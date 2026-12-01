"""Capture the listing frames (list page + auto-tunnel page) per language and theme.

The card frame is added separately. Writes raw captures to build/listing/shots/.

    python tools/capture_listing_shots.py <serial> --device phone
"""

import argparse
import sys
import time
from pathlib import Path

sys.path.insert(0, 'tools')
import listing_ui as ui  # noqa: E402

OUT = Path(r'D:\dsh\wg\build\listing\shots')

LANG_ROWS = {'zh': ['简体中文'], 'zh-Hant': ['繁體中文'], 'en': ['English']}
LANGUAGES = {'zh', 'zh-Hant', 'en'}
APPEARANCE = ['外观', '外觀', 'Appearance']
THEME = ['主题', '主題', 'Display theme']
LANGUAGE = ['语言', '語言', 'Language']
LIGHT = ['浅色', '淺色', 'Light']
DARK = ['深色', 'Dark']
TABS = 4


def labels(device):
    return [n['attributes'].get('text', '') for n in ui.nodes(device.tree())]


def wait_for(device, texts, tries=10, pause=0.7):
    for _ in range(tries):
        got = labels(device)
        for text in texts:
            if text in got:
                return text
        time.sleep(pause)
    return None


def tap_text(device, texts, tries=10):
    for _ in range(tries):
        node = None
        for text in texts:
            node = ui.find(device.tree(), [text])
            if node is not None:
                break
        if node is not None:
            device.tap(ui.centre(node))
            return True
        time.sleep(0.6)
    return False


def tap_tab(device, index: int):
    tree = device.tree()
    tabs = []
    for node in ui.nodes(tree):
        a = node['attributes']
        if a.get('type') == 'Stack' and a.get('clickable') == 'true':
            rect = ui.box(node)
            if 2400 < rect[1] and rect[3] < 2850:
                tabs.append(ui.centre(rect))
    tabs.sort()
    if len(tabs) == TABS:
        device.tap(tabs[index])
        time.sleep(1.0)
        return True
    return False


def set_language(device, lang: str):
    device.start()
    tap_tab(device, 2)
    time.sleep(1.0)
    tap_text(device, APPEARANCE)
    time.sleep(1.0)
    tap_text(device, LANGUAGE)
    time.sleep(1.2)
    tap_text(device, LANG_ROWS[lang])
    time.sleep(2.0)


def set_theme(device, theme: str):
    device.start()
    tap_tab(device, 2)
    time.sleep(1.0)
    tap_text(device, APPEARANCE)
    time.sleep(1.0)
    tap_text(device, THEME)
    time.sleep(1.2)
    tap_text(device, LIGHT if theme == 'light' else DARK)
    time.sleep(1.5)


def shoot(device, lang: str, theme: str):
    device.start()
    tap_tab(device, 0)
    time.sleep(0.8)
    device.capture(OUT / f'{lang}-{theme}-01-list.jpeg')
    tap_tab(device, 1)
    time.sleep(0.8)
    device.capture(OUT / f'{lang}-{theme}-02-auto.jpeg')


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('serial')
    parser.add_argument('--device', default='phone')
    args = parser.parse_args()

    device = ui.Device(args.serial, f'cap-{args.device}')
    OUT.mkdir(parents=True, exist_ok=True)
    for lang in ('zh', 'zh-Hant', 'en'):
        set_language(device, lang)
        for theme in ('light', 'dark'):
            set_theme(device, theme)
            shoot(device, lang, theme)
            print(f'{lang}/{theme} done', flush=True)


if __name__ == '__main__':
    main()
