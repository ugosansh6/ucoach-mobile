import { Redirect, useLocalSearchParams } from 'expo-router';
export default function ProgramsAlias(){
  const params=useLocalSearchParams();
  return <Redirect href={{pathname:'/(tabs)/planning',params:{...params,trainingSection:'programmes'}}}/>;
}
