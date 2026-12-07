import { Float32BufferAttribute, MathUtils } from 'three';

const { smoothstep } = MathUtils;
const falloff = (offset, spread) => Math.exp(-((offset / spread) ** 2));
const slots = [6, 7, 8, 18, 1, 2, 13];

function prepareWeights({ geometry, name }) {
  geometry.computeBoundingBox();
  const { min, max } = geometry.boundingBox;
  const position = geometry.getAttribute('position');
  const weights = new Float32Array(position.count * 4);
  const top = new Float32Array(position.count * 3);
  const halfWidth = Math.max(-min.x, max.x);
  const halfDepth = Math.max(-min.z, max.z);
  for (let i = 0; i < position.count; i++) {
    const x = Math.abs(position.getX(i)) / halfWidth;
    const y = (position.getY(i) - min.y) / (max.y - min.y);
    const depth = position.getZ(i) / halfDepth;
    const front = smoothstep(depth, -.04, .72);
    const back = smoothstep(-depth, -.04, .66);
    if (name === 'Short') {
      // Broad areas on the fabric, independent of the skin's muscle boundaries.
      weights.set([
        .56 * front * falloff(y - .38, .32) * falloff(x - .61, .38),
        .56 * back * falloff(y - .25, .26) * falloff(x - .56, .42),
        .76 * back * falloff(y - .61 + .10 * x, .27) * falloff(x - .48, .57),
        .64 * falloff(x - .33, .24) * falloff(y - .30, .23) * falloff(depth - .18, .86),
      ], i * 4);
    } else {
      top.set([
        .66 * front * falloff(y - .40 - x * .17, .29) * falloff(x - .44, .55),
        .50 * (1 - front) * falloff(y - .25, .26) * falloff(x - .82, .29),
        .61 * back * falloff(y - .44, .29) * falloff(x - .26, .44),
      ], i * 3);
    }
  }
  geometry.setAttribute('clothWeights', new Float32BufferAttribute(weights, 4));
  geometry.setAttribute('clothTopWeights', new Float32BufferAttribute(top, 3));
}

export function attachGarmentTint(meshes, palette) {
  const cloth = meshes.filter(({ name }) => name === 'Short' || name === 'Brassière');
  for (const mesh of cloth) prepareWeights(mesh);
  for (const material of new Set(cloth.map(mesh => mesh.material))) {
    material.customProgramCacheKey = () => 'garment-tint';
    material.onBeforeCompile = shader => {
      shader.uniforms.clothPalette = { value: slots.map(slot => palette[slot]) };
      shader.vertexShader = `
        attribute vec4 clothWeights;
        attribute vec3 clothTopWeights;
        varying vec4 vClothWeights;
        varying vec3 vClothTopWeights;
        ${shader.vertexShader}
      `.replace('#include <begin_vertex>', `
        #include <begin_vertex>
        vClothWeights = clothWeights;
        vClothTopWeights = clothTopWeights;
      `);
      shader.fragmentShader = `
        uniform vec4 clothPalette[7];
        varying vec4 vClothWeights;
        varying vec3 vClothTopWeights;
        ${shader.fragmentShader}
      `.replace('#include <color_fragment>', `
        #include <color_fragment>
        vec4 halo = clothPalette[0] * vClothWeights.x
          + clothPalette[1] * vClothWeights.y + clothPalette[2] * vClothWeights.z
          + clothPalette[3] * vClothWeights.w + clothPalette[4] * vClothTopWeights.x
          + clothPalette[5] * vClothTopWeights.y + clothPalette[6] * vClothTopWeights.z;
        if (halo.a > 0.0) {
          vec3 tone = halo.rgb / halo.a;
          vec3 dyed = diffuseColor.rgb * (0.50 + 3.25 * tone) + 0.019 * tone;
          diffuseColor.rgb = mix(diffuseColor.rgb, dyed, min(halo.a, 0.72));
        }
      `);
    };
  }
}
