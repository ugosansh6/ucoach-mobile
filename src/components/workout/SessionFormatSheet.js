import { hydrateEnvironmentSessionExerciseIds } from '../../services/environmentSessionRuntimeService';
import { checkpointComposerPlayerProgress } from '../../services/composerPlayerProgressService';
import { Ionicons } from '@expo/vector-icons';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ActivityIndicator,
  Modal,
  Pressable,
  SafeAreaView,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';

import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { useWorkout } from '../../contexts/WorkoutContext';
import { MechanicSignature } from '../creation/MechanicCarousel';
import {
  changeWorkoutFormat,
  getWorkoutFormatOptions,
  reloadWorkoutSession,
} from '../../services/sessionMutationService';

function optionTitle(option) {
  return String(
    option?.display_name ??
      option?.option_id ??
      option?.mechanic ??
      'Format'
  );
}

export default function SessionFormatSheet({
  visible,
  onClose,
  onApplied = null,
}) {
  const {
    workout,
    setGeneratedWorkoutPreservingProgress,
  } = useWorkout();
  const { colors } = useUgerodTheme();
  const styles = useMemo(
    () => createStyles(colors),
    [colors]
  );

  const [options, setOptions] = useState([]);
  const [loading, setLoading] = useState(false);
  const [changing, setChanging] = useState(null);
  const changingRef=useRef(false);
  const [error, setError] = useState('');
  const [pendingRefresh,setPendingRefresh]=useState(null);
  const pendingRef=useRef(null);
  const requestRef=useRef(0);
  const [lockedReason,setLockedReason]=useState('');

  const loadOptions = useCallback(async () => {
    if (!workout?.sessionId || pendingRef.current) return;
    const request=++requestRef.current;
    try {
      setLoading(true);
      setError('');
      setOptions([]);
      setLockedReason('');
      const result = await getWorkoutFormatOptions(workout.sessionId);
      if(request!==requestRef.current)return;
      setOptions(result?.options ?? []);
      if(result?.formatLocked)setLockedReason(result?.wodStartedAt?'Le WOD a déjà commencé.':'Nombre de modifications autorisées atteint.');
    } catch (loadError) {
      if(request!==requestRef.current)return;
      setError(loadError?.message ?? 'Impossible de charger les mécaniques.');
      setOptions([]);
    } finally {
      if(request===requestRef.current)setLoading(false);
    }
  }, [workout?.sessionId]);

  useEffect(() => {
    if (!visible) return;
    loadOptions();
    return ()=>{requestRef.current++;};
  }, [loadOptions, visible]);

  useEffect(() => {
    if (visible) return;
    setOptions([]);
    setError('');
    setChanging(null);
    setLockedReason('');
  }, [visible]);

  async function refreshApplied(pending) {
    const {result,option,sessionId,preparationSnapshot,environment}=pending;
    const refreshed=await reloadWorkoutSession({
      confirmComposerProgressRebase:true,sessionId,preparationSnapshot,
    });
    const hydrated=['GYM','OUTDOOR'].includes(environment)
      ?await hydrateEnvironmentSessionExerciseIds(refreshed):refreshed;
    setGeneratedWorkoutPreservingProgress({
      ...hydrated,
      formatChangeCount:Number(result?.format_change_count??hydrated?.formatChangeCount??0),
      formatChangeLimit:Number(result?.format_change_limit??hydrated?.formatChangeLimit??3),
      remainingFormatChanges:Number(result?.remaining_format_changes??hydrated?.remainingFormatChanges??0),
      formatLocked:Boolean(result?.format_locked??hydrated?.formatLocked??false),
    },{resetUnstartedWodRuntime:result?.mutated===true});
    if(typeof onApplied==='function')await onApplied({result,workout:hydrated,option});
    pendingRef.current=null;
    setPendingRefresh(null);
    onClose?.();
  }

  async function retryRefresh(){
    if(changingRef.current||!pendingRef.current)return;
    changingRef.current=true;
    setChanging(pendingRef.current.option.option_id??pendingRef.current.option.mechanic);
    setError('');
    try{await refreshApplied(pendingRef.current);}
    catch{setError('La mécanique a été modifiée, mais la séance n’a pas pu être rechargée. Réessaie.');}
    finally{changingRef.current=false;setChanging(null);}
  }

  async function selectOption(option) {
    if (!option?.selectable || option?.current || changingRef.current || changing ||
        loading || pendingRef.current || !workout?.sessionId ||
        workout?.sessionClosed || ['completed','abandoned'].includes(workout?.status) ||
        workout?.wodStarted || workout?.wodStartedAt || workout?.wodRuntime?.started ||
        workout?.wodRuntime?.finished || workout?.timedRuntimes?.wod?.started) return;

    try {
      changingRef.current=true;
      setChanging(option.option_id ?? option.mechanic);
      setError('');
      await checkpointComposerPlayerProgress(workout);
      const result=await changeWorkoutFormat({
        sessionId:workout.sessionId,mechanic:option.mechanic,variantKey:option.variant_key??null,
      });
      const pending={result,option,sessionId:workout.sessionId,
        preparationSnapshot:workout?.preparationSnapshot??null,
        environment:String(workout?.meta?.environment_code??workout?.meta?.environmentCode??workout?.preparationSnapshot?.environmentCode??'').toUpperCase()};
      pendingRef.current=pending;setPendingRefresh(pending);
      await refreshApplied(pending);
    } catch(changeError) {
      if(pendingRef.current){
        setError('La mécanique a été modifiée, mais la séance n’a pas pu être rechargée. Réessaie.');
      }else{
        if(changeError?.classification==='NOT_RECOMMENDED'){
          setOptions(current=>current.map(item=>item.option_id===option.option_id?{...item,selectable:false,compatible:false,classification:'NOT_RECOMMENDED',rejectionMessage:changeError.message}:item));
        }else if(['LOCKED_AFTER_WOD_START','LOCKED_AFTER_FORMAT_CHANGE_LIMIT'].includes(changeError?.classification)){
          setOptions(current=>current.map(item=>({...item,selectable:false})));
        }
        setError(changeError?.message??'Impossible de changer la mécanique.');
      }
    } finally {
      changingRef.current=false;
      setChanging(null);
    }
  }

  const preventClose=Boolean(changing||pendingRefresh);
  return (
    <Modal
      visible={Boolean(visible)}
      transparent
      animationType="slide"
      onRequestClose={() => !preventClose && onClose?.()}
    >
      <SafeAreaView style={styles.root}>
        <Pressable
          style={styles.backdrop}
          disabled={preventClose}
          onPress={() => onClose?.()}
        />
        <View style={styles.sheet}>
          <View style={styles.handle} />
          <View style={styles.header}>
            <View style={styles.headerCopy}>
              <Text style={styles.title}>Mécanique du WOD</Text>
            </View>
            <Pressable
              disabled={preventClose}
              onPress={() => onClose?.()}
              style={styles.close}
            >
              <Ionicons
                name="close"
                size={20}
                color={colors.text}
              />
            </Pressable>
          </View>

          {error ? (
            <Text style={styles.error}>{error}</Text>
          ) : null}

          {lockedReason?<Text style={styles.subtitle}>{lockedReason}</Text>:null}
          {error&&!loading&&!changing&&(pendingRefresh||options.length===0)?
            <Pressable accessibilityRole="button" onPress={pendingRefresh?retryRefresh:loadOptions} style={styles.retry}>
              <Text style={styles.retryText}>{pendingRefresh?'Recharger la séance':'Réessayer'}</Text>
            </Pressable>:null}
          {loading ? (
            <ActivityIndicator
              color={colors.accent}
              style={styles.loader}
            />
          ) : null}

          <ScrollView
            showsVerticalScrollIndicator={false}
            contentContainerStyle={styles.list}
          >
            {options.map((option) => {
              const key =
                option?.option_id ??
                `${option?.mechanic ?? 'format'}:${option?.variant_key ?? ''}`;
              const disabled =
                !option?.selectable ||
                option?.current ||
                Boolean(changing||pendingRefresh||loading);

              return (
                <Pressable
                  key={key}
                  disabled={disabled}
                  accessibilityRole="button"
                  accessibilityState={{disabled,selected:Boolean(option?.current)}}
                  onPress={() => selectOption(option)}
                  style={[
                    styles.option,
                    disabled &&
                      !option?.current &&
                      styles.disabled,
                  ]}
                >
                  <MechanicSignature mechanic={option?.mechanic} colors={colors} compact />
                  <View style={styles.optionCopy}>
                    <Text style={styles.optionTitle}>
                      {optionTitle(option)}
                    </Text>
                    {option?.description ? (
                      <Text style={styles.optionDescription}>
                        {option.description}
                      </Text>
                    ) : null}
                    {option?.rejectionMessage || option?.classification==='FINAL_VALIDATION_ON_SELECTION' || option?.classification==='PREMIUM_REQUIRED' ? (
                      <Text style={styles.optionDescription}>
                        {option.rejectionMessage??(option.classification==='PREMIUM_REQUIRED'?'Réservée à Premium':'Compatibilité à vérifier lors du choix')}
                      </Text>
                    ) : null}
                  </View>

                  {changing === key ? (
                    <ActivityIndicator
                      size="small"
                      color={colors.accent}
                    />
                  ) : option?.current ? (
                    <Ionicons
                      name="checkmark-circle"
                      size={20}
                      color={colors.secondaryAccent}
                    />
                  ) : (
                    <Ionicons
                      name="chevron-forward"
                      size={18}
                      color={colors.textMuted}
                    />
                  )}
                </Pressable>
              );
            })}
          </ScrollView>
        </View>
      </SafeAreaView>
    </Modal>
  );
}

function createStyles(colors) {
  return StyleSheet.create({
    root: {
      flex: 1,
      justifyContent: 'flex-end',
    },
    backdrop: {
      ...StyleSheet.absoluteFillObject,
      backgroundColor: 'rgba(0,0,0,0.52)',
    },
    sheet: {
      maxHeight: '82%',
      borderTopLeftRadius: 26,
      borderTopRightRadius: 26,
      paddingHorizontal: 20,
      paddingTop: 10,
      paddingBottom: 18,
      backgroundColor: colors.background,
    },
    handle: {
      width: 42,
      height: 4,
      borderRadius: 2,
      alignSelf: 'center',
      marginBottom: 16,
      backgroundColor: colors.border,
    },
    header: {
      flexDirection: 'row',
      alignItems: 'flex-start',
      gap: 12,
    },
    headerCopy: {
      flex: 1,
    },
    eyebrow: {
      fontFamily: 'Manrope_700Bold',
      fontSize: 11,
      color: colors.accent,
    },
    title: {
      marginTop: 3,
      fontFamily: 'Manrope_800ExtraBold',
      fontSize: 24,
      lineHeight: 30,
      color: colors.text,
    },
    subtitle: {
      marginTop: 6,
      fontFamily: 'Manrope_500Medium',
      fontSize: 12,
      lineHeight: 17,
      color: colors.textSecondary,
    },
    close: {
      width: 40,
      height: 40,
      alignItems: 'center',
      justifyContent: 'center',
    },
    error: {
      marginTop: 14,
      fontFamily: 'Manrope_600SemiBold',
      fontSize: 12,
      lineHeight: 17,
      color: colors.error,
    },
    loader: {
      marginTop: 24,
    },
    retry:{minHeight:44,justifyContent:'center'},retryText:{fontFamily:'Manrope_700Bold',fontSize:13,color:colors.secondaryAccent},
    list: {paddingTop:10,paddingBottom:8},
    option: {
      minHeight: 68,
      paddingHorizontal: 2,
      paddingVertical: 12,
      borderBottomWidth: 1,
      borderBottomColor: colors.border,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 12,
    },
    disabled: {
      opacity: 0.72,
    },
    optionCopy: {
      flex: 1,
      minWidth: 0,
    },
    optionTitle: {
      fontFamily: 'Manrope_700Bold',
      fontSize: 14,
      color: colors.text,
    },
    optionDescription: {
      marginTop: 3,
      fontFamily: 'Manrope_500Medium',
      fontSize: 11,
      lineHeight: 16,
      color: colors.textSecondary,
    },
  });
}

