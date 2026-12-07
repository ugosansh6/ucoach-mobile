#!/usr/bin/env python3
"""Transfer the soft cloth tint from the review renderer to the two 2D views."""

import argparse
from pathlib import Path

import numpy as np
from PIL import Image


ASSETS = Path(__file__).resolve().parents[1] / 'assets' / 'body-map'
SIZE = (320, 394)
GROUPS = ('M01', 'M02', 'M06', 'M07', 'M08', 'M13', 'M18')


def pixels(file):
    with Image.open(file) as screenshot:
        return np.asarray(
            screenshot.convert('RGB').resize(SIZE, Image.Resampling.LANCZOS),
            dtype=np.float32,
        )


def rebuild(captures, groups):
    layer_dir = ASSETS / 'garment-fallbacks'
    layer_dir.mkdir(exist_ok=True)
    imports = ['// Generated from the clothing-only review frames.', 'export default {']
    for model in ('male', 'female'):
        imports.append(f'  {model}: {{')
        for side, view in (('front', 'face'), ('back', 'dos')):
            imports.append(f'    {side}: {{')
            prefix = captures / f'{model}-cloth-{view}-'
            neutral = pixels(f'{prefix}neutre.png')
            for group in GROUPS:
                name = f'{model}-{side}-{group}.png'
                path = layer_dir / name
                if group in groups:
                    colored = pixels(f'{prefix}{group}.png')
                    delta = (colored - neutral).mean(axis=-1)
                    if np.count_nonzero(delta > 9) < 40:
                        path.unlink(missing_ok=True)
                    else:
                        rgba = np.full((*delta.shape, 4), 255, dtype=np.uint8)
                        # The white halo captures the contribution over the neutral fabric.
                        opacity = (delta - 1.5) / np.maximum(255 - neutral.mean(axis=-1), 1)
                        rgba[:, :, 3] = np.rint(np.clip(opacity, 0, .8) * 255).astype(np.uint8)
                        Image.fromarray(rgba).save(path, optimize=True)
                if path.exists():
                    imports.append(f"      {group}: require('./garment-fallbacks/{name}'),")
            imports.append('    },')
        imports.append('  },')
    (ASSETS / 'garment-fallbacks.js').write_text('\n'.join([*imports, '};', '']), encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('captures', type=Path)
    parser.add_argument('--groups', nargs='+', choices=GROUPS, default=GROUPS)
    args = parser.parse_args()
    rebuild(args.captures, args.groups)
