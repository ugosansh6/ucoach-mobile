import { Color, DataTexture, NearestFilter, RedFormat, Vector4 } from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { mannequin, muscleMask } from 'virtual:assets';

const ZONE_COUNT = 13;
const SKIN_COLOR = '#D7D9DB';

function zoneNumber(id) {
  return typeof id === 'string' && /^M(?:0[1-9]|1[0-3])$/.test(id) ? Number(id.slice(1)) : 0;
}

async function readMask() {
  const image = new Image();
  image.src = `data:image/png;base64,${muscleMask}`;
  await image.decode();
  const { naturalWidth: width, naturalHeight: height } = image;
  const canvas = Object.assign(document.createElement('canvas'), { width, height });
  const context = canvas.getContext('2d');
  context.drawImage(image, 0, 0);
  const rgba = context.getImageData(0, 0, width, height).data;
  const bytes = new Uint8Array(width * height);
  for (let i = 0; i < bytes.length; i++) bytes[i] = rgba[i * 4];
  const texture = new DataTexture(bytes, width, height, RedFormat);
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

function attachPalette(material, mask, palette, garment) {
  material.customProgramCacheKey = () => garment ? 'short-overlay' : 'skin-overlay';
  material.onBeforeCompile = (shader) => {
    shader.uniforms.muscleMask = { value: mask };
    shader.uniforms.musclePalette = { value: palette };
    shader.vertexShader = `varying vec2 vMuscleUv;\n${shader.vertexShader}`.replace(
      '#include <uv_vertex>', '#include <uv_vertex>\nvMuscleUv = uv;',
    );
    shader.fragmentShader = `
      varying vec2 vMuscleUv;
      uniform highp sampler2D muscleMask;
      uniform vec4 musclePalette[14];

      vec4 muscleTint(ivec2 point, ivec2 size) {
        float sampleValue = texelFetch(muscleMask, clamp(point, ivec2(0), size - ivec2(1)), 0).r;
        int packedMask = int(sampleValue * 255.0 + 0.5);
        float distanceFromEdge = float(packedMask & 15) / 15.0;
        ${garment ? `
          float outline = smoothstep(0.06, 0.26, distanceFromEdge) * (1.0 - smoothstep(0.52, 0.86, distanceFromEdge));
          float coverage = 0.91 * outline + 0.045 * smoothstep(0.08, 0.33, distanceFromEdge);
        ` : 'float coverage = smoothstep(0.06, 0.50, distanceFromEdge);'}
        return musclePalette[packedMask >> 4] * coverage;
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
  const palette = Array.from({ length: ZONE_COUNT + 1 }, () => new Vector4(0, 0, 0, 0));
  for (const mesh of meshes) {
    mesh.geometry.computeBoundingSphere();
    if (mesh.material.name === 'Gris mat') mesh.material.color.set(SKIN_COLOR);
    attachPalette(mesh.material, mask.texture, palette, mesh.material.name === 'Anthracite');
  }

  return {
    model,
    meshes,
    recolor(config) {
      for (const tint of palette) tint.set(0, 0, 0, 0);
      const apply = (ids, hex) => {
        const color = new Color(hex);
        for (const id of ids) {
          const slot = zoneNumber(id);
          if (slot) palette[slot].set(color.r, color.g, color.b, 1);
        }
      };
      apply(config.secondary, config.secondaryColor);
      apply(config.primary, config.primaryColor);
      apply(config.selected, config.primaryColor);
    },
    pick(uv) {
      if (!uv) return null;
      const x = Math.max(0, Math.min(mask.width - 1, Math.floor(uv.x * mask.width)));
      const y = Math.max(0, Math.min(mask.height - 1, Math.floor(uv.y * mask.height)));
      const packedMask = mask.bytes[y * mask.width + x];
      if ((packedMask & 15) === 0) return null;
      const id = packedMask >> 4;
      return id >= 1 && id <= ZONE_COUNT ? `M${String(id).padStart(2, '0')}` : null;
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
