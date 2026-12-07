#!/usr/bin/env python3
"""Project the additional surface contours onto the two existing MakeHuman GLBs."""

import hashlib
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import binary_propagation, distance_transform_edt, gaussian_filter


ASSETS = Path(__file__).resolve().parents[1] / 'assets' / 'body-map'
# Landmarks on the posed GLBs, in metres. X is lateral, Y up, Z anterior.
LANDMARKS = {
    'male': {
        'elbow': (.290, 1.064, .032), 'wrist': (.357, .895, .114),
        'hip': (.108, .929, .005), 'knee': (.150, .493, .014), 'ankle': (.205, .082, -.010),
        'forearm_radius': .087, 'lumbar_limits': (.995, 1.174),
        'back': (1.03, 1.36, .180, -.035),
        'medial_thigh': (21, 33, .021),
    },
    'female': {
        'elbow': (.257, .968, .014), 'wrist': (.329, .824, .075),
        'hip': (.094, .825, .009), 'knee': (.134, .446, .028), 'ankle': (.161, .074, .006),
        'forearm_radius': .079, 'lumbar_limits': (.910, 1.108),
        'back': (.950, 1.254, .162, -.022),
        'medial_thigh': (8, 12, .008),
    },
}
SOURCE_MODELS = {
    'male': '46a2e6e4efafc2541dd4b69b401559fe8446bd89177f3d32f22510289397952c',
    'female': '24273af178473262be1e5159cb4f14474b8dec9ccb88071ccd34f3dcf9f75e9c',
}
DTYPES = {5123: '<u2', 5125: '<u4', 5126: '<f4'}
COMPONENTS = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}
REGION_IDS = np.array([12, 17, 18, 19], dtype=np.uint8)
REVIEWED_IDS = np.array([2, 13, 18], dtype=np.uint8)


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


def adductor_field(points, landmarks, extension=(0, 0, 0)):
    t, angle, radius = limb_coordinates(points, landmarks['hip'], landmarks['knee'])
    longitudinal = np.clip(t, 0, 1)
    anterior_gain, posterior_gain, medial_gain = extension
    # Widen the belly of the group along the inside of the thigh. Retain the
    # established limits near the short and taper towards the distal tendons.
    belly = np.sin(np.pi * np.clip((t - .24) / .64, 0, 1))
    anterior_limit = np.deg2rad(-13 - 21 * np.clip((longitudinal - .50) / .37, 0, 1) + anterior_gain * belly)
    posterior_limit = np.deg2rad(-133 + 15 * longitudinal - posterior_gain * belly)
    medial_limit = .036 - .029 * longitudinal - medial_gain * belly
    return np.minimum.reduce((t - .155, .87 - t,
                              (anterior_limit - angle) / 2,
                              (angle - posterior_limit) / 2,
                              (.108 - radius) * 8,
                              (points[:, 0] - medial_limit) * 8))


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

    adductors = adductor_field(points, landmarks)

    t, angle, radius = limb_coordinates(points, landmarks['knee'], landmarks['ankle'])
    # Fibular origin and belly lie just lateral to the anterior tibial crest.
    shin_angle = np.deg2rad(43 - 22 * np.clip(t, 0, 1))
    tibialis = np.minimum.reduce((t - .09, .83 - t,
                                  (np.deg2rad(23 - 13 * np.clip(t, 0, 1)) - abs(angle - shin_angle)) / 2,
                                  (.084 - radius) * 10))
    return np.stack((lumbar, forearm, adductors, tibialis), axis=1)


def reviewed_fields(points, landmarks):
    points = points.copy()
    points[:, 0] = np.abs(points[:, 0])
    x, y, z = points.T
    lower, scapular, half_width, back_depth = landmarks['back']
    level = (y - lower) / (scapular - lower)
    lateral = x / half_width

    # Follow the space between the shoulder blades. The central extension
    # widens above the lower scapular angles and tapers toward the spine below.
    levels = [0, .22, .42, .55, .67, .80, .93, 1.02]
    interscapular_curve = PchipInterpolator(levels, [0, 0, .03, .15, .34, .50, .67, .72])
    interscapular = interscapular_curve(np.clip(level, levels[0], levels[-1]))
    upper_back = np.minimum.reduce((level - .50, 1.02 - level,
                                    interscapular - lateral, (back_depth - z) / half_width))

    # The lats approach the lower midline, then follow the underside of
    # the scapula towards the armpit. Keep the two territories distinct.
    inner_lat = np.interp(level, levels, [.43, .33, .23, .18, .18, .32, .60, .88])
    inner_lat = np.maximum(inner_lat, interscapular + .022)
    outer_lat = np.interp(level, levels, [.69, .74, .79, .84, .89, .95, .99, .99])
    scapular_edge = .65 + .29 * lateral
    lats = np.minimum.reduce((level, scapular_edge - level, lateral - inner_lat,
                              outer_lat - lateral, (back_depth - z) / half_width))
    adductors = adductor_field(points, landmarks, landmarks['medial_thigh'])
    return np.stack((lats, upper_back, adductors), axis=1)


def project_fields(uv, triangles, fields, width, height, region_ids=REGION_IDS):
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
        labels[yy[paint], xx[paint]] = region_ids[scores.argmax(axis=2)[paint]]
    return labels


def extend_reviewed_regions(result, candidates, gender):
    previous_ids = result[:, :, 0].copy()
    for region_id in REVIEWED_IDS:
        before = previous_ids == region_id
        # Grow connected parts of the existing UV stencil on the 3D surface.
        # The validated neighbouring territories retain their original masks.
        neutral = result[:, :, 0] == 0
        vacant = neutral & (candidates == region_id)
        contour = binary_propagation(before, mask=before | vacant)
        blend_region = distance_transform_edt(~(contour & neutral)) <= 11
        smooth = gaussian_filter(contour.astype(np.float32), sigma=3.5) >= .47
        allowed = np.where(blend_region, smooth, before) & (before | neutral)
        contour = binary_propagation(before & allowed, mask=allowed)
        added = contour & neutral
        if not added.any():
            raise ValueError(f'M{region_id:02} ne s’étend pas sur le modèle {gender}.')
        coverage = np.rint(np.minimum(distance_transform_edt(contour) / 3, 1) * 255).astype(np.uint8)
        result[before & ~contour] = 0
        result[added, 0] = region_id
        result[contour & blend_region, 1] = coverage[contour & blend_region]
        print(f'{gender} M{region_id:02} {int(before.sum())} → {int(contour.sum())} texels')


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
    candidates = project_fields(uv, triangles, reviewed_fields(points, LANDMARKS[gender]), width, height, REVIEWED_IDS)
    extend_reviewed_regions(result, candidates, gender)
    Image.fromarray(result).save(folder / 'muscle-mask-extension.png', optimize=True)


if __name__ == '__main__':
    extend(ASSETS, 'male')
    extend(ASSETS / 'female', 'female')
