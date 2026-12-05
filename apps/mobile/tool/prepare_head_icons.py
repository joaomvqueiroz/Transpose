"""Launcher icons from João's two pictures of the head with headphones.

The pictures show a finished icon (a rounded tile on a margin). Phones cut
the shape themselves, so the head is taken from inside the tile and put on
a full square of the tile's own colour: light for the day theme, black for
the night one.

Run from apps/mobile:  python tool/prepare_head_icons.py
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[3]
APP = Path(__file__).resolve().parents[1]
RES = APP / 'android/app/src/main/res'
IOS = APP / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'

# (file, centre x, centre y, half side of the square taken, head width)
SOURCES = {
    'day': ('transpono_icone_claro.webp', 620, 620, 440, 800),
    'night': ('transpono_icone_escuro.webp', 650, 590, 400, 730),
}


def _tile(name):
    file, cx, cy, half, head = SOURCES[name]
    source = Image.open(ROOT / file).convert('RGBA')
    crop = source.crop((cx - half, cy - half, cx + half, cy + half))
    pixels = np.asarray(crop.convert('RGB')).astype(float)
    side = 2 * half
    # The tile's colour above and below the head (it shades a little).
    top = np.median(pixels[30:60, side // 3 : 2 * side // 3].reshape(-1, 3), 0)
    bottom = np.median(
        pixels[side - 60 : side - 30, side // 3 : 2 * side // 3].reshape(-1, 3), 0
    )
    return crop, head / side, top, bottom


def _compose(name, size, head_share):
    """A square of [size] with the head [head_share] of its width."""
    crop, share, top, bottom = _tile(name)
    target = round(size * head_share / share)
    crop = crop.resize((target, target), Image.LANCZOS)
    at = (size - target) // 2
    # The tile's shading goes on over the whole square.
    rows = np.clip((np.arange(size) - at) / max(target, 1), 0, 1)[:, None]
    column = top[None, :] * (1 - rows) + bottom[None, :] * rows
    canvas = Image.fromarray(
        np.repeat(column[:, None, :], size, 1).round().astype('uint8'), 'RGB'
    )
    # Only the middle of the picture is kept; its edge fades into the square
    # (the tile's corners and rim stay out).
    mask = Image.new('L', (target, target), 0)
    edge = round(target * 0.05)
    ImageDraw.Draw(mask).rounded_rectangle(
        (edge, edge, target - edge, target - edge), radius=round(target * 0.22),
        fill=255,
    )
    mask = mask.filter(ImageFilter.GaussianBlur(target * 0.018))
    alpha = np.asarray(crop.split()[3]).astype(float) / 255
    mask = Image.fromarray(
        (np.asarray(mask).astype(float) * alpha).round().astype('uint8'), 'L'
    )
    canvas.paste(crop.convert('RGB'), (at, at), mask)
    return canvas, top, bottom


def _save(image, path, size=None):
    if size is not None:
        image = image.resize((size, size), Image.LANCZOS)
    image.save(path, optimize=True)


def main():
    colours = {}
    for name in ('day', 'night'):
        night = name == 'night'
        icon, top, bottom = _compose(name, 1024, 0.74)
        # Android cuts a circle (or another shape) out of the middle.
        adaptive, _, _ = _compose(name, 1024, 0.56)
        colours[name] = '#%02X%02X%02X' % tuple(
            int(round(v)) for v in (top + bottom) / 2
        )
        suffix = '_night' if night else ''
        _save(icon, APP / f'assets/branding/transpono_launcher{suffix}.png')
        _save(adaptive, APP / f'assets/branding/transpono_adaptive{suffix}.png')
        folder = '-night' if night else ''
        for density, size in {
            'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192,
        }.items():
            _save(icon, RES / f'mipmap{folder}-{density}/ic_launcher.png', size)
            _save(
                adaptive,
                RES / f'drawable{folder}-{density}/ic_launcher_foreground.png',
                size * 9 // 4,
            )
        if night:
            _save(icon, IOS / 'Icon-App-1024x1024-dark.png')
        else:
            for entry in json.loads((IOS / 'Contents.json').read_text())['images']:
                file = entry.get('filename', '')
                if not file or 'dark' in file:
                    continue
                points = float(entry['size'].split('x')[0])
                scale = int(entry['scale'].rstrip('x'))
                _save(icon, IOS / file, round(points * scale))
    for name, folder in (('day', 'values'), ('night', 'values-night')):
        (RES / folder / 'colors.xml').write_text(
            '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
            f'    <color name="ic_launcher_background">{colours[name]}</color>\n'
            '</resources>',
            encoding='utf-8',
        )
    print(colours)


if __name__ == '__main__':
    main()
