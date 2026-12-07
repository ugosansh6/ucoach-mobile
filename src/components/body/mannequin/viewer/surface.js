import { Color, DataTexture, NearestFilter, RGFormat, Vector4 } from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { mannequin, muscleMask } from 'virtual:assets';
import { isSurfaceMuscle, LAST_MUSCLE_SURFACE_SLOT } from '../../../../utils/exerciseDetailMuscles';
import { attachGarmentTint } from './garmentTint';

const SKIN_COLOR = '#D7D9DB';

async function readMask() {
  const image = new Image();
  image.src = `data:image/png;base64,${muscleMask}`;
  await image.decode();
  const { naturalWidth: width, naturalHeight: height } = image;
  const canvas = Object.assign(document.createElement('canvas'), { width, height });
  const context = canvas.getContext('2d');
  context.drawImage(image, 0, 0);
  const rgba = context.getImageData(0, 0, width, height).data;
  const bytes = new Uint8Array(width * height * 2);
  for (let i = 0; i < bytes.length; i += 2) {
    bytes[i] = rgba[i * 2];
    bytes[i + 1] = rgba[i * 2 + 1];
  }
  const texture = new DataTexture(bytes, width, height, RGFormat);
  texture.minFilter = NearestFilter;
  texture.magFilter = NearestFilter;
  texture.needsUpdate = true;
  return { bytes, width, height, texture };
}

function decodeBase64(value) {
  if (Uint8Array.fromBase64) return Uint8Array.fromBase64(value);
  const bin = atob(value);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes;
}

function attachPalette(material, mask, palette) {
  material.customProgramCacheKey = () => 'skin-overlay';
  material.onBeforeCompile = (shader) => {
    shader.uniforms.muscleMask = { value: mask };
    shader.uniforms.musclePalette = { value: palette };
    shader.vertexShader = `varying vec2 vMuscleUv;\n${shader.vertexShader}`.replace(
      '#include <uv_vertex>', '#include <uv_vertex>\nvMuscleUv = uv;',
    );
    shader.fragmentShader = `
      varying vec2 vMuscleUv;
      uniform highp sampler2D muscleMask;
      uniform vec4 musclePalette[${LAST_MUSCLE_SURFACE_SLOT + 1}];

      vec4 muscleTint(ivec2 point, ivec2 size) {
        vec2 sampleValue = texelFetch(muscleMask, clamp(point, ivec2(0), size - ivec2(1)), 0).rg;
        int slot = int(sampleValue.r * 255.0 + 0.5);
        float coverage = smoothstep(0.06, 0.50, sampleValue.g);
        return musclePalette[slot] * coverage;
      }
      ${shader.fragmentShader}
    `.replace('#include <color_fragment>', `
      #include <color_fragment>
      ivec2 atlasSize = textureSize(muscleMask, 0);
      vec2 texel = vMuscleUv * vec2(atlasSize) - vec2(0.5);
      ivec2 corner = ivec2(floor(texel));
      vec2 f = fract(texel);
      vec4 tint = mix(
        mix(muscleTint(corner, atlasSize), muscleTint(corner + ivec2(1, 0), atlasSize), f.x),
        mix(muscleTint(corner + ivec2(0, 1), atlasSize), muscleTint(corner + ivec2(1, 1), atlasSize), f.x),
        f.y
      );
      diffuseColor.rgb = diffuseColor.rgb * (1.0 - tint.a) + tint.rgb;
    `);
  };
}

export async function loadSurface() {
  const loader = new GLTFLoader();
  const [gltf, maskResult] = await Promise.allSettled([
    loader.parseAsync(decodeBase64(mannequin).buffer, ''),
    readMask(),
  ]);
  const model = gltf.value?.scene;
  const meshes = model?.children.filter((child) => child.isMesh) ?? [];
  const mask = maskResult.value;
  if (!meshes.length || !mask) {
    mask?.texture.dispose();
    for (const mesh of meshes) disposeMesh(mesh);
    throw gltf.reason ?? maskResult.reason ?? new Error('Maillage manquant');
  }
  const palette = Array.from({ length: LAST_MUSCLE_SURFACE_SLOT + 1 }, () => new Vector4(0, 0, 0, 0));
  const garmentPalette = palette.map(() => new Vector4(0, 0, 0, 0));
  const skin = meshes.find((mesh) => mesh.material.name === 'Gris mat');
  for (const mesh of meshes) {
    mesh.geometry.computeBoundingSphere();
  }
  if (skin) {
    skin.material.color.set(SKIN_COLOR);
    attachPalette(skin.material, mask.texture, palette);
  }
  attachGarmentTint(meshes, garmentPalette);

  return {
    model,
    meshes,
    recolor(config) {
      for (const tint of palette) tint.set(0, 0, 0, 0);
      const apply = (ids, hex) => {
        const color = new Color(hex);
        for (const id of ids) {
          if (isSurfaceMuscle(id)) palette[Number(id.slice(1))].set(color.r, color.g, color.b, 1);
        }
      };
      apply(config.secondary, config.secondaryColor);
      apply(config.primary, config.primaryColor);
      apply(config.selected, config.primaryColor);
      for (const [slot, tint] of garmentPalette.entries()) tint.copy(palette[slot]);
      if (__BODY_MAP_REVIEW__ && config.clothOnly) {
        for (const tint of palette) tint.set(0, 0, 0, 0);
      }
      if (__BODY_MAP_REVIEW__ && config.skinOnly) {
        for (const tint of garmentPalette) tint.set(0, 0, 0, 0);
      }
    },
    pick(hit) {
      if (!hit?.uv || hit.object !== skin) return null;
      const { uv } = hit;
      const x = Math.max(0, Math.min(mask.width - 1, Math.floor(uv.x * mask.width)));
      const y = Math.max(0, Math.min(mask.height - 1, Math.floor(uv.y * mask.height)));
      const offset = (y * mask.width + x) * 2;
      if (mask.bytes[offset + 1] === 0) return null;
      const id = `M${String(mask.bytes[offset]).padStart(2, '0')}`;
      return isSurfaceMuscle(id) ? id : null;
    },
    dispose() {
      mask.texture.dispose();
      for (const mesh of meshes) disposeMesh(mesh);
    },
  };
}

function disposeMesh(mesh) {
  mesh.geometry.dispose();
  mesh.material.map?.source.data?.close?.();
  mesh.material.map?.dispose();
  mesh.material.dispose();
}
