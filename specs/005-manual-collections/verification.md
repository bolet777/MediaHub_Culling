# Bilan de vérification : 005-manual-collections (close le 2026-12-01)

Ce document distingue quatre choses, qu'il ne faut pas confondre :

1. ce qui est **implémenté** (tâches cochées dans `tasks.md`) ;
2. les **contrôles automatisés** exécutés par l'agent (`swift test`, compilation, contrôle par mutation, un essai du script) ;
3. les **essais manuels réalisés par l'utilisateur**, avec son vrai clavier et sa vraie souris : **sept contrôles, le 2026-12-01** (section 3) ;
4. les **essais manuels encore ouverts** (ceux que personne n'a faits : section 4).

Une tâche cochée ne prouve pas qu'un critère est atteint. Un test automatisé ne remplace pas un essai manuel, et inversement. **L'agent n'a émis aucune touche ni aucun clic système, n'a lancé aucune application et n'a rien installé dans `/Applications`** : les essais de la section 3 sont ceux de l'utilisateur.

Les tests et contrôles ont utilisé des dossiers, fixtures, catalogues et préférences temporaires ; aucune bibliothèque réelle, aucune application installée n'a été ouverte ou lancée.

## Statut de la slice

**Close le 2026-12-01 : implémentée, vérifiée par des tests automatisés (section 2) et validée à la main par l'utilisateur sur sept contrôles (section 3). Commit local dédié, aucun push.**

Réserves conservées : le scénario facultatif des **fichiers disparus** (`--vanish`, geste 9 de `quickstart.md`) **n'a pas été essayé à la main** ; tout ce que la section 4 liste comme non essayé reste ouvert.

## 1. Fonctionnalités implémentées

| Fonctionnalité | Story | Où |
|---|---|---|
| Table `cull_member` (migration `v5`, **seule** table ajoutée) : `collection_id` (clé étrangère, cascade), `asset_id` (**sans** clé étrangère), `added_at`, `rel_path` (copie de contexte), clé primaire `(collection_id, asset_id)`, index sur `asset_id` | US1 | `Catalog.swift`, `CatalogMembers.swift` |
| Créer une collection manuelle vide (« + »), ou depuis la photo sélectionnée (« Nouvelle collection… » du menu) : créée **et** remplie en une transaction, photo capturée à l'ouverture de la feuille ; jamais affichée d'office | US1 | `createManualCollection`, `AppModel.beginCreatingManualCollection`, `submitCollectionDraft` |
| Noms : mêmes règles que la 004, **uniques entre manuelles et intelligentes** (casse ignorée, accents conservés), de la même bibliothèque | US1, US3 | `CollectionName`, `UNIQUE(library_id, name_key)` |
| Section « COLLECTIONS » (au-dessus des collections intelligentes) : une ligne par collection, nom tronqué, nombre de photos **présentes**, marqueur d'avertissement s'il y a des introuvables | US1, US4 | `ManualCollectionSection.swift` |
| Bloc « Collections » du panneau de droite (entre « Votre décision » et les mots-clés, absent sans photo) : collections de la photo avec croix « Retirer », « Dans aucune collection. », menu « Ajouter à une collection… » (entrées cochées inactives, « Nouvelle collection… », jamais une collection intelligente ni d'une autre bibliothèque) | US1, US2 | `CollectionMembershipPanel.swift`, `PhotoPreview.swift` |
| Ajouter la photo sélectionnée (une seule, jamais de doublon) ; plusieurs collections par photo ; garde dans la transaction : collection manuelle, photo existante, **même bibliothèque** | US1 | `addPhoto`, `insertMember` |
| Afficher une collection : la grille montre **exactement** ses membres présents, dans l'ordre de la bibliothèque ; **vue exclusive** avec le filtre et les collections intelligentes (une seule portée) ; sélection hors collection vidée sans en choisir une autre | US1 | `selectManualCollection`, `memberPhotoIDs`, `recomputeDisplayedPhotos` |
| **Quitter** une collection manuelle (« Quitter la collection », clic sur la bibliothèque, « Retirer le filtre ») rend la bibliothèque entière **même sans filtre** : `clearKeywordFilter` est devenu `leaveActiveScope` | US1 | `AppModel.leaveActiveScope` |
| Retirer : par la croix du bloc ou « Retirer de la collection » de la barre ; **voisine** (suivante, sinon précédente, sinon aucune) quand la collection retirée est celle qui est affichée ; clavier rendu à la grille ; aucune décision écrite ; l'avance automatique n'intervient pas ; sélection et vue inchangées depuis une autre vue | US2 | `removeSelectedPhoto(fromCollection:)`, `neighborID(of:)` |
| Renommer et supprimer (menu contextuel, feuille et confirmation de la 004) ; message de suppression propre aux manuelles ; la cascade ne supprime que **les appartenances de cette collection** ; supprimer la collection affichée rend la bibliothèque | US3 | `CollectionDialogs`, `deleteCollection` (inchangée) |
| Membres **introuvables** : conservés, non comptés, non affichés ; marqueur sur la ligne ; message sous la barre avec l'ancien chemin et « aucun rapprochement » ; « Oublier » avec confirmation (seuls les introuvables de la collection) | US4 | `MissingMembersNotice`, `forgetMissingMembers`, `requestForgetMissingMembers` |
| Identité : identifiant supprimé **jamais réutilisé** ; fichier recréé au même chemin après une découverte complète = nouvelle photo dans aucune collection ; renommé = introuvable + nouvelle photo ; dossier introuvable ou inaccessible = **aucun** introuvable ; aucun rapprochement par chemin | US4 | voir section 5 |
| Nombre = `COUNT` de **la même requête SQL** que la grille ; liste, nombres et introuvables lus ensemble par une seule observation, republiée seulement si elle change | US1 | `memberPhotoIDsSQL`, `observeManualCollections` |
| Pas de raccourci clavier d'ajout ni de retrait ; erreurs par la bannière non modale (`keywordError`), jamais d'alerte ; le clavier de la grille n'est pas rendu pendant une feuille ou une confirmation (y compris celle de l'oubli) | transverse | `requestGridFocus` |
| `Scripts/demo-library.sh --vanish [dossier]` : supprime `gothique.tiff`, renomme `branche-a.jpg`, réécrit `reunion-commune.jpg`, **uniquement** dans un dossier créé par le script (marqueur `.culling-demo-fixtures`) | US4 | voir section 2 |

Choix faits là où les documents laissaient un cas ouvert :

- **Marqueur du dossier de démonstration** (ajout par rapport au plan) : le script pose `.culling-demo-fixtures` à la création ; `--vanish` et `vanishForMembership` le **exigent** (contenu exact, fichier ordinaire, pas un lien). Un dossier créé par une version plus ancienne du script est refusé : en créer un nouveau.
- Le message de suppression d'une collection manuelle est celui du contrat (« Seul le regroupement est supprimé… ») ; celui d'une collection intelligente est inchangé.
- Une collection supprimée depuis ailleurs pendant qu'elle est affichée fait quitter la portée (observation de la liste).
- La confirmation d'oubli est attachée par un support distinct de celui de la confirmation de suppression (deux `confirmationDialog` sur la même vue : SwiftUI n'en présente qu'une). **Non essayé visuellement.**

## 2. Contrôles automatisés exécutés par l'agent (2026-12-01)

| Contrôle | Résultat |
|---|---|
| `swift test` (suite complète) | **486 tests**, 0 échec, 3 sautés par construction (`KeywordFixtureExportTests` sans leurs variables d'environnement). `MediaHubCullingTests` 239, `CullingMediaTests` 87, `CullingCoreTests` 160. Base de la slice 004 : 397 tests, 2 sautés (commit `415eb5c`) : **89 tests ajoutés**, aucun existant supprimé ni affaibli (trois listes de tables attendues mises à jour pour `cull_member`) |
| `swift build` | réussi |
| Copie isolée | reconstruite : `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` → `.build/app-test/MediaHubCulling.app` ; **ni installée ni lancée** ; rien dans `/Applications` |
| `git diff` des zones à ne pas toucher | migrations `v1` à `v4`, `upsertPhotos`, `removePhotos`, `setDecision`, `renameCollection`, `deleteCollection`, `SupportedFormats` : **inchangés** (`Catalog.swift` : une migration enregistrée et un commentaire ; `CatalogCollections.swift` : trois fonctions internes devenues non privées et un commentaire) |
| Script `--vanish`, essai **réel, une fois** | dossier jetable créé sous `/tmp` par le script, puis `--vanish` (trois changements annoncés et constatés), second `--vanish` **refusé** sans rien changer ; puis refus constatés : dossier sans marqueur, dossier inexistant, dossier hors `/tmp` (rien créé), dossier lien symbolique, marqueur lien symbolique, fichier nommé lien symbolique (la cible `/etc/hosts` intacte), deux arguments. **Tous les dossiers jetables ont été supprimés ensuite** (seuls ceux créés pour l'essai) |
| Défaut trouvé par cet essai | la garde « dossier temporaire » du code Swift refusait `/private/tmp` (Foundation retire `/private`) ; corrigée par `realpath`, avec un test de régression |

### Contrôle par mutation (T034)

Chaque mutation a été appliquée seule, les tests concernés lancés, puis le fichier restauré (restauration vérifiée par comparaison).

| # | Mutation | Détectée par |
|---|---|---|
| 1 | clé primaire remplacée (doublons possibles) | `ManualCollectionCatalogTests` : 12 échecs (doublon, date et chemin d'origine, ajouts concurrents, schéma) |
| 2 | garde de bibliothèque retirée | `ManualCollectionCatalogTests` : 6 échecs (création + ajout atomique, refus d'une autre bibliothèque) |
| 3 | nombre calculé par une autre requête que la grille | catalogue (4), modèle (2), grille (3) |
| 4 | cascade de suppression retirée | `ManualCollectionCatalogTests` : 4 échecs |
| 5 | rattachement par `rel_path` (ancien chemin retrouvé) | `testAFileRecreatedAtTheSamePathAfterACompleteDiscoveryIsANewPhotoInNoCollection` |
| 6 | piège T004 : quitter sans filtre ne fait rien | modèle (7), grille (1) |
| 7 | voisine : toujours la précédente | modèle (4) |
| 8 | vue non exclusive (le filtre reste) | modèle (4) |
| 9 | garde du clavier ignore la confirmation d'oubli | modèle (1) |
| 10 | un filtre ne remplace pas la collection manuelle | modèle (2) |
| 11 | sélection après retrait non recalculée | modèle et grille |
| 12 | `fixedSize(horizontal: false, vertical: true)` sur le message d'introuvables | `ManualCollectionLayoutTests` : 18 assertions |
| 13 | même `fixedSize` sur un nom du bloc de droite | **non détectée** : le bloc défile, la taille minimale et les colonnes ne changent pas ; ce n'est pas la régression de la slice 003 |

## 3. Essais manuels réalisés par l'utilisateur

**Réalisés par l'utilisateur, le 2026-12-01, sur la copie isolée et le dossier de démonstration préparé par `Scripts/demo-library.sh`**, avec son clavier et sa souris. Il les rapporte **réussis**, sans détail de rendu consigné. Ils sont distincts des tests automatisés.

| # | Contrôle | Résultat rapporté |
|---|---|---|
| 1 | Création d'une collection et ajout de trois photos | réussi |
| 2 | Clavier après le menu d'ajout (flèches et touches de décision aussitôt actives) | réussi |
| 3 | Ouverture d'une collection et sortie | réussi |
| 4 | Retrait d'une photo, avec sélection de la voisine | réussi |
| 5 | Persistance après relancement | réussi |
| 6 | Renommage | réussi |
| 7 | Suppression avec confirmation, sans perte de photos ni de décisions | réussi |

Ce que ces sept contrôles **couvrent** : le menu d'ajout ouvert à la souris et le focus du clavier après un vrai choix de menu (hypothèse de `research.md`, section 4 : le menu ne vole pas le clavier, le repli par feuille de choix n'est pas nécessaire), le clic sur la ligne, la sortie, le retrait avec voisine, un vrai ⌘Q suivi d'un relancement, le renommage et la suppression par le menu contextuel et leurs confirmations.

Ce qu'ils **ne couvrent pas** : voir la section 4. En particulier, le scénario facultatif des fichiers disparus (`--vanish`, ⌘R, marqueur, message d'introuvables, « Oublier ») **n'a pas été essayé à la main**.

## 4. Essais manuels restant à faire

Les tests hors écran prouvent la géométrie de la hiérarchie de vues, le modèle et les événements livrés à un répondeur, **pas le rendu ni les gestes réels** ; les sept contrôles de la section 3 en couvrent une partie, sans détail de rendu consigné.

- **Scénario des fichiers disparus (geste 9 de `quickstart.md`, `--vanish`)** : **non essayé à la main**. Le marqueur d'introuvables sur la ligne, le message avec l'ancien chemin, « Oublier » et sa confirmation (présentée par un support distinct de celle de la suppression), le fichier renommé hors collection, le fichier réécrit en place toujours membre : vérifiés par des tests automatisés seulement.
- Rendu détaillé de la section « COLLECTIONS », du bloc « Collections », de la barre, du message d'introuvables : alignement, lisibilité, troncature, couleurs, marqueur d'avertissement (l'utilisateur n'a rapporté que la réussite des gestes).
- Entrée cochée inactive du menu pour une photo déjà rangée, collection vide (geste facultatif 8), nom refusé : non rapportés comme essayés.
- VoiceOver : libellés des lignes, du bloc, du marqueur, du message ; annonce au changement de collection.
- Performances de grandes collections ; défilement avec des centaines de collections.
- Un outil **réel** qui déplace ou remplace des fichiers pendant une actualisation.

## 5. Critères de réussite, preuve et limite

| Critère | Preuve automatisée | Ce qui n'est pas prouvé |
|---|---|---|
| SC-001 : créer et ranger une première photo en 4 gestes | `testNewCollectionFromAPhotoCapturesThePhotoAndCreatesAndFillsInOneStep` (la création + ajout se fait en une validation de feuille) ; contrôle manuel 1 de l'utilisateur (réussi) | le nombre exact de gestes n'a pas été compté |
| SC-002 : aucun doublon | clé primaire, `INSERT OR IGNORE`, ajouts successifs et concurrents (catalogue), ajout répété (modèle) ; mutation 1 | — |
| SC-003 : relancement, 0 fichier relu | `testMembershipsSurviveARelaunchWithoutRereadingAnything` (nouveau modèle sur le même catalogue), persistance du catalogue ; contrôle manuel 5 de l'utilisateur (réussi) | « 0 fichier relu » n'est pas observable à la main |
| SC-004 : décisions, photos, mots-clés identiques à l'octet près | tables brutes comparées avant et après ajout, retrait, suppression, oubli, échec du catalogue | — |
| SC-005 : ligne == barre == grille | `testTheGridShowsExactlyTheMembers…` (grille réelle hors écran) ; requête commune, mutation 3 | — |
| SC-006 : fichier recréé au même chemin | catalogue (`upsertPhotos` / `removePhotos`) **et** modèle avec la vraie fonction `vanishForMembership` puis la vraie découverte de l'actualisation | un outil réel |
| SC-007 : jamais une autre bibliothèque | catalogue, modèle (collection d'une autre bibliothèque refusée, listes séparées) ; mutation 2 | — |
| SC-008 : une seule table, code existant inchangé | `testOnlyTheSlicesTablesExist`, migration, `git diff` (section 2) | — |
| SC-009 : taille minimale 640 et trois colonnes | `ManualCollectionLayoutTests` (41 collections de noms longs, photo dans 41 collections, barre, message, feuille, confirmations) ; mutation 12 ; les sept contrôles de l'utilisateur n'ont rapporté aucun défaut de disposition | le rendu détaillé ; 41 collections jamais essayées à la main |
| SC-010 : moins de 10 gestes, une commande de préparation | `quickstart.md` : 9 gestes, `Scripts/demo-library.sh <dossier>` ; sept contrôles manuels réussis | le scénario des fichiers disparus (geste 9) n'a pas été essayé |

### Limites d'identité déclarées (I4, I5, I7, I8)

L'identité d'une photo reste son chemin (slices 001 à 004) : cette slice ne la change pas et **ne la présente pas comme résolue**.

- **Identifiant jamais réutilisé** (prouvé par test) : on supprime la photo de plus grand identifiant, la suivante reçoit un identifiant strictement supérieur et `sqlite_sequence` est d'accord. Une appartenance dont la photo a disparu ne peut donc s'attacher à aucune photo créée plus tard ; **cela ne couvre pas** un fichier remplacé sur place.
- **I2, I7, I8 : un fichier remplacé sur place garde son identité et ses appartenances.** Un fichier réécrit au même chemin (même autre photo), ou supprimé puis recréé **sans** découverte complète entre les deux, reste la même ligne : même identifiant, mêmes appartenances, mêmes décisions. L'application ne peut pas le distinguer d'une réécriture. Testé comme un **fait** (`testAFileRewrittenInPlaceKeepsItsIdentityAndItsMemberships`, `testDeletedRenamedAndRewrittenPhotosFollowTheIdentityRulesThroughTheRealDiscovery`), non comme une fonction.
- **I4** : un fichier recréé au chemin d'une photo supprimée, après une découverte complète, est une **nouvelle** photo : dans aucune collection ; l'ancien membre reste introuvable.
- **I5** : un fichier **renommé ou déplacé** apparaît comme une photo disparue (membre introuvable) **et** un nouveau fichier (dans aucune collection). **Aucun rapprochement automatique** : l'utilisateur ajoute le nouveau fichier à la main. Le message le dit.
- Les décisions sont soumises aux mêmes limites (inchangées).
- Chantier d'identité durable (empreinte, rapprochement) : hors périmètre, non traité.

### Écarts avec les documents

- `research.md`, section 4 : l'ouverture du `Menu` n'a pas pu être essayée hors écran ; elle l'a été par l'utilisateur (section 3, contrôles 1 et 2) : le repli par feuille de choix n'est pas nécessaire.
- T012 : « menu d'ajout ouvert » non couvert par un test automatisé (couvert par l'essai manuel).
- Le marqueur `.culling-demo-fixtures` et le refus de `--vanish` hors d'un dossier créé par le script **renforcent** le plan (T030) ; un dossier de démonstration d'une version antérieure du script n'est plus accepté par `--vanish`.
- Contrat `appartenance-et-identite.md`, I10 (photo supprimée pendant que la collection est affichée) : sélection vidée, couverte par `testAPhotoThatVanishesWhileSelectedClearsTheSelectionWithoutChoosingAnotherOne` ; la mention « marqueur, message » est couverte au niveau du modèle (liste et message construits), **pas** au rendu.

## 6. Limites ouvertes

Scénario des fichiers disparus non essayé à la main, rendu détaillé, VoiceOver, performances de grandes collections, identité durable (déplacements, renommages, fichiers remplacés sur place), outil réel d'un autre éditeur : voir sections 4 et 5. Les limites des slices 001 à 004 restent ouvertes.

## Clôture

Validation de l'utilisateur le 2026-12-01 (section 3), puis commit local dédié à la slice (aucun push). La réserve sur le scénario des fichiers disparus reste ouverte.
