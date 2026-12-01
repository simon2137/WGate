import { vpnExtension } from '@kit.NetworkKit';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WgTunnel } from '../model/Tunnel';
import { TunnelStore } from './TunnelStore';
import { KeepAlive } from './KeepAlive';
import { withTimeout, isTimeout } from '../util/Async';
import { Diag } from '../util/Diag';

const DOMAIN: number = 0x0001;
const TAG: string = 'VpnControl';
const EXT_ABILITY: string = 'WgVpnExtAbility';
const START_TIMEOUT_MS: number = 20000;
const STOP_TIMEOUT_MS: number = 8000;

function want(tunnel: WgTunnel): Want {
  return {
    bundleName: 'com.wgate.app',
    abilityName: EXT_ABILITY,
    parameters: { 'tunnel': JSON.stringify(tunnel) }
  };
}

/**
 * Asks the system to bring the tunnel up. Resolves to '' on success, or to a
 * sentence that can be shown as-is. The system answers long before the extension
 * has a tun device, so a later failure only shows up in the startup trace.
 */
export async function startTunnel(tunnel: WgTunnel): Promise<string> {
  TunnelStore.setLastError('');
  TunnelStore.setDesired(tunnel.id);
  Diag.write(`connect requested: ${tunnel.name} -> ${tunnel.peers[0].host}:${tunnel.peers[0].port}`);
  try {
    await withTimeout(vpnExtension.startVpnExtensionAbility(want(tunnel)), START_TIMEOUT_MS, 'start');
    Diag.write('startVpnExtensionAbility returned, the extension should be up');
    // A desktop keeps this process scheduled for as long as the tunnel is
    // wanted, and the request is the first moment that is true. Asking here
    // rather than in onBackground covers the close-to-tray path, which never
    // calls onBackground at all (see service/KeepAlive.ets).
    KeepAlive.reconcile();
    return '';
  } catch (err) {
    const e = err as BusinessError;
    hilog.error(DOMAIN, TAG, `start failed: ${e.code} ${e.message}`);
    Diag.write(`startVpnExtensionAbility failed: ${e.code} ${e.message}`);
    TunnelStore.setDesired('');
    const message: string = isTimeout(e) ?
      'The system did not confirm the WireGuard request' : `Could not start WireGuard (${e.code})`;
    TunnelStore.setLastError(message, tunnel.name, tunnel.id);
    return message;
  }
}

export async function stopTunnel(tunnel: WgTunnel, reason: string): Promise<void> {
  // The reason is for the trace: when a tunnel disappears on its own, the first
  // question is always which piece of the app asked for it.
  Diag.write(`stop requested (${reason}): ${tunnel.name}`);
  TunnelStore.setDesired('');
  try {
    await withTimeout(vpnExtension.stopVpnExtensionAbility(want(tunnel)), STOP_TIMEOUT_MS, 'stop');
  } catch (err) {
    const e = err as BusinessError;
    hilog.warn(DOMAIN, TAG, `stop failed: ${e.code} ${e.message}`);
  }
  TunnelStore.setActive('');
  // Nothing is wanted any more, so the desktop gives the continuous task back
  // instead of keeping the process (and its tray) scheduled for nothing.
  KeepAlive.reconcile();
}

/**
 * Six seconds after the request, the trace file says whether the extension came
 * up. Returns the first problem line, or '' when the start looks healthy.
 *
 * `notice:` lines are not the tunnel's business: the shade only mirrors it, so a
 * device that does not allow notifications must not be reported as a tunnel that
 * failed to start. The trace keeps those lines for whoever reads it by hand.
 */
export function startupProblem(): string {
  const text: string = Diag.read();
  if (text.length === 0) {
    return '';
  }
  const lines: string[] = text.split('\n').filter((line: string) => line.length > 0);
  for (let i = lines.length - 1; i >= 0 && i >= lines.length - 4; i--) {
    const line: string = lines[i];
    if (line.indexOf('notice: ') >= 0) {
      continue;
    }
    if (line.indexOf('failed') >= 0 || line.indexOf('engine open -> -') >= 0 ||
        line.indexOf('threw') >= 0) {
      return line.substring(line.indexOf('  ') + 2).trim();
    }
  }
  if (text.indexOf('extension onCreate') < 0) {
    return 'The WireGuard service did not start. Open Logs for the startup trace.';
  }
  return '';
}
