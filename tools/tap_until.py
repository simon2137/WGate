"""Tap with verification: repeat a tap until the expected label is on screen.

The emulator drops the odd synthetic tap while a sheet animates, so every
step in the seeding and capture scripts goes through `tap_until`.
"""

import time


def tap_until(device, spot, expect_texts, tries=8, wait=0.9, describe=''):
    """Tap `spot` until one of `expect_texts` appears; returns the tree."""
    for index in range(tries):
        device.tap(spot)
        time.sleep(wait)
        tree = device.tree()
        labels = [n['attributes'].get('text') for n in _nodes(tree)]
        if any(t in labels for t in expect_texts):
            return tree
    raise SystemExit(f'tap at {spot} never showed {expect_texts} ({describe})')


def _nodes(tree):
    stack = [tree]
    while stack:
        node = stack.pop()
        if 'attributes' in node:
            yield node
        stack.extend(node.get('children') or [])
