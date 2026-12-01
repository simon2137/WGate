"""Add a WGate card to the launcher desktop, using uinput for touch injection.

The launcher window is not inspectable by uitest and swallows its clicks, but
`uinput -T` (a real touch event) does reach it, so the whole widget flow runs
through uinput.
"""

import sys
import time

sys.path.insert(0, 'tools')
import listing_ui as ui  # noqa: E402


def shot(device, name):
    device.shell('snapshot_display -f /data/local/tmp/s.jpeg')
    device.run('file', 'recv', '/data/local/tmp/s.jpeg', str(ui.Path(r'D:\dsh\wg\build\listing') / name))


def labels(device):
    return [n['attributes'].get('text', '') for n in ui.nodes(device.tree())]


def main() -> None:
    serial = sys.argv[1] if len(sys.argv) > 1 else '127.0.0.1:5557'
    device = ui.Device(serial, 'card')
    device.shell('uitest uiInput keyEvent Home')
    time.sleep(2.0)
    device.shell('uinput -T -d 640 1400')
    time.sleep(1.3)
    device.shell('uinput -T -u 640 1400')
    time.sleep(1.6)
    node = ui.find(device.tree(), ['编辑桌面'])
    if node is None:
        print('no 编辑桌面 menu', flush=True)
        shot(device, 'card-step1.jpeg')
        return
    centre = ui.centre(node)
    device.shell(f'uinput -T -c {int(centre[0])} {int(centre[1])}')
    time.sleep(2.5)
    shot(device, 'card-step2.jpeg')
    print('edit mode entered', flush=True)

    device.shell('uinput -T -c 641 1830')     # 卡片 in the edit bar
    time.sleep(2.5)
    shot(device, 'card-step3.jpeg')

    device.shell('uinput -T -c 303 2737')     # WGate in the app list
    time.sleep(2.5)
    shot(device, 'card-step4.jpeg')
    print('picker state captured', flush=True)


if __name__ == '__main__':
    main()
