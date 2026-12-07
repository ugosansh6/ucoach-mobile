#!/usr/bin/env python3
"""Project the additional surface contours onto the two existing MakeHuman GLBs."""

import hashlib
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt


ASSETS = Path(__file__).resolve().parents[1] / 'assets' / 'body-map'
# Landmarks on the posed GLBs, in metres. X is lateral, Y up, Z anterior.
LANDMARKS = {
    'male': {
        'elbow': (.290, 1.064, .032), 'wrist': (.357, .895, .114),
        'hip': (.108, .929, .005), 'knee': (.150, .493, .014), 'ankle': (.205, .082, -.010),
        'forearm_radius': .087, 'lumbar_limits': (.995, 1.174),
    },
    'female': {
        'elbow': (.257, .968, .014), 'wrist': (.329, .824, .075),
        'hip': (.094, .825, .009), 'knee': (.134, .446, .028), 'ankle': (.161, .074, .006),
        'forearm_radius': .079, 'lumbar_limits': (.910, 1.108),
    },
}
SOURCE_MODELS = {
    'male': '46a2e6e4efafc2541dd4b69b401559fe8446bd89177f3d32f22510289397952c',
    'female': '24273af178473262be1e5159cb4f14474b8dec9ccb88071ccd34f3dcf9f75e9c',
}
DTYPES = {5123: '<u2', 5125: '<u4', 5126: '<f4'}
COMPONENTS = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}
REGION_IDS = np.array([12, 17, 18, 19], dtype=np.uint8)


def skin_geometry(path, checksum):
    raw = path.read_bytes()
    if hashlib.sha256(raw).hexdigest() != checksum:
        raise ValueError(f'La pose de {path} a changé. Vérifie les repères anatomiques.')
    length = struct.unpack_from('<I', raw, 12)[0]
    gltf = json.loads(raw[20:20 + length])
    binary = memoryview(raw)[28 + length:]
    node = next(node for node in gltf['nodes'] if node.get('name') == 'Mannequin')
    if set(node) & {'matrix', 'translation', 'rotation', 'scale'}:
        raise ValueError(f'La pose de {path} doit être relue avec ses transformations.')
    skin = gltf['meshes'][node['mesh']]['primitives'][0]
    if gltf['materials'][skin['material']]['name'] != 'Gris mat':
        raise ValueError(f'Matériau de peau inattendu dans {path}.')

    def accessor(index):
        access = gltf['accessors'][index]
        view = gltf['bufferViews'][access['bufferView']]
        dtype = np.dtype(DTYPES[access['componentType']])
        components = COMPONENTS[access['type']]
        return np.ndarray(
            (access['count'], components), dtype=dtype, buffer=binary,
            offset=view.get('byteOffset', 0) + access.get('byteOffset', 0),
            strides=(view.get('byteStride', dtype.itemsize * components), dtype.itemsize),
        )

    return (
        accessor(skin['attributes']['POSITION']).astype(np.float64),
        accessor(skin['attributes']['TEXCOORD_0']).astype(np.float64),
        accessor(skin['indices']).reshape(-1, 3),
    )


def limb_coordinates(points, start, end):
    axis = np.subtract(end, start)
    length = np.linalg.norm(axis)
    axis /= length
    anterior = np.array([0., 0., 1.]) - axis[2] * axis
    anterior /= np.linalg.norm(anterior)
    lateral = np.cross(anterior, axis)
    offset = points - start
    along = offset @ axis
    across, forward = offset @ lateral, offset @ anterior
    return along / length, np.arctan2(across, forward), np.hypot(across, forward)


def muscle_fields(points, landmarks):
    points = points.copy()
    points[:, 0] = np.abs(points[:, 0])
    x, y, z = points.T

    lower, upper = landmarks['lumbar_limits']
    relative_height = (y - lower) / (upper - lower)
    width = .035 + .048 * np.sin(np.pi * np.clip(relative_height, 0, 1)) ** 1.15
    # Widen on the outside of each lumbar column. Keep the spinal gap.
    lumbar = np.minimum.reduce((x - .032, width - x, y - lower, upper - y, -.033 - z))

    t, angle, radius = limb_coordinates(points, landmarks['elbow'], landmarks['wrist'])
    anterior = .5 + .5 * np.cos(angle)
    forearm = np.minimum.reduce((t - .015 - .048 * anterior,
                                 .981 - .036 * anterior - t,
                                 (landmarks['forearm_radius'] - radius) * 7))

    t, angle, radius = limb_coordinates(points, landmarks['hip'], landmarks['knee'])
    longitudinal = np.clip(t, 0, 1)
    # Follow the anteromedial thigh and taper at the knee. Leave the groin clear.
    anterior_limit = np.deg2rad(-13 - 21 * np.clip((longitudinal - .50) / .37, 0, 1))
    posterior_limit = np.deg2rad(-133 + 15 * longitudinal)
    adductors = np.minimum.reduce((t - .155, .87 - t,
                                  (anterior_limit - angle) / 2,
                                  (angle - posterior_limit) / 2,
                                  (.108 - radius) * 8,
                                  (x - (.036 - .029 * longitudinal)) * 8))

    t, angle, radius = limb_coordinates(points, landmarks['knee'], landmarks['ankle'])
    # Fibular origin and belly lie just lateral to the anterior tibial crest.
    shin_angle = np.deg2rad(43 - 22 * np.clip(t, 0, 1))
    tibialis = np.minimum.reduce((t - .09, .83 - t,
                                  (np.deg2rad(23 - 13 * np.clip(t, 0, 1)) - abs(angle - shin_angle)) / 2,
                                  (.084 - radius) * 10))
    return np.stack((lumbar, forearm, adductors, tibialis), axis=1)


def project_fields(uv, triangles, fields, width, height):
    labels = np.zeros((height, width), dtype=np.uint8)
    coords = uv * [width, height] - .5
    positive = (fields[triangles] > 0).any(axis=(1, 2))
    for triangle in triangles[positive]:
        a, b, c = coords[triangle]
        lower = np.maximum(0, np.ceil(np.min((a, b, c), axis=0)).astype(int))
        upper = np.minimum([width - 1, height - 1], np.floor(np.max((a, b, c), axis=0)).astype(int))
        if np.any(lower > upper):
            continue
        v1, v2 = b - a, c - a
        determinant = v1[0] * v2[1] - v2[0] * v1[1]
        if abs(determinant) < 1e-8:
            continue
        yy, xx = np.mgrid[lower[1]:upper[1] + 1, lower[0]:upper[0] + 1]
        x, y = xx - a[0], yy - a[1]
        u = (x * v2[1] - y * v2[0]) / determinant
        v = (y * v1[0] - x * v1[1]) / determinant
        w = 1 - u - v
        inside = (u >= -1e-8) & (v >= -1e-8) & (w >= -1e-8)
        scores = w[:, :, None] * fields[triangle[0]] + u[:, :, None] * fields[triangle[1]] + v[:, :, None] * fields[triangle[2]]
        paint = inside & (scores.max(axis=2) > 0)
        labels[yy[paint], xx[paint]] = REGION_IDS[scores.argmax(axis=2)[paint]]
    return labels


def extend(folder, gender):
    points, uv, triangles = skin_geometry(folder / 'mannequin.glb', SOURCE_MODELS[gender])
    with Image.open(folder / 'muscle-mask.png') as source:
        packed = np.asarray(source.convert('L'))
    height, width = packed.shape
    legacy_id, legacy_coverage = packed >> 4, (packed & 15) * 17
    added = project_fields(uv, triangles, muscle_fields(points, LANDMARKS[gender]), width, height)
    # The anterior-medial edge of the old quadriceps stencil touched the
    # adductors. Give only that overlap to M18, preserving the rest.
    medial_thigh = (legacy_id == 0) & (added == 18)
    medial_edge = distance_transform_edt(~medial_thigh) <= 5
    medial_quadriceps = (legacy_id == 6) & (added == 18) & medial_edge
    added[(legacy_id != 0) & ~medial_quadriceps] = 0
    result = np.stack((legacy_id, legacy_coverage, np.zeros_like(legacy_id)), axis=2)
    for region_id in REGION_IDS:
        region = added == region_id
        if region_id == 12:
            # Only extend the existing lumbar imprint, including across UV islands
            # that already carry this group. Keep its transition continuous.
            legacy_lumbar = legacy_id == 12
            adjacent = distance_transform_edt(~legacy_lumbar) <= 11
            region = legacy_lumbar | (region & adjacent)
        if not region.any():
            raise ValueError(f'M{region_id} manque sur le modèle {gender}.')
        coverage = np.minimum(distance_transform_edt(region) / 3, 1)
        result[region, 0] = region_id
        result[region, 1] = np.rint(coverage[region] * 255).astype(np.uint8)
        print(f'{gender} M{region_id} {int(region.sum())} texels')
    protected = (legacy_id != 0) & (legacy_id != 12) & ~medial_quadriceps
    assert np.array_equal(result[protected, 0], legacy_id[protected])
    assert np.array_equal(result[protected, 1], legacy_coverage[protected])
    Image.fromarray(result).save(folder / 'muscle-mask-extension.png', optimize=True)


if __name__ == '__main__':
    extend(ASSETS, 'male')
    extend(ASSETS / 'female', 'female')
