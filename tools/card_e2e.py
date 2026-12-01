"""Read the desktop card's state line, and put the app in the state worth reading.

Both 1.0.3 findings about the card are timing questions ("does it show the traffic",
"what does it say after the app is gone"), and a timing question needs a device. The
clearing itself is left to the person holding the phone -- the recents gesture is
the part of this that a script gets wrong, and a wrong gesture measures nothing.
What is scripted is the reading.

    # start the first tunnel (a card that is not pinned follows the session) and
    # print what the card says
    python tools/card_e2e.py 192.168.31.12:44213 --arm

    # then clear WGate from the recents list by hand, and watch the card:
    python tools/card_e2e.py 192.168.31.12:44213 --watch --minutes 6

What it should print: the card leaves 正在連線 (or 已連線) for 已斷開. At once is the
orderly path -- the VPN goes away, the extension's teardown push leaves before its
process dies. Up to five minutes is the fallback when the process was killed with
no callback: the launcher's own refresh repaints the card then, and the platform
does not allow a provider to ask for it any sooner than five minutes.
"""
import argparse
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import listing_ui as ui  # noqa: E402  (the path has to be set first)

try:
    # The device speaks UTF-8 and the Windows console does not by default.
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
except AttributeError:
    pass

BUNDLE = 'com.wgate.app'
# The card's state line: the catalogue ships Simplified and Traditional Chinese
# and English, and which one a device shows depends on its language setting.
CONNECTING = ('正在連線', '正在连线', 'Connecting')
UP = ('已連線', '已连线', 'Connected')
DOWN = ('已斷開', '已断开', 'Disconnected')
FAILED = ('連線失敗', '连线失败', 'Failed')
OFFLINE = ('無網路', '无网络', 'No network')
ALL_STATES = CONNECTING + UP + DOWN + FAILED + OFFLINE


def state_of(texts) -> str:
    found = [t for t in texts if any(word in t for word in ALL_STATES)]
    return found[0] if found else ''


def screen_size(device):
    """The display in physical pixels, which is what the touch injector takes."""
    for node in ui.nodes(device.tree()):
        rect = ui.box(node)
        if rect[2] - rect[0] > 400 and rect[3] - rect[1] > 400:
            return rect[2], rect[3]
    return 1280, 2832


def card_texts(device):
    """The texts of the page the card is on.

    Pressing Home goes to the first page, and the card may be on any of them, so
    the pages are walked until a state word shows up. A dump taken mid-animation
    is empty, which is also worth a retry.
    """
    device.home()
    width, height = screen_size(device)
    texts = []
    for page in range(4):
        for _ in range(2):
            texts = ui.dump_texts(device.tree())
            if texts:
                break
            time.sleep(1.2)
        if state_of(texts):
            return texts
        device.shell(f'uitest uiInput swipe {int(width * 0.85)} {int(height * 0.5)} '
                     f'{int(width * 0.15)} {int(height * 0.5)} 300')
        time.sleep(1.0)
    return texts


def arm(device) -> None:
    """Start the first tunnel, so the card has something to say."""
    device.start()
    tree = device.tree()
    toggles = [n for n in ui.nodes(tree) if n['attributes'].get('type') == 'Toggle']
    if not toggles:
        raise SystemExit('no tunnel row on the home page: nothing to switch on')
    device.tap(ui.centre(toggles[0]))
    print('tunnel switched on', flush=True)


def watch(device, minutes: float, step: float) -> None:
    start = time.time()
    last = ''
    while time.time() - start <= minutes * 60:
        texts = card_texts(device)
        state = state_of(texts)
        elapsed = int(time.time() - start)
        if state != last:
            print(f't+{elapsed}s  card: {state or texts}', flush=True)
            last = state
        if state in DOWN:
            print(f'-> the card reached "{DOWN[0]}" after {elapsed}s', flush=True)
            return
        time.sleep(step)
    print(f'-> still "{last or "unreadable"}" after {int(minutes * 60)}s', flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('serial', nargs='?', default='')
    parser.add_argument('--arm', action='store_true', help='switch the first tunnel on first')
    parser.add_argument('--watch', action='store_true', help='read the card until it is down')
    parser.add_argument('--minutes', type=float, default=6.0)
    parser.add_argument('--step', type=float, default=5.0)
    args = parser.parse_args()
    # One device only: hdc would pick the first target otherwise, and the emulator
    # cannot run a VPN at all (it ships without com.huawei.hmos.vpndialog).
    if not args.serial:
        raise SystemExit('give the device serial, e.g. 192.168.31.12:44213')
    device = ui.Device(args.serial, 'card-e2e')
    if BUNDLE not in device.shell(f'bm dump -n {BUNDLE} | head -3'):
        raise SystemExit(f'{BUNDLE} is not installed on {args.serial}')
    if args.arm or not args.watch:
        arm(device)
        name = state_of(card_texts(device))
        print(f'card: {name}', flush=True)
    if args.watch:
        watch(device, args.minutes, args.step)


if __name__ == '__main__':
    main()
