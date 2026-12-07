#!/usr/bin/env python3
"""Lay out unretouched comparison captures from the mannequin review renderer."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


BG = '#10171e'
TEXT = '#f2f5f8'
MUTED = '#b2c0cc'
ORANGE = '#ff803b'
CYAN = '#4cc3ec'
FONTS = Path('/usr/share/fonts/truetype/dejavu')
GROUPS = {
    'M01': 'Pectoraux', 'M02': 'Grands dorsaux', 'M03': 'Épaules', 'M04': 'Biceps',
    'M05': 'Triceps', 'M06': 'Quadriceps', 'M07': 'Ischio-jambiers', 'M08': 'Fessiers',
    'M09': 'Mollets', 'M10': 'Abdominaux', 'M11': 'Obliques', 'M12': 'Lombaires',
    'M13': 'Haut du dos', 'M17': 'Avant-bras', 'M18': 'Adducteurs', 'M19': 'Tibial antérieur',
}
MODELS = {'male': 'Masculin', 'female': 'Féminin'}
EXERCISES = [
    ('hip-thrust', 'Hip Thrust', 'Fessiers', 'Ischio-jambiers'),
    ('squat', 'Squat', 'Quadriceps, fessiers', 'Adducteurs'),
    ('tractions', 'Tractions', 'Grands dorsaux', 'Biceps, avant-bras'),
    ('developpe-couche', 'Développé couché', 'Pectoraux', 'Épaules, triceps'),
    ('russian-twist', 'Russian Twist', 'Obliques', 'Abdominaux'),
    ('machine-adducteurs', 'Machine à adducteurs', 'Adducteurs', ''),
]
DETAILS = [
    ('halo', 'Halo · fessiers', (80, 105, 440, 515)),
    ('avant-bras-face', 'Avant-bras · face', (4, 100, 516, 520)),
    ('avant-bras-dos', 'Avant-bras · dos', (4, 100, 516, 520)),
    ('adducteurs-face', 'Adducteurs · face', (85, 110, 435, 535)),
    ('adducteurs-trois-quarts', 'Adducteurs · trois quarts', (85, 110, 435, 535)),
    ('lombaires', 'Lombaires · dos', (93, 110, 427, 510)),
]
HALOS = [
    ('fessiers', 'Fessiers principaux', (147, 245, 373, 429)),
    ('fessiers-et-ischios', 'Fessiers et ischio-jambiers', (142, 245, 380, 468)),
    ('fessiers-secondaires-quadriceps', 'Fessiers secondaires et quadriceps', (141, 242, 378, 457)),
    ('quadriceps-et-adducteurs', 'Quadriceps et adducteurs', (146, 242, 374, 472)),
    ('pectoraux', 'Pectoraux et brassière', (148, 136, 373, 296)),
    ('dos-brassiere', 'Haut du dos et grands dorsaux', (157, 145, 370, 312)),
]


def text(draw, point, value, size=20, color=TEXT, bold=False):
    family = 'DejaVuSans-Bold.ttf' if bold else 'DejaVuSans.ttf'
    draw.text(point, value, font=ImageFont.truetype(str(FONTS / family), size), fill=color)


def board(title, width, height, subtitle):
    canvas = Image.new('RGB', (width, height), BG)
    draw = ImageDraw.Draw(canvas)
    text(draw, (26, 20), title, 30, bold=True)
    text(draw, (27, 62), subtitle, 17, MUTED)
    return canvas, draw


def capture(canvas, file, region, crop):
    x, y, width, height = region
    with Image.open(file) as raw:
        image = raw.convert('RGB').crop(crop)
    image.thumbnail((width, height), Image.Resampling.LANCZOS)
    canvas.paste(image, (x + (width - image.width) // 2, y + (height - image.height) // 2))


def atlas(after, out, model):
    canvas, draw = board('Atlas musculaire UGEROD V2.1', 1280, 1490, f'{MODELS[model]} · 16 groupes visibles')
    for index, (id, name) in enumerate(GROUPS.items()):
        x, y = 24 + index % 4 * 310, 97 + index // 4 * 342
        capture(canvas, after / f'{model}-v2-{id}.png', (x, y, 300, 306), (88, 27, 432, 618))
        text(draw, (x + 25, y + 314), id, 16, ORANGE, True)
        text(draw, (x + 83, y + 311), name, 18)
    canvas.save(out / f'planche-{model}.webp', quality=86, method=6)


def comparison(before, after, out):
    canvas, draw = board('Contours et halo · avant et après', 1500, 1940, 'Caméra, pose et éclairage identiques')
    for row, (key, label, crop) in enumerate(DETAILS):
        y = 121 + row * 300
        text(draw, (32, y + 6), label, 19, bold=True)
        for col, model in enumerate(MODELS):
            for step, folder in enumerate((before, after)):
                x = 26 + (col * 2 + step) * 366
                if row == 0:
                    text(draw, (x + 40, 91), f"{MODELS[model]} · {('Avant', 'V2.1')[step]}", 17, MUTED)
                capture(canvas, folder / f'{model}-comparatif-{key}.png', (x, y + 32, 358, 255), crop)
    canvas.save(out / 'comparatif.webp', quality=88, method=6)


def combinations(after, out, theme):
    name = 'Sombre' if theme == 'dark' else 'Clair'
    canvas, draw = board('Sollicitations combinées', 1450, 1410, f'Thème {name.lower()} · masculin à gauche, féminin à droite')
    for index, (key, label, primary, secondary) in enumerate(EXERCISES):
        x, y = 25 + index % 2 * 715, 108 + index // 2 * 427
        text(draw, (x + 10, y), label, 24, bold=True)
        text(draw, (x + 10, y + 36), primary, 16, ORANGE)
        if secondary:
            text(draw, (x + 10, y + 59), secondary, 16, CYAN)
        for col, model in enumerate(MODELS):
            capture(canvas, after / f'{model}-exercice-{theme}-{key}.png',
                    (x + col * 347, y + 82, 330, 330), (89, 26, 431, 618))
    canvas.save(out / f'sollicitations-{name.lower()}.webp', quality=86, method=6)


def fabric(after, out):
    canvas, draw = board('Halo sur les vêtements', 1510, 1370, 'Orange principal · cyan secondaire · détails à l’échelle du tissu')
    for index, (key, label, crop) in enumerate(HALOS):
        x, y = 27 + index % 2 * 736, 110 + index // 2 * 410
        text(draw, (x + 6, y), label, 21, bold=True)
        for col, theme in enumerate(('dark', 'light')):
            model = 'female' if key in ('pectoraux', 'dos-brassiere') else list(MODELS)[col]
            capture(canvas, after / f'{model}-halo-{theme}-{key}.png', (x + col * 360, y + 47, 343, 321), crop)
            text(draw, (x + col * 360 + 12, y + 375), 'Sombre' if theme == 'dark' else 'Clair', 17, MUTED)
    canvas.save(out / 'halos.webp', quality=87, method=6)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before', type=Path)
    parser.add_argument('after', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for model in MODELS:
        atlas(args.after, args.output, model)
    comparison(args.before, args.after, args.output)
    for theme in ('dark', 'light'):
        combinations(args.after, args.output, theme)
    fabric(args.after, args.output)
