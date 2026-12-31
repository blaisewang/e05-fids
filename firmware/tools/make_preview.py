#!/usr/bin/env python3
"""Draws the pictures in docs/preview/, in both languages, with the drawing code of the firmware.
Needs a C compiler and Pillow."""
from pathlib import Path
import subprocess
import tempfile

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
TESTS = ROOT / 'firmware/tests'
DOCS = ROOT / 'docs/preview'
SIDE = 360
STILLS = {'2-list': 'list', '7-detail-minutes': 'detail', '4-detail-delayed': 'delayed',
          '9-volume': 'volume', '2-charge': 'charging', '9-power': 'power-off'}
LANGUAGES = {'en': '', 'zh': 'zh-'}     # folder and the prefix that render.c gives its pictures


def program(name, folder):
    out = folder / name
    subprocess.run(['cc', '-std=c99', '-O2', str(TESTS / f'{name}.c'), str(ROOT / 'firmware/src/han.c'), '-o', str(out)], check=True)
    return out


def disc(scale):
    mask = Image.new('L', (SIDE * scale, SIDE * scale), 0)
    ImageDraw.Draw(mask).ellipse((scale, scale, (SIDE - 1) * scale - 1, (SIDE - 1) * scale - 1), fill=255)
    return mask.resize((SIDE, SIDE), Image.LANCZOS)


def stills(folder):
    subprocess.run([str(program('render', folder)), str(folder)], check=True)
    for language, prefix in LANGUAGES.items():
        for source, name in STILLS.items():
            image = Image.open(folder / f'{prefix}{source}.ppm').convert('RGBA')
            image.putalpha(disc(4))
            image.save(DOCS / language / f'{name}.png', optimize=True)


def animation(folder, language):
    raw = subprocess.run([str(program('demo', folder)), language], check=True, capture_output=True).stdout
    size = SIDE * SIDE * 2
    frames = [Image.frombytes('RGB', (SIDE, SIDE), raw[i:i + size], 'raw', 'BGR;16') for i in range(0, len(raw), size)]
    # One palette for all frames. Colour 0 is kept for the corners outside the round screen.
    sheet = Image.new('RGB', (SIDE * 4, SIDE * 3))
    for i in range(12):
        sheet.paste(frames[i * (len(frames) - 1) // 11], (i % 4 * SIDE, i // 4 * SIDE))
    colours = sheet.quantize(63, method=Image.Quantize.MEDIANCUT).getpalette()[:63 * 3]
    palette = Image.new('P', (1, 1))
    palette.putpalette(colours)
    outside = ImageChops.invert(disc(1).point(lambda v: 255 if v > 127 else 0))
    ready = []
    for frame in frames:
        p = frame.quantize(palette=palette, dither=Image.Dither.NONE).point(lambda v: v + 1)
        p.putpalette([0, 0, 0] + colours)
        p.paste(0, mask=outside)
        ready.append(p)
    ready[0].save(DOCS / language / 'board.gif', save_all=True, append_images=ready[1:], duration=50, loop=0,
                  transparency=0, disposal=1, optimize=False)


if __name__ == '__main__':
    for language in LANGUAGES:
        (DOCS / language).mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as t:
        stills(Path(t))
        for language in LANGUAGES:
            animation(Path(t), language)
    for f in sorted(DOCS.glob('*/*.*')):
        print(f.relative_to(ROOT), f.stat().st_size)
