// Photo assignments from the 14 Dec 2026 audit. Main Dashboard hero assets are intentionally excluded.
// Generic editorial cards rotate by local day; category and personal content defaults are stable.
const photo = {
  routineLight: [
    require('../../assets/editorial-photos/fond-banc-home-routine-ecbdadd0.webp'),
    require('../../assets/editorial-photos/mobilite-home-1844073c.webp'),
    require('../../assets/editorial-photos/mobilte-home-65d06177.webp'),
    require('../../assets/editorial-photos/fond-blanc-home-routine-249f2284.webp'),
    require('../../assets/editorial-photos/homme-fond-blanc-routine-8840aadc.webp'),
  ],
  routineDark: [
    require('../../assets/editorial-photos/fond-noir-routine-c2d23557.webp'),
    require('../../assets/editorial-photos/sushil-ghimire-dc5akqjyh4i-unsplash-699edfdd.webp'),
  ],
  modelLight: [
    require('../../assets/editorial-photos/greg-rosenke-0zkj1esh9dy-unsplash-2c324bd0.webp'),
    require('../../assets/editorial-photos/pexels-mart-production-8033019-5b8be652.webp'),
    require('../../assets/editorial-photos/halteres-fond-blanc-63e2364d.webp'),
  ],
  modelDark: [
    require('../../assets/editorial-photos/dumbell-2-fonds-bd1cb0d4.webp'),
    require('../../assets/editorial-photos/ambitious-studio-rick-barrett-t9bg-foxqma-unsplash-1209e972.webp'),
    require('../../assets/editorial-photos/pedro-araujo-pdjyclxmnyk-unsplash-602297b3.webp'),
  ],
  programsLight: [require('../../assets/editorial-photos/plan-seance-entrainement-228e0853.webp')],
  programsDark: [require('../../assets/editorial-photos/paln-entraintement-modele-beb14060.webp')],
};
export const ROUTINE_PHOTOS = Object.freeze({
  MOBILITY: require('../../assets/routine-categories/mobility.webp'),
  CORE: require('../../assets/routine-categories/core.webp'),
  PHYSIO: require('../../assets/routine-categories/physio.webp'),
  CONDITIONING: require('../../assets/routine-categories/conditioning.webp'),
});
// Existing, small descriptive images are deliberately used for the location selector and session cards.
export const ENVIRONMENT_PHOTOS = Object.freeze({
  HOME: require('../../assets/composer-environments/home.webp'),
  BOX: require('../../assets/composer-environments/box.webp'),
  GYM: require('../../assets/composer-environments/gym.webp'),
  OUTDOOR: require('../../assets/composer-environments/outdoor.webp'),
});
export const EQUIPMENT_PHOTO = require('../../assets/composer-environments/equipment.webp');
const ROUTINE_LIGHT = Object.freeze({
  ...ROUTINE_PHOTOS,
  MOBILITY: require('../../assets/editorial-photos/mobilite-home-1844073c.webp'),
});
const ROUTINE_DARK = Object.freeze({
  ...ROUTINE_PHOTOS,
  CORE: require('../../assets/editorial-photos/abdo-844070e1.webp'),
  CONDITIONING: require('../../assets/editorial-photos/fond-noir-routine-c2d23557.webp'),
});
export function routinePhotos(isDark) {
  return isDark ? ROUTINE_DARK : ROUTINE_LIGHT;
}
export function routinePhoto(category,isDark) {
  return routinePhotos(isDark)[category] ?? EQUIPMENT_PHOTO;
}
export function environmentPhoto(code) {
  const key = String(code ?? '').toUpperCase();
  return ENVIRONMENT_PHOTOS[key] ?? EQUIPMENT_PHOTO;
}
function localDayOrdinal(date) {
  return Math.floor(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 86400000);
}
export function dashboardCardPhoto(slot, isDark, date = new Date()) {
  const pool = photo[slot + (isDark ? 'Dark' : 'Light')];
  if (!pool?.length) return EQUIPMENT_PHOTO;
  const offset = { routine: 0, model: 1, programs: 2 }[slot] ?? 0;
  return pool[((localDayOrdinal(date) + offset) % pool.length + pool.length) % pool.length];
}
// Only defaults; explicit personal photo/preset always wins in CoverArtwork.
export function programDefaultPhoto(kind, isDark) {
  switch (kind) {
    case 'bodyweight': return isDark
      ? require('../../assets/editorial-photos/edgar-chaparro-shfo3woggtu-unsplash-afeb71db.webp')
      : require('../../assets/editorial-photos/taylor-blackler-w-kdbfyuyx8-unsplash-61fb28f5.webp');
    case 'outdoor': return ENVIRONMENT_PHOTOS.OUTDOOR;
    case 'conditioning': return ROUTINE_PHOTOS.CONDITIONING;
    case 'mobility': return ROUTINE_PHOTOS.MOBILITY;
    case 'strength':
    default: return isDark ? photo.modelDark[0] : photo.modelLight[0];
  }
}
// Reserved for the future Progression banner / completion visual; landscape framing must be validated.
export const SUCCESS_PHOTOS = Object.freeze({
  light: require('../../assets/editorial-photos/triomphe-apres-lentrainement-au-gymnase-8116937c.webp'),
  dark: require('../../assets/editorial-photos/triomphe-au-cur-du-crossfit-66e40154.webp'),
  gym: require('../../assets/editorial-photos/reussite-1ce14dc8.webp'),
  outdoor: require('../../assets/editorial-photos/reussite-outdoor-43b77b23.webp'),
});
