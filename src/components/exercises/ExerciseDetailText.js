import { Text, View } from 'react-native';
import { parseExerciseDetailText } from '../../utils/exerciseDetailText';

// Shared hanging indent, with separate markers rather than numbered text blocks.
export default function ExerciseDetailText({value,style,markerStyle,premiumSteps=false}){
  const rows=parseExerciseDetailText(value);
  if(!rows.length)return null;
  if(rows.length===1&&!rows[0].marker)return <Text style={style}>{rows[0].text}</Text>;
  return <View style={{gap:premiumSteps?12:6}}>
    {rows.map((row,index)=>row.marker
      ? <View key={index} style={{flexDirection:'row',alignItems:'flex-start',gap:premiumSteps?12:8}}>
          <Text style={[style,{minWidth:18,fontWeight:'600'},markerStyle]}>{premiumSteps&&/^\d+\.$/.test(row.marker)?row.marker.slice(0,-1).padStart(2,'0'):row.marker}</Text>
          <Text style={[style,{flex:1,minWidth:0}]}>{row.text}</Text>
        </View>
      : <Text key={index} style={style}>{row.text}</Text>)}
  </View>;
}
