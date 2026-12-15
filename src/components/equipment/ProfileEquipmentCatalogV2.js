import React, { useEffect, useMemo, useState } from 'react';
import { ActivityIndicator, Image, Keyboard, KeyboardAvoidingView, Modal, Platform, Pressable, SafeAreaView, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { buildProfileEquipmentView, PROFILE_EQUIPMENT_ENVIRONMENTS } from '../../utils/profileEquipmentCatalogueV2';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';

// Temporary local assets, selected by category, not by exercise. Replace via
// categoryImages once the final six crops are approved.
const DEFAULT_IMAGES = {
  weights: require('../../../assets/editorial-photos/dumbell-2-fonds-bd1cb0d4.webp'),
  structures: require('../../../assets/composer-environments/box.webp'),
  machines: require('../../../assets/composer-environments/gym.webp'),
  cardio: require('../../../assets/composer-environments/conditionning.jpg'),
  functional: require('../../../assets/composer-environments/equipment.webp'),
  mobility: require('../../../assets/editorial-photos/mobilite-home-1844073c.webp'),
};
const h = React.createElement;
const FONTS = { regular: 'Manrope_400Regular', medium: 'Manrope_500Medium', bold: 'Manrope_700Bold', title: 'BebasNeue_400Regular' };
const palette = c => ({background:c.background,surface:c.surface,tile:c.surface,text:c.text,muted:c.textSecondary,line:c.border,kaki:c.accent,cta:c.accent,ctaText:c.textOnAccent,error:c.error});
const initialUi = () => ({ query: '', expanded: ['weights'], showOther: false, overlay: null });

/**
 * Controlled, presentation-only #68 surface. Not a data service.
 * Parent owns account/environment drafts, transaction/validation and saving.
 * selectedIds are equipment IDs, never inventory-row IDs. summaryById values
 * are already formatted by the adapter. renderConfiguration owns fields and
 * calls onValidated only after the parent has committed its local draft.
 * No frontend calculation of an athlete's prescribed weight.
 */
export default function ProfileEquipmentCatalogV2({
  catalog = [], environment = 'HOME', selectedIds = [], summaryById = {},
  configurableIds = [], categoryImages = {}, isDark = true,
  isLoading = false, isSaving = false, canSave = false, saved = false, errorMessage = '',
  onBack, onEnvironmentChange, onToggle, onSave,
  onBeginConfiguration, onCancelConfiguration, renderConfiguration,
  pendingNavigation=null,onConfirmNavigation,onCancelNavigation,onRetry,loadFailed=false,validationMessage='',
}) {
  const [ui, setUi] = useState(initialUi);
  const {colors}=useUgerodTheme();
  const p = palette(colors);
  const busy = isLoading || isSaving || loadFailed;
  const navigationPending=Boolean(pendingNavigation);
  const { query, expanded, showOther, overlay } = ui;
  const selected = useMemo(() => new Set([...selectedIds].map(String)), [selectedIds]);
  const configurable = useMemo(() => new Set([...configurableIds].map(String)), [configurableIds]);
  const view = useMemo(() => buildProfileEquipmentView({ catalog, environment, selectedIds, showOther, search: query }),
    [catalog, environment, selectedIds, showOther, query]);
  const location = PROFILE_EQUIPMENT_ENVIRONMENTS.find(e => e.key === environment)?.label || 'Maison';
  useEffect(() => { setUi(initialUi()); }, [environment]);
  const updateUi = patch => setUi(prev => ({ ...prev, ...patch }));
  const dismiss = () => {
    if(navigationPending){onCancelNavigation?.();return;}
    if (overlay?.kind === 'editor') {
      onCancelConfiguration?.(overlay.item, environment);
      updateUi({ overlay: overlay.fromDrawer ? { kind: 'drawer' } : null });
    } else updateUi({ overlay: null });
    Keyboard.dismiss();
  };
  const openEditor = (item, fromDrawer = false) => {
    if (busy || !selected.has(item.id) || !configurable.has(item.id) || typeof renderConfiguration !== 'function') return;
    if (onBeginConfiguration?.(item, environment) === false) return;
    Keyboard.dismiss();
    updateUi({ overlay: { kind: 'editor', item, fromDrawer } });
  };
  const editorValidated = () => {
    Keyboard.dismiss();
    updateUi({ overlay: overlay?.fromDrawer ? { kind: 'drawer' } : null });
  };
  const text = (value, style, props = {}) => h(Text, { ...props, style: [styles.text, { color: p.text }, style] }, value);
  const icon = (name, color = p.muted, size = 20) => h(Ionicons, { name, size, color });
  const control = (label, name, onPress, extra = {}) => h(Pressable, {
    accessibilityRole: 'button', accessibilityLabel: label, onPress, disabled: busy,
    style: styles.control, ...extra,
  }, icon(name, p.kaki));
  const configurableItem = item => selected.has(item.id) && configurable.has(item.id) && typeof renderConfiguration === 'function';
  const summary = item => summaryById[item.id] || (configurableItem(item) ? 'Non renseigné' : '');
  const tile = item => {
    const checked = selected.has(item.id);
    return h(View, { key: item.id, testID: 'profile-equipment-tile-' + item.id,
      style: [styles.tile, { backgroundColor: p.tile, borderColor: checked ? p.kaki : p.line, borderWidth: checked ? 1.5 : 1 }] },
      h(Pressable, {
        testID: 'profile-equipment-select-' + item.id,
        accessibilityRole: 'checkbox', accessibilityLabel: item.displayName,
        accessibilityState: { checked, disabled: busy }, disabled: busy,
        onPress: () => onToggle?.(item.id, item), style: styles.tileSelection,
      }, text(item.displayName, { fontFamily: FONTS.medium, color:p.text }),
      checked && summary(item) ? text(summary(item), { color: p.muted, fontSize: 11, marginTop: 4 }) : null,
      checked ? h(View,{pointerEvents:'none',accessible:false,style:[styles.ownedMark,{borderColor:p.kaki}]},icon('checkmark',p.kaki,11)) : null),
      configurableItem(item) ? control('Configurer ' + item.displayName, 'options-outline', () => openEditor(item), { testID: 'profile-equipment-configure-' + item.id }) : null);
  };
  const category = section => {
    const searching = Boolean(query.trim());
    const open = searching || expanded.includes(section.key);
    const paired = [];
    for (let i = 0; i < section.items.length; i += 2) {
      paired.push(h(View, { key: section.items[i].id, style: styles.tileRow },
        tile(section.items[i]), section.items[i+1] ? tile(section.items[i+1]) : h(View, { style: styles.tileSpacer })));
    }
    return h(View, { key: section.key, style: [styles.category, { backgroundColor: p.surface, borderColor: p.line }] },
      h(Pressable, { testID: 'profile-equipment-category-' + section.key, accessibilityRole: 'button',
        accessibilityLabel: section.label, accessibilityState: { expanded: open, disabled: searching || busy },
        disabled: searching || busy, style: styles.categoryHeader,
        onPress: () => setUi(prev => ({ ...prev, expanded: prev.expanded.includes(section.key) ? prev.expanded.filter(k => k !== section.key) : [...prev.expanded, section.key] })) },
        h(Image, { accessible: false, source: categoryImages[section.key] || DEFAULT_IMAGES[section.key], resizeMode: 'cover', style: styles.categoryImage }),
        h(View, { style: styles.categoryCopy },
          text(section.label, { fontFamily: FONTS.bold, fontSize: 14 }),
          text(section.selectedCount + '/' + section.items.length + ' sélectionnés', { fontSize: 11, color: p.muted, marginTop: 4 })),
        icon(open ? 'chevron-up' : 'chevron-down', p.muted, 18)),
      open ? h(View, { style: styles.tileGrid }, ...paired) : null);
  };
  const drawer = overlay?.kind === 'drawer';
  const editor = overlay?.kind === 'editor';
  return h(SafeAreaView, { style: [styles.root, { backgroundColor: p.background }] },
    h(View, { style: styles.root, accessibilityElementsHidden: Boolean(overlay)||navigationPending, importantForAccessibility: overlay||navigationPending ? 'no-hide-descendants' : 'auto' },
      h(View, { style: styles.header },
        h(Pressable,{accessibilityRole:'button',accessibilityLabel:'Retour',disabled:isSaving,onPress:()=>onBack?.(),style:styles.control},icon('arrow-back',p.kaki)),
        h(View, { style: styles.headerCopy },
          text('PROFIL', { color: p.muted, fontSize: 11, letterSpacing: 1 }),
          text(['MON MATÉRIEL', h(Text, { key: 'dot', style: { color: '#FF6B19' } }, '.')], { fontFamily: FONTS.title, fontSize: 36, lineHeight: 40 })),
      ),
      h(View, { style: styles.region },
        h(ScrollView, { testID: 'profile-equipment-catalogue-scroll', style: styles.scroll, contentContainerStyle: styles.content,
          showsVerticalScrollIndicator: false, keyboardShouldPersistTaps: 'handled' },
          h(View, { style: styles.tabs },
            ...PROFILE_EQUIPMENT_ENVIRONMENTS.map(e => h(Pressable, { key: e.key,
              testID: 'profile-equipment-location-' + e.key,
              accessibilityRole: 'tab', accessibilityState: { selected: environment === e.key, disabled: isLoading||isSaving },
              disabled: isLoading||isSaving, onPress: () => { if (environment !== e.key) { Keyboard.dismiss(); onEnvironmentChange?.(e.key); } },
              style: [styles.tab, { borderColor: environment === e.key ? p.kaki : p.line, backgroundColor: p.surface }] },
              text(e.label, { fontSize: 11, textAlign: 'center', fontFamily: environment === e.key ? FONTS.bold : FONTS.medium, color: environment === e.key ? p.text : p.muted })))),
          h(View, { style: [styles.search, { backgroundColor: p.surface, borderColor: p.line }] },
            icon('search-outline'),
            h(TextInput, { testID: 'profile-equipment-search', accessibilityLabel: 'Rechercher un équipement',
              value: query, editable: !busy, onChangeText: value => updateUi({ query: value }),
              autoCorrect: false, autoCapitalize: 'none', returnKeyType: 'search', placeholder: 'Rechercher un équipement', placeholderTextColor: p.muted,
              style: [styles.searchInput, { color: p.text }] }),
            query ? control('Effacer la recherche', 'close', () => updateUi({ query: '' })) : null),
          errorMessage ? text(errorMessage, { color: p.error, marginBottom: 12 }, { accessibilityRole: 'alert' }) : null,
          h(View, { style: styles.summaryLine }, text('Équipements disponibles', { fontFamily: FONTS.bold }), text(view.selectedCount + ' sélectionnés', { color: p.muted, fontSize: 11 })),
          loadFailed ? h(Pressable,{accessibilityRole:'button',onPress:onRetry,style:styles.panelClose},text('Réessayer le chargement',{fontFamily:FONTS.bold})) : isLoading ? h(ActivityIndicator, { color: p.kaki, size: 'large', style: { margin: 24 } })
            : h(View, { testID: 'profile-equipment-categories', style: styles.categories }, ...view.sections.map(category),
              view.sections.length ? null : text('Aucun équipement correspondant.', { color: p.muted, padding: 18, textAlign: 'center' }),
              view.hasOther || showOther ? h(Pressable, { testID: 'profile-equipment-exceptions',
                accessibilityRole: 'button', accessibilityState: { expanded: showOther, disabled: busy }, disabled: busy,
                style: styles.exceptions, onPress: () => updateUi({ showOther: !showOther }) },
                icon(showOther ? 'remove' : 'add', p.kaki, 18),
                text(showOther ? 'Masquer les autres équipements' : 'Afficher les autres équipements', { color: p.muted, fontSize: 12 })) : null),
          !busy && !view.selectedCount ? text('Aucun matériel sélectionné. Entraînement au poids du corps.', { color: p.muted, marginTop: 12, fontSize: 12 }) : null),
        // Absolute sibling of ScrollView: no reserved column, no padding change.
        h(Pressable, { testID: 'profile-equipment-floating-tab',
          accessibilityRole: 'button', accessibilityLabel: 'Ouvrir mon inventaire, ' + view.selectedCount + ' équipements',
          disabled: busy, onPress: () => { Keyboard.dismiss(); updateUi({ overlay: { kind: 'drawer' } }); },
          style: [styles.floatingTab, { backgroundColor: p.surface, borderColor: p.kaki }] },
          icon('chevron-back', p.kaki, 19), icon('chevron-back', p.kaki, 19),
          text(String(view.selectedCount), { fontSize: 13, fontFamily: FONTS.bold }))),
      h(View, { style: [styles.footer, { backgroundColor: p.background, borderTopColor: p.line }] },
        h(View, { style: styles.summaryLine },
          h(View, { style: styles.legend }, h(View, { style: [styles.legendSample, { borderColor: p.kaki }] }), text('Matériel de mon inventaire', { color: p.muted, fontSize: 11 })),
          text(view.selectedCount + ' équipements', { color: p.muted, fontSize: 11 })),
        validationMessage ? text(validationMessage,{color:p.error,fontSize:12,marginBottom:8}) : null,
        h(Pressable, { testID: 'profile-equipment-save', accessibilityRole: 'button',
          disabled: !canSave || busy, accessibilityState: { disabled: !canSave || busy },
          onPress: () => onSave?.(), style: [styles.save, { backgroundColor: p.cta, opacity: !canSave || busy ? 0.45 : 1 }] },
          isSaving ? h(ActivityIndicator, { color: p.ctaText }) : text(saved ? 'Matériel enregistré' : 'Enregistrer mon matériel', { color: p.ctaText, fontFamily: FONTS.bold, fontSize: 14 })))),
    h(Modal, { visible: Boolean(overlay)||navigationPending, transparent: true, animationType: 'fade', onRequestClose: dismiss },
      h(KeyboardAvoidingView, { style: styles.modalRoot, behavior: Platform.OS === 'ios' ? 'padding' : undefined },
        h(Pressable, { style: styles.backdrop, accessibilityRole: 'button', accessibilityLabel: 'Fermer le panneau', onPress: dismiss }),
        navigationPending ? h(SafeAreaView,{accessibilityViewIsModal:true,style:[styles.sheet,{backgroundColor:p.surface,padding:18,gap:12}]},text('MODIFICATIONS NON ENREGISTRÉES',{fontFamily:FONTS.title,fontSize:27}),text('Tu peux rester ici pour enregistrer ton matériel, ou quitter sans conserver les changements.',{color:p.muted}),h(Pressable,{accessibilityRole:'button',style:[styles.save,{backgroundColor:p.cta}],onPress:onCancelNavigation},text('Rester et continuer',{color:p.ctaText,fontFamily:FONTS.bold})),h(Pressable,{accessibilityRole:'button',style:[styles.panelClose,{borderColor:p.line,margin:0}],onPress:onConfirmNavigation},text('Quitter sans enregistrer',{fontFamily:FONTS.bold}))) : null,
        drawer ? h(SafeAreaView, { testID: 'profile-equipment-drawer', accessibilityViewIsModal: true, style: [styles.drawer, { backgroundColor: p.surface, borderColor: p.line }] },
          h(View, { style: styles.panelHeader },
            h(View, { style: styles.headerCopy }, text('MON INVENTAIRE', { fontFamily: FONTS.title, fontSize: 28 }), text(location + ' · ' + view.selectedCount + ' équipements', { color: p.muted, fontSize: 12 })),
            control('Fermer mon inventaire', 'close', dismiss)),
          h(ScrollView, { contentContainerStyle: styles.panelContent, keyboardShouldPersistTaps: 'handled' },
            !view.selectedCount ? text('Aucun équipement sélectionné.', { color: p.muted }) : null,
            ...view.inventorySections.map(section => h(View, { key: section.key, style: styles.drawerGroup },
              text(section.label.toUpperCase(), { color: p.muted, fontSize: 11, fontFamily: FONTS.bold }),
              ...section.items.map(item => h(View, { key: item.id, style: [styles.drawerRow, { backgroundColor: p.tile, borderColor: p.line }] },
                h(View, { style: styles.headerCopy }, text(item.displayName, { fontFamily: FONTS.medium }), summary(item) ? text(summary(item), { color: p.muted, fontSize: 11, marginTop: 4 }) : null),
                configurableItem(item) ? control('Configurer ' + item.displayName, 'options-outline', () => openEditor(item, true)) : null,
                control('Retirer ' + item.displayName, 'close', () => onToggle?.(item.id, item))))))),
          h(Pressable, { style: [styles.panelClose, { borderColor: p.line }], accessibilityRole: 'button', onPress: dismiss },
            text('Revenir au catalogue', { fontFamily: FONTS.bold }))) : null,
        editor ? h(SafeAreaView, { testID: 'profile-equipment-editor', accessibilityViewIsModal: true, style: [styles.sheet, { backgroundColor: p.surface }] },
          h(View, { style: [styles.handle, { backgroundColor: p.line }] }),
          h(View, { style: styles.panelHeader },
            h(View, { style: styles.headerCopy }, text(location.toUpperCase(), { color: p.muted, fontSize: 11 }), text(overlay.item.displayName.toUpperCase(), { fontFamily: FONTS.title, fontSize: 29 })),
            control('Annuler la configuration', 'close', dismiss)),
          h(ScrollView, { keyboardShouldPersistTaps: 'handled', contentContainerStyle: styles.panelContent },
            renderConfiguration({ equipment: overlay.item, environment, isDark, onCancel: dismiss, onValidated: editorValidated }))) : null)));
}

const styles = StyleSheet.create({
  root: { flex: 1 },
  text: { fontFamily: FONTS.regular, fontSize: 13 },
  header: { flexDirection: 'row', alignItems: 'center', paddingHorizontal: 14, paddingTop: 10, paddingBottom: 5, gap: 8 },
  headerCopy: { flex: 1, minWidth: 0 },
  region: { flex: 1, position: 'relative' },
  scroll: { flex: 1 },
  content: { paddingHorizontal: 14, paddingBottom: 16 },
  tabs: { flexDirection: 'row', gap: 5, marginBottom: 12 },
  tab: { flex: 1, minHeight: 42, borderRadius: 9, borderWidth: 1, justifyContent: 'center', paddingHorizontal: 2 },
  search: { flexDirection: 'row', alignItems: 'center', borderWidth: 1, borderRadius: 11, paddingHorizontal: 10, gap: 7, minHeight: 46, marginBottom: 15 },
  searchInput: { flex: 1, minWidth: 0, fontFamily: FONTS.regular, fontSize: 13, paddingVertical: 9 },
  summaryLine: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', flexWrap: 'wrap', gap: 6, marginBottom: 9 },
  categories: { gap: 10 },
  category: { borderWidth: 1, borderRadius: 12, overflow: 'hidden' },
  categoryHeader: { minHeight: 74, flexDirection: 'row', alignItems: 'center', paddingRight: 13, gap: 11 },
  categoryImage: { width: 90, height: 74, alignSelf: 'stretch' },
  categoryCopy: { flex: 1, minWidth: 0, paddingVertical: 10 },
  tileGrid: { padding: 8, gap: 7 },
  tileRow: { flexDirection: 'row', gap: 7 },
  tile: { flex: 1, minWidth: 0, minHeight: 73, borderRadius: 9, flexDirection: 'row', alignItems: 'center' },
  tileSpacer: { flex: 1 },
  tileSelection: { flex: 1, minWidth: 0, alignSelf: 'stretch', justifyContent: 'center', paddingLeft: 10, paddingTop:20,paddingBottom:10,paddingRight: 8 },
  ownedMark:{position:'absolute',top:5,right:6,width:15,height:15,borderRadius:8,borderWidth:1,alignItems:'center',justifyContent:'center'},
  control: { minWidth: 44, minHeight: 44, alignItems: 'center', justifyContent: 'center' },
  exceptions: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', padding: 9, gap: 5 },
  floatingTab: { position: 'absolute', top: '60%', right: 0, zIndex: 20, elevation: 8, width: 40, minHeight: 80, borderWidth: 1, borderTopLeftRadius: 10, borderBottomLeftRadius: 10, alignItems: 'center', justifyContent: 'center', gap: 0 },
  footer: { paddingHorizontal: 14, paddingTop: 10, paddingBottom: 10, borderTopWidth: 1 },
  legend: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  legendSample: { width: 12, height: 12, borderWidth: 1.5, borderRadius: 3 },
  save: { borderRadius: 12, minHeight: 52, alignItems: 'center', justifyContent: 'center' },
  modalRoot: { flex: 1, justifyContent: 'flex-end' },
  backdrop: { ...StyleSheet.absoluteFillObject, backgroundColor: 'rgba(0,0,0,0.55)' },
  drawer: { alignSelf: 'flex-end', width: '88%', maxWidth: 440, height: '100%', borderLeftWidth: 1 },
  panelHeader: { flexDirection: 'row', alignItems: 'center', gap: 6, paddingHorizontal: 16, paddingTop: 12, paddingBottom: 12 },
  panelContent: { paddingHorizontal: 14, paddingBottom: 16, gap: 14 },
  drawerGroup: { gap: 7 },
  drawerRow: { minHeight: 54, flexDirection: 'row', alignItems: 'center', borderWidth: 1, borderRadius: 9, paddingLeft: 10, paddingVertical: 4 },
  panelClose: { minHeight: 46, borderRadius: 24, borderWidth: 1, margin: 14, alignItems: 'center', justifyContent: 'center' },
  sheet: { alignSelf: 'stretch', maxHeight: '90%', borderTopLeftRadius: 20, borderTopRightRadius: 20 },
  handle: { width: 36, height: 4, marginTop: 10, borderRadius: 2, alignSelf: 'center' },
});
