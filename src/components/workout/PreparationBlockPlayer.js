import ComposerSkillPlayer from './ComposerSkillPlayer';
import { useWorkout } from '../../contexts/WorkoutContext';

export default function PreparationBlockPlayer({ blockType, ...props }) {
  const { workout, updateWorkout } = useWorkout();
  const runtimeKey = blockType === 'unlock' ? 'unlockRuntime' : 'warmupRuntime';
  const runtime = workout[runtimeKey];
  return (
    <ComposerSkillPlayer
      {...props}
      blockType={blockType}
      runtime={runtime?.sessionId === workout.sessionId ? runtime : null}
      onRuntimeChange={(next) => updateWorkout({ [runtimeKey]: { ...next, sessionId: workout.sessionId } })}
    />
  );
}
