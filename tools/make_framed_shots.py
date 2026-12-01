"""Put a device shell around a raw emulator capture.

A capture taken with `hdc` is the display buffer - no bezel, no rounded
corners, no shadow. For listing material the shot usually wants a shell,
so this script draws one behind the screenshot: bezel, rounded screen and a
soft drop shadow, at the capture's own resolution (no store-sized resizing).

Usage:
    python tools/make_framed_shots.py <capture>... --out <dir>
        [--style dark|silver] [--preview light|dark|none] [--scale 1]

Output per capture: <name>-<style>.png (transparent, shell + shadow) and,
with --preview, <name>-<style>-preview.png on a flat background.
"""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

# Proportions of the screen width. A 1280 px wide phone then gets a ~23 px
# side bezel and ~58 px screen corner radius, close to a real HarmonyOS handset.
SIDE_BEZEL = 0.018
END_BEZEL = 0.022
SCREEN_RADIUS = 0.045

STYLES = {
    'dark': {
        'top': (44, 48, 54),
        'bottom': (17, 19, 22),
        'outline': (255, 255, 255, 55),
        'inner': (0, 0, 0, 150),
    },
    'silver': {
        'top': (238, 240, 243),
        'bottom': (186, 191, 197),
        'outline': (255, 255, 255, 140),
        'inner': (0, 0, 0, 90),
    },
}

SS = 2  # supersampling factor for round edges


def rounded_mask(size, radius):
    mask = Image.new('L', size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1],
                                           radius=radius, fill=255)
    return mask


def vertical_gradient(size, top, bottom):
    grad = Image.new('RGB', (1, size[1]))
    px = grad.load()
    for y in range(size[1]):
        t = y / max(size[1] - 1, 1)
        px[0, y] = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return grad.resize(size, Image.BILINEAR)


def frame_shot(shot: Image.Image, style: str) -> Image.Image:
    """Return the shot inside a shell, on a transparent canvas."""
    w, h = shot.size
    side = round(w * SIDE_BEZEL)
    end = round(w * END_BEZEL)
    r_screen = round(w * SCREEN_RADIUS)
    r_outer = r_screen + side

    dev_w, dev_h = w + 2 * side, h + 2 * end
    colours = STYLES[style]

    # --- device at supersampled size -------------------------------------
    dw, dh = dev_w * SS, dev_h * SS
    shell_mask = rounded_mask((dw, dh), r_outer * SS)

    device = vertical_gradient((dw, dh), colours['top'], colours['bottom']).convert('RGBA')
    device.putalpha(shell_mask)

    # screen, clipped to its rounded corners, placed inside the bezel
    screen = shot.convert('RGB').resize((w * SS, h * SS), Image.LANCZOS).convert('RGBA')
    screen_mask = rounded_mask((w * SS, h * SS), r_screen * SS)
    device.paste(screen, (side * SS, end * SS), screen_mask)

    draw = ImageDraw.Draw(device)
    # seam between glass and bezel
    draw.rounded_rectangle(
        [side * SS, end * SS, (side + w) * SS - 1, (end + h) * SS - 1],
        radius=r_screen * SS, outline=colours['inner'], width=max(1, SS))
    # one-pixel rim light on the outer edge (the shape is drawn at 2x, so a
    # two-pixel line lands as one crisp pixel after the downscale)
    draw.rounded_rectangle([0, 0, dw - 1, dh - 1], radius=r_outer * SS,
                           outline=colours['outline'], width=SS)

    device = device.resize((dev_w, dev_h), Image.LANCZOS)

    # --- shadow + canvas ---------------------------------------------------
    pad_side = round(dev_w * 0.11)
    pad_top = round(dev_h * 0.045)
    pad_bottom = round(dev_h * 0.07)
    canvas = Image.new('RGBA', (dev_w + 2 * pad_side, dev_h + pad_top + pad_bottom),
                       (0, 0, 0, 0))

    silhouette = Image.new('L', canvas.size, 0)
    silhouette.paste(shell_mask.resize((dev_w, dev_h), Image.LANCZOS), (pad_side, pad_top))

    # tight contact shadow and a wide ambient one
    for blur, alpha, dy in ((int(dev_h * 0.008), 120, int(dev_h * 0.006)),
                            (int(dev_h * 0.030), 90, int(dev_h * 0.020))):
        shadow = Image.new('L', canvas.size, 0)
        shadow.paste(silhouette, (0, dy))
        shadow = shadow.filter(ImageFilter.GaussianBlur(blur))
        shadow = shadow.point(lambda v: v * alpha // 255)
        canvas.paste((0, 0, 0, 255), (0, 0), shadow)

    canvas.alpha_composite(device, (pad_side, pad_top))
    return canvas


def preview(frame: Image.Image, bg: str) -> Image.Image:
    body = (243, 244, 246) if bg == 'light' else (24, 26, 30)
    out = Image.new('RGBA', frame.size, body + (255,))
    out.alpha_composite(frame)
    return out


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('captures', nargs='+', help='raw emulator captures')
    parser.add_argument('--out', required=True, help='output folder')
    parser.add_argument('--style', choices=list(STYLES), action='append',
                        help='shell colour (default: dark)')
    parser.add_argument('--preview', choices=['light', 'dark', 'none'], default='light',
                        help='also save a version on this flat background')
    parser.add_argument('--scale', type=float, default=1.0,
                        help='resize the finished picture (1 = capture size)')
    args = parser.parse_args()

    styles = args.style or ['dark']
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    for name in args.captures:
        path = Path(name)
        shot = Image.open(path).convert('RGB')
        for style in styles:
            framed = frame_shot(shot, style)
            if args.scale != 1.0:
                size = (round(framed.width * args.scale), round(framed.height * args.scale))
                framed = framed.resize(size, Image.LANCZOS)
            target = out_dir / f'{path.stem}-{style}.png'
            framed.save(target)
            print(target, framed.size)
            if args.preview != 'none':
                preview(framed, args.preview).save(
                    out_dir / f'{path.stem}-{style}-preview.png')
                print('  preview', args.preview)


if __name__ == '__main__':
    main()
