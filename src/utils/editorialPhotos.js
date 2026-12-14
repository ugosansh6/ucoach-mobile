// Photo assignments from the 14 Dec 2026 audit. Main Dashboard hero assets are intentionally excluded.
// Generic editorial cards rotate by local day; category and personal content defaults are stable.
const photo = {
  routineLight: [
    require('../../assets/branding/fond banc home routine.jpg'),
    require('../../assets/branding/mobilité home.jpg'),
    require('../../assets/branding/mobilté home.jpg'),
    require('../../assets/branding/fond blanc home routine.jpg'),
    require('../../assets/branding/homme fond blanc routine.jpg'),
  ],
  routineDark: [
    require('../../assets/branding/fond noir routine.jpg'),
    require('../../assets/branding/sushil-ghimire-DC5akQJyH4I-unsplash.jpg'),
  ],
  modelLight: [
    require('../../assets/branding/greg-rosenke-0zkJ1EsH9dY-unsplash.jpg'),
    require('../../assets/composer-environments/pexels-mart-production-8033019.jpg'),
    require('../../assets/branding/halteres fond blanc.jpeg'),
  ],
  modelDark: [
    require('../../assets/branding/dumbell 2 fonds.jpg'),
    require('../../assets/branding/ambitious-studio-rick-barrett-t9bG_FOXqMA-unsplash.jpg'),
    require('../../assets/branding/pedro-araujo-PDjYClxmnyk-unsplash.jpg'),
  ],
  programsLight: [require('../../assets/branding/plan seance entrainement.jpg')],
  programsDark: [require('../../assets/branding/paln entraintement modele.jpg')],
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
  MOBILITY: require('../../assets/branding/mobilité home.jpg'),
});
const ROUTINE_DARK = Object.freeze({
  ...ROUTINE_PHOTOS,
  CORE: require('../../assets/composer-environments/abdo.jpg'),
  CONDITIONING: require('../../assets/branding/fond noir routine.jpg'),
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
      ? require('../../assets/branding/edgar-chaparro-sHfo3WOgGTU-unsplash.jpg')
      : require('../../assets/branding/taylor-blackler-W_KdbFyuYX8-unsplash.jpg');
    case 'outdoor': return ENVIRONMENT_PHOTOS.OUTDOOR;
    case 'conditioning': return ROUTINE_PHOTOS.CONDITIONING;
    case 'mobility': return ROUTINE_PHOTOS.MOBILITY;
    case 'strength':
    default: return isDark ? photo.modelDark[0] : photo.modelLight[0];
  }
}
// Reserved for the future Progression banner / completion visual; landscape framing must be validated.
export const SUCCESS_PHOTOS = Object.freeze({
  light: require('../../assets/branding/Triomphe après l’entraînement au gymnase.png'),
  dark: require('../../assets/branding/Triomphe au cœur du CrossFit.png'),
  gym: require('../../assets/branding/reussite.jpg'),
  outdoor: require('../../assets/branding/reussite outdoor.jpg'),
});
