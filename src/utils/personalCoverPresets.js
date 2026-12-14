import {PROGRAM_COVER_PRESETS} from './programCovers';

import {ROUTINE_PHOTOS} from './editorialPhotos';
export {ROUTINE_PHOTOS};
const categoryPresets=[
 {id:'routine-mobility',label:'Mobilité',source:ROUTINE_PHOTOS.MOBILITY},
 {id:'routine-core',label:'Gainage',source:ROUTINE_PHOTOS.CORE},
 {id:'routine-physio',label:'Kiné',source:ROUTINE_PHOTOS.PHYSIO},
 {id:'routine-conditioning',label:'Conditioning',source:ROUTINE_PHOTOS.CONDITIONING},
];
export const PERSONAL_COVER_PRESETS=[...categoryPresets,...PROGRAM_COVER_PRESETS];
export const personalCoverPreset=id=>PERSONAL_COVER_PRESETS.find(p=>p.id===id);
