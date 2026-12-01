/**
 * A small append-only trace file shared by the UI and the VPN extension.
 *
 * The two do not reliably share memory: a `VpnExtensionAbility` may run in its
 * own process, and `preferences` caches per process, so an error the extension
 * records there can be invisible to the UI that started it. A file in the app's
 * `filesDir` is the only channel that always crosses that boundary, and it
 * survives the process being killed, which is exactly what happens when the VPN
 * setup fails.
 */
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';

const DOMAIN: number = 0x0001;
const TAG: string = 'Diag';
const FILE_NAME: string = 'vpn_diag.log';
/**
 * Keeps the trace readable in a sheet and bounded on disk.
 *
 * 24k rather than the 8k it used to be: the two processes now say they are alive
 * once a minute and twice a minute (see EntryAbility.beat and
 * WgVpnExtAbility.heartbeat), which is roughly four lines a minute at rest, so
 * this is about an hour of history -- long enough that the moment a report is
 * about is still in the file when the report is written.
 */
const MAX_CHARS: number = 24000;
/** Marks a trace written after the UTF-8 fix; older files lack it. */
const FORMAT: string = 'trace v2';

export class Diag {
  private static dir: string = '';

  static init(context: common.Context): void {
    if (Diag.dir.length === 0) {
      Diag.dir = context.filesDir;
      Diag.migrate();
    }
  }

  /**
   * Drops a trace written before the file was decoded as UTF-8: those lines
   * were re-encoded on every append, so they can never read correctly again.
   */
  private static migrate(): void {
    const text = Diag.read();
    if (text.includes(FORMAT)) {
      return;
    }
    if (text.length > 0) {
      Diag.clear();
    }
    Diag.write(FORMAT);
  }

  /** Sandbox directory shared by both processes; '' until init() ran. */
  static directory(): string {
    return Diag.dir;
  }

  private static path(): string {
    return Diag.dir + '/' + FILE_NAME;
  }

  /**
   * Appends one line. Every failure path of the VPN setup calls this, so it is
   * deliberately forgiving: a diagnostic that throws is worse than none.
   *
   * The format marker is written with the first line of an empty file, not only
   * by init(): a line can land before the other process has initialised, and a
   * file without the marker is what migrate() clears.
   */
  static write(message: string): void {
    if (Diag.dir.length === 0) {
      return;
    }
    try {
      const now = new Date();
      const stamp: string = now.toTimeString().substring(0, 8);
      let text: string = Diag.read();
      if (text.length === 0) {
        text = stamp + '  ' + FORMAT + '\n';
      }
      text += stamp + '  ' + message + '\n';
      if (text.length > MAX_CHARS) {
        text = Diag.tail(text);
      }
      const file = fileIo.openSync(Diag.path(),
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, text);
      fileIo.closeSync(file);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, `trace write failed: ${(err as Error).message}`);
    }
  }

  /**
   * The last MAX_CHARS characters, with the format marker kept.
   *
   * A plain `substring` rolls the marker off the top once the trace has run long
   * enough, and the next process to call init() then reads a file without it as
   * a pre-v2 trace and clears it -- a trace that deletes itself exactly when it
   * has become long enough to be worth exporting. The body starts on a line
   * boundary for the same reason: half a timestamped line at the top reads as a
   * message that never happened.
   */
  private static tail(text: string): string {
    const headEnd: number = text.indexOf('\n');
    if (headEnd < 0) {
      return text.substring(text.length - MAX_CHARS);
    }
    const head: string = text.substring(0, headEnd + 1);
    if (head.length >= MAX_CHARS) {
      return text.substring(text.length - MAX_CHARS);
    }
    const keep: number = MAX_CHARS - head.length;
    let body: string = text.substring(text.length - keep);
    const firstEnd: number = body.indexOf('\n');
    if (firstEnd >= 0) {
      body = body.substring(firstEnd + 1);
    }
    return head + body;
  }

  static read(): string {
    if (Diag.dir.length === 0) {
      return '';
    }
    try {
      if (!fileIo.accessSync(Diag.path())) {
        return '';
      }
      const file = fileIo.openSync(Diag.path(), fileIo.OpenMode.READ_ONLY);
      const stat = fileIo.statSync(file.fd);
      const buffer = new ArrayBuffer(stat.size);
      const read = fileIo.readSync(file.fd, buffer);
      fileIo.closeSync(file);
      return buffer2text(buffer, read);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, `trace read failed: ${(err as Error).message}`);
      return '';
    }
  }

  static clear(): void {
    try {
      if (fileIo.accessSync(Diag.path())) {
        fileIo.unlinkSync(Diag.path());
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, `trace clear failed: ${(err as Error).message}`);
    }
  }
}

function buffer2text(buffer: ArrayBuffer, length: number): string {
  // The file is UTF-8. Decoding it byte by byte and writing the result back
  // re-encoded every non-ASCII byte again on each append, which is how a
  // Chinese tunnel name turned the whole trace into mojibake.
  const view = new Uint8Array(buffer, 0, length);
  try {
    return util.TextDecoder.create('utf-8').decodeToString(view);
  } catch (err) {
    return '';
  }
}
