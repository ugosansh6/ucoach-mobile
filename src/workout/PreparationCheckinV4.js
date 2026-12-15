import ExerciseName from '../components/exercises/ExerciseName';
import { composerUsesOutdoorEngine } from '../utils/composerOutdoor';
import { OUTDOOR_PLACES, selectableOutdoorPlaces, terrainOptionsForPlace } from '../constants/outdoorContext';
import { Ionicons } from '@expo/vector-icons';
import { Image as ExpoImage } from 'expo-image';
import { router, useFocusEffect, useLocalSearchParams } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import {
  ActivityIndicator,
  Alert,
  Image,
  Modal,
  Pressable,
  SafeAreaView,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';

import { spacing } from '../constants';
import { useUgerodTheme } from '../contexts/UgerodThemeContext';
import { useWorkout } from '../contexts/WorkoutContext';
import {
  getEquipmentCatalog,
  getUserEnvironmentEquipmentPreset,
} from '../services/equipmentService';
import { listComposersForLocalDate, selectComposerForDay } from '../services/composerService';
import { readComposerPreferences, legacyComposerTargetRegion, readDailyRegions, dailyRegionPatch, toggleDailyRegion } from '../utils/composerPreferences';
import ComposerMuscleSelector from './ComposerMuscleSelector';
import { DurationControl, PhotoChoiceGrid } from '../components/creation/CreationFrameControls';
import {CreationActionButton,CreationProgressiveSection} from '../components/creation/CreationProgressive';
import {CHECKIN_STEPS,initialCheckinNav,openCheckinStep,advanceCheckinStep,invalidateCheckinSteps,firstIncompleteCheckinStep,gotoRequiredCheckinStep} from '../utils/dailyCheckinNavigation';
import { ENVIRONMENT_PHOTOS, EQUIPMENT_PHOTO } from '../utils/editorialPhotos';
import { groupProfileEquipmentItems } from '../utils/profileEquipmentCatalogueV2';
import { dailyEquipmentPatch, dailyEquipmentValues, dailyEquipmentRestore, dailyEquipmentToggle, dailyEquipmentConfirmed } from '../utils/dailyEquipmentCheckin';
import { readRememberedDailyEquipment, rememberDailyEquipment } from '../services/dailyEquipmentMemory';
import { getAuthenticatedUserWithRetry } from '../lib/supabaseAuthRetry';
import { getCurrentProfile } from '../services/profileService';
import { preparationPrimaryActionLabel } from '../utils/preparationPrimaryActionLabel';

const darkBrandIcon = require('../../assets/branding/ugerod-icon.png');
const lightBrandIcon = require('../../assets/branding/LOGO VERSION NOIR.png');

const MANROPE = {
  regular: 'Manrope_400Regular',
  medium: 'Manrope_500Medium',
  semiBold: 'Manrope_600SemiBold',
  bold: 'Manrope_700Bold',
  extraBold: 'Manrope_800ExtraBold',
};

const DURATIONS = [20, 30, 45, 60, 75, 90];

const ENVIRONMENTS = [
  { code: 'HOME', label: 'Maison', icon: 'home-outline' },
  { code: 'BOX', label: 'Box', icon: 'fitness-outline' },
  { code: 'GYM', label: 'Salle', icon: 'barbell-outline' },
  { code: 'OUTDOOR', label: 'Extérieur', icon: 'sunny-outline' },
];


function localDateKey(date = new Date()) {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}


const READINESS_OPTIONS = [
  {
    value: 3,
    label: 'Fatigué',
    description: 'Séance plus légère.',
    icon: 'battery-dead-outline',
  },
  {
    value: 6,
    label: 'Normal',
    description: 'Entraînement habituel.',
    icon: 'battery-half-outline',
  },
  {
    value: 9,
    label: 'En forme',
    description: 'Je peux pousser davantage.',
    icon: 'flash-outline',
  },
];

const LOAD_CAPABLE_EQUIPMENT_IDS = new Set(['E03', 'E04', 'E09', 'E14']);

function buildReferenceEquipment(catalog, inventory) {
  const rowsByEquipment = new Map();

  for (const row of inventory ?? []) {
    const equipmentId = String(row.equipment_id ?? '');
    if (!equipmentId || equipmentId === 'E00') continue;
    if (!rowsByEquipment.has(equipmentId)) rowsByEquipment.set(equipmentId, []);
    rowsByEquipment.get(equipmentId).push(row);
  }

  return (catalog ?? [])
    .filter((item) => item.id !== 'E00' && rowsByEquipment.has(item.id))
    .map((item) => {
      const rows = rowsByEquipment.get(item.id) ?? [];
      const supportsLoad = LOAD_CAPABLE_EQUIPMENT_IDS.has(item.id);
      const hasConfirmedLoad = rows.some((row) =>
        ['fixed_load', 'adjustable_load'].includes(row.inventory_mode)
      );
      const hasUnknownLoad =
        supportsLoad &&
        !hasConfirmedLoad &&
        rows.some((row) => row.inventory_mode === 'load_unknown');
      const quantity = rows.reduce(
        (total, row) => total + Math.max(1, Number(row.quantity ?? 1)),
        0
      );
      const fixedLoads = rows
        .filter((row) => row.inventory_mode === 'fixed_load' && row.load_kg != null)
        .map((row) => ({
          quantity: Math.max(1, Number(row.quantity ?? 1)),
          load: Number(row.load_kg),
        }));
      const adjustable = rows.find((row) => row.inventory_mode === 'adjustable_load');

      let detail = null;
      if (fixedLoads.length > 0) {
        detail = fixedLoads.map((row) => `${row.quantity}×${row.load} kg`).join(' · ');
      } else if (adjustable) {
        detail = `${adjustable.min_load_kg}–${adjustable.max_load_kg} kg`;
      } else if (hasUnknownLoad) {
        detail = 'Charge non renseignée';
      } else if (quantity > 1) {
        detail = `×${quantity}`;
      }

      return { id: item.id, name: item.name, category: item.category, detail };
    });
}


function buildSessionEquipmentOptions(catalog, presetRows) {
  const presetReference = buildReferenceEquipment(catalog, presetRows);
  return {
    presetReference,
    options: presetReference,
  };
}

function readinessBand(value) {
  const numeric = Number(value ?? 6);
  if (numeric <= 4) return READINESS_OPTIONS[0];
  if (numeric >= 8) return READINESS_OPTIONS[2];
  return READINESS_OPTIONS[1];
}

function summarizePain(painZones) {
  const zones = Array.isArray(painZones) ? painZones.filter(Boolean) : [];
  if (zones.includes('Aucune')) return 'Aucune gêne';
  if (zones.length === 0) return 'À confirmer';
  if (zones.length <= 2) return zones.join(' · ');
  return `${zones.slice(0, 2).join(' · ')} · +${zones.length - 2}`;
}

function environmentSummary(preparation) {
  const code = String(preparation?.environmentCode ?? 'HOME').toUpperCase();
  const environment = ENVIRONMENTS.find((item) => item.code === code);
  if (code !== 'OUTDOOR') return environment?.label ?? 'Maison';

  const place = OUTDOOR_PLACES.find(
    (item) => item.code === preparation?.outdoorPlaceCode
  );
  return place ? place.label : 'Extérieur · à préciser';
}

function isAuthSessionError(error) {
  const value = String(error?.message ?? error ?? '').toLowerCase();
  return (
    value.includes('auth session missing') ||
    value.includes('jwt') ||
    value.includes('not authenticated') ||
    value.includes('session')
  );
}

function ChoiceChip({ label, selected, onPress, styles, colors, icon = null }) {
  return (
    <Pressable
      onPress={onPress}
      style={({ pressed }) => [
        styles.choiceChip,
        selected && styles.choiceChipSelected,
        pressed && styles.pressed,
      ]}
    >
      {icon ? (
        <Ionicons
          name={icon}
          size={17}
          color={selected ? colors.textOnAccent : colors.textSecondary}
        />
      ) : null}
      <Text style={[styles.choiceChipText, selected && styles.choiceChipTextSelected]}>
        {label}
      </Text>
    </Pressable>
  );
}

function EquipmentChoice({ item, selected, onPress, colors, styles, preview = false }) {
  const displayName = item.displayName || item.name;
  return (
    <Pressable accessibilityRole={preview?'button':'checkbox'} accessibilityState={preview?{selected}:{checked:selected}}
      accessibilityLabel={(item.detail?displayName+', '+item.detail:displayName)+(preview?', modifier la sélection':'')}
      onPress={onPress} style={({ pressed }) => [styles.equipmentChoice,
        selected && styles.equipmentChoiceSelected, pressed && styles.pressed]}>
      <View style={styles.equipmentChoiceCopy}>
        <Text style={[styles.equipmentChoiceTitle, selected && styles.equipmentChoiceTitleSelected]}>{displayName}</Text>
        {item.detail ? <Text style={styles.equipmentChoiceDetail}>{item.detail}</Text> : null}
      </View>
      <View pointerEvents="none" style={styles.equipmentCheckSlot} accessible={false}>
        {selected ? <Ionicons name="checkmark" size={18} color={colors.secondaryAccent} accessible={false}/> : null}
      </View>
    </Pressable>
  );
}

function EquipmentGrid({ items, equipment, onPress, styles, colors, preview = false }) {
  const sections = groupProfileEquipmentItems(items);
  return <View style={styles.equipmentSections}>
    {sections.map(section => <View key={section.key} style={styles.equipmentSection}>
      <Text accessibilityRole="header" style={styles.equipmentCategoryTitle}>{section.label.toLocaleUpperCase('fr-FR')}</Text>
      {Array.from({length:Math.ceil(section.items.length/2)},(_,index)=>section.items.slice(index*2,index*2+2)).map(row=>
        <View key={row[0].id} style={styles.equipmentGrid}>
          {row.map(item=><EquipmentChoice key={item.id} item={item} selected={equipment.includes(item.name)}
            onPress={()=>onPress(item.name)} styles={styles} colors={colors} preview={preview}/>)}
          {row.length===1?<View style={styles.equipmentSpacer} accessible={false}/>:null}
        </View>)}
    </View>)}
  </View>;
}

function SheetShell({ visible, title, onClose, children, styles, colors, footer = null }) {
  return (
    <Modal
      visible={visible}
      transparent
      animationType="slide"
      statusBarTranslucent
      onRequestClose={onClose}
    >
      <View style={styles.modalRoot}>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Fermer"
          onPress={onClose}
          style={styles.modalBackdrop}
        />
        <View style={styles.sheetCard} accessibilityViewIsModal>
          <View style={styles.sheetHandle} />
          <View style={styles.sheetHeader}>
            <Text style={styles.sheetTitle}>{title}</Text>
            <Pressable onPress={onClose} hitSlop={12} style={styles.sheetClose}>
              <Ionicons name="close" size={23} color={colors.text} />
            </Pressable>
          </View>
          <ScrollView
            showsVerticalScrollIndicator={false}
            contentContainerStyle={styles.sheetScrollContent}
          >
            {children}
          </ScrollView>
          {footer}
        </View>
      </View>
    </Modal>
  );
}

export default function PreparationCheckinV4() {
  const params=useLocalSearchParams();
  const requestedPlanItemId=Array.isArray(params?.planItemId)?params.planItemId[0]:params?.planItemId;
  const { colors, isDark } = useUgerodTheme();
  const styles = useMemo(() => createStyles(colors, isDark), [colors, isDark]);
  const brandIcon = isDark ? darkBrandIcon : lightBrandIcon;
  const { workout, preparation, updatePreparation } = useWorkout();

  const [sheet, setSheet] = useState(null);
  const [mannequinCharacter, setMannequinCharacter] = useState('male');
  const [referenceEquipment, setReferenceEquipment] = useState([]);
  const [nav,setNav]=useState(initialCheckinNav);
  const [replacingExisting,setReplacingExisting]=useState(false);
  const sectionLayouts=useRef({});
  const checkinY=useRef(null);
  const scrollTarget=useRef(null);
  const navRef=useRef(nav);
  navRef.current=nav;
  const [equipmentLoadedEnvironment, setEquipmentLoadedEnvironment] = useState(null);
  const [equipmentLoading, setEquipmentLoading] = useState(true);
  const [equipmentError, setEquipmentError] = useState('');
  const [equipmentNeedsLogin, setEquipmentNeedsLogin] = useState(false);
  const [painConfirmedToday, setPainConfirmedToday] = useState(false);
  const [todayComposer, setTodayComposer] = useState(null);
  const [todayComposers,setTodayComposers]=useState([]);
  const composerSelectionRequired=(todayComposers.length>1&&!todayComposer)||Boolean(requestedPlanItemId&&todayComposer?.planItemId!==requestedPlanItemId);
  const [composerLoading, setComposerLoading] = useState(true);
  const [composerReadError, setComposerReadError] = useState(false);
  const hydratedComposerDateRef = useRef(null);
  const painScreenOpenedRef = useRef(null);
  const scrollRef = useRef(null);
  const sectionTitles=['Durée','Lieu','Mon matériel','Mon énergie','Mes zones musculaires','Mon état physique'];
  const preparationRef = useRef(preparation);
  const equipmentRequestRef = useRef(0);
  const equipmentAccountRef = useRef(null);
  preparationRef.current = preparation;

  const duration = (todayComposer?.draft?.personal_program_version==='PERSONAL_PROGRAM_V1'&&Number(preparation?.duration)===Number(todayComposer.draft.duration_minutes)) || DURATIONS.includes(Number(preparation?.duration))
    ? Number(preparation.duration)
    : 45;
  const environmentCode = String(preparation?.environmentCode ?? 'HOME').toUpperCase();
  const readiness = Number(preparation?.readiness ?? 6);
  const readinessOption = readinessBand(readiness);
  const painZones = Array.isArray(preparation?.painZones) ? preparation.painZones : [];
  const checkinDate = localDateKey();
  const equipment = dailyEquipmentValues(preparation, environmentCode, checkinDate);
  const equipmentConfirmed = dailyEquipmentConfirmed(preparation, environmentCode, checkinDate)
    && equipmentLoadedEnvironment === environmentCode && !equipmentLoading && !equipmentError && !equipmentNeedsLogin;
  const selectedEquipmentCount = equipment.filter(name => name !== 'Poids du corps').length;
  const bodyweightSelected = equipment.length === 1 && equipment[0] === 'Poids du corps';
  const allEquipmentSelected = referenceEquipment.length > 0 &&
    referenceEquipment.every(item => equipment.includes(item.name)) && selectedEquipmentCount === referenceEquipment.length;
  const focus = preparation?.region ?? null;
  const preferredRegions = todayComposer
    ? readComposerPreferences(todayComposer.preferences ?? todayComposer.draft ?? {}).preferred_regions
    : readDailyRegions(preparation);
  const selectedPlace = OUTDOOR_PLACES.find(
    (item) => item.code === preparation?.outdoorPlaceCode
  );
  const placeNeedsTerrain =
    environmentCode === 'OUTDOOR' && Boolean(selectedPlace && !selectedPlace.surface);
  const availableTerrainOptions = terrainOptionsForPlace(selectedPlace);
  const effectiveOutdoorSurface =
    preparation?.surfaceCode ?? selectedPlace?.surface ?? null;
  const outdoorContextComplete =
    environmentCode !== 'OUTDOOR' ||
    Boolean((selectedPlace||todayComposer?.draft?.personal_program_version==='PERSONAL_PROGRAM_V1') && effectiveOutdoorSurface);

  const normalizedStatus = String(workout?.status ?? '').toLowerCase();
  const hasExistingSession =
    Boolean(workout?.sessionId) && !['completed', 'abandoned'].includes(normalizedStatus);
  const hasStartedSession = Boolean(
    hasExistingSession &&
      (workout?.sessionStarted ||
        workout?.startedAt ||
        workout?.startedLocalDate ||
        workout?.wodStarted ||
        workout?.wodStartedAt ||
        workout?.wodRuntime?.started ||
        normalizedStatus === 'in_progress' ||
        (workout?.validatedBlocks ?? []).length > 0 ||
        (workout?.exercises ?? []).some((exercise) => {
          const status = String(exercise?.userExecutionStatus ?? exercise?.status ?? 'pending')
            .trim()
            .toLowerCase();
          return ['completed', 'adapted', 'not_completed', 'skipped'].includes(status);
        }))
  );

  const loadEquipment = useCallback(async (targetEnvironment = 'HOME') => {
    const environment = String(targetEnvironment ?? 'HOME').toUpperCase();
    const requestId = ++equipmentRequestRef.current;

    setEquipmentLoading(true);
    setEquipmentLoadedEnvironment(null);
    equipmentAccountRef.current = null;
    setEquipmentError('');
    setEquipmentNeedsLogin(false);

    try {
      const [catalog, presetRows, user] = await Promise.all([
        getEquipmentCatalog(),
        getUserEnvironmentEquipmentPreset(environment),
        getAuthenticatedUserWithRetry(),
      ]);
      const rememberedNames = await readRememberedDailyEquipment(user.id,environment);

      if (requestId !== equipmentRequestRef.current) return;

      const { presetReference, options } =
        buildSessionEquipmentOptions(catalog, presetRows, environment);
      const allowedNames = new Set(presetReference.map(item => item.name));
      const current = preparationRef.current;
      let available = options;
      if(current?.personalProgramEquipment===true && current?.equipmentEnvironmentCode===environment){
        for(const entry of catalog??[]) if((current?.equipment??[]).includes(entry.name)) allowedNames.add(entry.name);
        available = [...options,...(catalog??[]).filter(x=>allowedNames.has(x.name)&&!options.some(item=>item.name===x.name))
          .map(x=>({id:x.id,name:x.name,category:x.category,detail:'Séance personnelle'}))];
      }
      setReferenceEquipment(available);
      const accountContext = current?.equipmentCheckinUserId && current.equipmentCheckinUserId!==user.id
        ? {...current,equipmentCheckinVersion:null}
        : current;
      const normalized = {...dailyEquipmentRestore(accountContext, environment, localDateKey(), [...allowedNames], rememberedNames),
        equipmentCheckinUserId:user.id};
      equipmentAccountRef.current=user.id;
      preparationRef.current = {...current,...normalized};
      updatePreparation(normalized);
      setEquipmentLoadedEnvironment(environment);
    } catch (error) {
      if (requestId !== equipmentRequestRef.current) return;
      if (isAuthSessionError(error)) {
        setEquipmentNeedsLogin(true);
      } else {
        setEquipmentError('Impossible de charger ton matériel pour le moment.');
      }
    } finally {
      if (requestId === equipmentRequestRef.current) {
        setEquipmentLoading(false);
      }
    }
  }, [updatePreparation]);

  useFocusEffect(
    useCallback(() => {
      loadEquipment(environmentCode);
      return () => { ++equipmentRequestRef.current; };
    }, [environmentCode, loadEquipment, todayComposer?.planItemId, preparation?.personalProgramEquipment])
  );

  useFocusEffect(
    useCallback(() => {
      const pending = painScreenOpenedRef.current;
      if (!pending) return;
      painScreenOpenedRef.current = null;
      const zones = Array.isArray(preparation?.painZones) ? preparation.painZones.filter(Boolean) : [];
      if (zones.length > 0 && (preparation?.painConfirmationRevision ?? 0) !== pending.revision) {
        setPainConfirmedToday(true);
      }
    }, [preparation?.painZones, preparation?.painConfirmationRevision])
  );

  // The dashboard must discover a composition already saved in Ma semaine.
  // Only known future context is hydrated; today's readiness and pain are
  // deliberately never imported from the future plan.
  useFocusEffect(useCallback(() => {
    let active = true;
    async function loadTodayComposer() {
      setComposerLoading(true);
      setComposerReadError(false);
      try {
        const date = localDateKey();
        const choices=await listComposersForLocalDate(date);
        if (!active) return;
        setTodayComposers(choices);
        const saved=selectComposerForDay(choices,requestedPlanItemId);
        setTodayComposer(saved);
        const identity=saved?date+':'+saved.planItemId:null;
        if (saved && hydratedComposerDateRef.current !== identity) {
          const future = saved.futureContext ?? {};
          const draft = saved.draft ?? {};
          const preferences = saved.preferences ?? readComposerPreferences(draft);
          const plannedEquipment = Array.isArray(future.equipment)
            ? future.equipment.filter(Boolean)
            : [];
          hydratedComposerDateRef.current = identity;
          setPainConfirmedToday(false);
          setNav(initialCheckinNav());
          setReplacingExisting(false);
          const plannedContext = {
            duration: Number(draft.duration_minutes ?? future.duration_minutes ?? 45),
            environmentCode: draft.environment_code ?? future.environment_code ?? 'HOME',
            region: legacyComposerTargetRegion(preferences),
            dayPreferredRegions: null,
            composerPreferences: preferences,
            personalProgramEquipment:draft.personal_program_version==='PERSONAL_PROGRAM_V1',
            ...(draft.personal_program_version==='PERSONAL_PROGRAM_V1'&&draft.environment_code==='OUTDOOR'?{surfaceCode:future.surface_code,surfaceSelectionSource:'user_selected'}:{}),
            ...(composerUsesOutdoorEngine(draft) ? {
              outdoorPlaceCode: draft.outdoor_context?.place_code,
              surfaceCode: draft.outdoor_context?.surface_code,
              runningAllowed: draft.outdoor_context?.running_allowed ?? true,
              reliableDistance: draft.outdoor_context?.reliable_distance ?? false,
            } : {}),
            ...dailyEquipmentPatch(plannedEquipment.length > 0 ? plannedEquipment : ['Poids du corps'],
              draft.environment_code ?? future.environment_code ?? 'HOME',date),
          };
          preparationRef.current = {...preparationRef.current,...plannedContext};
          updatePreparation(plannedContext);
        }
      } catch (loadError) {
        if (active) {
          console.warn('[Preparation] Composer day-J read failed', loadError);
          setComposerReadError(true);
          setTodayComposer(null);
        }
      } finally {
        if (active) setComposerLoading(false);
      }
    }
    loadTodayComposer();
    return () => { active = false; };
  }, [updatePreparation,requestedPlanItemId]));

  // Visual preference only: profile availability must never block preparation.
  useFocusEffect(useCallback(() => {
    let active = true;
    setMannequinCharacter('male');
    getCurrentProfile().then(profile => {
      if (active) setMannequinCharacter(profile?.gender === 'female' ? 'female' : 'male');
    }).catch(() => {});
    return () => { active = false; };
  }, []));

  function revealCheckinStep(index,required=false){
    if(index!==navRef.current.active)delete sectionLayouts.current[index];
    scrollTarget.current=index;
    setNav(old=>required?gotoRequiredCheckinStep(old,index):openCheckinStep(old,index));
    if(index===navRef.current.active)requestAnimationFrame(scrollToActiveCheckin);
  }

  function scrollToActiveCheckin(){
    const index=scrollTarget.current;
    if(index==null||navRef.current.active!==index||sectionLayouts.current[index]==null||checkinY.current==null)return;
    scrollTarget.current=null;
    scrollRef.current?.scrollTo({y:Math.max(0,checkinY.current+sectionLayouts.current[index]-10),animated:true});
  }
  useEffect(()=>{
    if(scrollTarget.current!==nav.active)return;
    const frame=requestAnimationFrame(scrollToActiveCheckin);
    return ()=>cancelAnimationFrame(frame);
  },[nav.active,nav.revealed]);

  function handleBack() {
    if((!hasExistingSession||replacingExisting)&&nav.active>0){
      revealCheckinStep(nav.active-1);
      return;
    }
    if(replacingExisting){setReplacingExisting(false);setNav(initialCheckinNav());return;}
    if (router.canGoBack()) router.back();
    else router.replace('/(tabs)');
  }

  function selectEnvironment(code) {
    if(code===environmentCode){
      if(code==='OUTDOOR')setSheet('location');
      return;
    }
    ++equipmentRequestRef.current;
    setEquipmentLoadedEnvironment(null);
    setEquipmentLoading(true);
    setReferenceEquipment([]);
    setNav(old=>invalidateCheckinSteps(old,[1,2]));
    const patch = {
      environmentCode: code,
      formatCode: null,
      executionStyle: null,
      outdoorPlaceCode: null,
      surfaceCode: null,
      surfaceSelectionSource: null,
      ...dailyEquipmentPatch([],code,localDateKey()),
      equipmentCheckinVersion:null, // Fresh context: restore only this location's saved choices.
      equipmentCheckinUserId:null,
    };
    preparationRef.current = {...preparationRef.current,...patch};
    updatePreparation(patch);
    setSheet(code==='OUTDOOR'?'location':null);
  }

  function selectOutdoorPlace(item) {
    updatePreparation({
      outdoorPlaceCode: item.code,
      surfaceCode: item.surface ?? null,
      surfaceSelectionSource: item.surface ? 'place_inferred' : null,
      formatCode: null,
    });

    // Piste et plage sont suffisamment explicites : le backend sait déjà
    // en déduire le sol. On ne demande une deuxième information que lorsque
    // le lieu est réellement ambigu.
    if (item.surface) setSheet(null);
  }

  function selectTerrain(code) {
    updatePreparation({
      surfaceCode: code,
      surfaceSelectionSource: 'user_selected',
    });
    setSheet(null);
  }

  function changeEquipment(names,confirmed=false) {
    const patch=dailyEquipmentPatch(names,environmentCode,localDateKey(),confirmed);
    preparationRef.current={...preparationRef.current,...patch};
    updatePreparation(patch);
  }

  function toggleEquipment(name) {
    const current=dailyEquipmentValues(preparationRef.current,environmentCode,localDateKey());
    changeEquipment(dailyEquipmentToggle(current,name));
  }

  function selectAllProfileEquipment() {
    changeEquipment(referenceEquipment.map(item=>item.name));
  }

  function confirmEquipment() {
    if(equipmentLoading||equipmentLoadedEnvironment!==environmentCode||equipmentError||equipmentNeedsLogin)return false;
    const current=dailyEquipmentValues(preparationRef.current,environmentCode,localDateKey());
    if(!current.length)return false;
    changeEquipment(current,true);
    // Planned sessions have their own prescribed equipment, not the automatic preference.
    if(!todayComposer && !composerLoading && !composerReadError && !composerSelectionRequired){
      rememberDailyEquipment(equipmentAccountRef.current,environmentCode,current);
    }
    return true;
  }

  function selectReadiness(value) {
    updatePreparation({ readiness: value });
    setSheet(null);
  }

  function confirmNoPain() {
    updatePreparation({ painZones: ['Aucune'] });
    setPainConfirmedToday(true);
    setSheet(null);
  }

  function openPainZones() {
    painScreenOpenedRef.current = {revision:preparation?.painConfirmationRevision ?? 0};
    setPainConfirmedToday(false);
    setSheet(null);
    router.push('/workout/injuries');
  }

  function handleGenerate({ replaceExisting = false, ignoreComposer = false } = {}) {
    if(composerSelectionRequired)return;
    if (composerLoading || composerReadError) {
      setSheet('composer-read-error');
      return;
    }
    if (!outdoorContextComplete) {
      revealCheckinStep(1,true);
      setSheet('location');
      return;
    }
    if (!equipmentConfirmed) {
      revealCheckinStep(2,true);
      return;
    }
    if (!painConfirmedToday) {
      revealCheckinStep(5,true);
      return;
    }
    const incomplete=firstIncompleteCheckinStep(nav);
    if(incomplete!==-1){revealCheckinStep(incomplete,true);return;}

    updatePreparation({
      duration,
      readiness: readinessOption.value,
      equipment,
      ...(todayComposer ? { region: focus } : dailyRegionPatch(preferredRegions)),
      environmentCode,
      ...(environmentCode === 'OUTDOOR'
        ? { surfaceCode: effectiveOutdoorSurface }
        : {}),
    });

    const navigate = () => {
      if (todayComposer && !ignoreComposer) {
        router.push({
          pathname: '/workout/generating',
          params: { mode: 'composer', planItemId: todayComposer.planItemId, date: todayComposer.date },
        });
      } else if (replaceExisting) {
        router.push({ pathname: '/workout/generating', params: { mode: 'new' } });
      } else {
        router.push('/workout/generating');
      }
    };

    if (replaceExisting && hasStartedSession) {
      Alert.alert(
        'Générer une nouvelle séance ?',
        'Cette séance contient déjà du travail enregistré. Elle sera conservée comme abandonnée et UGEROD préparera une nouvelle séance avec ton check-in actuel.',
        [
          { text: 'Annuler', style: 'cancel' },
          { text: 'Nouvelle séance', style: 'destructive', onPress: navigate },
        ]
      );
      return;
    }

    navigate();
  }

  const equipmentSummary = equipmentLoading ? 'Chargement…'
    : equipmentNeedsLogin ? 'Profil non chargé'
    : equipmentError ? 'Matériel indisponible'
    : bodyweightSelected ? 'Poids du corps'
    : allEquipmentSelected ? 'Tout mon matériel'
    : selectedEquipmentCount ? 'Ma sélection' : 'Choisir mon matériel';
  const canGenerate =
    !equipmentLoading &&
    !composerLoading &&
    !composerReadError &&
    !composerSelectionRequired &&
    equipmentConfirmed &&
    painConfirmedToday &&
    outdoorContextComplete;

  const checkinAvailable=!composerLoading&&!composerReadError&&!composerSelectionRequired;
  const showCheckin=checkinAvailable&&(!hasExistingSession||replacingExisting);
  const equipmentReady=!equipmentLoading&&!equipmentError&&!equipmentNeedsLogin&&equipmentLoadedEnvironment===environmentCode&&equipment.length>0;
  const sectionSummaries=[
    duration+' min',environmentSummary(preparation),
    equipmentLoading?'Chargement…':equipmentNeedsLogin||equipmentError?'À confirmer':bodyweightSelected?'Poids du corps':selectedEquipmentCount?selectedEquipmentCount+' équipement'+(selectedEquipmentCount>1?'s':''):'À choisir',
    readinessOption.label,
    preferredRegions.length?preferredRegions.map(region=>({'Full Body':'Corps entier',Upper:'Haut du corps',Back:'Dos',Lower:'Jambes',Core:'Abdos/gainage'})[region]??region).join(' · '):'Le coach choisit',
    painConfirmedToday?summarizePain(painZones):'À renseigner',
  ];
  function proceedCheckin(){
    if(!checkinAvailable)return;
    if(nav.active===1&&!outdoorContextComplete){setSheet('location');return;}
    if(nav.active===2&&!confirmEquipment())return;
    if(nav.active===5){
      handleGenerate({replaceExisting:hasExistingSession&&replacingExisting});
      return;
    }
    scrollTarget.current=nav.active+1;
    delete sectionLayouts.current[nav.active+1];
    setNav(advanceCheckinStep);
  }
  function sectionCompleted(i){
    return nav.completed.includes(i)&&(i!==1||outdoorContextComplete)&&(i!==2||equipmentConfirmed);
  }

  return (
    <SafeAreaView style={styles.screen}>
      <StatusBar style={isDark ? 'light' : 'dark'} />
      <ScrollView
        ref={scrollRef}
        showsVerticalScrollIndicator={false}
        contentContainerStyle={[styles.content, showCheckin && styles.checkinContent]}
      >
        <View style={styles.header}>
          <Pressable onPress={handleBack} hitSlop={12} style={styles.headerButton}>
            <Ionicons name="arrow-back" size={21} color={colors.text} />
          </Pressable>
          <View style={styles.headerCopy}>
            <Text style={styles.eyebrow}>{new Date().toLocaleDateString('fr-FR',{weekday:'long',day:'numeric',month:'long'}).toUpperCase()}</Text>
            <Text style={styles.title}>
              À TOI DE JOUER<Text style={styles.dot}>.</Text>
            </Text>
          </View>
          <Image source={brandIcon} style={styles.brandIcon} resizeMode="contain" />
        </View>

        {todayComposers.length>1&&!composerReadError?<View style={styles.composerSavedCard}>
          <Text style={styles.composerSavedKicker}>TES SÉANCES DU JOUR</Text>
          {todayComposers.map((item,index)=><Pressable key={item.planItemId} accessibilityRole="button"
            accessibilityState={{selected:todayComposer?.planItemId===item.planItemId}}
            onPress={()=>{if(todayComposer?.planItemId!==item.planItemId){setComposerLoading(true);setTodayComposer(null);setPainConfirmedToday(false);setNav(initialCheckinNav());setReplacingExisting(false);router.setParams({planItemId:item.planItemId});}}}
            style={[styles.composerChoice,{borderColor:todayComposer?.planItemId===item.planItemId?colors.accent:colors.border,backgroundColor:todayComposer?.planItemId===item.planItemId?colors.accentSoft:colors.surface}]}>
            <View style={{flex:1,minWidth:0}}>
              <Text style={styles.composerSavedBlockTitle}>{index+1}. {item.draft?.architecture?.title??item.draft?.intent?.label??'Séance personnalisée'}</Text>
              <Text style={styles.composerSavedContext}>{item.draft?.duration_minutes} min · {({HOME:'Maison',BOX:'Box',GYM:'Salle',OUTDOOR:'Extérieur'})[item.draft?.environment_code]??''}</Text>
            </View>
            <Ionicons name={todayComposer?.planItemId===item.planItemId?'checkmark-circle':'chevron-forward'} size={20} color={colors.accent}/>
          </Pressable>)}
        </View>:null}
        {todayComposer ? (
          <View style={styles.composerSavedCard}>
            <Text style={styles.composerSavedKicker}>COMPOSÉE DANS MA SEMAINE</Text>
            <Text style={styles.composerSavedTitle}>
              {todayComposer.draft?.intent?.label ?? 'Ta séance personnalisée'}
            </Text>
            <Text style={styles.composerSavedContext}>
              {todayComposer.draft?.duration_minutes} min · {
                (todayComposer.draft?.architecture?.blocks ?? [])
                  .map((block) => block.label)
                  .filter(Boolean)
                  .join(' + ')
              }
            </Text>
            {(todayComposer.draft?.architecture?.blocks ?? []).map((block, index) => (
              <View key={`${block.type}-${index}`} style={styles.composerSavedBlock}>
                <Text style={styles.composerSavedBlockTitle}>{block.label} · {block.minutes} min</Text>
                {block.exercises?.length ? <View style={{gap:4}}>{block.exercises.map((item,index)=><ExerciseName key={item.exercise_id??item.id??index} exercise={item} style={styles.composerSavedExercises}/>)}</View> : <Text style={styles.composerSavedExercises}>Aucun mouvement</Text>}
              </View>
            ))}
            {todayComposer.draft?.mechanic?.title ? (
              <Text style={styles.composerSavedMechanic}>WOD · {todayComposer.draft.mechanic.title}</Text>
            ) : null}
            <Text style={styles.composerSavedPending}>
              Tes choix sont conservés. UGEROD finalisera séries, répétitions, récupérations et mécanique pour le player après ton check-in.
            </Text>
          </View>
        ) : null}
        {composerReadError ? (
          <Text style={styles.composerReadError}>
            Impossible de vérifier si une séance composée est prévue aujourd'hui.
            La génération automatique est suspendue pour protéger tes choix.
          </Text>
        ) : null}

        {hasExistingSession&&!replacingExisting?<View style={styles.sessionActions}>
          <CreationActionButton primary icon="play-outline" title={todayComposer&&workout.sessionId!==todayComposer.sessionId?'Reprendre une autre séance':'Reprendre ma séance'}
            onPress={()=>router.replace({pathname:'/workout/session',params:{sessionId:workout.sessionId}})}/>
          {!todayComposer&&checkinAvailable?<CreationActionButton icon="refresh-outline" title="Préparer une nouvelle séance" onPress={()=>{setNav(initialCheckinNav());setReplacingExisting(true);scrollTarget.current=0;}}/>:null}
        </View>:null}
        {composerLoading?<View style={styles.sessionActions}><ActivityIndicator color={colors.accent}/><Text style={styles.focusHelp}>Vérification de ta séance du jour…</Text></View>:null}
        {composerSelectionRequired&&!composerLoading&&!composerReadError?<Text style={styles.focusHelp}>Choisis la séance à préparer ci-dessus.</Text>:null}

        {showCheckin?<View style={styles.progressiveCheckin} onLayout={event=>{checkinY.current=event.nativeEvent.layout.y;scrollToActiveCheckin();}}>
          <View style={styles.stepMeta} accessibilityLabel={'Étape '+(nav.active+1)+' sur '+CHECKIN_STEPS.length}>
            <View style={styles.stepTrack}>
              {CHECKIN_STEPS.map((key,i)=><View key={key} style={[styles.stepSegment,{backgroundColor:i===nav.active?colors.secondaryAccent:sectionCompleted(i)?colors.accent:colors.border}]}/>)}
            </View>
            <Text style={styles.stepMetaText}>{nav.active+1}/{CHECKIN_STEPS.length}</Text>
          </View>

          {CHECKIN_STEPS.map((key,i)=><CreationProgressiveSection key={key} variant="daily" index={i} title={sectionTitles[i]} shortTitle={sectionTitles[i]}
            summary={i<=nav.revealed?sectionSummaries[i]:null} active={nav.active===i} completed={sectionCompleted(i)} locked={i>nav.revealed}
            onOpen={()=>revealCheckinStep(i)} onLayout={event=>{sectionLayouts.current[i]=event.nativeEvent.layout.y;scrollToActiveCheckin();}}>
            {nav.active===i?<View style={styles.stepContent}>
              {i===0?<DurationControl value={duration} onChange={(next) => updatePreparation({ duration: next })}
                colors={colors} durations={DURATIONS} showTitle={false}/>:null}
              {i===1?<View style={styles.stepContent}>
                <PhotoChoiceGrid items={ENVIRONMENTS} photos={ENVIRONMENT_PHOTOS} value={environmentCode}
                  onChange={selectEnvironment} colors={colors} reselect selectionStyle="routine"/>
                {environmentCode==='OUTDOOR'?<Pressable accessibilityRole="button" onPress={()=>setSheet('location')} style={styles.contextRow}>
                  <View style={styles.flexOne}>
                    <Text style={styles.equipmentSummaryTitle}>{environmentSummary(preparation)}</Text>
                    <Text style={styles.focusHelp}>{outdoorContextComplete?'Modifier le lieu et le terrain':'Préciser le lieu et le terrain'}</Text>
                  </View><Ionicons name="chevron-forward" size={20} color={colors.textSecondary}/>
                </Pressable>:null}
              </View>:null}
              {i===2?<View style={styles.stepContent}>
                <View style={styles.equipmentSummaryRow}>
                  <ExpoImage source={EQUIPMENT_PHOTO} style={styles.equipmentPhoto} contentFit="cover" accessible={false}/>
                  <View style={styles.flexOne}>
                    <Text style={styles.equipmentSummaryTitle}>{environmentSummary(preparation)} · {equipmentSummary}</Text>
                    <Text style={styles.equipmentSummaryCount}>{selectedEquipmentCount}/{referenceEquipment.length} équipements sélectionnés</Text>
                  </View>
                </View>
                {equipmentLoading?<ActivityIndicator color={colors.accent}/>:equipmentNeedsLogin||equipmentError?
                  <Pressable onPress={()=>loadEquipment(environmentCode)} style={styles.errorRow}>
                    <Ionicons name="alert-circle-outline" size={18} color={colors.error}/>
                    <Text style={styles.errorText}>{equipmentNeedsLogin?'Reconnecte-toi pour récupérer ton matériel.':equipmentError} Réessayer.</Text>
                  </Pressable>:<>
                    <View style={styles.quickActions}>
                      <Pressable accessibilityRole="button" accessibilityState={{selected:bodyweightSelected}}
                        onPress={()=>changeEquipment(['Poids du corps'])} style={[styles.equipmentQuickButton,bodyweightSelected&&styles.equipmentChoiceSelected]}>
                        <Text style={[styles.equipmentQuickText,bodyweightSelected&&styles.equipmentChoiceTitleSelected]}>Poids du corps</Text>
                      </Pressable>
                      <Pressable accessibilityRole="button" accessibilityState={{selected:allEquipmentSelected,disabled:referenceEquipment.length===0}}
                        disabled={referenceEquipment.length===0} onPress={selectAllProfileEquipment}
                        style={[styles.equipmentQuickButton,allEquipmentSelected&&styles.equipmentChoiceSelected,referenceEquipment.length===0&&styles.primaryButtonPending]}>
                        <Text style={[styles.equipmentQuickText,allEquipmentSelected&&styles.equipmentChoiceTitleSelected]}>Tout mon matériel</Text>
                      </Pressable>
                    </View>
                    {referenceEquipment.length?<EquipmentGrid items={referenceEquipment} equipment={equipment}
                      onPress={toggleEquipment} styles={styles} colors={colors}/>:<Text style={styles.focusHelp}>Aucun matériel enregistré pour ce lieu.</Text>}
                    <Pressable accessibilityRole="button" onPress={()=>router.push({
                      pathname:'/profile/equipment',params:{returnTo:'/workout/preparation',environment:environmentCode,view:'categories'}
                    })} style={({pressed})=>[styles.addEquipmentButton,pressed&&styles.pressed]}>
                      <Ionicons name="add" size={20} color={colors.accent} accessible={false}/>
                      <Text style={styles.addEquipmentButtonText}>Ajouter du matériel</Text>
                    </Pressable>
                  </>}
              </View>:null}
              {i===3?<View style={styles.stepContent}>
                <Text style={styles.focusHelp}>Comment te sens-tu aujourd’hui ?</Text>
                <View style={styles.energyRow}>
                  {READINESS_OPTIONS.map(item=>{
                    const selected=readinessOption.value===item.value;
                    return <Pressable key={item.value} accessibilityRole="radio" accessibilityState={{selected}}
                      accessibilityLabel={item.label+', '+item.description} onPress={()=>selectReadiness(item.value)}
                      style={[styles.energyCard,selected&&styles.quickButtonSelected]}>
                      <Ionicons name={item.icon} size={25} color={selected?colors.secondaryAccent:colors.textSecondary}/>
                      <Text style={[styles.energyLabel,selected&&styles.quickButtonTextSelected]}>{item.label}</Text>
                    </Pressable>;
                  })}
                </View>
              </View>:null}
              {i===4?<View style={styles.stepContent}>
                <Text style={styles.focusHelp}>{todayComposer
                  ? 'Zones de ta séance planifiée · Modifiables dans Ma semaine.'
                  : 'Optionnel · Tu peux sélectionner plusieurs zones.'}</Text>
                <ComposerMuscleSelector values={preferredRegions} onChange={(regions) => updatePreparation(dailyRegionPatch(regions))}
                  regionToggle={toggleDailyRegion} readOnly={Boolean(todayComposer)} showExtendedMuscles={!todayComposer}
                  colors={colors} fontFamilies={{ ...MANROPE, medium: MANROPE.semiBold }} use3D character={mannequinCharacter} isDark={isDark} stacked />

              </View>:null}
              {i===5?<View style={styles.stepContent}>
                <Text style={styles.focusHelp}>Avant de commencer. Une douleur ou une gêne particulière aujourd’hui ?</Text>
                <Pressable accessibilityRole="radio" accessibilityState={{selected:painConfirmedToday&&painZones.includes('Aucune')}}
                  onPress={confirmNoPain} style={[styles.painChoice,painConfirmedToday&&painZones.includes('Aucune')&&styles.painChoiceSafe]}>
                  <Ionicons name="shield-checkmark-outline" size={23} color={colors.success}/>
                  <View style={styles.flexOne}><Text style={styles.painChoiceTitle}>Aucune gêne</Text></View>
                  <Ionicons name={painConfirmedToday&&painZones.includes('Aucune')?'checkmark-circle':'ellipse-outline'} size={22} color={painConfirmedToday&&painZones.includes('Aucune')?colors.success:colors.textMuted}/>
                </Pressable>
                <Pressable accessibilityRole="button" accessibilityState={{selected:painConfirmedToday&&!painZones.includes('Aucune')}}
                  onPress={openPainZones} style={[styles.painChoice,painConfirmedToday&&!painZones.includes('Aucune')&&{borderColor:colors.secondaryAccent}]}>
                  <Ionicons name="medical-outline" size={23} color={colors.secondaryAccent}/>
                  <View style={styles.flexOne}><Text style={styles.painChoiceTitle}>Signaler une gêne</Text>
                    {painConfirmedToday&&!painZones.includes('Aucune')?<Text style={styles.painChoiceText}>{summarizePain(painZones)}</Text>:null}</View>
                  <Ionicons name="chevron-forward" size={20} color={colors.textMuted}/>
                </Pressable>
              </View>:null}
              <CreationActionButton primary icon={i===5?'arrow-forward-outline':'arrow-down-outline'}
                title={i===5?(todayComposer?preparationPrimaryActionLabel({ hasComposer: Boolean(todayComposer), canGenerate }):replacingExisting?'Générer une nouvelle séance':'Générer ma séance'):'Continuer'}
                disabled={(i===2&&!equipmentReady)||(i===5&&(!painConfirmedToday||equipmentLoading))} onPress={proceedCheckin}/>
            </View>:null}
          </CreationProgressiveSection>)}
        </View>:null}

        {!showCheckin ? <View style={styles.bottomSpace} /> : null}
      </ScrollView>

      <SheetShell
        visible={sheet === 'composer-read-error'}
        title="Connexion à Ma semaine indisponible"
        onClose={() => setSheet(null)}
        styles={styles}
        colors={colors}
      >
        <Text style={styles.sheetHelp}>
          Je ne peux pas vérifier la présence d'une séance composée. Réessaie en rouvrant Preparation
          avant de générer, pour ne pas perdre tes choix.
        </Text>
      </SheetShell>

      <SheetShell
        visible={sheet === 'location'}
        title="Où tu t’entraînes ?"
        onClose={() => setSheet(null)}
        styles={styles}
        colors={colors}
      >
        <View style={styles.choiceGrid}>
          {ENVIRONMENTS.map((item) => (
            <ChoiceChip
              key={item.code}
              label={item.label}
              icon={item.icon}
              selected={environmentCode === item.code}
              onPress={() => selectEnvironment(item.code)}
              styles={styles}
              colors={colors}
            />
          ))}
        </View>

        {environmentCode === 'OUTDOOR' ? (
          <>
            <Text style={styles.subsectionTitle}>1. Choisis le lieu</Text>
            <Text style={styles.sheetHelp}>
              Le lieu donne le contexte général de la séance.
            </Text>
            <View style={styles.choiceGrid}>
              {selectableOutdoorPlaces().map((item) => (
                <ChoiceChip
                  key={item.code}
                  label={item.label}
                  selected={preparation?.outdoorPlaceCode === item.code}
                  onPress={() => selectOutdoorPlace(item)}
                  styles={styles}
                  colors={colors}
                />
              ))}
            </View>

            {placeNeedsTerrain ? (
              <>
                <Text style={styles.subsectionTitle}>
                  2. Quel est principalement le terrain ?
                </Text>
                <Text style={styles.sheetHelp}>
                  On te le demande seulement quand le lieu ne suffit pas. UGEROD s’en sert
                  pour les impacts, les déplacements et les exercices au sol.
                </Text>
                <View style={styles.choiceGrid}>
                  {availableTerrainOptions.map((item) => (
                    <ChoiceChip
                      key={item.code}
                      label={item.label}
                      selected={preparation?.surfaceCode === item.code}
                      onPress={() => selectTerrain(item.code)}
                      styles={styles}
                      colors={colors}
                    />
                  ))}
                </View>
              </>
            ) : null}
          </>
        ) : null}
      </SheetShell>

    </SafeAreaView>
  );
}

function createStyles(colors, isDark) {
  return StyleSheet.create({
    screen: { flex: 1, backgroundColor: colors.background },
    content: { paddingHorizontal: spacing.xl, paddingTop: 8, paddingBottom: 30, width:'100%',maxWidth:620,alignSelf:'center' },
    flexOne: { flex: 1 },
    pressed: { opacity: 0.76 },

    composerChoice:{minHeight:52,flexDirection:'row',alignItems:'center',gap:8,borderWidth:1,borderRadius:10,padding:10},
    composerSavedCard: { marginTop: 18, borderWidth: 1, borderColor: colors.border, borderRadius: 18, backgroundColor: colors.surface, padding: 17 },
    composerSavedKicker: { fontFamily: MANROPE.bold, fontSize: 10, color: colors.accent, letterSpacing: 1 },
    composerSavedTitle: { marginTop: 8, fontFamily: MANROPE.bold, fontSize: 18, color: colors.text },
    composerSavedContext: { marginTop: 6, fontFamily: MANROPE.medium, fontSize: 12, color: colors.textSecondary },
    composerSavedBlock: { marginTop: 13, borderTopWidth: 1, borderTopColor: colors.border, paddingTop: 10 },
    composerSavedBlockTitle: { fontFamily: MANROPE.bold, fontSize: 12, color: colors.text },
    composerSavedExercises: { marginTop: 4, fontFamily: MANROPE.regular, fontSize: 12, lineHeight: 18, color: colors.textSecondary },
    composerSavedMechanic: { marginTop: 12, fontFamily: MANROPE.semiBold, fontSize: 12, color: colors.accent },
    composerSavedPending: { marginTop: 14, fontFamily: MANROPE.medium, fontSize: 12, lineHeight: 19, color: colors.textSecondary },
    composerReadError: { marginTop: 16, color: colors.error, fontFamily: MANROPE.medium, fontSize: 13 },
    header: { minHeight: 70, flexDirection: 'row', alignItems: 'center', gap: 12 },
    headerButton: {
      width: 42,
      height: 42,
      borderRadius: 21,
      alignItems: 'center',
      justifyContent: 'center',
      backgroundColor: colors.surface,
      borderWidth: 1,
      borderColor: colors.border,
    },
    headerCopy: { flex: 1 },
    eyebrow: {
      fontFamily: MANROPE.medium,
      fontSize: 12,
      lineHeight: 16,
      letterSpacing: 0.35,
      color: colors.textSecondary,
    },
    title: {
      fontFamily: 'BebasNeue_400Regular',
      fontSize: 34,
      lineHeight: 38,
      letterSpacing: 0.2,
      color: colors.text,
    },
    dot: { color: colors.secondaryAccent },
    brandIcon: { width: 44, height: 44 },
    checkinContent:{flexGrow:1,paddingBottom:16},
    // Use surplus viewport height between sections; keep the minimum gap and allow scrolling for long steps.
    progressiveCheckin:{marginTop:12,gap:8,flexGrow:1,justifyContent:'space-between'},
    stepMeta:{flexDirection:'row',alignItems:'center',gap:12,marginBottom:5},
    stepMetaText:{fontFamily:MANROPE.medium,fontSize:12,lineHeight:17,color:colors.textSecondary,flexShrink:0},
    stepTrack:{flex:1,flexDirection:'row',gap:5},
    stepSegment:{flex:1,height:5,borderRadius:3},
    stepContent:{gap:12},

    editorialSection: { marginTop: 28, gap: 10 },
    sectionTitle: {fontFamily:'BebasNeue_400Regular',fontSize:25,lineHeight:29,color:colors.text},
    contextRow:{minHeight:54,borderWidth:1,borderColor:colors.border,borderRadius:12,padding:12,flexDirection:'row',alignItems:'center',gap:10},
    equipmentSummaryRow:{minHeight:88,flexDirection:'row',alignItems:'center',gap:12,padding:9,borderRadius:12,backgroundColor:colors.surface},
    equipmentSummaryCount:{fontFamily:MANROPE.medium,fontSize:12,lineHeight:17,color:colors.textSecondary,marginTop:3},
    equipmentPhoto:{width:72,height:72,borderRadius:8},
    equipmentSummaryTitle:{fontFamily:MANROPE.bold,fontSize:15,lineHeight:21,color:colors.text},
    equipmentExpanded:{gap:8},
    energyRow:{flexDirection:'row',gap:8},
    energyCard:{flex:1,minHeight:76,borderWidth:1,borderColor:colors.border,borderRadius:12,backgroundColor:colors.surface,alignItems:'center',justifyContent:'center',gap:7,padding:8},
    energyLabel:{fontFamily:MANROPE.semiBold,fontSize:13,lineHeight:18,color:colors.text,textAlign:'center'},
    equipmentConfirmButton:{minHeight:46,borderRadius:12,backgroundColor:colors.text,alignItems:'center',justifyContent:'center',paddingHorizontal:10},
    focusSection: { marginTop: 28, gap: 10 },
    focusTitle: {
      fontFamily: MANROPE.bold,
      fontSize: 17,
      lineHeight: 22,
      letterSpacing: -0.3,
      color: colors.text,
    },
    focusHelp: {
      marginTop: 4,
      fontFamily: MANROPE.regular,
      fontSize: 14,
      lineHeight: 20,
      color: colors.textSecondary,
    },
    focusRow: { paddingTop: 11, paddingRight: 20, gap: 8 },

    sessionActions: {
      marginTop: 20,
      gap: 10,
    },
    primaryButton: {
      minHeight: 58,
      borderRadius: 16,
      backgroundColor: colors.text,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 9,
    },
    primaryButtonPending: { opacity: 0.66 },
    primaryButtonText: {
      fontFamily: MANROPE.bold,
      fontSize: 17,
      lineHeight: 22,
      letterSpacing: -0.1,
      color: colors.background,
    },
    newSessionButton: {
      minHeight: 54,
      borderRadius: 16,
      borderWidth: 1,
      borderColor: colors.accent,
      backgroundColor: colors.surface,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 9,
    },
    newSessionButtonText: {
      fontFamily: MANROPE.bold,
      fontSize: 15,
      lineHeight: 20,
      letterSpacing: -0.1,
      color: colors.accent,
    },


    modalRoot: {
      flex: 1,
      justifyContent: 'flex-end',
      backgroundColor: 'rgba(0,0,0,0.18)',
    },
    modalBackdrop: {
      ...StyleSheet.absoluteFillObject,
      backgroundColor: 'rgba(0,0,0,0.48)',
    },
    sheetCard: {
      width: '100%',
      maxWidth: 620,
      maxHeight: '86%',
      alignSelf: 'center',
      backgroundColor: colors.background,
      borderTopLeftRadius: 28,
      borderTopRightRadius: 28,
      borderWidth: 1,
      borderBottomWidth: 0,
      borderColor: colors.border,
      overflow: 'hidden',
    },
    sheetHandle: {
      width: 38,
      height: 4,
      borderRadius: 2,
      alignSelf: 'center',
      marginTop: 10,
      backgroundColor: colors.borderStrong,
    },
    sheetHeader: {
      minHeight: 68,
      paddingHorizontal: 20,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'space-between',
      borderBottomWidth: 1,
      borderBottomColor: colors.border,
    },
    sheetTitle: {
      flex: 1,
      paddingRight: 12,
      fontFamily: MANROPE.bold,
      fontSize: 21,
      lineHeight: 28,
      letterSpacing: -0.45,
      color: colors.text,
    },
    sheetClose: {
      width: 40,
      height: 40,
      borderRadius: 20,
      alignItems: 'center',
      justifyContent: 'center',
      backgroundColor: colors.surface,
      borderWidth: 1,
      borderColor: colors.border,
    },
    sheetScrollContent: {
      paddingHorizontal: 20,
      paddingTop: 18,
      paddingBottom: 22,
    },
    sheetHelp: {
      fontFamily: MANROPE.regular,
      fontSize: 14,
      lineHeight: 21,
      color: colors.textSecondary,
    },
    sheetDoneButton: {
      marginHorizontal: 20,
      marginTop: 4,
      marginBottom: 16,
      minHeight: 52,
      borderRadius: 14,
      alignItems: 'center',
      justifyContent: 'center',
      backgroundColor: colors.accent,
    },
    sheetDoneButtonText: {
      fontFamily: MANROPE.bold,
      fontSize: 15,
      color: colors.textOnAccent,
    },
    sheetLoading: {
      minHeight: 100,
      alignItems: 'center',
      justifyContent: 'center',
    },

    subsectionTitle: {
      marginTop: 22,
      fontFamily: MANROPE.bold,
      fontSize: 15,
      lineHeight: 21,
      letterSpacing: -0.2,
      color: colors.text,
    },
    choiceGrid: {
      flexDirection: 'row',
      flexWrap: 'wrap',
      gap: 8,
    },
    choiceChip: {
      minHeight: 44,
      paddingHorizontal: 14,
      paddingVertical: 10,
      borderRadius: 22,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surfaceElevated,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 7,
    },
    choiceChipSelected: { backgroundColor: colors.accent, borderColor: colors.accent },
    choiceChipText: {
      fontFamily: MANROPE.semiBold,
      fontSize: 13,
      lineHeight: 18,
      letterSpacing: -0.1,
      color: colors.textSecondary,
    },
    choiceChipTextSelected: { color: colors.textOnAccent },

    quickActions: { flexDirection: 'row', gap: 8 },
    quickButton: {flex:1,minHeight:44,borderRadius:10,alignItems:'center',justifyContent:'center',paddingHorizontal:6,backgroundColor:colors.surface,borderWidth:1,borderColor:colors.border},
    quickButtonSelected: {backgroundColor:colors.surface,borderColor:colors.secondaryAccent},
    quickButtonText: {fontFamily:MANROPE.semiBold,fontSize:12,lineHeight:17,color:colors.text,textAlign:'center'},
    quickButtonTextSelected:{color:colors.text},
    equipmentQuickButton:{flex:1,minHeight:44,borderRadius:8,alignItems:'center',justifyContent:'center',paddingHorizontal:6,paddingVertical:8,backgroundColor:isDark?colors.surfaceElevated:colors.inputDisabled},
    equipmentQuickText:{fontFamily:MANROPE.semiBold,fontSize:12,lineHeight:17,color:colors.textSecondary,textAlign:'center'},
    equipmentSections:{gap:10},
    equipmentSection:{gap:5},
    equipmentCategoryTitle:{fontFamily:MANROPE.bold,fontSize:11,lineHeight:15,letterSpacing:0.3,color:colors.textSecondary},
    equipmentGrid:{flexDirection:'row',gap:6},
    equipmentSpacer:{flex:1,minWidth:0},
    equipmentChoice:{flex:1,minWidth:0,minHeight:44,paddingHorizontal:10,paddingVertical:8,borderRadius:8,backgroundColor:isDark?colors.surfaceElevated:colors.inputDisabled,flexDirection:'row',alignItems:'center',gap:5},
    equipmentChoiceSelected:{backgroundColor:colors.accentSoft},
    equipmentChoiceCopy:{flex:1,minWidth:0},
    equipmentCheckSlot:{width:18,alignItems:'center',justifyContent:'center'},
    equipmentChoiceTitle:{fontFamily:MANROPE.semiBold,fontSize:12,lineHeight:16,color:colors.textSecondary,textAlign:'left'},
    equipmentChoiceTitleSelected:{color:colors.text},
    equipmentChoiceDetail:{marginTop:2,fontFamily:MANROPE.regular,fontSize:10,lineHeight:14,color:colors.textSecondary,textAlign:'left'},
    addEquipmentButton:{minHeight:48,borderRadius:10,borderWidth:1,borderColor:colors.accent,backgroundColor:colors.background,flexDirection:'row',alignItems:'center',justifyContent:'center',gap:8,paddingHorizontal:12,paddingVertical:10},
    addEquipmentButtonText:{fontFamily:MANROPE.semiBold,fontSize:13,lineHeight:18,color:isDark?colors.text:colors.accent},
    infoRow: {
      marginTop: 14,
      padding: 12,
      borderRadius: 12,
      flexDirection: 'row',
      alignItems: 'flex-start',
      gap: 9,
      backgroundColor: colors.accentSoft,
    },
    infoText: {
      flex: 1,
      fontFamily: MANROPE.regular,
      fontSize: 13,
      lineHeight: 19,
      color: colors.textSecondary,
    },
    errorRow: { marginTop: 14, flexDirection: 'row', alignItems: 'center', gap: 8 },
    errorText: {
      flex: 1,
      fontFamily: MANROPE.regular,
      fontSize: 13,
      color: colors.error,
    },

    readinessStack: { gap: 9 },
    readinessChoice: {
      minHeight: 76,
      padding: 13,
      borderRadius: 14,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surfaceElevated,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 11,
    },
    readinessChoiceSelected: {
      borderColor: colors.accent,
      backgroundColor: colors.accentSoft,
    },
    readinessIcon: {
      width: 42,
      height: 42,
      borderRadius: 21,
      alignItems: 'center',
      justifyContent: 'center',
      backgroundColor: colors.surface,
    },
    readinessTitle: {
      fontFamily: MANROPE.bold,
      fontSize: 15,
      lineHeight: 20,
      color: colors.text,
    },
    readinessDescription: {
      marginTop: 3,
      fontFamily: MANROPE.regular,
      fontSize: 13,
      lineHeight: 18,
      color: colors.textSecondary,
    },

    painChoice: {
      minHeight: 58,
      padding: 13,
      borderRadius: 14,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surfaceElevated,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 10,
    },
    painChoiceSafe: { borderColor: colors.success, backgroundColor: colors.successSoft },
    painChoiceTitle: {
      fontFamily: MANROPE.bold,
      fontSize: 15,
      lineHeight: 20,
      color: colors.text,
    },
    painChoiceText: {
      marginTop: 3,
      fontFamily: MANROPE.regular,
      fontSize: 13,
      lineHeight: 18,
      color: colors.textSecondary,
    },

    bottomSpace: { height: 24 },
  });
}
