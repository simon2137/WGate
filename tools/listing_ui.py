"""Small uitest helpers for the listing-screenshot runs.

Talks to one device over hdc: dumps the layout, finds a node by its label,
taps it, types text, takes a picture. Used by seed_demo_tunnels.py and
capture_listing_shots.py.
"""

import json
import re
import shlex
import subprocess
import time
from pathlib import Path

HDC = Path(r'C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe')
BOUNDS = re.compile(r'\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]')


class Device:
    def __init__(self, serial: str, tag: str = ''):
        self.serial = serial
        self.tag = tag or serial.replace(':', '_')
        self.tmp = Path(r'D:\dsh\wg\build\listing')
        self.tmp.mkdir(parents=True, exist_ok=True)

    def run(self, *args: str) -> str:
        done = subprocess.run([str(HDC), '-t', self.serial, *args],
                              capture_output=True, timeout=120)
        return (done.stdout + done.stderr).decode('utf-8', 'replace')

    def shell(self, command: str) -> str:
        return self.run('shell', command)

    def start(self) -> None:
        self.shell('aa force-stop com.wgate.app')
        time.sleep(0.5)
        self.shell('aa start -b com.wgate.app -a EntryAbility')
        time.sleep(3.5)

    def tap(self, spot) -> None:
        self.shell(f'uitest uiInput click {int(spot[0])} {int(spot[1])}')
        time.sleep(0.8)

    def back(self) -> None:
        self.shell('uitest uiInput keyEvent Back')
        time.sleep(0.8)

    def home(self) -> None:
        self.shell('uitest uiInput keyEvent Home')
        time.sleep(1.5)

    def text(self, value: str) -> None:
        # shlex.quote keeps backslashes as they are (repr would double them,
        # and the configuration text carries literal \n markers on purpose).
        self.shell('uitest uiInput text ' + shlex.quote(value))
        time.sleep(0.8)

    def tree(self) -> dict:
        self.shell('uitest dumpLayout -p /data/local/tmp/layout.json')
        local = self.tmp / f'{self.tag}-layout.json'
        self.run('file', 'recv', '/data/local/tmp/layout.json', str(local))
        return json.loads(local.read_text(encoding='utf-8'))

    def capture(self, path: Path) -> None:
        self.shell('snapshot_display -f /data/local/tmp/shot.jpeg')
        path.parent.mkdir(parents=True, exist_ok=True)
        if path.exists():
            path.unlink()
        self.run('file', 'recv', '/data/local/tmp/shot.jpeg', str(path))


def nodes(tree: dict):
    stack = [tree]
    while stack:
        node = stack.pop()
        if 'attributes' in node:
            yield node
        stack.extend(node.get('children') or [])


def box(node: dict):
    found = BOUNDS.search(node['attributes']['bounds'])
    return int(found.group(1)), int(found.group(2)), int(found.group(3)), int(found.group(4))


def centre(node_or_rect) -> tuple:
    rect = node_or_rect if isinstance(node_or_rect, tuple) else box(node_or_rect)
    return (rect[0] + rect[2]) / 2, (rect[1] + rect[3]) / 2


def find(tree: dict, texts, strict: bool = True):
    """First node whose label is one of `texts` (or contains it when not strict)."""
    wanted = [t.strip() for t in texts]
    for node in nodes(tree):
        label = (node['attributes'].get('text') or '').strip()
        hit = label in wanted if strict else any(w in label for w in wanted)
        if hit:
            return node
    return None


def tap_text(device: Device, texts, strict: bool = True, tries: int = 6):
    for _ in range(tries):
        node = find(device.tree(), texts, strict)
        if node is not None:
            device.tap(centre(node))
            return node
        time.sleep(0.6)
    raise SystemExit(f'none of {texts} on screen')


def dump_texts(tree: dict):
    out = []
    for node in nodes(tree):
        a = node['attributes']
        if a.get('text'):
            out.append(a['text'])
    return out
