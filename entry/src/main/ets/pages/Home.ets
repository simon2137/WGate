import { common } from '@kit.AbilityKit';
import { router, window } from '@kit.ArkUI';
import pasteboard from '@ohos.pasteboard';
import { fileIo, picker } from '@kit.CoreFileKit';
import { BusinessError, zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { WgTunnel, parseWgQuick, toWgQuick } from '../model/Tunnel';
import { TunnelStore } from '../service/TunnelStore';
import { SettingsStore } from '../service/SettingsStore';
import { Diag } from '../util/Diag';
import { publishedTunnelId } from '../service/EngineStatus';
import { AutoTunnel } from '../service/AutoTunnel';
import {
  startTunnel, stopTunnel
} from '../service/VpnControl';
import { Palette, Type, ROW_PAD_H , FONT, applyScheme, resolveTheme, isLightScheme, glassCore, glassHalo, followSystemAppearance} from '../theme/Theme';
import { BottomNav, navWidth } from '../components/BottomNav';
import { PinLockPad } from '../components/PinLockPad';
import { NameTunnelSheet } from '../components/NameTunnelSheet';
import { SurfaceRow, SectionHeader } from '../components/SurfaceRow';
import { TunnelsView } from '../view/TunnelsView';
import { AutoTunnelView } from '../view/AutoTunnelView';
import { SettingsView } from '../view/SettingsView';
import { SupportView } from '../view/SupportView';
import { Tr } from '../i18n/Tr';
import { offeredLocale } from '../i18n/Locales';
import { sheetWillDismiss } from '../components/SheetGestures';

const SHEET_NONE: string = '';
const SHEET_IMPORT: string = 'import';
const SHEET_DETAIL: string = 'detail';
const SHEET_LOGS: string = 'logs';
const SHEET_APPEARANCE: string = 'appearance';
const SHEET_PREFERRED: string = 'preferred';
/** The naming step an import ends in; the same sheet, a different body. */
const SHEET_NAME: string = 'name';

const THEMES: string[] = ['automatic', 'dark', 'darker', 'amoled'];

/** Slide-and-fade used when the capsule switches between the main tabs. */
const TAB_TRANSITION: TransitionEffect = TransitionEffect
  .translate({ y: 24 })
  .combine(TransitionEffect.OPACITY)
  .animation({ duration: 280, curve: Curve.EaseOut });

/**
 * What one import produced: the tunnel that is now stored, and whether it is new.
 *
 * Importing a configuration that is already there updates it instead of piling up
 * duplicates, and an update must not be renamed by the dialog: the name the user
 * gave that tunnel once is the one it keeps.
 */
interface Imported {
  tunnel: WgTunnel;
  created: boolean;
}

/** One pending naming question, settled by the dialog or by its dismissal. */
class NameRequest {
  tunnel: WgTunnel;
  resolve: (name: string) => void;
  settled: boolean = false;

  constructor(tunnel: WgTunnel, resolve: (name: string) => void) {
    this.tunnel = tunnel;
    this.resolve = resolve;
  }
}

/**
 * The four-tab shell, matching the reference app's `MainScreen`:
 * Tunnels / Auto-tunnel / Settings / Support, with the tab bar replaced by the
 * HarmonyOS immersive material bar.
 */
@Entry
@Component
struct Home {
  @StorageProp('theme_tick') themeTick: number = 0;
  // System-bar avoid insets (set by EntryAbility): the app draws full screen, so
  // the top inset keeps the tab headers below the status bar and the bottom inset
  // keeps the capsule above the gesture bar.
  @StorageProp('safe_top') safeTop: number = 40;
  @StorageProp('safe_bottom') safeBottom: number = 40;
  @State tab: number = 0;
  // The capsule's light is drawn here rather than inside BottomNav: a child of
  // the node that carries the system material is composited into the material
  // pass, which washes its colour out to a grey smudge.
  @State navGlowX: number = -300;
  @State navGlow: number = 0;
  // Width of the window in vp, fed to `navWidth` so the capsule keeps its shape
  // on a tablet or a 2-in-1 window instead of stretching or shrinking to a stub.
  // Zero until the window is measured.
  @State windowVp: number = 0;
  @State tunnels: WgTunnel[] = [];
  @State activeId: string = '';
  @State toast: string = '';
  @State sheet: string = SHEET_NONE;
  @State detailId: string = '';
  @State logsText: string = '';
  @State themeName: string = 'dark';
  @State preferredId: string = '';
  /**
   * Set while the add sheet shows the box instead of the four rows: the clipboard
   * read was refused, so the sheet stays open and the system pastes into the box.
   */
  @State pasteMode: boolean = false;
  @State pasteText: string = '';
  @State pasteReason: string = '';
  @State pasteError: string = '';
  /** Set while the PIN lock is in front of the tabs. */
  @State locked: boolean = false;
  @State pinError: string = '';
  /**
   * The import waiting for a name, and whether the dialog can be shown yet.
   *
   * The add sheet is modal too, so opening the naming dialog while it is still on
   * screen puts two modals in the same frame and the field loses the keyboard.
   * `askName` therefore queues the question and the sheet's `onDisappear` releases
   * it. Neither field is painted, so neither is state.
   */
  private nameRequest: NameRequest | null = null;
  private nameQueued: boolean = false;
  /** The tunnel the naming body is asking about. */
  @State private nameTunnel: WgTunnel = new WgTunnel();

  aboutToAppear(): void {
    const context = getContext(this) as common.UIAbilityContext;
    SettingsStore.init(context);
    TunnelStore.init(context);
    Diag.init(context);
    // The reference app ships Inter; registering it through the UI context is
    // the non-deprecated path and takes effect for pages built afterwards.
    try {
      this.getUIContext().getFont().registerFont({
        familyName: 'Inter',
        familySrc: $rawfile('inter.ttf')
      });
      Diag.write('font: registered Inter');
    } catch (e) {
      Diag.write(`font: register failed ${(e as Error).message}`);
    }
    this.reload();
    this.themeName = SettingsStore.theme();
    applyScheme(resolveTheme(this.themeName, context));
    this.syncWindowTheme(context);
    this.watchWidth(context);
    // The interface language is looked up per literal, so it only has to be set
    // once before the first page is built. Only three interfaces are offered, so
    // anything else stored by an earlier build folds onto one of them here too.
    Tr.setLocale(offeredLocale(SettingsStore.language()));
    this.preferredId = SettingsStore.preferredTunnelId();
    this.locked = SettingsStore.pinHash().length > 0;
    AutoTunnel.start();
  }

  aboutToDisappear(): void {
    AutoTunnel.stop();
  }

  onPageShow(): void {
    this.reload();
    // A system appearance change made while another window was in front is not
    // delivered as a configuration callback — the ability was not the one being
    // configured — so the screen that comes back asks the device itself. With
    // `automatic` stored this repaints, and with any other theme it does
    // nothing (see `followSystemAppearance`).
    const context = getContext(this) as common.UIAbilityContext;
    followSystemAppearance(SettingsStore.theme(), context.config.colorMode);
    this.syncWindowTheme(context);
    // Resuming after the system took the VPN down leaves the rules intact; ask
    // again so a trusted network puts the tunnel back up without a manual tap.
    AutoTunnel.evaluate('page shown');
  }

  /**
   * Paints the window background and system bars from the APPLIED palette.
   *
   * `configureWindow` runs at startup, before the app has resolved its theme
   * (`context.config.colorMode` is not trustworthy yet for "automatic"), so its
   * guess can leave a mismatched window background behind the transparent bars.
   * Re-applying here — after `applyScheme` has set the real palette — makes the
   * bars follow whatever theme the page drew, in light and dark alike.
   */
  private syncWindowTheme(context: common.UIAbilityContext): void {
    window.getLastWindow(context).then((win: window.Window) => {
      const light: boolean = isLightScheme();
      const fg: string = light ? '#17191B' : '#EAF2FB';
      try {
        win.setWindowBackgroundColor(Palette.BACKGROUND);
      } catch (e) {
        // Not fatal: the page itself still covers the content area.
      }
      win.setWindowSystemBarProperties({
        statusBarContentColor: fg,
        navigationBarContentColor: fg,
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000'
      }).catch((e: Error) => {
        console.error(`ui: sysbar sync failed ${e.message}`);
      });
    }).catch((e: Error) => {
      console.error(`ui: getLastWindow failed ${e.message}`);
    });
  }

  /**
   * Tracks the window width so the capsule can keep its shape on every device.
   *
   * Breakpoints follow the window, not the screen: a 2-in-1 window is resized at
   * will and a foldable's usable width changes while it runs. `navWidth` turns
   * this into the capsule's length — the phone's 74 % until the window is wide
   * enough for the reference 2-in-1's 28 % to be longer, then that share.
   */
  private watchWidth(context: common.UIAbilityContext): void {
    window.getLastWindow(context).then((win: window.Window) => {
      this.windowVp = px2vp(win.getWindowProperties().windowRect.width);
      win.on('windowSizeChange', (size: window.Size) => {
        this.windowVp = px2vp(size.width);
      });
    }).catch((e: Error) => {
      // The capsule keeps the phone's length; narrower than it could be, and
      // nothing else in the app depends on the measurement.
      console.error(`ui: window metrics unavailable ${e.message}`);
    });
  }

  private reload(): void {
    this.tunnels = TunnelStore.list();
    // Only what the extension actually reports counts as running. The stored
    // "desired" tunnel is the intent a killed session left behind: painting it
    // as the active row is what made the list show a switch on next to
    // "Disconnected". Auto-tunnel re-checks the network at startup, and the
    // list adopts the id it publishes.
    this.activeId = publishedTunnelId();
  }

  private flash(message: string): void {
    this.toast = message;
    setTimeout(() => {
      if (this.toast === message) {
        this.toast = '';
      }
    }, 2600);
  }

  private copyConfig(tunnel: WgTunnel): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, toWgQuick(tunnel));
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.flash(Tr.t('Configuration copied'));
    }).catch(() => {
      this.flash(Tr.t('Could not copy the configuration'));
    });
  }

  /**
   * Stores one configuration text. Re-importing the same keys and endpoint
   * updates the existing tunnel instead of piling up duplicates.
   *
   * `created` is what decides whether the naming dialog appears: a tunnel the user
   * already named is not asked about again, no matter which import path found it.
   */
  private storeImported(text: string, fallbackName: string): Imported | null {
    const raw: string = text.trim();
    if (raw.length === 0) {
      return null;
    }
    const parsed: WgTunnel | null = parseWgQuick(raw, fallbackName);
    if (parsed === null) {
      return null;
    }
    let created: boolean = true;
    const existing: WgTunnel[] = TunnelStore.list();
    for (let i = 0; i < existing.length; i++) {
      const other: WgTunnel = existing[i];
      if (other.privateKey === parsed.privateKey && other.peers.length > 0 &&
          parsed.peers.length > 0 && other.peers[0].host === parsed.peers[0].host &&
          other.peers[0].port === parsed.peers[0].port) {
        parsed.id = other.id;
        parsed.name = other.name;
        created = false;
        break;
      }
    }
    TunnelStore.save(parsed);
    // Written right after the store so the audit can measure save -> dialog.
    Diag.write(`import: saved ${parsed.id} t=${Date.now()}`);
    this.applyInterfaceDefaults(parsed, raw);
    return { tunnel: parsed, created: created };
  }

  /**
   * HarmonyOS hands out the clipboard only to an app that holds
   * `ohos.permission.READ_PASTEBOARD`, a system permission an ordinary install
   * cannot obtain, so the read is normally refused. That refusal is not an empty
   * clipboard: the add sheet stays open and turns into a box, which the system's
   * own Paste action fills without asking this app for any permission. Switching
   * the sheet's body rather than closing and reopening it keeps the sheet from
   * being torn down mid-animation.
   */
  private importFromClipboard(): void {
    pasteboard.getSystemPasteboard().getData().then((data: pasteboard.PasteData) => {
      let text: string = '';
      try {
        text = data.getPrimaryText();
      } catch (e) {
        Diag.write(`import: clipboard holds no text: ${e}`);
      }
      this.importPasted(text);
    }).catch((err: BusinessError) => {
      Diag.write(`import: clipboard read refused (${err.code})`);
      this.pasteText = '';
      this.pasteReason = Tr.t('Paste the configuration into the box below instead');
      this.pasteMode = true;
    });
  }

  /** Stores one pasted configuration, or says why it is not one. */
  private importPasted(text: string): void {
    const result: Imported | null = this.storeImported(text, Tr.t('Imported configuration'));
    if (result === null) {
      // The sheet covers the page, so its toast would never be seen: the reason
      // goes into the sheet itself and the box keeps what was pasted.
      this.pasteError = Tr.t('That is not a WireGuard configuration');
      return;
    }
    this.pasteError = '';
    this.pasteText = '';
    this.pasteMode = false;
    this.sheet = SHEET_NONE;
    if (result.created) {
      // Closing the sheet first matters: `askName` waits for its onDisappear, so
      // the naming dialog is opened onto a page that is no longer covered.
      this.askName(result.tunnel).then(() => {
        this.reload();
        this.flash(Tr.tf('Imported %1$s', result.tunnel.name));
      });
      return;
    }
    this.reload();
    this.flash(Tr.tf('Imported %1$s', result.tunnel.name));
  }

  /** A picked document, read as UTF-8 text. */
  private readPickedText(path: string): string {
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      const info = fileIo.statSync(file.fd);
      const buffer = new ArrayBuffer(info.size > 0 ? info.size : 4096);
      const read = fileIo.readSync(file.fd, buffer);
      const decoder = util.TextDecoder.create('utf-8');
      return decoder.decodeToString(new Uint8Array(buffer, 0, read));
    } finally {
      fileIo.closeSync(file);
    }
  }

  private static isConfiguration(name: string): boolean {
    const lower: string = name.toLowerCase();
    return lower.endsWith('.conf') || lower.endsWith('.wg') || lower.endsWith('.txt');
  }

  private async importFromFileOrZip(): Promise<void> {
    this.sheet = SHEET_NONE;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const documents = new picker.DocumentViewPicker(context);
      const uris: string[] = await documents.select({
        maxSelectNumber: 1,
        fileSuffixFilters: ['.conf', '.wg', '.txt', '.zip']
      });
      if (uris.length === 0) {
        return;
      }
      const uri: string = uris[0];
      if (uri.toLowerCase().endsWith('.zip')) {
        const count: number = await this.importFromZip(uri);
        this.reload();
        this.flash(count > 0 ? Tr.tf('Imported tunnels: %1$s', count.toString())
          : Tr.t('That zip holds no configuration'));
        return;
      }
      const result: Imported | null =
        this.storeImported(this.readPickedText(uri), Tr.t('Imported configuration'));
      if (result === null) {
        this.reload();
        this.flash(Tr.t('That file is not a WireGuard configuration'));
        return;
      }
      if (result.created) {
        // The add sheet is already gone here — the picker outlived its closing
        // animation — so the question can open straight away.
        await this.askName(result.tunnel);
      }
      this.reload();
      this.flash(Tr.tf('Imported %1$s', result.tunnel.name));
    } catch (e) {
      Diag.write(`import: file failed: ${e}`);
      this.flash(Tr.t('Could not read that file'));
    }
  }

  /**
   * A zip of `.conf` files: the archive is copied into the cache, unpacked there
   * (zlib only reads real paths, not document uris) and every configuration in
   * it is imported.
   */
  private async importFromZip(uri: string): Promise<number> {
    const context = getContext(this) as common.UIAbilityContext;
    const work: string = `${context.cacheDir}/import-${Date.now()}`;
    const out: string = `${work}/out`;
    fileIo.mkdirSync(work);
    // `decompressFile` extracts into an existing directory; it rejects a path it
    // would have to create (`900002: destination path is not an existing
    // directory`), which is what kept every zip import failing on this platform.
    fileIo.mkdirSync(out);
    try {
      // The picker hands over a `file://docs/...` URI that only the descriptor it
      // granted may open. `copyFileSync` resolves the URI as a path and fails with
      // ENOENT (`import: file failed: No such file or directory`), so the archive
      // is copied through its own descriptor.
      const source = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const stat = fileIo.statSync(source.fd);
        const buffer = new ArrayBuffer(stat.size);
        const read: number = fileIo.readSync(source.fd, buffer);
        const target = fileIo.openSync(`${work}/bundle.zip`,
          fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
        fileIo.writeSync(target.fd, buffer.slice(0, read));
        fileIo.closeSync(target);
      } finally {
        fileIo.closeSync(source);
      }
      await zlib.decompressFile(`${work}/bundle.zip`, out);
      // Collect first, import after. The archive's order is whatever the zip tool
      // wrote — `tunnels-5.zip` stores e,d,c,b,a — and naming five tunnels in an
      // order nobody can predict is impossible to follow, so the file order is
      // what the questions follow.
      const folders: string[] = [out];
      const paths: string[] = [];
      while (folders.length > 0) {
        const folder: string = folders.pop() as string;
        const names: string[] = fileIo.listFileSync(folder);
        for (let i = 0; i < names.length; i++) {
          const path: string = `${folder}/${names[i]}`;
          if (fileIo.statSync(path).isDirectory()) {
            folders.push(path);
          } else if (Home.isConfiguration(names[i])) {
            paths.push(path);
          }
        }
      }
      paths.sort((left: string, right: string) => left < right ? -1 : (left > right ? 1 : 0));
      let count: number = 0;
      for (let i = 0; i < paths.length; i++) {
        const result: Imported | null =
          this.storeImported(this.readPickedText(paths[i]), Tr.t('Imported configuration'));
        if (result === null) {
          continue;
        }
        count++;
        if (result.created) {
          // One question at a time: the next file is imported only after this one
          // has been named, so an answer can never land on the wrong tunnel.
          await this.askName(result.tunnel);
        }
      }
      return count;
    } finally {
      try {
        fileIo.rmdirSync(work);
      } catch (e) {
        Diag.write(`import: cache cleanup failed: ${e}`);
      }
    }
  }

  /**
   * Asks for a newly imported tunnel's name.
   *
   * The answer is '' when the user keeps the endpoint name (Cancel, the mask, the
   * back key), so the caller never has to tell "dismissed" from "left empty".
   */
  private askName(tunnel: WgTunnel): Promise<string> {
    return new Promise<string>((resolve: (name: string) => void) => {
      this.nameRequest = new NameRequest(tunnel, resolve);
      this.nameQueued = true;
      this.maybeOpenNaming();
    });
  }

  /**
   * Opens the queued question — but only once the add sheet is out of the way.
   *
   * Two panels in the same frame lose the keyboard and the focus ring, so the add
   * sheet's `onDisappear` calls back here instead of the import opening the naming
   * sheet itself.
   */
  private maybeOpenNaming(): void {
    const request: NameRequest | null = this.nameRequest;
    if (request === null || !this.nameQueued) {
      return;
    }
    if (this.sheet !== SHEET_NONE) {
      return;
    }
    this.nameQueued = false;
    Diag.write(`import: naming dialog ${request.tunnel.id} t=${Date.now()}`);
    // The same sheet surface the add panel uses, with the naming body in it: one
    // mechanism for both steps, and the fields sit at the top where the keyboard
    // cannot cover them.
    this.nameTunnel = request.tunnel;
    this.sheet = SHEET_NAME;
  }

  /**
   * Applies the answer and releases the importer waiting for it.
   *
   * `settled` makes this idempotent: Save answers and then the sheet closes, and
   * the dismissal callback that follows must not repaint the list twice.
   */
  private completeNaming(name: string, close: boolean): void {
    const request: NameRequest | null = this.nameRequest;
    if (request === null || request.settled) {
      return;
    }
    request.settled = true;
    this.nameRequest = null;
    if (close) {
      this.sheet = SHEET_NONE;
    }
    const trimmed: string = name.trim();
    if (trimmed.length > 0 && trimmed !== request.tunnel.name) {
      request.tunnel.name = trimmed;
      TunnelStore.save(request.tunnel);
      Diag.write(`import: named ${request.tunnel.id} as ${trimmed} t=${Date.now()}`);
    }
    this.reload();
    request.resolve(name);
  }

  /**
   * How tall this sheet should be.
   *
   * A fixed list (the four import options, the four themes) has a known height, so
   * a `MEDIUM` sheet left a measured 200vp of dead space under it. Everything whose
   * height depends on data — a tunnel's details, the engine log, the preferred
   * tunnel list, the paste box — keeps the half sheet, where the extra room is
   * where the content goes.
   */
  private sheetHeight(): SheetSize {
    if (this.sheet === SHEET_NAME) {
      return SheetSize.FIT_CONTENT;
    }
    if (this.sheet === SHEET_IMPORT) {
      return SheetSize.FIT_CONTENT;
    }
    if (this.sheet === SHEET_APPEARANCE) {
      return SheetSize.FIT_CONTENT;
    }
    return SheetSize.MEDIUM;
  }

  /** The body of the naming sheet; the sheet itself is a window-level surface. */
  @Builder
  private nameSheetBody() {
    NameTunnelSheet({
      tunnel: this.nameTunnel,
      onDone: (name: string) => {
        this.completeNaming(name, true);
      }
    })
  }

  /**
   * `TunnelGlobalsScreen`'s contract: values a configuration leaves out come
   * from the global interface defaults.
   */
  private applyInterfaceDefaults(tunnel: WgTunnel, raw: string): void {
    let changed: boolean = false;
    if (raw.indexOf('MTU') < 0) {
      tunnel.mtu = SettingsStore.defaultMtu();
      changed = true;
    }
    if (raw.indexOf('DNS') < 0) {
      tunnel.dns = SettingsStore.defaultDns();
      changed = true;
    }
    if (raw.indexOf('PersistentKeepalive') < 0 && tunnel.peers.length > 0) {
      const keepalive: number = SettingsStore.defaultKeepalive();
      for (let i = 0; i < tunnel.peers.length; i++) {
        tunnel.peers[i].keepalive = keepalive;
      }
      changed = true;
    }
    if (changed) {
      TunnelStore.save(tunnel);
    }
  }

  private async removeTunnel(tunnel: WgTunnel): Promise<void> {
    if (this.activeId === tunnel.id) {
      await stopTunnel(tunnel, 'the tunnel was removed');
      this.activeId = '';
    }
    TunnelStore.remove(tunnel.id);
    this.sheet = SHEET_NONE;
    this.reload();
    this.flash(Tr.t('Tunnel deleted'));
  }

  private detailTunnel(): WgTunnel | null {
    for (let i = 0; i < this.tunnels.length; i++) {
      if (this.tunnels[i].id === this.detailId) {
        return this.tunnels[i];
      }
    }
    return null;
  }

  @Builder
  private sheetHeader(title: string) {
    Row() {
      Text(title)
        .fontSize(Type.TITLE_LARGE)
        .fontFamily(FONT)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ON_SURFACE)
        .layoutWeight(1)
    }
    .width('100%')
    .height(56)
    .padding({ left: ROW_PAD_H, right: ROW_PAD_H })
    .alignItems(VerticalAlign.Center)
  }

  /**
   * The paste box's own header — title only. The save action lives in the button
   * under the text area: pasting means reading and correcting a block of text, and
   * the button sits where the eye already is.
   *
   * It still reads state instead of taking a parameter: `pasteMode` flips *after*
   * the sheet is already up (the clipboard read can be refused) and a builder
   * parameter is captured when the row is first built, which is how the old title
   * stayed on screen while the body had already switched to the text box.
   */
  @Builder
  private pasteHeader() {
    Row() {
      Text(Tr.t('Paste config'))
        .fontSize(Type.TITLE_LARGE)
        .fontFamily(FONT)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ON_SURFACE)
        .layoutWeight(1)
      // The same save icon the settings sheets wear: this sheet takes a value and
      // writes it, so the action lives in the header, not in a button underneath.
      Row() {
        Image($r('app.media.ic_save'))
          .width(24)
          .height(24)
          .fillColor(Palette.PRIMARY)
      }
      .width(40)
      .height(40)
      .justifyContent(FlexAlign.Center)
      .accessibilityText(Tr.t('Save'))
      .onClick(() => {
        this.commitPaste();
      })
    }
    .width('100%')
    .height(56)
    .padding({ left: ROW_PAD_H, right: ROW_PAD_H })
    .alignItems(VerticalAlign.Center)
  }

  /** One row of the import sheet, the same shape as `TunnelImportSheet.kt`. */
  @Builder
  private importOption(icon: Resource, title: string, description: string, onTap: () => void) {
    Row() {
      Image(icon)
        .width(24)
        .height(24)
        .fillColor(Palette.ON_SURFACE)
      Column() {
        Text(title)
          .fontSize(Type.BODY_LARGE)
          .fontFamily(FONT)
          .fontColor(Palette.ON_SURFACE)
          .width('100%')
        if (description.length > 0) {
          Text(description)
            .fontSize(Type.BODY_SMALL)
            .fontFamily(FONT)
            .fontColor(Palette.MUTED)
            .width('100%')
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 16 })
    }
    .width('100%')
    .height(description.length > 0 ? 72 : 60)
    .padding({ left: ROW_PAD_H, right: ROW_PAD_H })
    .alignItems(VerticalAlign.Center)
    .onClick(onTap)
  }

  /** Saves the pasted configuration, or says why there is nothing to save. */
  private commitPaste(): void {
    if (this.pasteText.trim().length === 0) {
      this.pasteError = Tr.t('Paste a configuration first');
      return;
    }
    this.importPasted(this.pasteText);
  }

  @Builder
  private importSheet() {
    Column() {
      if (this.pasteMode) {
        this.pasteHeader();
        this.pasteBox();
      } else {
        this.sheetHeader(Tr.t('Add tunnel'));
        Column() {
            this.importOption($r('app.media.ic_folder'), Tr.t('Add from file or zip'),
              Tr.t('.conf, .wg, or a zip of them'), () => {
                this.importFromFileOrZip();
              })
            this.importOption($r('app.media.ic_qr'), Tr.t('Add from QR code'), '', () => {
              this.sheet = SHEET_NONE;
              router.pushUrl({ url: 'pages/Scan' });
            })
            this.importOption($r('app.media.ic_copy'), Tr.t('Add from clipboard'), '', () => {
              this.importFromClipboard();
            })
            this.importOption($r('app.media.ic_add'), Tr.t('Create from scratch'), '', () => {
              this.sheet = SHEET_NONE;
              router.pushUrl({ url: 'pages/ConfigEdit' });
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ bottom: 48 })
  }

  /**
   * The box that stands in for a direct clipboard read: the system's own Paste
   * action fills it, which asks this app for no permission at all.
   */
  @Builder
  private pasteBox() {
    Column() {
      if (this.pasteReason.length > 0) {
        Text(this.pasteReason)
          .fontSize(Type.BODY_SMALL)
          .fontFamily(FONT)
          .fontColor(Palette.MUTED)
          .width('100%')
          .padding({ left: ROW_PAD_H, right: ROW_PAD_H, bottom: 12 })
      }
      TextArea({
        text: this.pasteText,
        placeholder: '[Interface]\nPrivateKey = ...\nAddress = 10.66.0.2/32\n\n[Peer]\nPublicKey = ...\nEndpoint = host:51820\nAllowedIPs = 0.0.0.0/0'
      })
        .fontSize(Type.BODY_SMALL)
        .fontFamily('monospace')
        .fontColor(Palette.ON_SURFACE)
        .placeholderColor(Palette.MUTED)
        .backgroundColor(Palette.SURFACE)
        .borderRadius(8)
        .height(220)
        .width('100%')
        .padding(12)
        .defaultFocus(true)
        .onChange((value: string) => {
          this.pasteText = value;
          this.pasteError = '';
        })
      if (this.pasteError.length > 0) {
        Text(this.pasteError)
          .fontSize(Type.BODY_SMALL)
          .fontFamily(FONT)
          .fontColor(Palette.ALERT)
          .width('100%')
          .padding({ top: 8 })
      }
    }
    .width('100%')
    // The same 48vp foot the settings sheets use: the box (or its error line)
    // keeps clear of the sheet's rounded bottom edge.
    .padding({ left: ROW_PAD_H, right: ROW_PAD_H, bottom: 48 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private detailSheet() {
    Column() {
      this.sheetHeader(Tr.t('Tunnel details'))
      if (this.detailTunnel() !== null) {
        Scroll() {
          Column() {
            SurfaceRow({ title: Tr.t('Name'), trailingText: this.detailTunnel()!.name })
            SurfaceRow({
              title: Tr.t('Endpoint'),
              trailingText: this.detailTunnel()!.peers.length > 0 ?
                `${this.detailTunnel()!.peers[0].host}:${this.detailTunnel()!.peers[0].port}` : '—'
            })
            SurfaceRow({ title: Tr.t('Interface'), trailingText: this.detailTunnel()!.address })
            SurfaceRow({ title: 'DNS', trailingText: this.detailTunnel()!.dns })
            SurfaceRow({
              title: Tr.t('Allowed IPs'),
              trailingText: this.detailTunnel()!.peers.length > 0 ?
                this.detailTunnel()!.peers[0].allowedIPs : '—'
            })
            SurfaceRow({ title: Tr.t('MTU'), trailingText: this.detailTunnel()!.mtu.toString() })
            if (this.detailTunnel()!.awg) {
              SurfaceRow({
                title: 'AmneziaWG',
                trailingText: `Jc ${this.detailTunnel()!.jc} · Jmin ${this.detailTunnel()!.jmin}`
              })
            }

            Row() {
              Button(this.activeId === this.detailId ? Tr.t('Disconnect') : Tr.t('Connect'))
                .fontColor(Palette.BACKGROUND)
                .backgroundColor(Palette.PRIMARY)
                .layoutWeight(1)
                .onClick(() => {
                  this.toggleDetail();
                })
              Button(Tr.t('Copy'))
                .fontColor(Palette.ON_SURFACE)
                .backgroundColor(Palette.RAISED)
                .layoutWeight(1)
                .margin({ left: 8 })
                .onClick(() => {
                  this.copyConfig(this.detailTunnel()!);
                })
            }
            .width('100%')
            .margin({ top: 16 })

            Button(Tr.t('Delete'))
              .fontColor(Palette.ALERT)
              .backgroundColor(Palette.RAISED)
              .width('100%')
              .margin({ top: 8 })
              .onClick(() => {
                this.removeTunnel(this.detailTunnel()!);
              })
          }
          .width('100%')
          .padding({ left: ROW_PAD_H, right: ROW_PAD_H, bottom: 24 })
        }
        .edgeEffect(EdgeEffect.Spring)
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
    }
    .width('100%')
    .height('100%')
  }

  private async toggleDetail(): Promise<void> {
    const tunnel: WgTunnel | null = this.detailTunnel();
    if (tunnel === null) {
      return;
    }
    if (this.activeId === tunnel.id) {
      await stopTunnel(tunnel, 'the switch in settings was turned off');
      this.activeId = '';
    } else {
      const problem: string = await startTunnel(tunnel);
      if (problem.length > 0) {
        this.flash(problem);
      } else {
        this.activeId = tunnel.id;
        TunnelStore.setActive(tunnel.id);
      }
    }
    this.reload();
  }

  @Builder
  private logsSheet() {
    Column() {
      this.sheetHeader(Tr.t('Engine log'))
      Scroll() {
        Text(this.logsText.length > 0 ? this.logsText : 'no log lines yet')
          .fontSize(Type.BODY_SMALL)
          .fontFamily(FONT)
          .fontFamily('monospace')
          .fontColor(Palette.MUTED)
          .width('100%')
          .padding(12)
      }
      .edgeEffect(EdgeEffect.Spring)
      .layoutWeight(1)
      .backgroundColor(Palette.SURFACE)
      .borderRadius(8)
      .margin({ left: ROW_PAD_H, right: ROW_PAD_H })
      .align(Alignment.Top)
      Button(Tr.t('Clear'))
        .fontColor(Palette.ON_SURFACE)
        .backgroundColor(Palette.RAISED)
        .width('100%')
        .margin({ left: ROW_PAD_H, right: ROW_PAD_H, top: 12, bottom: 12 })
        .onClick(() => {
          Diag.clear();
          this.logsText = '';
        })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private appearanceSheet() {
    Column() {
      this.sheetHeader(Tr.t('Appearance'))
      Column() {
          ForEach(THEMES, (name: string) => {
            SurfaceRow({
              title: name.charAt(0).toUpperCase() + name.substring(1),
              trailingText: this.themeName === name ? Tr.t('Selected') : '',
              onTap: () => {
                this.themeName = name;
                SettingsStore.setTheme(name);
              }
            })
          }, (name: string) => `${name}-${this.themeName === name}`)
          Text(Tr.t('The dark palette is used in this build; the other options are recorded for later.'))
            .fontSize(Type.BODY_SMALL)
            .fontFamily(FONT)
            .fontColor(Palette.MUTED)
            .padding({ left: ROW_PAD_H, right: ROW_PAD_H, top: 16 })
        }
        .width('100%')
    }
    .width('100%')
    .padding({ bottom: 48 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private preferredSheet() {
    Column() {
      this.sheetHeader(Tr.t('Preferred tunnel'))
      Scroll() {
        Column() {
          ForEach(this.tunnels, (tunnel: WgTunnel) => {
            SurfaceRow({
              title: tunnel.name,
              trailingText: this.preferredId === tunnel.id ? Tr.t('Selected') : '',
              onTap: () => {
                this.preferredId = tunnel.id;
                SettingsStore.setPreferredTunnelId(tunnel.id);
                this.sheet = SHEET_NONE;
              }
            })
          }, (tunnel: WgTunnel) => `${tunnel.id}-${this.preferredId === tunnel.id}`)
        }
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private sheetBody() {
    if (this.sheet === SHEET_IMPORT) {
      this.importSheet();
    } else if (this.sheet === SHEET_DETAIL) {
      this.detailSheet();
    } else if (this.sheet === SHEET_LOGS) {
      this.logsSheet();
    } else if (this.sheet === SHEET_APPEARANCE) {
      this.appearanceSheet();
    } else if (this.sheet === SHEET_NAME) {
      this.nameSheetBody();
    } else {
      this.preferredSheet();
    }
  }

  /** Halo of the capsule highlight; a white light paints nothing on the light palette. */
  private navHaloColor(): string {
    return glassHalo();
  }

  /** Bright core of the capsule highlight. */
  private navCoreColor(): string {
    return glassCore();
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.tab === 0) {
        TunnelsView({
          tunnels: $tunnels,
          activeId: $activeId,
          onOpenTunnel: (id: string) => {
            this.detailId = id;
            router.pushUrl({ url: 'pages/TunnelSettings', params: { id: id } });
          },
          onAdd: () => {
            this.pasteMode = false;
            this.pasteError = '';
            this.sheet = SHEET_IMPORT;
          },
          onChanged: () => {
            this.reload();
          },
          onError: (message: string) => {
            this.flash(message);
          }
        })
        .transition(TAB_TRANSITION)
      } else if (this.tab === 1) {
        AutoTunnelView({
          tunnels: $tunnels,
          onError: (message: string) => {
            this.flash(message);
          },
          onPickPreferred: () => {
            this.sheet = SHEET_PREFERRED;
          }
        })
        .transition(TAB_TRANSITION)
      } else if (this.tab === 2) {
        SettingsView({
          onOpenLogs: () => {
            this.logsText = Diag.read();
            this.sheet = SHEET_LOGS;
          },
          onOpenAppearance: () => {
            this.sheet = SHEET_APPEARANCE;
          },
          onNote: (message: string) => {
            this.flash(message);
          }
        })
        .transition(TAB_TRANSITION)
      } else {
        SupportView()
          .transition(TAB_TRANSITION)
      }

      // The bar floats over the content so the immersive material has something
      // to refract; every list pads its bottom by BAR_SPACE to make room.
      BottomNav({
        selected: this.tab,
        autoActive: this.activeId.length > 0 && SettingsStore.autoEnabled(),
        barWidth: navWidth(this.windowVp),
        onSelect: (index: number) => {
          // Wrapping the branch change in animateTo drives the if/else views'
          // appearance/disappearance transitions, so switching tabs slides and
          // fades instead of snapping.
          animateTo({ duration: 280, curve: Curve.EaseOut }, () => {
            this.tab = index;
          });
          if (index === 0) {
            this.reload();
          }
        },
        onGlow: (x: number, on: boolean) => {
          // The light tracks the finger at once; only the brightness animates, so
          // a moving light never smears behind a quick flick. Faster in, gentler
          // out reads like light switching on and slowly cooling off.
          this.navGlowX = x;
          animateTo({ duration: on ? 100 : 240, curve: Curve.EaseOut }, () => {
            this.navGlow = on ? 1 : 0;
          });
        }
      })

      // The moving highlight, painted over the capsule from outside the material.
      // A radial gradient rather than a solid disc: a hard-edged circle reads as a
      // pasted layer, light has no edge.
      Column()
        .width(navWidth(this.windowVp))
        // The same length as the capsule, so the light stays inside it.
        .height(56)
        .radialGradient({
          center: [this.navGlowX, 28],
          radius: 110,
          colors: [
            [this.navCoreColor(), 0.0],
            [this.navHaloColor(), 0.42],
            ['#00FFFFFF', 1.0]
          ] as Array<[ResourceColor, number]>
        })
        .opacity(this.navGlow)
        .borderRadius(28)
        .clip(true)
        .margin({ bottom: 16 + this.safeBottom })
        .hitTestBehavior(HitTestMode.None)

      // The reference app gates the tunnel list behind `PinLockScreen`; here the
      // pad covers the tabs so nothing underneath can be tapped.
      if (this.locked) {
        Column() {
          PinLockPad({
            title: Tr.t('Enter PIN'),
            error: this.pinError,
            onCode: (code: string) => {
              if (SettingsStore.checkPin(code)) {
                this.locked = false;
                this.pinError = '';
                Diag.write('pin: unlocked');
                return;
              }
              this.pinError = 'Pin is incorrect';
              setTimeout(() => {
                this.pinError = '';
              }, 1600);
            }
          })
            .width('100%')
            .height('100%')
        }
        .width('100%')
        .height('100%')
        .backgroundColor(Palette.BACKGROUND)
      }

      if (this.toast.length > 0) {
        Text(this.toast)
          .fontSize(Type.BODY_SMALL)
          .fontFamily(FONT)
          .fontColor(Palette.ON_SURFACE)
          .backgroundColor(Palette.RAISED)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .borderRadius(20)
          .margin({ bottom: 96 })
      }
    }
    .width('100%')
    .height('100%')
    // Full-screen rendering: this background fills behind the status bar, and
    // the top inset keeps every tab's header below the status bar.
    .backgroundColor(Palette.BACKGROUND)
    .padding({ top: this.safeTop })
    .bindSheet(this.sheet !== SHEET_NONE, this.sheetBody(), {
      // The naming body asks one short question; a MEDIUM sheet gave it half a
      // screen of empty background under the field.
      height: this.sheetHeight(),
      dragBar: true,
      preferType: SheetType.BOTTOM,
      showClose: false,
      onWillDismiss: sheetWillDismiss('home'),
      backgroundColor: Palette.BACKGROUND,
      onDisappear: () => {
        const wasNaming: boolean = this.sheet === SHEET_NAME;
        this.sheet = SHEET_NONE;
        this.pasteMode = false;
        if (wasNaming) {
          // Dragged away or dismissed with the back key: the tunnel keeps the
          // endpoint name. A save already settled the request, so this is a no-op.
          this.completeNaming('', false);
          return;
        }
        // An import queued its naming question while this sheet was still up;
        // now that it is gone the naming body can take the focus it needs.
        this.maybeOpenNaming();
      }
    })
  }
}

