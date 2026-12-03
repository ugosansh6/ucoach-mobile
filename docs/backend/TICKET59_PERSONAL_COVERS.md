# #59 — Couvertures des contenus personnels

## Stockage et droits

Le bucket `personal-covers` est privé. Les objets sont des JPEG de 450 000 octets au maximum. `personal_cover_records` contient la révision, le visuel ou la référence de la photo par compte et contenu. La lecture de la table et l’accès à l’objet exigent le compte propriétaire. Les URLs signées expirent après trois minutes et le client les renouvelle sur les écrans concernés. Les images privées restent en cache mémoire. Le client ne possède aucun droit d’écriture Storage ni de clé de service.

La fonction Edge `personal-cover` valide le jeton avec Supabase Auth, vérifie le contenu et l’identité du propriétaire, réencode les pixels pour supprimer EXIF, XMP et commentaires, puis téléverse sous un nom unique. La transaction `personal_cover_commit_v1` compare la révision attendue, publie le nouveau choix et retire l’ancienne référence. Une erreur de transfert ou un conflit laisse la version en vigueur disponible. Une réinitialisation conserve un enregistrement de type `default`, qui empêche une ancienne copie locale de réapparaître après reconnexion.

Une routine archivée conserve sa couverture. Supprimer un modèle retire sa référence. La duplication reprend un visuel de catalogue. La copie d’une routine ou d’un modèle avec une photo personnelle revient à son visuel par défaut, sans réutiliser le fichier source. Le planificateur, les objectifs, les Players et leurs données restent indépendants des couvertures.

## Programmes existants

Les anciennes couvertures stockées par #54 restent intactes. L’action **Importer la couverture de cet appareil** les affiche et les téléverse après confirmation. Les groupes historiques utilisent leur identifiant stable. Le premier enregistrement de la couverture d’un brouillon existant enregistre aussi une copie privée du brouillon V1, composée du titre, de l’objectif et des références aux modèles dans les phases. Les autres appareils peuvent ainsi retrouver le contenu auquel la couverture appartient. Cette copie conserve les mêmes références et le statut brouillon privé. Les brouillons non personnalisés gardent le parcours local de #54. Un nouveau brouillon doit être enregistré une première fois pour disposer de son identifiant sur l’écran de personnalisation.

## Images et validation native

Le sélecteur Web conserve le traitement Canvas. Le natif utilise Expo ImagePicker 17.0.11 et ImageManipulator 14.0.8, versions du SDK 54. Les mêmes commandes ajustent le recadrage 16:9. L’application réduit les fichiers reçus à 960×540 au maximum avant envoi. JPEG, PNG, WebP, HEIC, HEIF et AVIF dépendent du décodeur de la plateforme. Une sélection annulée ne modifie pas le contenu. La caméra Web utilise un flux vidéo local, sans audio. La caméra native utilise le sélecteur système.

Les exports Hermes iOS et Android et la génération des projets natifs ont passé. Android utilise l’identifiant recommandé par Expo, `com.ugosansh.UGEROD`. La recette sur appareil physique doit couvrir le build de développement, la galerie, la caméra, le refus de permission, la prise d’une photo en portrait et le décodage HEIC. L’utilisation d’AVIF et HEIC dépend également du navigateur. Les captures Web utilisent des données de test.

## Nettoyage et opérations DEV

Les migrations DEV `20261203011911_ticket59_private_personal_covers` et `20261203012008_ticket59_cover_cleanup_schedule` sont additives. La seconde installe le mécanisme de maintenance et son secret dans Vault. Le worker réclame des lots de fichiers sans référence, après 24 h pour un transfert abandonné et après 1 h pour un fichier retiré. La suppression passe par l’API Storage. Une erreur laisse une tâche à reprendre. Une revendication de nettoyage empêche de publier le même objet.

L’activation du cron sur DEV est une opération distincte, soumise à arbitrage. Vérifier `cron.job` pour connaître son état. La recette SQL `qa_personal_covers_rollback.sql` simule la sélection des orphelins et annule les données créées. La recette API à deux comptes vérifie l’envoi, la suppression d’EXIF, les URLs signées, les refus d’accès, la réinitialisation et la synchronisation, avec des photos synthétiques de recette.
