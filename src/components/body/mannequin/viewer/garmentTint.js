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
      const medialThigh = smoothstep(x, .18, .34) * (1 - smoothstep(x, .47, .70));
      const hamstrings = back * falloff(y - .17, .20) * (1 - smoothstep(y, .33, .50));
      weights.set([
        .56 * front * falloff(y - .38, .32) * falloff(x - .61, .38),
        .56 * hamstrings * falloff(x - .56, .42),
        .76 * back * falloff(y - .61 + .10 * x, .27) * falloff(x - .48, .57),
        .71 * medialThigh * falloff(y - .31, .23) * falloff(depth - .18, .86),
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
      `.replace('#include <opaque_fragment>', `
        // Sharpen the balance between adjacent hues without hardening the outer edges.
        vec4 shortWeights = vClothWeights * vClothWeights;
        vec3 topWeights = vClothTopWeights * vClothTopWeights;
        vec4 halo = clothPalette[0] * shortWeights.x
          + clothPalette[1] * shortWeights.y + clothPalette[2] * shortWeights.z
          + clothPalette[3] * shortWeights.w + clothPalette[4] * topWeights.x
          + clothPalette[5] * topWeights.y + clothPalette[6] * topWeights.z;
        if (halo.a > 0.0) {
          vec3 tone = halo.rgb / halo.a;
          // Lift the hue after lighting so it reads on black, while the
          // fabric luminance still modulates folds and stitching.
          float fabricLight = dot(outgoingLight, vec3(0.2126, 0.7152, 0.0722));
          vec3 dyed = tone * (0.44 + 4.5 * fabricLight) + outgoingLight * 0.32;
          float blend = 0.78 * smoothstep(0.045, 0.75, sqrt(halo.a));
          outgoingLight = mix(outgoingLight, dyed, blend);
        }
        #include <opaque_fragment>
      `);
    };
  }
}
