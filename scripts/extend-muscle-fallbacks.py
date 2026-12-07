#!/usr/bin/env python3
"""Transfer visible front/back contours from captures of the shared 3D renderer."""

import argparse
import json
from pathlib import Path

import contourpy
import numpy as np
from PIL import Image
from scipy.ndimage import label


ASSETS = Path(__file__).resolve().parents[1] / 'assets' / 'body-map'
GRID = (320, 394)
SIDES = {'front': 'face', 'back': 'dos'}
UPDATED_GROUPS = ('M06', 'M12', 'M17', 'M18')
SUPPORTED_GROUPS = (*UPDATED_GROUPS, 'M02', 'M13')


def pixels(file):
    with Image.open(file) as screenshot:
        return np.asarray(screenshot.convert('RGB').resize(GRID, Image.Resampling.LANCZOS), dtype=np.int16)


def path_from_mask(mask):
    components, _ = label(mask)
    counts = np.bincount(components.ravel())
    mask = (components > 0) & (counts[components] >= 5)
    contour = contourpy.contour_generator(z=mask.astype(float))
    parts = []
    for polygon in contour.lines(.5):
        if len(polygon) < 6:
            continue
        corners = polygon[:-1]
        previous = corners - np.roll(corners, 1, axis=0)
        following = np.roll(corners, -1, axis=0) - corners
        turns = previous[:, 0] * following[:, 1] - previous[:, 1] * following[:, 0]
        points = ' '.join(f'{x:g} {y:g}' for x, y in corners[turns != 0])
        parts.append(f'M{points}Z')
    return ''.join(parts)


def new_paths(captures, model, view, groups):
    baseline = pixels(captures / f'{model}-{view}-neutre.png')
    paths = {}
    for muscle in groups:
        tinted = pixels(captures / f'{model}-{view}-{muscle}.png')
        # A warm difference isolates the skin tint from the cloth and shadows.
        mask = ((tinted[:, :, 0] - tinted[:, :, 2] > 28)
                & (baseline[:, :, 2] - tinted[:, :, 2] > 12))
        path = path_from_mask(mask)
        if path:
            paths[muscle] = path
    return paths


def run(captures, groups):
    for model in ('male', 'female'):
        folder = ASSETS if model == 'male' else ASSETS / 'female'
        output = folder / 'fallback-paths.json'
        paths = json.loads(output.read_text(encoding='utf-8'))
        for side, view in SIDES.items():
            projected = new_paths(captures, model, view, groups)
            for muscle in groups:
                if muscle in projected:
                    paths[side][muscle] = projected[muscle]
                else:
                    paths[side].pop(muscle, None)
            print(model, side, ','.join(paths[side]))
        output.write_text(json.dumps(paths, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('captures', type=Path)
    parser.add_argument('--groups', nargs='+', choices=SUPPORTED_GROUPS, default=UPDATED_GROUPS)
    args = parser.parse_args()
    run(args.captures, args.groups)
