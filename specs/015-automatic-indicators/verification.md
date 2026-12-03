# Vérification : calcul automatique des indicateurs

**Date** : 2026-12-03. **Statut** : **close le 2026-12-03**. Tests automatisés au § 3. **Validation manuelle de l'utilisateur le 2026-12-03** au § 5, à distinguer des tests. Elle ne les remplace pas et ne compte pas dans leurs totaux. Commit local dédié, aucun push. La slice 016 n'est pas commencée.

Même formule que les slices 013 et 014 : `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`. JPEG et PNG gardent leurs identifiants. Un HEIC ou HEIF fixe admis garde `srgb8-white-matte-exif-long-edge-1600-imageio-heif`. Les réserves de la slice 014 restent ouvertes. Le commit `a8a91d75b20603fdfb6ebd726873d81557e1c768` les constate ; ses textes de clôture disent que la 015 n'était pas commencée. C'est l'état de ce commit.

## 1. Ce qui a changé

| Fichier | Changement |
|---|---|
| `Sources/CullingMedia/TechnicalJob.swift` | préférence, délai 400 ms, affichage ou attente ou maintien, identifiants admis, écriture optionnelle sous verrou d'annulation, case « Calculer à la sélection » |
| `Sources/MediaHubCulling/TechnicalReadingSession.swift` | une attente, une analyse automatique, priorité du groupe explicite, photo quittée non écrite, attente du décodage de la vue pour l'automatique seulement |
| `Sources/MediaHubCulling/MediaHubCullingApp.swift` | préférence mémorisée, programmation au changement de photo principale, intégration d'une ligne avant la republication du catalogue |
| `Sources/MediaHubCulling/PhotoPreview.swift` | case visible, identifiant `technical-reading-automatic` |
| `Tests/CullingMediaTests/TechnicalAutomaticRulesTests.swift` | règles sans fichier |
| `Tests/MediaHubCullingTests/TechnicalAutomaticAppTests.swift` | parcours sur JPEG temporaires |
| `Tests/CullingMediaTests/TechnicalJobTests.swift` | les deux phrases nouvelles entrent dans le corpus sans verdict |

Pas de migration. Pas de formule nouvelle. Aucun droit de sandbox modifié. Aucune photo personnelle, aucun sidecar, aucun accès à Facet, rien installé dans `/Applications`.

## 2. Comportement livré

La case est cochée quand la préférence n'a jamais été écrite. La couper efface l'attente et annule seulement une analyse automatique en cours. Elle ne masque pas une ligne déjà enregistrée et n'annule pas une demande explicite.

Une ligne valide, dont le fichier correspond et dont l'identifiant de paramètres est encore admis, s'affiche sans nouveau calcul. Une ligne absente, dont le fichier ne correspond plus, ou dont l'identifiant n'est plus admis, masque les nombres. Si cette photo est la principale, l'interrupteur est actif et aucune lecture explicite ne tourne, un calcul part après 400 ms. Une seule analyse automatique, une seule attente : la sélection la plus récente remplace la précédente.

En sélection multiple, seule la principale part automatiquement. En comparaison, seul le volet actif. La vue agrandie suit la photo sélectionnée. Le bouton explicite lit la sélection figée, une à douze photos, et reste utilisable pendant l'automatique. Il annule l'automatique en cours sans l'écrire. L'automatique n'annule pas l'explicite.

Une photo quittée avant la fin n'enregistre pas de nouvelle ligne. L'annulation et l'écriture partagent le même verrou. Une ligne plus ancienne déjà enregistrée reste. Les nombres d'une photo ne sont pas présentés sur une autre.

Un échec pour l'instantané déjà tenté, ou pour un disque qui correspond encore, n'est pas relancé. Un échec « fichier changé » non plus, tant que la ligne de catalogue porte encore cette taille et cette date. « Recalculer les indicateurs » reste le geste explicite. Après une analyse automatique terminée dont la ligne n'est toujours pas montrable, la même photo n'est pas reprogrammée tant qu'elle reste la principale. Annuler une lecture automatique a le même effet jusqu'au prochain changement de principale.

L'automatique attend, par sondages de 50 ms, que la vue agrandie ou le volet actif ait fini un décodage en cours de cette photo. La demande explicite n'attend pas.

## 3. Tests automatisés

Pendant le développement, filtre `TechnicalAutomaticRulesTests|TechnicalAutomaticAppTests|TechnicalJobTests|TechnicalReadingAppTests|TechnicalReadingLayoutTests`. Le premier passage a échoué sur une assertion de `testAStaleReadingHidesItsNumbersAndALeftPhotoIsNotWritten` : elle comparait deux listes de valeurs vides. L'assertion a été reprise. Le test seul est ensuite passé. Les autres suites de ce filtre étaient déjà vertes. Cette correction n'a pas relancé le filtre entier avant la passe complète.

**Passe complète** (`swift test`, 2026-12-03) : **1 281 tests** (`MediaHubCullingTests` 553, `CullingMediaTests` 424, `CullingCoreTests` 304), **40 ignorés par conception**, **0 échec**. La slice en ajoute 13, tous exécutés, aucun ignoré : 4 règles pures, 9 parcours sur une bibliothèque JPEG temporaire. Pas de campagne de mutations. Aucune photothèque réelle.

La clôture de la 014 citait 1 265 tests et 39 ignorés, sans relancer la passe après la correction de la clé de profondeur absente. La passe ci-dessus inclut cette correction et les 13 tests de la 015. L'ignoré supplémentaire est celui de cette correction, quand l'encodeur inscrit une profondeur.

Compilation isolée : `./Scripts/run-app.sh --isolated`, réussie, **non lancée**. Conteneur `.build/app-test/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling.test`, signature de développement déjà portée. La copie habituelle `.build/app/MediaHubCulling.app` n'est pas remplacée par cette commande. Rien dans `/Applications`.

## 4. Ce que ces tests couvrent

| Contrôle | Constat automatisé |
|---|---|
| Cache valide | retour sur la photo : aucun second décodage, mêmes valeurs, bouton de recalcul disponible |
| Défilement | toutes les photos du jeu traversées, seul `vrac/h.jpg` est écrit |
| Photo quittée | la première, bloquée pendant la mesure, n'a pas de ligne ; la suivante en a une |
| Périmé | après ajout d'un octet, l'autre photo ne montre pas ces valeurs ; au retour, le texte est « Cette lecture ne correspond plus au fichier », l'ancienne variance est encore celle enregistrée. Le test s'arrête avant un second calcul |
| Groupe explicite | trois photos figées, la sélection bouge pendant la mesure, les trois sont écrites, la photo d'après ne l'est pas, la décision Conserver d'avant est intacte |
| Sélection multiple | seule la dernière de l'ordre, `c.jpg`, est lue automatiquement |
| Échec | un refus, deux retours sur la photo, toujours un seul décodage ; le bouton explicite en obtient un second, puis une ligne prête |
| Interrupteur | coupé pendant un groupe explicite, le groupe finit ; une photo suivante n'est pas lue ; la ligne déjà prête reste ; un recalcul explicite part encore ; décisions inchangées |
| Comparaison et vue agrandie | seul le volet actif est lu ; après un pas dans la vue agrandie, la nouvelle photo ne montre pas les valeurs de la précédente |
| Préférence | absente : active ; écrite : relue par un second modèle ; décisions et appartenances inchangées |
| HEIC, sans nouveau fichier | identifiant HEIF admis, identifiant JPEG sur une extension HEIC traité comme périmé, `deepColor` non relancé |

## 5. Validation manuelle

**Réalisée par l'utilisateur le 2026-12-03.** Elle est séparée des tests du § 3. Un seul constat, tel qu'il l'a énoncé : les cinq contrôles manuels passent.

- affichage immédiat des résultats existants ;
- calcul après stabilisation de la sélection ;
- priorité de l'analyse explicite ;
- absence de relance en boucle après limitation ;
- désactivation persistante de l'automatisme.

Ce constat ne détaille pas les photos, les vues, ni les étapes. Il ne couvre pas les variantes HEIC ou HDR. Il ne dit pas qu'un fichier changé sans changement de sélection a été essayé.

## 6. Limites

Couleur à l'écran, VoiceOver et rendu de la case ne sont pas couverts par le § 5. Pas de surveillance des fichiers : un fichier qui change sans changement de sélection ne relance pas le calcul automatique. Les nombres qui ne correspondent plus ne sont masqués qu'au prochain affichage du panneau. Un nouveau calcul automatique part quand cette photo redevient la principale, ou quand la case est recochée.

Un échec « fichier changé » dont le catalogue porte encore l'ancienne taille peut s'afficher comme lecture périmée, pas comme le texte de l'échec, parce que le disque ne correspond plus. Il n'est pas relancé tant que cette ligne de catalogue n'a pas bougé.

L'attente du décodage de la vue est un sondage, pas un signal de fin. Elle ne concerne que l'automatique.

Cette slice ne refait pas la campagne HEIC de la 014. Les réserves restent ouvertes : variantes HEIC, HDR, profondeurs indéterminées, carte de gain réelle, 10 bits réel, HEIF d'encodeur non produit, conteneur adapté non vérifié, photothèque réelle. Le § 5 ne les lève pas. Les 13 tests non plus.

La préférence est relue par un second modèle de test. Une demande en mémoire n'existe pas dans ce second modèle. Les lignes de `ai_technical` restent celles déjà persistées par les slices 013 et 014. La slice 016 n'est pas commencée.
