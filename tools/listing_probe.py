"""Probe the clipboard import path: what does tapping "Add from clipboard" show?

Writes the sheet's labels to build/listing/probe.txt so a run can be read back
without the console's encoding in the way. The tap retries, because the first
synthetic tap after a cold start is sometimes dropped.
"""

import sys
import time

sys.path.insert(0, 'tools')
import listing_ui as ui  # noqa: E402


def labels(device):
    return [n['attributes'].get('text', '') for n in ui.nodes(device.tree())]


def wait_for(device, label, tries=10, pause=0.8):
    for _ in range(tries):
        got = labels(device)
        if label in got:
            return got
        time.sleep(pause)
    return None


def main() -> None:
    serial = sys.argv[1] if len(sys.argv) > 1 else '127.0.0.1:5557'
    device = ui.Device(serial, 'phone')
    device.start()
    device.home()
    device.start()
    time.sleep(1.0)

    out = []
    for attempt in range(6):
        device.tap((1182, 234))
        got = wait_for(device, '添加隧道', tries=4)
        if got is not None:
            out.append(f'add sheet open after {attempt + 1} tap(s)')
            break
    else:
        out.append('add sheet never opened')
        got = labels(device)

    if '添加隧道' in (got or []):
        tree = device.tree()
        option = ui.find(tree, ['从剪贴板添加'])
        if option is not None:
            device.tap(ui.centre(option))
            time.sleep(2.0)
            got = labels(device)
            out.append('after clipboard:')
            out += got

    device.capture(ui.Path(r'D:\dsh\wg\build\listing\probe.jpeg'))
    with open(r'D:\dsh\wg\build\listing\probe.txt', 'w', encoding='utf-8') as handle:
        handle.write('\n'.join(out))
    print('written', len(out), 'labels')


if __name__ == '__main__':
    main()
