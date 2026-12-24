import { useEffect, useState } from 'react';
import { AccessibilityInfo } from 'react-native';

export default function useReducedMotion(enabled = true) {
  const [reduced, setReduced] = useState(true);

  useEffect(() => {
    if (!enabled) return;
    let active = true;
    let changed = false;
    const subscription = AccessibilityInfo.addEventListener('reduceMotionChanged', (value) => {
      changed = true;
      setReduced(value);
    });
    AccessibilityInfo.isReduceMotionEnabled().then((value) => {
      if (active && !changed) setReduced(value);
    }).catch(() => {});
    return () => {
      active = false;
      subscription?.remove();
    };
  }, [enabled]);

  return reduced;
}
