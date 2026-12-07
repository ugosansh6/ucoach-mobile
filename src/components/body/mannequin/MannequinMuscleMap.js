import { Image, StyleSheet, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import malePaths from '../../../../assets/body-map/fallback-paths.json';
import femalePaths from '../../../../assets/body-map/female/fallback-paths.json';
import garmentLayers from '../../../../assets/body-map/garment-fallbacks';

const models = {
  male: {
    paths: malePaths,
    front: {
      dark: require('../../../../assets/body-map/male-face-dark.webp'),
      light: require('../../../../assets/body-map/male-face-light.webp'),
    },
    back: {
      dark: require('../../../../assets/body-map/male-dos-dark.webp'),
      light: require('../../../../assets/body-map/male-dos-light.webp'),
    },
  },
  female: {
    paths: femalePaths,
    front: {
      dark: require('../../../../assets/body-map/female/female-face-dark.webp'),
      light: require('../../../../assets/body-map/female/female-face-light.webp'),
    },
    back: {
      dark: require('../../../../assets/body-map/female/female-dos-dark.webp'),
      light: require('../../../../assets/body-map/female/female-dos-light.webp'),
    },
  },
};

export default function MannequinMuscleMap({ character, side, colorsByMuscle, isDark }) {
  const model = models[character];
  const image = model[side][isDark ? 'dark' : 'light'];
  const garment = garmentLayers[character][side];
  return <View style={StyleSheet.absoluteFill} pointerEvents="none">
    <Image source={image} style={styles.raster} resizeMode="contain" accessible={false} />
    {Object.entries(colorsByMuscle).map(([id, color]) => garment[id]
      ? <Image key={id} source={garment[id]} style={[styles.raster, { tintColor: color }]} resizeMode="contain" accessible={false} />
      : null)}
    <Svg style={StyleSheet.absoluteFill} width="100%" height="100%" viewBox="0 0 320 394">
      {Object.entries(colorsByMuscle).map(([id, color]) => {
        const path = model.paths[side][id];
        return path ? <Path key={id} d={path} fill={color} fillOpacity={.8} fillRule="evenodd" /> : null;
      })}
    </Svg>
  </View>;
}

const styles = StyleSheet.create({
  raster: { ...StyleSheet.absoluteFillObject, width: '100%', height: '100%' },
});
