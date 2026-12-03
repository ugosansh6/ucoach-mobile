import {View} from 'react-native';
import CoverArtwork from '../covers/CoverArtwork';
import {programCoverPreset} from '../../utils/programCovers';

export default function ProgramCover({cover,entry,fallback='strength',height=140,width='100%',radius=12}){
 const preset=programCoverPreset(cover,fallback);
 return <View style={{width,height,borderRadius:radius,overflow:'hidden',backgroundColor:preset.background}}>
  <CoverArtwork entry={entry} legacy={cover} fallback={fallback} iconSize={Math.min(62,height*0.48)} decorationSize={height}/>
 </View>;
}
