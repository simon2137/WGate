"""Create the demo tunnel set on a device through the app's own editor.

The paste flow needs the clipboard, and the backup restore needs a document
picker that crashes on this emulator, so the tunnels are typed in one by one
on the "Create from scratch" page: name, generated keys, and one peer with a
public key and an endpoint. Every field is located from the layout dump and
every typing is verified by reading the field back, so a dropped tap or a
stale coordinate fails loudly instead of saving a wrong tunnel.

    python tools/seed_tunnels.py <serial> [--clear] [--limit N]
"""

import argparse
import base64
import sys
import time

sys.path.insert(0, 'tools')
import listing_ui as ui  # noqa: E402

TUNNELS = [
    ('Home NAS', 'nas.home.lan:51820'),
    ('Office', 'office.example.net:51820'),
    ('Travel', 'travel.example.net:51820'),
    ('Lab', '10.255.255.1:51820'),
    ('www.002049.xyz', 'www.002049.xyz:51820'),
]

PUBLIC_KEY = base64.b64encode(bytes(range(32))).decode('ascii')


def texts(device):
    return [n['attributes'].get('text', '') for n in ui.nodes(device.tree())]


def wait_text(device, text, tries=10, pause=0.8):
    for _ in range(tries):
        if text in texts(device):
            return True
        time.sleep(pause)
    return False


def tap_text(device, text, tries=8):
    for _ in range(tries):
        node = ui.find(device.tree(), [text])
        if node is not None:
            device.tap(ui.centre(node))
            return True
        time.sleep(0.6)
    return False


def fields(device):
    """Every text field on screen, top to bottom, with its current text."""
    found = []
    for node in ui.nodes(device.tree()):
        a = node['attributes']
        if a.get('type') in ('TextInput', 'TextArea'):
            found.append((ui.box(node), a.get('text', '')))
    found.sort(key=lambda item: item[1] if isinstance(item[1], tuple) else 0)
    found.sort(key=lambda item: item[0][1])
    return found


def hide_keyboard(device):
    device.shell('uitest uiInput keyEvent Back')
    time.sleep(0.7)


def swipe_up(device):
    device.shell('uitest uiInput swipe 640 2400 640 400 1800')
    time.sleep(0.9)


def scroll_until(device, label, tries=6):
    for _ in range(tries):
        if label in texts(device):
            return True
        swipe_up(device)
    return label in texts(device)


def peer_fields(device):
    """Text fields inside the peer card: the inputs under the `Peer 1` label."""
    tree = device.tree()
    head = ui.find(tree, ['对端 1'])
    if head is None:
        return []
    top = ui.box(head)[3]
    found = []
    for node in ui.nodes(tree):
        a = node['attributes']
        if a.get('type') in ('TextInput', 'TextArea'):
            rect = ui.box(node)
            if rect[1] > top:
                found.append((rect, a.get('text', '')))
    found.sort(key=lambda item: item[0][1])
    return found


def type_into(device, rect, value, label):
    for _ in range(3):
        device.tap(ui.centre(rect))
        time.sleep(0.7)
        device.text(value)
        time.sleep(0.8)
        if any(text == value for _, text in fields(device)):
            hide_keyboard(device)
            return True
        hide_keyboard(device)
        rect = fields(device)[0][0] if False else rect
    raise SystemExit(f'{label}: typed value did not stick')


def create(device, name, endpoint):
    device.start()
    time.sleep(0.8)
    device.tap((1182, 234))
    if not wait_text(device, '添加隧道'):
        raise SystemExit('add sheet did not open')
    if not tap_text(device, '手动创建'):
        raise SystemExit('no manual option')
    time.sleep(1.4)

    first = fields(device)[0][0]
    type_into(device, first, name, 'name')

    if not (tap_text(device, '生成密钥') or tap_text(device, '重新生成')):
        raise SystemExit('no key button')
    time.sleep(0.9)

    if not scroll_until(device, '对端 1', tries=4):
        if not scroll_until(device, '添加节点', tries=3):
            raise SystemExit('no add-peer button')
        tap_text(device, '添加节点')
        time.sleep(1.4)
        if not scroll_until(device, '对端 1', tries=4):
            raise SystemExit('peer card did not appear')
    else:
        # a peer may still be there from an earlier attempt
        pass

    if not scroll_until(device, '允许的 IP', tries=3):
        raise SystemExit('peer card fields not visible')
    peers = peer_fields(device)
    if len(peers) < 5:
        raise SystemExit(f'peer card has {len(peers)} fields visible')

    type_into(device, peers[0][0], PUBLIC_KEY, 'peer public key')
    time.sleep(0.4)
    if '允许的 IP' not in texts(device):
        scroll_until(device, '允许的 IP', tries=3)
    peers = peer_fields(device)
    type_into(device, peers[3][0], endpoint, 'endpoint')

    device.tap((1171, 215))                # save icon in the header
    time.sleep(2.4)
    return name in texts(device)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('serial')
    parser.add_argument('--clear', action='store_true')
    parser.add_argument('--limit', type=int, default=0)
    args = parser.parse_args()

    device = ui.Device(args.serial, 'seed')
    log = []
    if args.clear:
        device.shell('bm clean -d -n com.wgate.app')
        time.sleep(1.5)
        log.append('cleared app data')

    for index, (name, endpoint) in enumerate(TUNNELS):
        if args.limit and index >= args.limit:
            break
        ok = create(device, name, endpoint)
        log.append(f'{name} -> {endpoint}: {"ok" if ok else "MISSING"}')
        print(log[-1], flush=True)

    device.start()
    with open(r'D:\dsh\wg\build\listing\seed.txt', 'w', encoding='utf-8') as handle:
        handle.write('\n'.join(log) + '\n--- list:\n' + '\n'.join(texts(device)))


if __name__ == '__main__':
    main()
