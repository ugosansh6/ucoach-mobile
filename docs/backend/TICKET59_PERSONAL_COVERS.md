# #59 — Couvertures des contenus personnels

## Stockage et droits

Le bucket `personal-covers` est privé. Les objets sont des JPEG de 450 000 octets au maximum. `personal_cover_records` contient la révision, le visuel ou la référence de la photo par compte et contenu. La lecture de la table et l’accès à l’objet exigent le compte propriétaire. Les URLs signées expirent après trois minutes et le client les renouvelle sur les écrans concernés. Les images privées restent en cache mémoire. Le client ne possède aucun droit d’écriture Storage ni de clé de service.

La fonction Edge `personal-cover` valide le jeton avec Supabase Auth, vérifie le contenu et l’identité du propriétaire, réencode les pixels pour supprimer EXIF, XMP et commentaires, puis téléverse sous un nom unique. La transaction `personal_cover_commit_v1` compare la révision attendue, publie le nouveau choix et retire l’ancienne référence. Une erreur de transfert ou un conflit laisse la version en vigueur disponible. Une réinitialisation conserve un enregistrement de type `default`, qui empêche une ancienne copie locale de réapparaître après reconnexion.

Une routine archivée conserve sa couverture. Supprimer un modèle retire sa référence. La duplication reprend un visuel de catalogue. La copie d’une routine ou d’un modèle avec une photo personnelle revient à son visuel par défaut, sans réutiliser le fichier source. Le planificateur, les objectifs, les Players et leurs données restent indépendants des couvertures.

## Programmes existants

Les anciennes couvertures stockées par #54 restent intactes. L’action **Importer la couverture de cet appareil** les affiche et les téléverse après confirmation. Les groupes historiques utilisent leur identifiant stable. Le premier enregistrement de la couverture d’un brouillon existant enregistre aussi une copie privée du brouillon V1, composée du titre, de l’objectif et des références aux modèles dans les phases. Les autres appareils peuvent ainsi retrouver le contenu auquel la couverture appartient. Cette copie conserve les mêmes références et le statut brouillon privé. Les brouillons non personnalisés gardent le parcours local de #54. Un nouveau brouillon doit être enregistré une première fois pour disposer de son identifiant sur l’écran de personnalisation.

Un groupe garde sa couverture tant qu’il contient un modèle d’origine programme. La suppression du dernier modèle remet la couverture du groupe par défaut et fait entrer l’ancienne photo dans la rétention de sept jours. La référence par défaut est conservée pour éviter qu’un ancien visuel local réapparaisse à la recréation du groupe. Les groupes déjà vides avant cette migration restent en l’état.

L’enregistrement d’un brouillon vérifie sa présence sur le compte avant toute écriture. Un brouillon synchronisé s’enregistre à partir de la révision lue et ne bascule pas en stockage local si la connexion échoue. Si le serveur a bien enregistré les mêmes champs malgré une réponse perdue, une nouvelle lecture confirme l’enregistrement. Si les champs ont changé sur un autre appareil, la saisie reste dans l’éditeur et la version distante est conservée. L’utilisateur peut recopier ses changements après avoir rouvert la dernière version. Les modifications non enregistrées restent en mémoire tant que l’éditeur est ouvert. Une modification de couverture seule conserve le contenu du brouillon enregistré.

## Images et validation native

Le sélecteur Web conserve le traitement Canvas. Le natif utilise Expo ImagePicker 17.0.11 et ImageManipulator 14.0.8, versions du SDK 54. Les mêmes commandes ajustent le recadrage 16:9. L’application réduit les fichiers reçus à 960×540 au maximum avant envoi. JPEG, PNG, WebP, HEIC, HEIF et AVIF dépendent du décodeur de la plateforme. Une sélection annulée ne modifie pas le contenu. La caméra Web utilise un flux vidéo local, sans audio. La caméra native utilise le sélecteur système.

Les exports Hermes iOS et Android et la génération des projets natifs ont passé. Android utilise l’identifiant recommandé par Expo, `com.ugosansh.UGEROD`. La recette sur appareil physique doit couvrir le build de développement, la galerie, la caméra, le refus de permission, la prise d’une photo en portrait et le décodage HEIC. L’utilisation d’AVIF et HEIC dépend également du navigateur. Les captures Web utilisent des données de test.

## Nettoyage et opérations DEV

Les migrations DEV `20261203011911_ticket59_private_personal_covers` et `20261203012008_ticket59_cover_cleanup_schedule` installent le stockage et le secret dans Vault. La migration `20261203102247_ticket59_cover_retention_audit` introduit les seuils de **24 heures** pour un import abandonné et de **7 jours** pour une photo retirée. Le passage quotidien est prévu à **03 h 17 UTC** sur DEV, par lots de 100 objets au maximum. Les seuils correspondent à la première date d’éligibilité. Un retard du worker ou un lot plein décale la suppression.

Le worker authentifie l’appel avec le secret conservé dans Vault. Le mode par défaut (`{"mode":"simulate"}`) énumère uniquement les objets éligibles sans modifier la base ni Storage. Le mode `execute` réclame les objets par transaction, les journalise dans `personal_cover_cleanup_log`, puis utilise l’API Storage. Le journal conserve la date et le résultat de chaque tentative, y compris si l’objet est déjà absent ou si la tentative doit être rejouée. Une erreur ou une interruption laisse un fichier à reprendre. Une revendication empêche de réutiliser l’objet comme couverture. La table de journal est réservée aux opérateurs et au rôle de service.

La tâche `personal-cover-cleanup-v1` a été activée sur DEV le 3 décembre 2026 après validation de la contre-revue. La tâche 1 dans `cron.job` est active, avec l’expression `17 3 * * *` et le fuseau GMT. Elle appelle la fonction Edge du projet DEV en mode `execute`. Le premier passage est prévu le 4 décembre à 03 h 17 UTC. Le résultat est consigné dans le [ticket #59](https://github.com/ugosansh6/ucoach-mobile/issues/59).

Le worker refuse l’exécution globale si la tâche est inactive. Une exécution de recette reçoit une liste explicite de chemins dans `paths`. La base vérifie que chaque chemin appartient à un compte de test marqué côté serveur via `auth.users.raw_app_meta_data.cover_cleanup_qa`.

`supabase/tests/qa_personal_covers_rollback.sql` vérifie les seuils, l’absence d’écriture en simulation, le journal, l’isolation des comptes et la suppression du dernier modèle dans une transaction annulée. `scripts/qa-personal-program-drafts.cjs` couvre l’échec réseau, les conflits de révision, la réponse perdue après validation distante et l’absence de double écriture. La recette API précédente à deux comptes couvre les uploads, l’EXIF, les URLs signées, les réinitialisations et la synchronisation avec des images synthétiques.

### Recette DEV du 3 décembre 2026

| Vérification | Résultat observé |
| --- | --- |
| Migration dans une transaction avec `ROLLBACK`, puis application | Validée sur DEV. Fonction Edge `personal-cover` v2 active. Bucket privé et journal inaccessible au client authentifié. |
| Simulation Edge | Deux candidats parmi six JPEG synthétiques. Six objets encore présents après la simulation et aucune ligne de journal créée. |
| Exécution manuelle avec les deux chemins sélectionnés | Deux suppressions Storage confirmées, deux entrées `deleted` horodatées, aucun résultat hors des fixtures. Lot `743cdacb-798c-4d68-8717-1d3b0a4a7402`. |
| Témoins de rétention | Photo attachée, photo de groupe récemment retirée, import de 23 h et photo retirée depuis 6 jours toujours présents. |
| Cycle d’un groupe de programmes | Photo conservée après la première suppression, puis référence remise par défaut et fichier retiré après la suppression du dernier modèle. |
| Couverture d’un brouillon synchronisé | Une modification de couverture envoyée avec un ancien titre conserve le titre le plus récent sur le serveur. |
| Éditeur Web sous Chromium avec erreurs réseau simulées | À 390 px en clair et 320 px en sombre, une lecture en échec garde la saisie dans l’éditeur. Une réponse perdue après écriture est confirmée par relecture. Un conflit laisse la saisie et la version distante intactes. L’ancienne copie locale reste identique dans les trois cas. |
| Exécution globale et cron | Appel global refusé avec HTTP 403. Zéro tâche planifiée pour ce worker. |

À la fin de cette recette, le compte de test et les quatre objets témoins étaient présents sur DEV. À l’activation du cron, un de ces imports synthétiques était devenu éligible. Pour vérifier le premier passage quotidien, rapprocher la première exécution de la tâche dans `cron.job_run_details`, la réponse du service dans `net._http_response` (conservée six heures) et les entrées du lot dans `personal_cover_cleanup_log`. L’état de la tâche confirme uniquement l’envoi de la requête.
