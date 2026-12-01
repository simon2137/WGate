"""The app icon, checked the way DevEco's UX test checks it before publishing.

1.0.3 came back with two findings about the single layer that goes into the
package: it rounded its own corners, and those corners were transparent pixels.
The checker that produces those findings is on this machine, at
``%DevEco Studio%/tools/UxTestService/checkMethod/AppIconChecker/app_icon_checker.py``,
and it wants more than a corrected single layer:

* a **layered icon** -- the ability's icon resource has to be a ``*.json`` whose
  ``layered-image`` names a foreground and a background; a single-layer icon is
  reported as missing both, which is why the finding talks about "单层图";
* each layer **512x512 px** (``app_icon_hw = 512`` in that checker, and the build
  leaves a 512 px PNG byte-for-byte alone while it resamples anything else);
* the **background** must not be rounded -- the four 2% corner squares are
  sampled and any transparency there is "圆角" -- and must contain no pixel with
  ``alpha == 0``, which is "透明像素";
* the foreground is expected to be transparent around the mark; only the
  background is tested.

The upload to the store is a different file at a different size (1024x1024,
square, opaque), rendered from the same vectors.

    python tools/check_icon.py              # the tree, and the built HAP if there is one
    python tools/check_icon.py --preview    # also draw build/icon-check.png
"""
import io
import json
import sys
import zipfile
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
MEDIA_DIRS = [ROOT / 'AppScope/resources/base/media',
              ROOT / 'entry/src/main/resources/base/media']
APP_JSON = ROOT / 'AppScope/app.json5'
MODULE_JSON = ROOT / 'entry/src/main/module.json5'
HAP = ROOT / 'entry/build/default/outputs/default/entry-default-unsigned.hap'
PREVIEW = ROOT / 'build/icon-check.png'

PACKAGE = 512                  # what each layer and the flat icon have to be
STORE = 1024                   # what is uploaded to the store
CORNER = 0.02                  # the share of each side the check samples as "corner"
MASK_RADIUS = 0.22             # the launcher's rounding, as a share of the side

failures = []


def fail(name, problem):
    failures.append(f'{name}: {problem}')


def audit(name, image, size, expect_opaque):
    """Checks one layer: the size, then either "no transparency" or "some"."""
    problems = []
    image = image.convert('RGBA')
    if image.size != (size, size):
        problems.append(f'{image.width}x{image.height} instead of {size}x{size}')
    alpha = image.getchannel('A')
    low = alpha.getextrema()[0]
    if expect_opaque and low != 255:
        histogram = alpha.histogram()
        problems.append(f'{sum(histogram[:255])} transparent or semi-transparent '
                        f'pixel(s)')
    if not expect_opaque and low != 0:
        problems.append('no transparent area: a foreground has to be cut out')
    if expect_opaque:
        # get_jaggedness: the four corner squares, 2% of a side.
        border = max(1, round(size * CORNER))
        for box in ((0, 0, border, border), (size - border, 0, size, border),
                    (0, size - border, border, size),
                    (size - border, size - border, size, size)):
            if alpha.crop(box).getextrema()[0] != 255:
                problems.append('a corner is see-through, so the layer is rounded')
                break
    for problem in problems:
        fail(name, problem)
    print(f'{name}: {image.width}x{image.height}, alpha min {low}'
          + (f' -- {len(problems)} problem(s)' if problems else ' -- OK'))
    return problems


def load(path):
    if not path.exists():
        fail(path.relative_to(ROOT).as_posix(), 'missing')
        return None
    return Image.open(io.BytesIO(path.read_bytes()))


def check_tree():
    """The three package copies, the wiring, and the upload."""
    layers = {}
    for folder in MEDIA_DIRS:
        where = folder.relative_to(ROOT).as_posix()
        flat = load(folder / 'app_icon.png')
        if flat:
            audit(f'{where}/app_icon.png', flat, PACKAGE, expect_opaque=True)
        background = load(folder / 'app_icon_background.png')
        if background:
            audit(f'{where}/app_icon_background.png', background, PACKAGE, expect_opaque=True)
        foreground = load(folder / 'app_icon_foreground.png')
        if foreground:
            audit(f'{where}/app_icon_foreground.png', foreground, PACKAGE, expect_opaque=False)
        manifest = folder / 'layered_image.json'
        if not manifest.exists():
            fail(f'{where}/layered_image.json', 'missing: the ability icon is a layer JSON')
        else:
            try:
                body = json.loads(manifest.read_text(encoding='utf-8'))
                described = body['layered-image']
                names = {described['background'], described['foreground']}
            except (ValueError, KeyError) as error:
                fail(f'{where}/layered_image.json', f'not a layered-image: {error}')
            else:
                for name in names:
                    wanted = name.split(':')[-1] + '.png'
                    if name not in ('$media:app_icon_background',
                                    '$media:app_icon_foreground'):
                        fail(f'{where}/layered_image.json', f'unexpected layer {name}')
                    if not (folder / wanted).exists():
                        fail(f'{where}/layered_image.json', f'{wanted} does not exist')
        if flat and background and foreground:
            # The launcher composites the layers; the start window and the tray
            # read the flat file, so the two have to be the same picture.  The
            # two routes round their blending differently, so a channel may be a
            # unit apart.
            composited = background.convert('RGBA').copy()
            composited.alpha_composite(foreground.convert('RGBA'))
            difference = ImageChops.difference(composited, flat.convert('RGBA'))
            off = max(high for _, high in difference.getextrema())
            if off > 2:
                fail(f'{where}/app_icon.png',
                     f'differs from foreground over background by {off}/255')
            layers[where] = (flat, background, foreground)

    if len({flat.tobytes() for flat, _, _ in layers.values()}) > 1:
        fail('copies', 'the AppScope and entry copies are different drawings')

    # The manifests have to point at the layered resource, or the launcher reads
    # the flat one and the check is back to "single layer".
    for path, wanted in ((APP_JSON, '"icon": "$media:layered_image"'),
                         (MODULE_JSON, '"icon": "$media:layered_image"')):
        text = path.read_text(encoding='utf-8')
        if wanted not in text:
            fail(path.relative_to(ROOT).as_posix(), f'{wanted} is not configured')
        if path == MODULE_JSON and '"startWindowIcon": "$media:app_icon"' not in text:
            fail(path.relative_to(ROOT).as_posix(), 'the start window icon is not the flat one')

    upload = load(ROOT / 'docs/img/app-icon.png')
    if upload:
        audit('docs/img/app-icon.png (store upload)', upload, STORE, expect_opaque=True)
    return layers


def check_hap(layers):
    """The package the store installs, read the way the checker reads it."""
    if not HAP.exists():
        print('no HAP yet: the copy inside the package was not checked')
        return
    if not layers:
        return
    packaged_to_source = {
        'resources/base/media/app_icon.png': ('app_icon.png', True),
        'resources/base/media/app_icon_foreground.png': ('app_icon_foreground.png', False),
        'resources/base/media/app_icon_background.png': ('app_icon_background.png', True),
    }
    source_dir = MEDIA_DIRS[0]
    with zipfile.ZipFile(HAP) as hap:
        names = set(hap.namelist())
        for name in ['resources/base/media/layered_image.json'] + list(packaged_to_source):
            if name not in names:
                fail(HAP.name, f'{name} is not in the package')
        for name, (source, expect_opaque) in packaged_to_source.items():
            if name not in names:
                continue
            label = f'{HAP.name}!/{name}'
            packaged = Image.open(io.BytesIO(hap.read(name))).convert('RGBA')
            drawn = Image.open(source_dir / source).convert('RGBA')
            problems = []
            if packaged.tobytes() != drawn.tobytes():
                problems.append('the packaged pixels differ from the source drawing')
            low = packaged.getchannel('A').getextrema()[0]
            # restool resamples anything that is not already 512 px, and a resample
            # turns every alpha into 254: 512 px is the size that is carried through
            # untouched, and a transparent pixel in an opaque layer is the finding.
            if expect_opaque and low != 255:
                problems.append(f'alpha reaches {low}: not opaque once packaged')
            if not expect_opaque and low != 0:
                problems.append('the foreground lost its transparent background')
            for problem in problems:
                fail(label, problem)
            print(f'{label}: {packaged.width}x{packaged.height}, alpha min {low}'
                  + (f' -- {len(problems)} problem(s)' if problems else ' -- OK'))


def squircle(image):
    """The square layer under the launcher's mask, the way a desktop shows it."""
    mask = Image.new('L', image.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, image.width - 1, image.height - 1],
        round(image.width * MASK_RADIUS), fill=255)
    out = Image.new('RGBA', image.size, (0, 0, 0, 0))
    out.paste(image, (0, 0), mask)
    return out


def font(size):
    for name in ('msyh.ttc', 'segoeui.ttf'):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def checkerboard(size):
    """Behind a transparent layer, so a light mark is legible and the cut is obvious."""
    board = Image.new('RGB', (size, size), (146, 149, 153))
    draw = ImageDraw.Draw(board)
    step = max(4, size // 16)
    for y in range(0, size, step):
        for x in range(0, size, step):
            if (x // step + y // step) % 2:
                draw.rectangle([x, y, x + step - 1, y + step - 1], fill=(120, 123, 127))
    return board


def preview(layers):
    """Upload, launcher view, layer split -- at the sizes they are read at."""
    if not layers:
        return
    PREVIEW.parent.mkdir(parents=True, exist_ok=True)
    flat, background, foreground = next(iter(layers.values()))
    cells = [('上传的图层 1024（方形、不透明）',
              Image.open(ROOT / 'docs/img/app-icon.png').convert('RGBA'), False),
             ('桌面上的样子（系统加遮罩）', squircle(flat.convert('RGBA')), False),
             ('背景层 512（方角、不透明）', background.convert('RGBA'), False),
             ('前景层 512（标记、透明底）', foreground.convert('RGBA'), True)]
    side, pad, top = 190, 26, 40
    board = Image.new('RGB', (pad * (len(cells) + 1) + side * len(cells),
                              top + side + 44 + 76), (246, 247, 248))
    draw = ImageDraw.Draw(board)
    for column, (label, art, transparent) in enumerate(cells):
        x = pad + column * (side + pad)
        tile = art.resize((side, side), Image.LANCZOS)
        if transparent:
            under = checkerboard(side)
            board.paste(under, (x, top))
        board.paste(tile, (x, top), tile)
        draw.text((x, top + side + 10), label, fill=(24, 24, 27), font=font(13))
        cursor = x
        for small in (64, 32, 16):
            scaled = art.resize((small, small), Image.LANCZOS)
            if transparent:
                board.paste(checkerboard(small), (cursor, top + side + 40))
            board.paste(scaled, (cursor, top + side + 40), scaled)
            cursor += small + 8
    board.save(PREVIEW)
    print(f'{PREVIEW.relative_to(ROOT)}: {PREVIEW.stat().st_size} B')


def main():
    layers = check_tree()
    check_hap(layers)
    if '--preview' in sys.argv:
        preview(layers)
    if failures:
        print()
        for failure in failures:
            print(f'FAIL {failure}')
        raise SystemExit(1)
    print('the icon passes: layered, 512 px square layers, opaque background, '
          '1024 px square upload')


if __name__ == '__main__':
    main()
