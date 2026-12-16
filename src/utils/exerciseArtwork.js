import catalogueV23 from '../constants/exerciseCatalogueV23.json';

// Open Exercise Illustrations, CC0 1.0; audited candidates only (#48).
// Pinned source: 2786aefa4b36a08faeca8114e0d1eb0af3ef6732. These are static positions, not animations.
// A = candidate for DEV visual review, not a coach-certified movement.
const SOURCE = 'https://raw.githubusercontent.com/hitmanrepo/open-exercise-illustrations/2786aefa4b36a08faeca8114e0d1eb0af3ef6732/';
export const EXERCISE_ARTWORK = Object.freeze({
  "EX_C03": "images/superman/end.webp",
  "EX001": "images/wall-push-up/end.webp",
  "EX003": "images/incline-push-up/end.webp",
  "EX006": "images/knee-push-up/end.webp",
  "EX009": "images/push-up/end.webp",
  "EX013": "images/diamond-push-up/end.webp",
  "EX016": "images/archer-push-up/end.webp",
  "EX020": "images/pike-push-up/end.webp",
  "EX024": "images/bench-dip/end.webp",
  "EX027": "images/wall-handstand-hold/hold.webp",
  "EX030": "images/box-squat/end.webp",
  "EX033": "images/bodyweight-squat/end.webp",
  "EX037": "images/goblet-squat/end.webp",
  "EX044": "images/pistol-squat/end.webp",
  "EX045": "images/cossack-squat/end.webp",
  "EX051": "images/reverse-lunge/end.webp",
  "EX062": "images/suspension-row/end.webp",
  "EX065": "images/scap-pulls/end.webp",
  "EX070": "images/negative-pull-up/end.webp",
  "EX071": "images/pull-up/end.webp",
  "EX075": "images/chin-up/end.webp",
  "EX081": "images/dead-bug/end.webp",
  "EX084": "images/seated-knee-tuck/end.webp",
  "EX087": "images/hollow-body-hold/hold.webp",
  "EX089": "images/hollow-body-rock/end.webp",
  "EX090": "images/v-up/end.webp",
  "EX093": "images/knee-plank/hold.webp",
  "EX095": "images/plank/hold.webp",
  "EX097": "images/plank-up-down/end.webp",
  "EX098": "images/side-plank/hold.webp",
  "EX101": "images/bird-dog/end.webp",
  "EX104": "images/glute-bridge/end.webp",
  "EX107": "images/dumbbell-hip-thrust/end.webp",
  "EX110": "images/kettlebell-swing/end.webp",
  "EX115": "images/dumbbell-romanian-deadlift/end.webp",
  "EX118": "images/dumbbell-shoulder-press/end.webp",
  "EX121": "images/dumbbell-push-press/end.webp",
  "EX127": "images/kettlebell-snatch/end.webp",
  "EX128": "images/kettlebell-clean/end.webp",
  "EX130": "images/dumbbell-thruster/end.webp",
  "EX131": "images/dumbbell-row/end.webp",
  "EX134": "images/renegade-row/end.webp",
  "EX135": "images/band-pull-apart/end.webp",
  "EX138": "images/band-overhead-press/end.webp",
  "EX141": "images/band-pallof-press/end.webp",
  "EX146": "images/burpees/end.webp",
  "EX148": "images/jumping-jacks/end.webp",
  "EX149": "images/mountain-climbers/end.webp",
  "EX150": "images/high-knees/end.webp",
  "EX151": "images/skater-jump/end.webp",
  "EX152": "images/box-jump/end.webp",
  "EX153": "images/step-ups/end.webp",
  "EX155": "images/broad-jump/end.webp",
  "EX156": "images/jump-rope/end.webp",
  "EX158": "images/cat-cow/end.webp",
  "EX159": "images/downward-dog/hold.webp",
  "EX163": "images/pigeon-stretch/hold.webp",
  "EX203": "images/handstand-push-up/end.webp",
  "EX301": "images/farmers-walk/end.webp",
  "EX302": "images/suitcase-carry/end.webp",
  "EX304": "images/overhead-carry/end.webp",
  "EX306": "images/medicine-ball-slam/end.webp",
  "EX307": "images/dumbbell-floor-press/end.webp",
  "EX308": "images/dumbbell-chest-press/end.webp",
  "EX309": "images/dumbbell-deadlift/end.webp",
  "EX310": "images/kettlebell-deadlift/end.webp",
  "EX311": "images/bear-crawl/end.webp",
  "EX315": "images/plank-shoulder-tap/end.webp",
  "EX316": "images/bicycle-crunch/end.webp",
  "EX317": "images/reverse-crunch/end.webp",
  "EX318": "images/flutter-kicks/end.webp",
  "EX319": "images/heel-taps/end.webp",
  "EX321": "images/band-row/end.webp",
  "EX323": "images/ankle-rocks/end.webp",
  "EX401": "images/bodyweight-good-mornings/end.webp",
  "EX402": "images/single-leg-glute-bridge/end.webp",
  "EX403": "images/hamstring-walkout/end.webp",
  "EX404": "images/glute-bridge-march/end.webp",
  "EX405": "images/single-leg-romanian-deadlift/end.webp",
  "EX406": "images/reverse-snow-angels/end.webp",
  "EX407": "images/prone-w-raise/end.webp",
  "EX409": "images/rear-delt-fly/end.webp",
  "EX411": "images/scap-pulls/end.webp",
  "EX412": "images/pull-up/end.webp",
  "EX413": "images/superman-pulldown/end.webp",
  "EX414": "images/russian-twists/end.webp",
  "EX418": "images/standing-knee-drive/end.webp",
  "EX419": "images/jump-squat/end.webp",
  "EX420": "images/suspension-hamstring-curl/end.webp",
  "EX421": "images/ankle-rocks/end.webp",
  "EX423": "images/adductor-rock-backs/end.webp",
  "EX427": "images/squat-to-stand/end.webp",
  "EX430": "images/glute-bridge/end.webp",
  "EX431": "images/clamshells/end.webp",
  "EX432": "images/band-lateral-walk/end.webp",
  "EX434": "images/bird-dog/end.webp",
  "EX438": "images/band-external-rotation/end.webp",
  "EX440": "images/prone-y-raise/end.webp",
  "EX441": "images/wall-slides/end.webp",
  "EX442": "images/marching-in-place/end.webp",
  "EX443": "images/step-jack/end.webp",
  "EX444": "images/arm-circles/end.webp",
  "EX450": "images/pike-push-up/start.webp",
  "EX458": "images/handstand-push-up/end.webp",
  "EX470": "images/dips/start.webp",
  "EX471": "images/dips/end.webp",
  "EX472": "images/dips/end.webp",
  "EX475": "images/l-sit/hold.webp",
  "EX479": "images/pistol-squat/end.webp",
  "EX482": "images/hanging-knee-raise/end.webp",
  "EX483": "images/hanging-leg-raise/end.webp",
  "EX485": "images/toes-to-bar/end.webp",
  "EX487": "images/deadlift/end.webp",
  "EX488": "images/romanian-deadlift/end.webp",
  "EX489": "images/front-squat/end.webp",
  "EX490": "images/push-press/end.webp",
  "EX491": "images/push-jerk/end.webp",
  "EX492": "images/thruster/end.webp",
  "EX494": "images/power-clean/end.webp",
  "EX499": "images/snatch/end.webp",
  "EX501": "images/rowing-machine/end.webp",
  "EX502": "images/stationary-bike/hold.webp",
  "EX503": "images/air-bike/hold.webp",
  "EX506": "images/ski-machine/end.webp",
  "EX512": "images/treadmill-run/hold.webp",
  "EX513": "images/seated-cable-row/end.webp",
  "EX514": "images/lat-pulldown/end.webp",
  "EX515": "images/standing-cable-chest-press/end.webp",
  "EX517": "images/step-ups/end.webp",
  "EX518": "images/step-ups/end.webp",
  "EX520": "images/foam-rolling-quads/hold.webp",
  "EX522": "images/medicine-ball-slam/end.webp",
  "EX523": "images/sit-up/end.webp",
  "EX524": "images/crunches/end.webp",
  "EX525": "images/leg-raises/end.webp",
  "EX526": "images/toe-touches/end.webp",
  "EX527": "images/cable-crunch/end.webp",
  "EX528": "images/ab-wheel-rollout/end.webp",
  "EX530": "images/back-extensions/end.webp",
  "EX531": "images/squat/end.webp",
  "EX532": "images/overhead-press/end.webp",
  "EX533": "images/bent-over-row/end.webp",
  "EX534": "images/hip-thrusts/end.webp",
  "EX535": "images/overhead-squat/end.webp",
  "EX540": "images/kettlebell-goblet-squat/end.webp",
  "EX541": "images/bulgarian-split-squat/end.webp",
  "EX544": "images/muscle-up/end.webp",
  "EX562": "images/turkish-get-up/mid.webp",
  "EX563": "images/turkish-get-up/end.webp",
  "EX582": "images/band-lat-pulldown/end.webp",
  "EX585": "images/dead-hang/hold.webp",
  "EX586": "images/alternating-dumbbell-curl/end.webp",
  "EXW002": "images/squat-thrust/end.webp",
  "EXW007": "images/jump-rope/end.webp",
  "EXW008": "images/step-ups/end.webp",
  "EXW010": "images/prone-t-raise/end.webp",
  "EXW017": "images/bodyweight-good-mornings/end.webp",
  "EXW020": "images/lateral-lunge/end.webp",
  "EXW021": "images/bodyweight-squat/end.webp",
  "EXW025": "images/marching-in-place/end.webp",
  "EXW029": "images/wall-push-up/end.webp",
  "EXW031": "images/cossack-squat/end.webp",
  "GYM001": "images/bench-press/end.webp",
  "GYM002": "images/incline-dumbbell-press/end.webp",
  "GYM003": "images/chest-press-machine/end.webp",
  "GYM005": "images/machine-row/end.webp",
  "GYM006": "images/lat-pulldown/end.webp",
  "GYM007": "images/shoulder-press-machine/end.webp",
  "GYM008": "images/biceps-curl/end.webp",
  "GYM009": "images/barbell-curl/end.webp",
  "GYM010": "images/cable-curl/end.webp",
  "GYM011": "images/tricep-pushdowns/end.webp",
  "GYM012": "images/leg-press/end.webp",
  "GYM013": "images/leg-extension/end.webp",
  "GYM016": "images/hip-thrust-machine/end.webp",
  "GYM017": "images/hack-squat/end.webp",
  "GYM018": "images/pec-deck/end.webp",
  "GYM019": "images/lateral-raises/end.webp",
  "GYM020": "images/face-pulls/end.webp",
  "GYM021": "images/hammer-curls/end.webp",
  "GYM023": "images/cable-overhead-triceps-extension/end.webp",
  "GYM024": "images/hip-abduction-machine/end.webp",
  "GYM025": "images/hip-adduction-machine/end.webp",
  "GYM026": "images/smith-machine-squat/end.webp",
  "GYM027": "images/smith-machine-bench-press/end.webp",
  "GYM028": "images/smith-machine-romanian-deadlift/end.webp",
  "RTN_ANKLE_CARS": "images/ankle-circles/end.webp",
  "RTN_BEAR_PLANK_HOLD": "images/bear-plank/hold.webp",
  "RTN_BENT_KNEE_SIDE_PLANK": "images/knee-side-plank/hold.webp",
  "RTN_BUTT_KICKS": "images/butt-kicks/end.webp",
  "RTN_BUTTERFLY_STRETCH": "images/butterfly-stretch/hold.webp",
  "RTN_CHILDS_POSE": "images/childs-pose/hold.webp",
  "RTN_CROSS_BODY_SHOULDER_STRETCH": "images/cross-body-shoulder-stretch/hold.webp",
  "RTN_DOORWAY_CHEST_STRETCH": "images/doorway-chest-stretch/hold.webp",
  "RTN_FOREARM_PLANK": "images/plank/hold.webp",
  "RTN_HALF_KNEELING_HIP_FLEXOR": "images/kneeling-hip-flexor-stretch/hold.webp",
  "RTN_HIGH_PLANK": "images/push-up/start.webp",
  "RTN_JUMPING_LUNGES": "images/jump-lunge/end.webp",
  "RTN_OVERHEAD_TRICEPS_STRETCH": "images/overhead-triceps-stretch/hold.webp",
  "RTN_REVERSE_PLANK": "images/reverse-plank/hold.webp",
  "RTN_SEATED_KNEE_EXTENSION": "images/seated-knee-extension/end.webp",
  "RTN_SHADOW_BOXING": "images/shadow-boxing/end.webp",
  "RTN_SIDE_LYING_HIP_ABDUCTION": "images/side-lying-leg-raise/end.webp",
  "RTN_SIDE_PLANK_HIP_LIFT": "images/side-plank-hip-dip/end.webp",
  "RTN_STANDING_CALF_STRETCH": "images/wall-calf-stretch/hold.webp",
  "RTN_STANDING_QUAD_STRETCH": "images/standing-quad-stretch/hold.webp",
  "RTN_STRAIGHT_LEG_SIDE_PLANK": "images/side-plank/hold.webp",
  "RTN_SUPINE_FIGURE_FOUR": "images/figure-four-stretch/hold.webp",
  "RTN_WRIST_EXTENSOR_STRETCH": "images/wrist-extensor-stretch/hold.webp",
  "RTN_WRIST_FLEXOR_STRETCH": "images/wrist-flexor-stretch/hold.webp"
});
// Original UGEROD artwork, approved by the Product Owner (#48).
// Pin the asset commit so later file moves cannot change existing illustrations.
const UGEROD_SOURCE = 'https://raw.githubusercontent.com/ugosansh6/ucoach-mobile/aa06e4cb048de840d11c67f0079907a50683208b/';
export const UGEROD_FEMALE_ARTWORK = Object.freeze({
  "EX091": [
    {
      "key": "hold",
      "path": "assets/exercices/EX091/EX091_hold.webp"
    }
  ],
  "EX111": [
    {
      "key": "start",
      "path": "assets/exercices/EX111 American KB Swing/EX111_start.webp"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX111 American KB Swing/EX111_end.webp"
    }
  ],
  "EX112": [
    {
      "key": "start",
      "path": "assets/exercices/EX112 Good Morning Band/EX112_start.webp"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX112 Good Morning Band/EX112_end.webp"
    }
  ],
  "EX164": [
    {
      "key": "hold",
      "path": "assets/exercices/EX164/EX164_hold.webp"
    }
  ],
  "EX201": [
    {
      "key": "representative",
      "path": "assets/exercices/EX201/EX201_representative.webp"
    }
  ],
  "EX303": [
    {
      "key": "representative",
      "path": "assets/exercices/EX303/EX303_representative.webp"
    }
  ],
  "EX312": [
    {
      "key": "representative",
      "path": "assets/exercices/EX312/EX312_representative.webp"
    }
  ],
  "EX313": [
    {
      "key": "representative",
      "path": "assets/exercices/EX313/EX313_representative.webp"
    }
  ],
  "EX314": [
    {
      "key": "representative",
      "path": "assets/exercices/EX314/EX314_representative.webp"
    }
  ],
  "EX422": [
    {
      "key": "start",
      "path": "assets/exercices/EX422/EX422start.png"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX422/EX422end.png"
    }
  ],
  "EX429": [
    {
      "key": "start",
      "path": "assets/exercices/EX429 Bascule de hanches au mur/EX429_start.webp"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX429 Bascule de hanches au mur/EX429_end.webp"
    }
  ],
  "EX451": [
    {
      "key": "hold",
      "path": "assets/exercices/EX451/EX451_hold.webp"
    }
  ],
  "EX473": [
    {
      "key": "hold",
      "path": "assets/exercices/EX473/EX473_hold.webp"
    }
  ],
  "EX474": [
    {
      "key": "hold",
      "path": "assets/exercices/EX474/EX474_hold.webp"
    }
  ],
  "EX480": [
    {
      "key": "hold",
      "path": "assets/exercices/EX480/EX480.jpg"
    }
  ],
  "EX481": [
    {
      "key": "hold",
      "path": "assets/exercices/EX481/EX481_hold.webp"
    }
  ],
  "EX505": [
    {
      "key": "hold",
      "path": "assets/exercices/EX505/EX505_hold.webp"
    }
  ],
  "EX507": [
    {
      "key": "representative",
      "path": "assets/exercices/EX507 Sled Push/EX507_representative.webp"
    }
  ],
  "EX508": [
    {
      "key": "representative",
      "path": "assets/exercices/EX508 Backward Sled Drag/EX508_representative.webp"
    }
  ],
  "EX509": [
    {
      "key": "representative",
      "path": "assets/exercices/EX509 Sandbag Bear Hug Carry/EX509_representative.webp"
    }
  ],
  "EX511": [
    {
      "key": "representative",
      "path": "assets/exercices/EX511 Battle Rope Alternating Waves/EX511_representative.webp"
    }
  ],
  "EX516": [
    {
      "key": "representative",
      "path": "assets/exercices/EX516 Marche lestée/EX516_representative.webp"
    }
  ],
  "EX519": [
    {
      "key": "representative",
      "path": "assets/exercices/EX519 Foam Roll mollets/EX519_representative.webp"
    }
  ],
  "EX551": [
    {
      "key": "hold",
      "path": "assets/exercices/EX551/EX551_hold.webp"
    }
  ],
  "EX559": [
    {
      "key": "start",
      "path": "assets/exercices/EX559 KB High Pull/EX559_start.webp"
    },
    {
      "key": "mid",
      "path": "assets/exercices/EX559 KB High Pull/EX559_mid.webp"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX559 KB High Pull/EX559_end.webp"
    }
  ],
  "EX564": [
    {
      "key": "hold",
      "path": "assets/exercices/EX564/EX564_hold.webp"
    }
  ],
  "EX565": [
    {
      "key": "hold",
      "path": "assets/exercices/EX565/EX565_hold.webp"
    }
  ],
  "EX566": [
    {
      "key": "hold",
      "path": "assets/exercices/EX566/EX566_hold.webp"
    }
  ],
  "EX567": [
    {
      "key": "hold",
      "path": "assets/exercices/EX567/EX567_hold.webp"
    }
  ],
  "EX568": [
    {
      "key": "hold",
      "path": "assets/exercices/EX568/EX568_hold.webp"
    }
  ],
  "EX569": [
    {
      "key": "hold",
      "path": "assets/exercices/EX569/EX569_hold.webp"
    }
  ],
  "EX570": [
    {
      "key": "hold",
      "path": "assets/exercices/EX570/EX570_hold.webp"
    }
  ],
  "EX571": [
    {
      "key": "hold",
      "path": "assets/exercices/EX571/EX571_hold.webp"
    }
  ],
  "EX572": [
    {
      "key": "hold",
      "path": "assets/exercices/EX572/EX572_hold.webp"
    }
  ],
  "EX574": [
    {
      "key": "representative",
      "path": "assets/exercices/EX574 Sled Pull/EX574_representative.webp"
    }
  ],
  "EX576": [
    {
      "key": "representative",
      "path": "assets/exercices/EX576 Farmer Carry kettlebells/EX576_representative.webp"
    }
  ],
  "EX578": [
    {
      "key": "start",
      "path": "assets/exercices/EX578 DB Swing/EX578_start.webp"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX578 DB Swing/EX578_end.webp"
    }
  ],
  "EX584": [
    {
      "key": "hold",
      "path": "assets/exercices/EX584/EX584_hold.webp"
    }
  ],
  "EX_L02": [
    {
      "key": "start",
      "path": "assets/exercices/EX_L02 Single Leg Romanian Deadlift au poids du corps/EX_L02_start.webp"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX_L02 Single Leg Romanian Deadlift au poids du corps/EX_L02_end.webp"
    }
  ],
  "GYM014": [
    {
      "key": "start",
      "path": "assets/exercices/GYM014 Machine Leg Curl/GYM014_start.webp"
    },
    {
      "key": "end",
      "path": "assets/exercices/GYM014 Machine Leg Curl/GYM014_end.webp"
    }
  ],
  "RTN_BRISK_WALKING": [
    {
      "key": "representative",
      "path": "assets/exercices/RTN_BRISK_WALKING Marche rapide/RTN_BRISK_WALKING_representative.webp"
    }
  ],
  "RTN_COPENHAGEN_SHORT": [
    {
      "key": "hold",
      "path": "assets/exercices/RTN_COPENHAGEN_SHORT Gainage Copenhagen, genou sur banc/RTN_COPENHAGEN_SHORT_hold.webp"
    }
  ],
  "RTN_LONG_LEVER_PLANK": [
    {
      "key": "hold",
      "path": "assets/exercices/RTN_LONG_LEVER_PLANK Planche à levier long/RTN_LONG_LEVER_PLANK_hold.webp"
    }
  ],
  "RTN_QUAD_SET": [
    {
      "key": "hold",
      "path": "assets/exercices/RTN_QUAD_SET Contraction statique du quadriceps/RTN_QUAD_SET_hold.webp"
    }
  ],
  "RTN_SOLEUS_STRETCH": [
    {
      "key": "hold",
      "path": "assets/exercices/RTN_SOLEUS_STRETCH Étirement du soléaire, genou fléchi/RTN_SOLEUS_STRETCH_hold.webp"
    }
  ],
  "RTN_SPHINX_STRETCH": [
    {
      "key": "hold",
      "path": "assets/exercices/RTN_SPHINX_STRETCH Position du sphinx/RTN_SPHINX_STRETCH_hold.webp"
    }
  ],
  "RTN_SUPINE_HAMSTRING_STRETCH": [
    {
      "key": "hold",
      "path": "assets/exercices/RTN_SUPINE_HAMSTRING_STRETCH Étirement des ischio-jambiers allongé/RTN_SUPINE_HAMSTRING_STRETCH_hold.webp"
    }
  ],
  "RTN_SUPPORTED_SINGLE_LEG_BALANCE": [
    {
      "key": "hold",
      "path": "assets/exercices/RTN_SUPPORTED_SINGLE_LEG_BALANCE Équilibre sur une jambe avec appui/RTN_SUPPORTED_SINGLE_LEG_BALANCE_hold.webp"
    }
  ],
  "EX427": [
    {
      "key": "start",
      "path": "assets/exercices/EX427 Squat to Stand/EX427_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX427 Squat to Stand/EX427_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "EX428": [
    {
      "key": "start",
      "path": "assets/exercices/EX428 Assisted Lateral Squat Shift/EX428_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX428 Assisted Lateral Squat Shift/EX428_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "EX432": [
    {
      "key": "start",
      "path": "assets/exercices/EX432 Mini-Band Lateral Walk/EX432_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX432 Mini-Band Lateral Walk/EX432_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "EX478": [
    {
      "key": "start",
      "path": "assets/exercices/EX478 Pistol Squat assisté support/EX478_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX478 Pistol Squat assisté support/EX478_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "EX479": [
    {
      "key": "start",
      "path": "assets/exercices/EX479 Pistol Squat négatif contrôlé/EX479_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX479 Pistol Squat négatif contrôlé/EX479_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "EX510": [
    {
      "key": "start",
      "path": "assets/exercices/EX510 Sandbag Front Squat/EX510_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX510 Sandbag Front Squat/EX510_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "EX518": [
    {
      "key": "start",
      "path": "assets/exercices/EX518 Step-up sur marche — préparation/EX518_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX518 Step-up sur marche — préparation/EX518_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "EX541": [
    {
      "key": "start",
      "path": "assets/exercices/EX541 Bulgarian Split Squat haltères/EX541_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX541 Bulgarian Split Squat haltères/EX541_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "EX573": [
    {
      "key": "start",
      "path": "assets/exercices/EX573 Pistol Squat to Box/EX573_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX573 Pistol Squat to Box/EX573_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "EX577": [
    {
      "key": "start",
      "path": "assets/exercices/EX577 Sandbag Walking Lunge/EX577_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/EX577 Sandbag Walking Lunge/EX577_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "GYM017": [
    {
      "key": "start",
      "path": "assets/exercices/GYM017 Machine Hack Squat/GYM017_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/GYM017 Machine Hack Squat/GYM017_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "GYM024": [
    {
      "key": "start",
      "path": "assets/exercices/GYM024 Machine Hip Abduction/GYM024_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/GYM024 Machine Hip Abduction/GYM024_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "GYM025": [
    {
      "key": "start",
      "path": "assets/exercices/GYM025 Machine Hip Adduction/GYM025_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/GYM025 Machine Hip Adduction/GYM025_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ],
  "GYM026": [
    {
      "key": "start",
      "path": "assets/exercices/GYM026 Smith Machine Squat/GYM026_start.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    },
    {
      "key": "end",
      "path": "assets/exercices/GYM026 Smith Machine Squat/GYM026_end.webp",
      "revision": "47f1f3319213febcc62c20adca28465d91a59816"
    }
  ]
});
const ugerodUri = ({path,revision}) => (revision ? `https://raw.githubusercontent.com/ugosansh6/ucoach-mobile/${revision}/` : UGEROD_SOURCE) + path.split('/').map(encodeURIComponent).join('/');
function ugerodFrames(id) {
  return typeof id==='string' && Object.hasOwn(UGEROD_FEMALE_ARTWORK,id) ? UGEROD_FEMALE_ARTWORK[id] : null;
}

// User-approved motion demos (16 Dec 2026, #48). Pin unchanged animated bytes.
const ANIMATION_REVISION = '29a1dc8be4b469a86e38c4b1db93e55a273e6edc';
export const UGEROD_ANIMATED_ARTWORK = Object.freeze({
  "EXW014": {
    "path": "assets/exercices/EXW014/EXW014_animation.webp",
    "poster": "assets/exercices/EXW014/EXW014_poster.webp"
  },
  "EX529": {
    "path": "assets/exercices/EX529/EX529_animation.webp",
    "poster": "assets/exercices/EX529/EX529_poster.webp"
  },
  "EX145": {
    "path": "assets/exercices/EX145/EX145_animation.webp",
    "poster": "assets/exercices/EX145/EX145_poster.webp"
  },
  "EX322": {
    "path": "assets/exercices/EX322/EX322_animation.webp",
    "poster": "assets/exercices/EX322/EX322_poster.webp"
  },
  "EX111": {
    "path": "assets/exercices/EX111 American KB Swing/EX111_animation.webp"
  },
  "EX422": {
    "path": "assets/exercices/EX422/EX422_animation.webp"
  }
});
const animatedArtwork = id => typeof id === 'string' && Object.hasOwn(UGEROD_ANIMATED_ARTWORK,id) ? UGEROD_ANIMATED_ARTWORK[id] : null;
const animationUri = path => ugerodUri({path,revision:ANIMATION_REVISION});

function qualificationFrames(id) {
  return typeof id === 'string' && Object.hasOwn(catalogueV23, id) ? catalogueV23[id].frames : [];
}

function staticExerciseArtworkPath(id, existing = null) {
  // Preserve explicit, valid catalogue images if supplied in the future.
  if (typeof existing === 'string' && /^https:\/\//i.test(existing)) return existing;
  const [qualificationFrame] = qualificationFrames(id);
  if (qualificationFrame) return qualificationFrame.uri;
  const own = ugerodFrames(id);
  if (own) return ugerodUri(own[0]);
  return typeof id === 'string' && Object.hasOwn(EXERCISE_ARTWORK,id) ? SOURCE + EXERCISE_ARTWORK[id] : null;
}

// List thumbnails stay still; for animation-only movements use a derived poster.
export function exerciseArtworkPath(id, existing = null) {
  const still = staticExerciseArtworkPath(id, existing);
  const poster = animatedArtwork(id)?.poster;
  return still ?? (poster ? animationUri(poster) : null);
}

// Ordered source frames, verified against the pinned manifest and Git tree.
const SOURCE_FRAMES = Object.freeze({
  "ab-wheel-rollout": [
    "start",
    "end"
  ],
  "adductor-rock-backs": [
    "start",
    "end"
  ],
  "air-bike": [
    "hold"
  ],
  "alternating-dumbbell-curl": [
    "start",
    "end"
  ],
  "ankle-circles": [
    "start",
    "mid",
    "end"
  ],
  "ankle-rocks": [
    "start",
    "end"
  ],
  "archer-push-up": [
    "start",
    "end"
  ],
  "arm-circles": [
    "start",
    "mid",
    "end"
  ],
  "back-extensions": [
    "start",
    "end"
  ],
  "band-external-rotation": [
    "start",
    "end"
  ],
  "band-lat-pulldown": [
    "start",
    "end"
  ],
  "band-lateral-walk": [
    "start",
    "end"
  ],
  "band-overhead-press": [
    "start",
    "end"
  ],
  "band-pallof-press": [
    "start",
    "end"
  ],
  "band-pull-apart": [
    "start",
    "end"
  ],
  "band-row": [
    "start",
    "end"
  ],
  "barbell-curl": [
    "start",
    "end"
  ],
  "bear-crawl": [
    "start",
    "end"
  ],
  "bear-plank": [
    "hold"
  ],
  "bench-dip": [
    "start",
    "end"
  ],
  "bench-press": [
    "start",
    "end"
  ],
  "bent-over-row": [
    "start",
    "end"
  ],
  "biceps-curl": [
    "start",
    "end"
  ],
  "bicycle-crunch": [
    "start",
    "end"
  ],
  "bird-dog": [
    "start",
    "end"
  ],
  "bodyweight-good-mornings": [
    "start",
    "end"
  ],
  "bodyweight-squat": [
    "start",
    "end"
  ],
  "box-jump": [
    "start",
    "end"
  ],
  "box-squat": [
    "start",
    "end"
  ],
  "broad-jump": [
    "start",
    "end"
  ],
  "bulgarian-split-squat": [
    "start",
    "end"
  ],
  "burpees": [
    "start",
    "mid",
    "end"
  ],
  "butt-kicks": [
    "start",
    "end"
  ],
  "butterfly-stretch": [
    "hold"
  ],
  "cable-crunch": [
    "start",
    "end"
  ],
  "cable-curl": [
    "start",
    "end"
  ],
  "cable-overhead-triceps-extension": [
    "start",
    "end"
  ],
  "cat-cow": [
    "start",
    "end"
  ],
  "chest-press-machine": [
    "start",
    "end"
  ],
  "childs-pose": [
    "hold"
  ],
  "chin-up": [
    "start",
    "end"
  ],
  "clamshells": [
    "start",
    "end"
  ],
  "cossack-squat": [
    "start",
    "end"
  ],
  "cross-body-shoulder-stretch": [
    "hold"
  ],
  "crunches": [
    "start",
    "end"
  ],
  "dead-bug": [
    "start",
    "end"
  ],
  "dead-hang": [
    "hold"
  ],
  "deadlift": [
    "start",
    "end"
  ],
  "diamond-push-up": [
    "start",
    "end"
  ],
  "dips": [
    "start",
    "end"
  ],
  "doorway-chest-stretch": [
    "hold"
  ],
  "downward-dog": [
    "hold"
  ],
  "dumbbell-chest-press": [
    "start",
    "end"
  ],
  "dumbbell-deadlift": [
    "start",
    "end"
  ],
  "dumbbell-floor-press": [
    "start",
    "end"
  ],
  "dumbbell-hip-thrust": [
    "start",
    "end"
  ],
  "dumbbell-push-press": [
    "start",
    "end"
  ],
  "dumbbell-romanian-deadlift": [
    "start",
    "end"
  ],
  "dumbbell-row": [
    "start",
    "end"
  ],
  "dumbbell-shoulder-press": [
    "start",
    "end"
  ],
  "dumbbell-thruster": [
    "start",
    "end"
  ],
  "face-pulls": [
    "start",
    "end"
  ],
  "farmers-walk": [
    "start",
    "end"
  ],
  "figure-four-stretch": [
    "hold"
  ],
  "flutter-kicks": [
    "start",
    "end"
  ],
  "foam-rolling-quads": [
    "hold"
  ],
  "front-squat": [
    "start",
    "end"
  ],
  "glute-bridge": [
    "start",
    "end"
  ],
  "glute-bridge-march": [
    "start",
    "end"
  ],
  "goblet-squat": [
    "start",
    "end"
  ],
  "hack-squat": [
    "start",
    "end"
  ],
  "hammer-curls": [
    "start",
    "end"
  ],
  "hamstring-walkout": [
    "start",
    "end"
  ],
  "handstand-push-up": [
    "start",
    "end"
  ],
  "hanging-knee-raise": [
    "start",
    "end"
  ],
  "hanging-leg-raise": [
    "start",
    "end"
  ],
  "heel-taps": [
    "start",
    "end"
  ],
  "high-knees": [
    "start",
    "end"
  ],
  "hip-abduction-machine": [
    "start",
    "end"
  ],
  "hip-adduction-machine": [
    "start",
    "end"
  ],
  "hip-thrust-machine": [
    "start",
    "end"
  ],
  "hip-thrusts": [
    "start",
    "end"
  ],
  "hollow-body-hold": [
    "hold"
  ],
  "hollow-body-rock": [
    "start",
    "end"
  ],
  "incline-dumbbell-press": [
    "start",
    "end"
  ],
  "incline-push-up": [
    "start",
    "end"
  ],
  "jump-lunge": [
    "start",
    "end"
  ],
  "jump-rope": [
    "start",
    "end"
  ],
  "jump-squat": [
    "start",
    "end"
  ],
  "jumping-jacks": [
    "start",
    "end"
  ],
  "kettlebell-clean": [
    "start",
    "end"
  ],
  "kettlebell-deadlift": [
    "start",
    "end"
  ],
  "kettlebell-goblet-squat": [
    "start",
    "end"
  ],
  "kettlebell-snatch": [
    "start",
    "end"
  ],
  "kettlebell-swing": [
    "start",
    "end"
  ],
  "knee-plank": [
    "hold"
  ],
  "knee-push-up": [
    "start",
    "end"
  ],
  "knee-side-plank": [
    "hold"
  ],
  "kneeling-hip-flexor-stretch": [
    "hold"
  ],
  "l-sit": [
    "hold"
  ],
  "lat-pulldown": [
    "start",
    "end"
  ],
  "lateral-lunge": [
    "start",
    "end"
  ],
  "lateral-raises": [
    "start",
    "end"
  ],
  "leg-extension": [
    "start",
    "end"
  ],
  "leg-press": [
    "start",
    "end"
  ],
  "leg-raises": [
    "start",
    "end"
  ],
  "machine-row": [
    "start",
    "end"
  ],
  "marching-in-place": [
    "start",
    "end"
  ],
  "medicine-ball-slam": [
    "start",
    "end"
  ],
  "mountain-climbers": [
    "start",
    "end"
  ],
  "muscle-up": [
    "start",
    "mid",
    "end"
  ],
  "negative-pull-up": [
    "start",
    "end"
  ],
  "overhead-carry": [
    "start",
    "end"
  ],
  "overhead-press": [
    "start",
    "end"
  ],
  "overhead-squat": [
    "start",
    "end"
  ],
  "overhead-triceps-stretch": [
    "hold"
  ],
  "pec-deck": [
    "start",
    "end"
  ],
  "pigeon-stretch": [
    "hold"
  ],
  "pike-push-up": [
    "start",
    "end"
  ],
  "pistol-squat": [
    "start",
    "end"
  ],
  "plank": [
    "hold"
  ],
  "plank-shoulder-tap": [
    "start",
    "end"
  ],
  "plank-up-down": [
    "start",
    "end"
  ],
  "power-clean": [
    "start",
    "mid",
    "end"
  ],
  "prone-t-raise": [
    "start",
    "end"
  ],
  "prone-w-raise": [
    "start",
    "end"
  ],
  "prone-y-raise": [
    "start",
    "end"
  ],
  "pull-up": [
    "start",
    "end"
  ],
  "push-jerk": [
    "start",
    "end"
  ],
  "push-press": [
    "start",
    "end"
  ],
  "push-up": [
    "start",
    "end"
  ],
  "rear-delt-fly": [
    "start",
    "end"
  ],
  "renegade-row": [
    "start",
    "end"
  ],
  "reverse-crunch": [
    "start",
    "end"
  ],
  "reverse-lunge": [
    "start",
    "end"
  ],
  "reverse-plank": [
    "hold"
  ],
  "reverse-snow-angels": [
    "start",
    "end"
  ],
  "romanian-deadlift": [
    "start",
    "end"
  ],
  "rowing-machine": [
    "start",
    "end"
  ],
  "russian-twists": [
    "start",
    "end"
  ],
  "scap-pulls": [
    "start",
    "end"
  ],
  "seated-cable-row": [
    "start",
    "end"
  ],
  "seated-knee-extension": [
    "start",
    "end"
  ],
  "seated-knee-tuck": [
    "start",
    "end"
  ],
  "shadow-boxing": [
    "start",
    "end"
  ],
  "shoulder-press-machine": [
    "start",
    "end"
  ],
  "side-lying-leg-raise": [
    "start",
    "end"
  ],
  "side-plank": [
    "hold"
  ],
  "side-plank-hip-dip": [
    "start",
    "end"
  ],
  "single-leg-glute-bridge": [
    "start",
    "end"
  ],
  "single-leg-romanian-deadlift": [
    "start",
    "end"
  ],
  "sit-up": [
    "start",
    "end"
  ],
  "skater-jump": [
    "start",
    "end"
  ],
  "ski-machine": [
    "start",
    "end"
  ],
  "smith-machine-bench-press": [
    "start",
    "end"
  ],
  "smith-machine-romanian-deadlift": [
    "start",
    "end"
  ],
  "smith-machine-squat": [
    "start",
    "end"
  ],
  "snatch": [
    "start",
    "mid",
    "end"
  ],
  "squat": [
    "start",
    "end"
  ],
  "squat-thrust": [
    "start",
    "mid",
    "end"
  ],
  "squat-to-stand": [
    "start",
    "end"
  ],
  "standing-cable-chest-press": [
    "start",
    "end"
  ],
  "standing-knee-drive": [
    "start",
    "end"
  ],
  "standing-quad-stretch": [
    "hold"
  ],
  "stationary-bike": [
    "hold"
  ],
  "step-jack": [
    "start",
    "mid",
    "end"
  ],
  "step-ups": [
    "start",
    "end"
  ],
  "suitcase-carry": [
    "start",
    "end"
  ],
  "superman-pulldown": [
    "start",
    "end"
  ],
  "suspension-hamstring-curl": [
    "start",
    "end"
  ],
  "suspension-row": [
    "start",
    "end"
  ],
  "thruster": [
    "start",
    "end"
  ],
  "toe-touches": [
    "start",
    "end"
  ],
  "toes-to-bar": [
    "start",
    "end"
  ],
  "treadmill-run": [
    "hold"
  ],
  "tricep-pushdowns": [
    "start",
    "end"
  ],
  "turkish-get-up": [
    "start",
    "mid",
    "end"
  ],
  "v-up": [
    "start",
    "end"
  ],
  "wall-calf-stretch": [
    "hold"
  ],
  "wall-handstand-hold": [
    "hold"
  ],
  "wall-push-up": [
    "start",
    "end"
  ],
  "wall-slides": [
    "start",
    "end"
  ],
  "wrist-extensor-stretch": [
    "hold"
  ],
  "wrist-flexor-stretch": [
    "hold"
  ]
});
// Position-only mappings: holds, eccentric variants and partial Turkish Get-Up.
// A related source's full movement must not replace the prescribed variant.
const POSITION_ONLY = new Set(["EX_C03","EX412","EX430","EX450","EX470","EX562","RTN_HIGH_PLANK","EX458","EX471","EX479"]);
const FRAME_LABELS = {start:'Départ',mid:'Intermédiaire',end:'Arrivée',hold:'Position',representative:'Position'};
function staticExerciseArtworkFrames(id, existing = null) {
  const mapped = staticExerciseArtworkPath(id);
  const effective = staticExerciseArtworkPath(id,existing);
  if (!effective) return [];
  const qualification = qualificationFrames(id);
  if (qualification.length && effective === mapped) {
    return qualification.map(frame => ({ ...frame, label: FRAME_LABELS[frame.key] }));
  }
  const own = ugerodFrames(id);
  if (own && effective === mapped) return own.map(frame=>({key:frame.key,label:FRAME_LABELS[frame.key],uri:ugerodUri(frame),character:'female'}));
  if (!mapped || effective !== mapped || POSITION_ONLY.has(id)) return [{key:'position',label:'Position',uri:effective}];
  const sourceId = EXERCISE_ARTWORK[id].split('/')[1];
  const frames = SOURCE_FRAMES[sourceId];
  if (!frames?.length) return [{key:'position',label:'Position',uri:effective}];
  return frames.map(key=>({key,label:FRAME_LABELS[key],uri:SOURCE+'images/'+sourceId+'/'+key+'.webp'}));
}

// Motion is the first gallery item. Keep the existing static resolver and its order.
export function exerciseArtworkFrames(id, existing = null) {
  const animation = animatedArtwork(id);
  if (!animation) return staticExerciseArtworkFrames(id, existing);
  const uri = animationUri(animation.path);
  const posterUri = exerciseArtworkPath(id);
  // An animation-only thumbnail is not a second gallery position. Explicit
  // catalogue images other than the generated poster remain consultable.
  const stillExisting = existing === uri || (animation.poster && existing === animationUri(animation.poster)) ? null : existing;
  return [
    {key:'animation',label:'Animation',uri,character:'female',posterUri},
    ...staticExerciseArtworkFrames(id, stillExisting),
  ];
}

// Player rows may be session instances or routine snapshots. Never match by name.
// A private exercise has no public identity. Occurrence replacements carry their
// current exerciseId even if other fields still describe the original row.
export function playerExerciseArtworkFrames(exercise) {
  if (!exercise || exercise.personal_exercise || exercise.exercise_id === null) return [];
  const id = exercise.exerciseId ?? exercise.exercise_id ?? exercise.id;
  // Only the exact validated catalogue association; stale session image URLs
  // must not leak into a replacement movement.
  return exerciseArtworkFrames(id);
}
