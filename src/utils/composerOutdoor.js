import { OUTDOOR_PLACES } from '../constants/outdoorContext';

export const COMPOSER_OUTDOOR_VERSION = 'COMPOSER_OUTDOOR_V1';
export const OUTDOOR_RUNNING_EXERCISE_IDS = ['EX312', 'EX313', 'EX512'];

export function composerOutdoorContext(preparation = {}, saved = {}) {
  const placeCode = preparation.outdoorPlaceCode ?? saved?.place_code ?? null;
  const place = OUTDOOR_PLACES.find((item) => item.code === placeCode);
  const savedSurface = placeCode === saved?.place_code ? saved.surface_code : null;
  const calibrationOpportunity = preparation.calibrationOpportunity ?? saved?.calibration_opportunity;
  return {
    place_code: placeCode,
    surface_code: place?.surface ?? preparation.surfaceCode ?? savedSurface ?? null,
    running_allowed: (preparation.runningAllowed ?? saved?.running_allowed) !== false,
    reliable_distance: preparation.reliableDistance ?? saved?.reliable_distance ?? false,
    ...(calibrationOpportunity != null ? { calibration_opportunity: calibrationOpportunity } : {}),
  };
}

export function composerUsesOutdoorEngine(draft) {
  return draft?.environment_code === 'OUTDOOR' && draft?.outdoor_engine_version === COMPOSER_OUTDOOR_VERSION;
}
