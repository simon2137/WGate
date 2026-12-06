import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Palette, Type, ROW_PAD_H, BAR_SPACE , FONT} from '../theme/Theme';
import { SurfaceRow, SectionHeader } from '../components/SurfaceRow';
import { SettingsStore } from '../service/SettingsStore';
import { Tr } from '../i18n/Tr';
import { CardRefresh } from '../form/CardRefresh';

const DOMAIN: number = 0x0001;
const TAG: string = 'Notifications';

/**
 * `ui/screens/settings/appearance/notifications/NotificationsScreen.kt`: the
 * live-update switch plus the four detail switches the reference app exposes.
 */
@Entry
@Component
struct Notifications {
  @StorageProp('theme_tick') themeTick: number = 0;
  @StorageProp('safe_top') safeTop: number = 40;
  @State live: boolean = true;
  @State origin: boolean = true;
  @State transfer: boolean = true;
  @State recovery: boolean = true;
  @State failureTint: boolean = true;

  aboutToAppear(): void {
    SettingsStore.init(getContext(this) as common.UIAbilityContext);
    this.live = SettingsStore.notification('live');
    this.origin = SettingsStore.notification('origin');
    this.transfer = SettingsStore.notification('transfer');
    this.recovery = SettingsStore.notification('recovery');
    this.failureTint = SettingsStore.notification('failure_tint');
  }

  /**
   * Opens this app's notification page in the system settings: the HarmonyOS
   * counterpart of the reference app's `ACTION_APP_NOTIFICATION_SETTINGS`
   * intent. Error 1600018 only means that window is already up, which is not a
   * failure; a device without the settings window at all (801) falls back to the
   * system's own "allow notifications" prompt, so the tap still does something
   * the user can see instead of looking broken.
   */
  private openSystemNotificationSettings(): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    notificationManager.openNotificationSettings(context).catch((error: BusinessError) => {
      if (error.code === 1600018) {
        return;
      }
      hilog.warn(DOMAIN, TAG, 'openNotificationSettings: %{public}s', JSON.stringify(error));
      notificationManager.requestEnableNotification(context).catch((fallback: BusinessError) => {
        hilog.warn(DOMAIN, TAG, 'requestEnableNotification: %{public}s', JSON.stringify(fallback));
      });
    });
  }

  /**
   * Whether the system lets this app post at all. The five switches on this page
   * only shape the text; this one decides whether there is a notification at all,
   * and it is not ours to keep.
   */
  private systemAllows(): boolean {
    try {
      return notificationManager.isNotificationEnabledSync();
    } catch (error) {
      // No answer is not a refusal.
      return true;
    }
  }

  build() {
    Column() {
      Row() {
        Row() {
          Image($r('app.media.ic_back'))
            .width(24)
            .height(24)
            .fillColor(Palette.ON_SURFACE)
        }
        .width(48)
        .height(48)
        .justifyContent(FlexAlign.Center)
        .margin({ right: 8 })
        .onClick(() => {
          router.back();
        })
        Column() {
          Text(Tr.t('Notifications'))
            .fontSize(Type.TITLE_LARGE)
            .fontFamily(FONT)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ON_SURFACE)
            .width('100%')
          Text(Tr.t('What the status notification shows'))
            .fontSize(Type.BODY_SMALL)
            .fontFamily(FONT)
            .fontColor(Palette.MUTED)
            .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .height(64)
      .padding({ left: ROW_PAD_H, right: ROW_PAD_H })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          // The reference puts this above the switches and outside the section
          // headers: it is not a setting of ours, it is the way out to the page
          // where the system actually controls this app's notifications.
          SurfaceRow({
            title: Tr.t('Settings'),
            icon: $r('app.media.ic_settings'),
            trailingIcon: $r('app.media.ic_launch'),
            onTap: () => {
              this.openSystemNotificationSettings();
            }
          })
          SectionHeader({ label: Tr.t('Live updates') })
          SurfaceRow({
            title: Tr.t('Enable'),
            icon: $r('app.media.ic_notifications_active'),
            description: Tr.t('Keep the notification in sync with the tunnel while it runs'),
            hasSwitch: true,
            switchOn: this.live,
            onSwitch: (on: boolean) => {
              this.live = on;
              SettingsStore.setNotification('live', on);
              if (on && !this.systemAllows()) {
                // Turning the shade on while the system forbids it would do
                // nothing visible. The row above is the only place that can be
                // fixed, so open it instead of leaving the switch looking dead.
                this.openSystemNotificationSettings();
              }
            }
          })
          SurfaceRow({
            title: Tr.t('Show origin'),
            icon: $r('app.media.ic_alt_route'),
            description: Tr.t('Show the interface the traffic leaves from'),
            hasSwitch: true,
            switchOn: this.origin,
            onSwitch: (on: boolean) => {
              this.origin = on;
              SettingsStore.setNotification('origin', on);
              // The card's source line is this switch, so it has to be redrawn
              // the moment the switch moves.
              CardRefresh.soon(getContext(this) as common.UIAbilityContext);
            }
          })
          SurfaceRow({
            title: Tr.t('Show transfer'),
            icon: $r('app.media.ic_swap_vert'),
            description: Tr.t('Show received and sent totals'),
            hasSwitch: true,
            switchOn: this.transfer,
            onSwitch: (on: boolean) => {
              this.transfer = on;
              SettingsStore.setNotification('transfer', on);
            }
          })
          SurfaceRow({
            title: Tr.t('Show recovery'),
            icon: $r('app.media.ic_replay'),
            description: Tr.t('Show a recovery line while the tunnel reconnects'),
            hasSwitch: true,
            switchOn: this.recovery,
            onSwitch: (on: boolean) => {
              this.recovery = on;
              SettingsStore.setNotification('recovery', on);
            }
          })
          SurfaceRow({
            title: Tr.t('Failure mark'),
            icon: $r('app.media.ic_warning_amber'),
            description: Tr.t('Mark the notification while the tunnel is down'),
            hasSwitch: true,
            switchOn: this.failureTint,
            onSwitch: (on: boolean) => {
              this.failureTint = on;
              SettingsStore.setNotification('failure_tint', on);
            }
          })
        }
        .width('100%')
        .padding({ bottom: BAR_SPACE })
      }
      .edgeEffect(EdgeEffect.Spring)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.BACKGROUND)
    .padding({ top: this.safeTop })
  }
}
