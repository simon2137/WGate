import { AbilityConstant, Configuration, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { rpc } from '@kit.IPCKit';
import { window, display, router } from '@kit.ArkUI';
import { vpnExtension } from '@kit.NetworkKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import wgcore from 'libwgcore.so';
import { WgTunnel, parseWgQuick } from '../model/Tunnel';
import { TunnelStore } from '../service/TunnelStore';
import { SettingsStore } from '../service/SettingsStore';
import { schemeFor, resolveTheme, followSystemAppearance } from '../theme/Theme';
import { Diag } from '../util/Diag';
import { publishedTunnelId } from '../service/EngineStatus';
import { BridgeStatus, StatusBridge } from '../util/StatusBridge';
import { KeepAlive } from '../service/KeepAlive';
import { TunnelGuard } from '../service/TunnelGuard';
import { PcTray } from '../service/PcTray';
import { toggleTunnel as toggleTunnelCommand } from '../service/TunnelCommands';
import { startTunnel } from '../service/VpnControl';
import { CardRefresh } from '../form/CardRefresh';
import { withTimeout, isTimeout } from '../util/Async';

const TAG: string = 'WgTunnel';
const ACTION_TOGGLE: string = 'com.wgate.app.action.TOGGLE_TUNNEL';
const EXT_ABILITY: string = 'WgVpnExtAbility';
/** The method name the desktop card's "call" action asks for (see form/WgCard.ets). */
const CARD_TOGGLE: string = 'cardToggle';
/**
 * How often this process says it is still running.
 *
 * A minute is short enough that a tunnel that died a minute ago is bracketed by
 * two heartbeats, and long enough that a day of it stays inside the trace's
 * rolling window.
 */
const HEARTBEAT_MS: number = 60000;

/** The want's action in words: an empty one is what a launcher or a card sends. */
function actionName(action: string | undefined): string {
  if (action === undefined || action.length === 0) {
    return 'none';
  }
  return action;
}

/** The window stage states, in words the trace can be read in. */
function stageEventName(event: window.WindowStageEventType): string {
  switch (event) {
    case window.WindowStageEventType.SHOWN:
      return 'shown';
    case window.WindowStageEventType.ACTIVE:
      return 'active';
    case window.WindowStageEventType.INACTIVE:
      return 'inactive';
    case window.WindowStageEventType.HIDDEN:
      return 'hidden';
    case window.WindowStageEventType.RESUMED:
      return 'resumed';
    case window.WindowStageEventType.PAUSED:
      return 'paused';
    default:
      return `event ${event}`;
  }
}

/**
 * What a callee handler has to hand back. The card's call action is a one-way
 * request — the switch only needs the palette repainted — so the reply is empty
 * and only exists because `CalleeCallback` is typed to return a Parcelable.
 */
class CardReply implements rpc.Parcelable {
  marshalling(messageSequence: rpc.MessageSequence): boolean {
    return true;
  }

  unmarshalling(messageSequence: rpc.MessageSequence): boolean {
    return true;
  }
}

function param(params: Record<string, Object> | undefined, key: string): string {
  if (params === undefined) {
    return '';
  }
  const value: Object | undefined = params[key];
  if (value === undefined || value === null) {
    return '';
  }
  return value.toString();
}

export default class EntryAbility extends UIAbility {
  // Kept so the window can be put aside and brought back: the desktop tray
  // minimises it instead of letting the close end the app, and its 打开主界面
  // entry has to show the window again (see watchCloseButton below).
  private stage: window.WindowStage | null = null;
  /**
   * The card the launcher asked to edit, if this launch is the card's long-press
   * "编辑" entry: the id cannot be routed before the page stack exists, so it is
   * parked here until onWindowStageCreate has loaded Home.
   */
  private pendingCardEdit: string = '';
  /** The once-a-minute "this process is still scheduled" timer, -1 before start. */
  private heartbeat: number = -1;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, TAG, 'EntryAbility onCreate');
    // The trace has to know its directory before the first line goes in: this
    // write used to come before Diag.init and was dropped, so a cold launch --
    // the one an exported trace is read for -- never said it had happened.
    Diag.init(this.context);
    Diag.write(`app: created for ${actionName(want.action)}`);
    TunnelStore.init(this.context);
    // The desktop continuous task needs a UIAbilityContext and the pages that
    // start a tunnel have none: the one window hands it over here.
    KeepAlive.attach(this.context);
    // The desktop card's switch runs in this process: a "call" action starts the
    // ability in the background and asks for a method by name, which is how the
    // card flips the tunnel without putting a window in front of the user.
    this.watchCardActions();
    // Watches the published snapshot and rebuilds a tunnel the system took away
    // while this process is still schedulable (see service/TunnelGuard.ets).
    TunnelGuard.start();
    // One line a minute whether or not a tunnel is publishing: without it a
    // frozen UI process and a quiet one leave the same silence in the trace, and
    // "was the app still running when the tunnel died" is the one question a
    // drop report cannot answer (see service/TunnelGuard.ets for the other half).
    this.startHeartbeat();
    if (this.importTunnel(want)) {
      return;
    }
    if (want.action === ACTION_TOGGLE) {
      this.quickAction();
    }
    // The launcher's card "编辑" entry arrives here with the edited card's id.
    this.pendingCardEdit = param(want.parameters, 'formId');
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    Diag.write(`app: a new want, action ${actionName(want.action)}`);
    // The window may be minimised (the tray put it aside) or behind other
    // windows; starting the ability again is a request to look at it.
    this.raiseWindow();
    if (this.importTunnel(want)) {
      return;
    }
    const editing: string = param(want.parameters, 'formId');
    if (editing.length > 0) {
      // The app is already up, so the page stack exists and the editor can open
      // straight away instead of waiting for a window stage.
      this.openCardEditor(editing);
      return;
    }
    if (want.action === ACTION_TOGGLE) {
      this.quickAction();
    }
  }

  /**
   * The device appearance moved while this ability was on screen — most often
   * the system light/dark switch. That is the change `automatic` used to notice
   * only at the next launch: the stored theme is what decides, and with an
   * explicit light/dark choice in place a system flip is none of our business
   * (see `followSystemAppearance`).
   */
  onConfigurationUpdate(newConfig: Configuration): void {
    hilog.info(0x0000, TAG, `EntryAbility onConfigurationUpdate colorMode=${newConfig.colorMode}`);
    if (followSystemAppearance(SettingsStore.theme(), newConfig.colorMode)) {
      Diag.write(`theme: followed the system appearance (color mode ${newConfig.colorMode})`);
    }
  }

  /**
   * Imports a wg-quick configuration handed over by another application
   * through Want parameters:
   *   wgquick  the whole [Interface]/[Peer] text
   *   name     optional tunnel name
   *   connect  "true" to bring the imported tunnel up right away
   *
   * Returns true when the want carried a configuration.
   */
  private importTunnel(want: Want): boolean {
    const text: string = param(want.parameters, 'wgquick');
    if (text.length === 0) {
      hilog.info(0x0000, TAG, 'import: no configuration in the want');
      return false;
    }
    hilog.info(0x0000, TAG, `import: ${text.length} bytes of configuration`);
    const name: string = param(want.parameters, 'name');
    const parsed = parseWgQuick(text, name.length > 0 ? name : 'Imported tunnel');
    if (parsed === null) {
      hilog.warn(0x0000, TAG, 'import: configuration not usable');
      return true;
    }
    parsed.publicKey = wgcore.publicKeyFrom(parsed.privateKey) as string;
    // Importing the same configuration twice should update the existing tunnel
    // instead of piling up duplicates.
    const same = TunnelStore.list().find((t: WgTunnel) =>
      t.privateKey === parsed.privateKey && t.endpoint() === parsed.endpoint());
    if (same !== undefined) {
      parsed.id = same.id;
      hilog.info(0x0000, TAG, `import: updating ${same.id}`);
    }
    TunnelStore.save(parsed);
    hilog.info(0x0000, TAG, `import: saved ${parsed.id} with ${parsed.peers.length} peer(s)`);
    if (param(want.parameters, 'connect') === 'true') {
      this.connect(parsed);
    }
    return true;
  }

  private connect(tunnel: WgTunnel): void {
    const want: Want = {
      bundleName: 'com.wgate.app',
      abilityName: EXT_ABILITY,
      parameters: { 'tunnel': JSON.stringify(tunnel) }
    };
    TunnelStore.setDesired(tunnel.id);
    withTimeout(vpnExtension.startVpnExtensionAbility(want), 20000, 'start')
      .catch((err: BusinessError) => {
        hilog.error(0x0000, TAG, `import connect failed: ${err.code} ${err.message}`);
        TunnelStore.setLastError(isTimeout(err) ?
          'The system did not confirm the WireGuard request' : `Could not start WireGuard (${err.code})`,
          tunnel.name, tunnel.id);
      });
  }

  /**
   * Opens the card's tunnel picker for the card the launcher handed over.
   *
   * The page reads the id from its router params, writes the binding through
   * CardRegistry and closes itself; nothing about the choice is kept here.
   */
  private openCardEditor(formId: string, delayMs: number = 0): void {
    this.pendingCardEdit = '';
    Diag.write(`app: editing card ${formId}`);
    const open = (): void => {
      router.pushUrl({ url: 'pages/CardConfig', params: { formId: formId } })
        .catch((err: BusinessError) => {
          hilog.warn(0x0000, TAG, `card editor failed: ${err.message}`);
        });
    };
    // On a cold launch the editor is asked for from inside loadContent's
    // callback, before Home has finished its first layout; replacing the stack
    // there threw the editor away. A moment later it sticks.
    if (delayMs > 0) {
      setTimeout(open, delayMs);
      return;
    }
    open();
  }

  /**
   * Quick action handler: brings the last used tunnel up, or takes the active
   * one down.  The launcher shortcut and the desktop tray menu both end up here
   * (see service/TunnelCommands.ets), so the two surfaces cannot disagree about
   * which tunnel they act on.
   */
  private quickAction(): void {
    toggleTunnelCommand('launcher shortcut').catch((err: Error) => {
      hilog.warn(0x0000, TAG, `quick action failed: ${err.message}`);
    });
    CardRefresh.settle(this.context);
    // Same two pushes the card's own switch gets: this is the identical action
    // reaching the app by another door, and the card on the desktop must follow.
    CardRefresh.soon(this.context);
  }

  /**
   * Registers the method the desktop card's switch calls.
   *
   * `postCardAction({action:'call'})` starts this ability without scheduling it
   * to the foreground and then invokes the method named in the action's params.
   * The card asks for `cardToggle`; the tunnel is picked by the same helper the
   * launcher shortcut and the tray use, so all three surfaces act on one tunnel.
   * The cards are refreshed here rather than inside the card because only this
   * process can see the tunnel store and the extension's snapshot.
   *
   * What the card shows while the request is in flight ("connecting") and after
   * it answers (a failure lasts two minutes) is decided in form/CardData.ets.
   */
  private watchCardActions(): void {
    try {
      this.callee.on(CARD_TOGGLE, (data: rpc.MessageSequence) => {
        // The card names the tunnel it is showing; without it a card that read
        // "failed: Office" would retry whichever tunnel came first in the list.
        const tunnelId: string = this.cardTunnelId(data);
        Diag.write(`app: the desktop card asked to toggle ${tunnelId.length > 0 ? tunnelId : 'the current'} tunnel`);
        // One push now so the tap is answered immediately, one when the request
        // has resolved so the card ends on the truth rather than on "connecting".
        CardRefresh.after(this.context, 700);
        toggleTunnelCommand('the desktop card', tunnelId)
          .then(() => {
            CardRefresh.all(this.context);
            CardRefresh.settle(this.context);
          })
          .catch((err: Error) => {
            hilog.warn(0x0000, TAG, `card toggle failed: ${err.message}`);
            CardRefresh.all(this.context);
          });
        return new CardReply();
      });
    } catch (err) {
      hilog.warn(0x0000, TAG, `card action registration failed: ${(err as BusinessError).message}`);
    }
  }

  /**
   * The tunnel id a card's "call" carried, '' when the payload cannot be read.
   *
   * `postCardAction` hands the params object to the callee as one JSON string.
   * A card built before this field existed simply answers '' and the generic
   * order in service/TunnelCommands.ets applies — the tap still does something
   * sensible instead of failing.
   */
  private cardTunnelId(data: rpc.MessageSequence): string {
    try {
      const text: string = data.readString();
      const parsed = JSON.parse(text) as Record<string, Object>;
      const value: Object | undefined = parsed['tunnelId'];
      if (value === undefined || value === null) {
        return '';
      }
      return value.toString();
    } catch (err) {
      return '';
    }
  }

  /**
   * Records what the window does in the trace.
   *
   * `windowStageEvent` is the only callback a desktop window reports when it is
   * put aside: `onBackground` never fires for a close-to-tray, which is why a
   * trace from a PC drop is missing the "app left the screen" line the phone
   * case has.
   */
  private watchWindowStage(stage: window.WindowStage): void {
    try {
      stage.on('windowStageEvent', (event: window.WindowStageEventType) => {
        Diag.write(`app: window ${stageEventName(event)}`);
        // The moment the window goes away is the moment the desktop task starts
        // to matter, and it is also the only signal this path gets: there is no
        // onBackground for a close-to-tray.
        KeepAlive.reconcile();
      });
    } catch (err) {
      hilog.warn(0x0000, TAG, 'window stage events unavailable');
      Diag.write('app: window stage events could not be watched');
    }
  }

  /**
   * The title bar's close button, through the window rather than the ability.
   *
   * A desktop app that owns a tray icon stays alive when its window is closed:
   * otherwise the icon would disappear with the window and the tray would be
   * pointless.  This is done here, on the window, and deliberately *not* with
   * onPrepareToTerminate: that callback also covers the dock's and the tray's
   * own 退出 (the field test showed the shell appends one), so cancelling there
   * would make quitting impossible.  `windowWillClose` (since API 15) fires for
   * the close button only, and its promise decides: true cancels the close.
   */
  private watchCloseButton(stage: window.WindowStage): void {
    try {
      const win: window.Window = stage.getMainWindowSync();
      win.on('windowWillClose', (): Promise<boolean> => {
        if (!PcTray.isActive()) {
          // No tray means nothing would be left to come back to: close.
          return Promise.resolve(false);
        }
        Diag.write('app: the close button was used, staying in the tray');
        hilog.info(0x0000, TAG, 'windowWillClose: staying in the tray');
        PcTray.sync(true).catch((err: Error) => {
          hilog.warn(0x0000, TAG, `tray sync failed: ${err.message}`);
        });
        this.hideWindow();
        return Promise.resolve(true);
      });
    } catch (e) {
      hilog.warn(0x0000, TAG, 'windowWillClose could not be registered');
      Diag.write('app: the close button could not be watched, closing will quit');
    }
  }

  private hideWindow(): void {
    const stage: window.WindowStage | null = this.stage;
    if (stage === null) {
      return;
    }
    Diag.write('app: the window was put aside');
    try {
      stage.getMainWindowSync().minimize().catch((e: Error) => {
        hilog.warn(0x0000, TAG, `minimize failed: ${e.message}`);
      });
    } catch (e) {
      hilog.warn(0x0000, TAG, 'minimize failed');
    }
  }

  private raiseWindow(): void {
    const stage: window.WindowStage | null = this.stage;
    if (stage === null) {
      return;
    }
    Diag.write('app: the window was brought back');
    try {
      stage.getMainWindowSync().show().catch((e: Error) => {
        hilog.warn(0x0000, TAG, `show failed: ${e.message}`);
      });
    } catch (e) {
      hilog.warn(0x0000, TAG, 'show failed');
    }
  }

  onDestroy(): void {
    hilog.info(0x0000, TAG, 'EntryAbility onDestroy');
    if (this.heartbeat >= 0) {
      clearInterval(this.heartbeat);
      this.heartbeat = -1;
    }
    // The desktop tray is removed with the ability, not with the window: a PC
    // user closes the window and expects the icon to stay useful.
    PcTray.detach();
    KeepAlive.detach();
    // The process that owns the tunnel is going away, so the cards have to be told
    // the truth once more, now, before there is nobody left to tell them.
    this.announceTermination('onDestroy');
  }

  /**
   * The system's "this ability is about to be shut down for good" call.
   *
   * It only runs on 2-in-1 devices and tablets, and only when the permission is
   * declared, so it is not the whole answer to "the card stays on connecting after
   * the app is cleared" — the VPN extension's own teardown push (see
   * WgVpnExtAbility.shutdown) and the five-minute refresh timer carry the phone
   * case. What this adds is the desktop case, where quitting from the dock or the
   * tray icon is the way the app ends.
   *
   * The answer is `false`: the termination goes ahead. This hook is not here to
   * ask the user anything, only to publish the last state.
   */
  onPrepareToTerminateAsync(): Promise<boolean> {
    hilog.info(0x0000, TAG, 'EntryAbility onPrepareToTerminateAsync');
    Diag.write('app: termination requested, cards told the tunnel is gone');
    this.announceTermination('prepare to terminate');
    return Promise.resolve(false);
  }

  /**
   * Publishes "nothing is running" for every surface outside this process.
   *
   * Three things have to happen together, and only one of them is the snapshot:
   * the shared status file says stopped, the desired tunnel keeps its id (the
   * always-on resume still needs it) but loses its stamp, so no card can read it
   * as a request still in flight, and the cards are pushed the state they will
   * show when the process is gone.
   */
  private announceTermination(source: string): void {
    TunnelStore.demoteDesired();
    const last: BridgeStatus | null = StatusBridge.read();
    if (last !== null && last.state !== 'stopped') {
      StatusBridge.publish({
        id: last.id, name: last.name, state: 'stopped', rxBytes: 0, txBytes: 0,
        rxPackets: 0, txPackets: 0, peersUp: 0, peerCount: 0, handshakeAgeMs: 0,
        udpFd: -1, updated: Date.now(), session: 0, notified: false
      });
    }
    Diag.write(`app: ${source}, cards told the tunnel is gone`);
    CardRefresh.urgent(this.context, this.context.config.colorMode);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.stage = windowStage;
    // What the window does is the app's only "am I still schedulable" signal on a
    // desktop: there is no onBackground for a window put aside there, so a tunnel
    // that dies while it is away has nothing in the trace to be lined up against.
    this.watchWindowStage(windowStage);
    // The close button has to leave the app running on a desktop (see the
    // method); on a phone the callback answers false and nothing changes.
    this.watchCloseButton(windowStage);

    windowStage.loadContent('pages/Home', (err) => {
      if (err.code) {
        hilog.error(0x0000, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      const win = windowStage.getMainWindowSync();
      this.configureWindow(win);
      // Desktops (PC / 2-in-1) get an icon in the system tray: the shell keeps
      // it across the window being closed, so the tunnel stays visible and
      // controllable without a window (see service/PcTray.ets).
      PcTray.attach(this.context).catch((err: Error) => {
        hilog.warn(0x0000, TAG, `tray attach failed: ${err.message}`);
      });
      // A launch that came from a card's "编辑" menu only has a page stack now.
      if (this.pendingCardEdit.length > 0) {
        this.openCardEditor(this.pendingCardEdit, 400);
      }
    });
  }

  /**
   * Phone: draw behind the system bars in portrait.  Tablet and 2in1 windows
   * keep their own decoration, and 2in1 does not support the full screen
   * layout call at all, so the window is left as the system created it.
   */
  private configureWindow(win: window.Window): void {
    const type: string = deviceInfo.deviceType;
    // Paint the window and system bars with the palette that the resolved theme
    // will draw a moment later, so the bottom strips never clash with the app's
    // own background. The app resolves its theme (Store + resolveTheme) rather
    // than reading the device's dark/light setting directly, because an explicit
    // dark theme on a light system must still get dark bars. This runs before
    // the page applies the scheme, so the palette is derived here instead of
    // read from the active Palette.
    SettingsStore.init(this.context);
    const resolved: string = resolveTheme(SettingsStore.theme(), this.context);
    const barBg: string = schemeFor(resolved).background;
    const light: boolean = barBg.charAt(1) === 'F';
    const barFg: string = light ? '#17191B' : '#EAF2FB';
    try {
      win.setWindowBackgroundColor(barBg);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'setWindowBackgroundColor failed');
    }
    // Draw the app edge-to-edge: the window background fills the whole screen
    // behind the status bar and the gesture bar. ArkUI does not auto-avoid the
    // bars in window-full-screen mode, so the avoided height of each system bar
    // is published for the pages to inset their headers and the capsule.
    if (type === 'phone') {
      win.setWindowLayoutFullScreen(true).then(() => {
        try {
          const topAvoid = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
          // getWindowAvoidArea reports the avoid areas in physical pixels, so they
          // are normalised to vp before the pages use them as padding (padding
          // numbers are in vp).  Log the raw values too, in case a real device
          // reports a non-standard cutout.
          const density: number = display.getDefaultDisplaySync().densityPixels;
          const topVp: number = Math.round(topAvoid.topRect.height / density);
          const bottomVp: number = Math.round(topAvoid.bottomRect.height / density);
          hilog.info(0x0000, TAG,
            `avoid rawTop=${topAvoid.topRect.height} rawBottom=${topAvoid.bottomRect.height} density=${density} -> top=${topVp} bottom=${bottomVp}`);
          AppStorage.setOrCreate('safe_top', topVp);
          AppStorage.setOrCreate('safe_bottom', bottomVp);
        } catch (e) {
          hilog.warn(0x0000, TAG, 'getWindowAvoidArea failed');
        }
      }).catch((e: Error) => {
        hilog.warn(0x0000, TAG, 'setWindowLayoutFullScreen failed: %{public}s', e.message);
      });
    }
    // Bars are transparent so the themed window background shows through: the
    // bottom then blends with the content instead of leaving a fixed-colour
    // strip wherever the phone reserves its gesture/navigation area.
    win.setWindowSystemBarProperties({
      statusBarContentColor: barFg,
      navigationBarContentColor: barFg,
      statusBarColor: '#00000000',
      navigationBarColor: '#00000000'
    }).catch((e: Error) => {
      hilog.warn(0x0000, TAG, 'setWindowSystemBarProperties failed: %{public}s', e.message);
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(0x0000, TAG, 'EntryAbility onWindowStageDestroy');
    Diag.write('app: window stage destroyed');
  }

  onForeground(): void {
    hilog.info(0x0000, TAG, 'EntryAbility onForeground');
    // The window is visible again, so the process does not need the grace
    // period; giving it back keeps the daily quota for the next screen-off.
    KeepAlive.disarm();
    // The transient grace is a phone budget and goes back the moment the window
    // is here again. The desktop continuous task is not the same thing: while a
    // tunnel is up this process has to stay scheduled even with the window on
    // screen, because the guard that puts a dead tunnel back runs in it. That
    // task is given back by stopTunnel, or by the heartbeat's reconcile once
    // nothing is wanted any more.
    if (TunnelStore.desiredId().length === 0 && TunnelStore.activeId().length === 0) {
      KeepAlive.releaseContinuous(this.context).catch((err: Error) => {
        hilog.warn(0x0000, TAG, `continuous task release failed: ${err.message}`);
      });
    }
    // A frozen process cannot react to the platform taking the tunnel away, so
    // the first thing a returning window does is check whether the tunnel that
    // should be up still is. Without this the user had to press connect again
    // after the phone had spent its background quota.
    this.resumeDroppedTunnel();
    // Which tunnel the extension says it is running, next to the id this process
    // has cached: when a "the notification disappeared" report arrives, these two
    // are what say whether the app asked for the tunnel again or left it alone.
    const alive: string = publishedTunnelId();
    Diag.write(`app: foreground, published tunnel ${alive.length > 0 ? alive : 'none'}`);
    // Whatever changed while the window was away, the cards on the desktop are
    // showing the state from before it.
    CardRefresh.soon(this.context);
    PcTray.sync(true).catch((err: Error) => {
      hilog.warn(0x0000, TAG, `tray sync failed: ${err.message}`);
    });
  }

  /**
   * Starts the tunnel again when the app comes back and the one that should be
   * running is not. Only the "wanted but not active" case: an active tunnel is
   * still owned by the extension and must not be started twice.
   */
  private resumeDroppedTunnel(): void {
    const desired: string = TunnelStore.desiredId();
    if (desired.length === 0) {
      return;
    }
    // `preferences` caches per process, so this copy of the active id can be
    // empty while the extension is running the tunnel quite happily. Asking for
    // it again on that basis restarted a live session, and the restart took the
    // notification down with it: the published snapshot is the only
    // cross-process truth, so it decides.
    const published: string = publishedTunnelId();
    if (published.length > 0 || TunnelStore.activeId().length > 0) {
      return;
    }
    const tunnel: WgTunnel | null = TunnelStore.find(desired);
    if (tunnel === null) {
      TunnelStore.setDesired('');
      return;
    }
    Diag.write(`app: the tunnel was gone while the window was away, asking for ${tunnel.name}`);
    startTunnel(tunnel).then((problem: string) => {
      if (problem.length > 0) {
        Diag.write(`app: the tunnel could not be restored (${problem})`);
      }
    }).catch((err: Error) => {
      hilog.warn(0x0000, TAG, `resume failed: ${err.message}`);
    });
  }

  /**
   * Starts the unconditional heartbeat of the UI process.
   *
   * The guard's own heartbeat only speaks while the snapshot it reads is fresh
   * (see TunnelGuard.check), so it is silent in exactly the case worth deciding:
   * the extension is gone and nobody noticed. This one is on a plain timer, so
   * the gap between two lines is how long the platform kept the process out of
   * the scheduler -- and a gap that covers the moment the tunnel died is the
   * answer to "could the app have noticed at all".
   */
  private startHeartbeat(): void {
    if (this.heartbeat >= 0) {
      return;
    }
    this.beat();
    this.heartbeat = setInterval(() => {
      this.beat();
      // Same cadence, same question: a tunnel that is wanted keeps this process
      // scheduled on a desktop, and a task the platform dropped is taken again.
      KeepAlive.reconcile();
    }, HEARTBEAT_MS);
  }

  /** One line of "where the tunnel state stands", from the copy this process sees. */
  private beat(): void {
    try {
      const snap: BridgeStatus | null = StatusBridge.read();
      const age: string = snap === null ? 'never' :
        `${Math.round((Date.now() - snap.updated) / 1000)}s`;
      Diag.write(`app: heartbeat, bridge ${snap === null ? 'none' : snap.state} ${age} old, ` +
        `published ${EntryAbility.nameOf(publishedTunnelId())}, ` +
        `desired ${EntryAbility.nameOf(TunnelStore.desiredId())}`);
    } catch (err) {
      // The trace must never be the reason the app fails.
    }
  }

  /** A tunnel's name for the trace, or 'none' when the id is empty. */
  private static nameOf(id: string): string {
    if (id.length === 0) {
      return 'none';
    }
    const tunnel: WgTunnel | null = TunnelStore.find(id);
    return tunnel === null ? id : tunnel.name;
  }

  onBackground(): void {
    hilog.info(0x0000, TAG, 'EntryAbility onBackground');
    // The auto-tunnel watcher and the tunnel guard both live in this process and
    // the platform freezes a background process shortly after this callback. A
    // transient task keeps it schedulable long enough to notice the tunnel going
    // away and to ask for it again (see service/KeepAlive.ets for what the
    // platform does and does not allow). A tunnel that is up or wanted is reason
    // enough to ask for that window, whether or not the auto-tunnel rule is on.
    const expecting: boolean = TunnelStore.desiredId().length > 0 || TunnelStore.activeId().length > 0;
    const wanted: boolean = SettingsStore.autoEnabled() || expecting;
    if (wanted && deviceInfo.deviceType === '2in1') {
      // The desktop may hold a continuous task, so the tray and the watcher stay
      // alive instead of being frozen after three minutes. The same task is
      // already asked for when the tunnel is connected and on every window event
      // (see service/KeepAlive.ets, reconcile); this is the last of the three
      // doors into it, and on the desktop it is the one that does not always
      // open -- a close-to-tray is not an onBackground.
      KeepAlive.reconcile();
    } else if (wanted) {
      // The phone can only ask for a transient grace, and arm() reads the daily
      // quota first so a spent quota is logged as such instead of failing.
      KeepAlive.arm().catch((err: Error) => {
        hilog.warn(0x0000, TAG, `keep-alive failed: ${err.message}`);
      });
    }
    // Recorded so the trace shows when the app left the screen: a tunnel that
    // drops a few minutes later can then be lined up against this stamp instead
    // of being guessed at (the extension runs in its own process and keeps
    // writing to the same file; see module.json5).
    Diag.write(`app: background, grace ${KeepAlive.armed() ? 'armed' : 'off'}, ` +
      `tunnel ${expecting ? 'expected' : 'not expected'}`);
    PcTray.sync(true).catch((err: Error) => {
      hilog.warn(0x0000, TAG, `tray sync failed: ${err.message}`);
    });
  }
}

