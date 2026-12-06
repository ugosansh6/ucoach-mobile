import { Image, StyleSheet, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import musclePaths from '../../../../assets/body-map/female/fallback-paths.json';

const images = {
  front: {
    dark: require('../../../../assets/body-map/female/female-face-dark.webp'),
    light: require('../../../../assets/body-map/female/female-face-light.webp'),
  },
  back: {
    dark: require('../../../../assets/body-map/female/female-dos-dark.webp'),
    light: require('../../../../assets/body-map/female/female-dos-light.webp'),
  },
};

export default function FemaleMuscleMap({ side, colorsByMuscle, isDark }) {
  const image = images[side][isDark ? 'dark' : 'light'];
  return <View style={StyleSheet.absoluteFill} pointerEvents="none">
    <Image source={image} style={StyleSheet.absoluteFill} resizeMode="contain" accessible={false} />
    <Svg style={StyleSheet.absoluteFill} width="100%" height="100%" viewBox="0 0 320 394">
      {Object.entries(colorsByMuscle).map(([id, color]) => {
        const path = musclePaths[side][id];
        return path ? <Path key={id} d={path} fill={color} fillOpacity={.8} fillRule="evenodd" /> : null;
      })}
    </Svg>
  </View>;
}
