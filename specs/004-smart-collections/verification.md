# Bilan de vérification : 004-smart-collections (close le 2026-12-01)

Ce document distingue quatre choses, qu'il ne faut pas confondre :

1. ce qui est **implémenté** (tâches cochées dans `tasks.md`) ;
2. les **contrôles automatisés** exécutés par l'agent (`swift test`, compilation) ;
3. les **essais manuels réalisés par l'utilisateur**, avec son vrai clavier et sa vraie souris : **cinq contrôles, le 2026-12-01** (section 3) ;
4. les **essais manuels encore ouverts** (ceux que personne n'a faits).

Une tâche cochée ne prouve pas qu'un critère est atteint. Un test automatisé ne remplace pas un essai manuel, et inversement.

Date : 2026-12-01. Les tests et contrôles de l'agent ont utilisé des dossiers, fixtures, catalogues et préférences temporaires ; aucune bibliothèque réelle, aucune application installée n'a été ouverte ou lancée par l'agent, aucune touche système n'a été émise (les touches des tests sont livrées à un premier répondeur de fenêtre hors écran), rien n'a été installé dans `/Applications`, aucun push.

## Statut de la slice

**Close le 2026-12-01 : implémentée, vérifiée par des tests automatisés, et validée à la main par l'utilisateur sur cinq contrôles (section 3). Commit local dédié, aucun push.**

Réserves conservées : l'essai facultatif d'actualisation (8 → 7 photos, geste 8 de `quickstart.md`) **n'a pas été effectué à la main** ; tout ce que la section 4 liste comme non essayé reste ouvert.

## 1. Fonctionnalités implémentées

| Fonctionnalité | Story | Où |
|---|---|---|
| « Enregistrer comme collection… » dans la barre de filtre quand un filtre ordinaire est actif (jamais sans filtre, jamais dans une collection) ; feuille de nom pré-remplie du dernier composant du mot-clé, modifiable, avec rappel de la règle ; annulable sans effet | US1 | `KeywordFilterBar.swift`, `CollectionSidebar.swift` (`CollectionNameSheet`), `AppModel.beginSavingCollection` |
| Collection intelligente = **une règle** (`file.tag`, `is`, `descendants`, chemin du mot-clé), version 1, JSON canonique ; aucune photo copiée ni référencée | US1 | `Collection.swift`, `cull_collection` (migration `v4-cull-collection`) |
| Noms : espaces de bord retirés, NFC, 1 à 80 caractères, un nom vide ou invisible refusé ; **doublon refusé** (casse ignorée, accents conservés, formes Unicode équivalentes), sans rien écrire ; changer la casse de son propre nom est permis ; deux noms différents peuvent partager une règle | US1, US3 | `CollectionName`, `UNIQUE (library_id, name_key)` |
| Section « COLLECTIONS INTELLIGENTES » sous les bibliothèques, pour la bibliothèque affichée seulement, triée par nom ; chaque ligne : nom, règle en clair, nombre ; aide quand il n'y en a pas | US1 | `CollectionSidebar.swift`, `LibraryWindow.swift` |
| Un clic affiche **exactement** le filtre de la règle (mêmes photos, même ordre, même nombre, mêmes sélection, flèches, touches, avance automatique) ; barre « Collection : nom · n photos sur N » et « Quitter la collection » | US1 | `AppModel.selectCollection`, `applyFilter` partagé |
| Une collection active est effacée par tout autre changement de filtre, le retrait du filtre, le changement de bibliothèque ; un simple filtre n'est jamais pris pour une collection ; le clic sur la bibliothèque affichée quitte une collection mais n'enlève jamais un filtre ordinaire | US1 | `activeCollectionID`, `leaveCollection` |
| Persistance au relancement (liste et nombres depuis le catalogue, 0 fichier relu) | US1 | `observeCollections` |
| Nombre = `COUNT` de **la même requête SQL** que le filtre ; une seule observation pour liste et nombres, republiée seulement si elle change | US1, US2 | `CatalogKeywords.photoIDsSQL`, `CatalogCollections.swift` |
| Suivi des fichiers : après « Actualiser », contenu et nombre suivent (8 → 7) ; nombres provisoires (« 8… ») pendant une lecture ; collection à 0 conservée avec le message de grille vide | US2 | `AppModel.areCollectionCountsProvisional`, `CollectionText.count` |
| Règle non reconnue : conservée octet pour octet, « Règle non reconnue », sans nombre, non cliquable, jamais évaluée ; renommable et supprimable | US2 | `CollectionRule.unrecognized` |
| Renommer (menu contextuel, même feuille) ; supprimer (menu contextuel, confirmation qui dit que photos, décisions et mots-clés ne sont pas touchés) ; supprimer la collection active rend la bibliothèque entière | US3 | `CollectionDialogs`, `AppModel` |
| Échec du catalogue (création, renommage, suppression) : message non modal, rien de fait à moitié, grille et décisions inchangées | US1, US3 | `AppModel.keywordError` |
| Focus et clavier : la feuille et la confirmation sont attachées à la fenêtre ; pendant leur ouverture, le focus n'est pas rendu à la grille ; à la fermeture, il l'est ; les raccourcis de tri ne s'y déclenchent pas | US1 | `requestGridFocus` gardé, `DecisionShortcut` |
| `Scripts/demo-library.sh` : crée le dossier de démonstration (29 photos synthétiques) ; `--refresh` applique une fois les modifications d'un « autre outil » | Polish | voir section 2 |

Choix faits là où les documents laissaient un cas ouvert :

- **Doublons de nom** : refusés avec un message sous le champ (« Ce nom est déjà utilisé dans cette bibliothèque. »), **sans suffixe automatique** ; la feuille reste ouverte pour corriger. L'unicité est tranchée par l'index unique du catalogue, pas seulement par une vérification préalable (deux créations simultanées de noms équivalents : une seule gagne).
- **`Scripts/demo-library.sh`** diffère de la description de T022 : il ne crée pas de dossier par `mktemp -d` et ne copie rien dans le presse-papiers ; il prend un dossier en argument (par défaut `/tmp/culling-demo-collections`), accepté **seulement sous `/tmp` ou `$TMPDIR`**, refuse un dossier non vide, un lien symbolique et un dossier absent pour `--refresh` ; l'option s'appelle `--refresh` (et non `--mutate`). Il ne supprime jamais rien.

Hors périmètre, non touché (vérifié par `git diff`) : `upsertPhotos`, `removePhotos`, `setDecision`, `SupportedFormats`, migrations `v1` à `v3`, `Package.swift` (aucune dépendance ajoutée). `CatalogKeywords.swift` n'a que l'extraction de `photoIDsSQL` (même texte, partagé avec le compteur). Aucun appel d'écriture de fichier ni de métadonnées dans le code de la slice.

## 2. Contrôles automatisés exécutés

**Passe complète finale (2026-12-01)** : `swift build` sans erreur ; `swift test` : **397 tests, 0 échec, 2 sautés par construction** (les deux de `KeywordFixtureExportTests`, sans leurs variables d'environnement) : `MediaHubCullingTests` 194, `CullingMediaTests` 77, `CullingCoreTests` 126. Base de la slice 003 : 331 ; **+66 tests** pour la slice : 26 (`CollectionCatalogTests`), 7 (`CollectionLayoutTests`), 30 (`CollectionModelTests`), 3 (`KeywordGridTests`).

**Ce que ces tests établissent** (`Tests/README.md` détaille chaque fichier) :

- Catalogue : migration `v4` seule table ajoutée, SQL de `v1` à `v3` identique, idempotente ; noms (normalisation, unicité, casse, accents, longueur, simultanéité) ; règle (aller-retour canonique, reconnaissance stricte de la version 1, règle inconnue conservée octet pour octet) ; nombre égal au filtre pour chaque mot-clé des fixtures, descendants compris ; observation sans republication inutile même pendant que l'indexeur écrit ; créer, renommer, supprimer ne touchent ni `cull_decision`, ni `src_asset`, ni les tables de mots-clés (lignes comparées à l'octet près) ; reconstruire l'index laisse les collections intactes.
- Modèle réel, vrai indexeur sur les 29 photos : tous les critères de `spec.md` SC-001 à SC-007 (création en 2 gestes, collection = filtre, relancement sans fichier relu, 8 → 7, nombres provisoires, 0 conservé, règle non reconnue, bibliothèque absente, renommage, suppression avec confirmation, échec du catalogue par déclencheur SQLite réversible, changement de bibliothèque, empreinte du dossier inchangée).
- Grille réelle hors écran : grille d'une collection = grille du filtre, flèches bornées, touches, avance automatique **dans la collection**, sélection sortie des résultats vidée sans autre choix, actualisation dans une collection, suppression de la collection active.
- Disposition (SC-008), vraie `LibraryWindow` hors écran, cadre 1020 × 640 : taille minimale (640), trois colonnes, barre latérale, grille qui défile, avec section vide, 41 collections aux noms et règles très longs, barre « Collection : … » et bouton d'enregistrement, feuille de création (attachée, champ focalisé, saisie sans décision de tri), refus d'un nom, confirmation de suppression, feuille de renommage.
- Script : essayé **une fois** sur des dossiers jetables sous `/tmp`, tous supprimés ensuite : création réussie (41 fichiers, 29 photos) ; refus d'un dossier hors temporaire (`/Volumes/Photos/...`, dossier personnel), non vide, lien symbolique, parent absent, `--refresh` sur un dossier absent ou déjà modifié ; aucun chemin réel n'a été créé.

**Contrôle par mutation** (puis restauration, vérifiée par comparaison avec des sauvegardes) :

| Mutation | Tests qui échouent |
|---|---|
| Un filtre choisi dans la liste n'efface plus `activeCollectionID` | `testChoosingAnotherKeywordInTheList…`, `testCollectionsSurviveARelaunch…`, `testRenamingRefuses…` |
| Le nombre d'une collection vient d'une autre requête que le filtre (plafonné) | au moins 8 tests, dont `testCreatingFromTheFilter…`, `testRefreshingFollows…`, `testCountsAreProvisional…`, `testACollectionGridIsExactlyTheFilterGrid…` |
| La clé de nom devient sensible à la casse (unicité) | 6 tests, dont `testADuplicateNameIsRefused…`, `testRefusedNames…`, `testTheSchemaItselfRefuses…` |
| `fixedSize` sans `lineLimit` sur le texte de la barre « Collection : … » (type de la régression de la slice 003) | `testTheCollectionBarAndTheSaveButtonKeepTheLayoutAtTheNarrowestWindow` |

Deux mutations de disposition **n'ont pas** été détectées, et c'est normal : `fixedSize` sur l'aide de la barre latérale (le `ScrollView` de la barre latérale protège la fenêtre) et `fixedSize` avec `lineLimit(2)` sur le texte de la barre (la hauteur reste bornée). Elles ne reproduisent pas la régression de la slice 003.

**Copie isolée** : reconstruite (`CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build`, signature « Apple Development »), non lancée, rien installé dans `/Applications`.

## 3. Essais manuels réalisés par l'utilisateur

**Le 2026-12-01, par l'utilisateur** (copie isolée de l'application, dossier de démonstration préparé par `Scripts/demo-library.sh`). Ces cinq contrôles sont **ses** constats, rapportés par lui ; l'agent ne les a pas faits et n'en détaille pas d'autres que ceux-ci :

1. Ajout du dossier de démonstration : **réussi**.
2. Création de la collection « Lieux › Architecture », avec 8 photos : **réussi**.
3. Réouverture de la collection, navigation et raccourci `P` : **fonctionnels**.
4. Collection conservée après ⌘Q et relance : **réussi**.
5. Renommage puis suppression, sans perte de photos ni de décisions : **réussi**.

Ils correspondent aux gestes 1 à 7 de `quickstart.md`. Le **geste 8** (actualisation de 8 à 7 photos par `Scripts/demo-library.sh --refresh`) est facultatif et **n'a pas été effectué à la main** : il n'est couvert que par les tests automatisés (`testRefreshingFollowsTheFilesFromEightToSeven…`). Aucune autre observation de l'utilisateur n'est consignée ici (rendu précis, thème, VoiceOver, noms longs, clavier de la feuille) : elles ne sont ni affirmées ni niées.

## 4. Essais manuels encore ouverts

Non constaté par l'utilisateur (ses cinq contrôles de la section 3 ne le mentionnent pas), à voir à la main (`quickstart.md`) si on le souhaite : le **rendu réel** de la section « Collections intelligentes », de la feuille de nom, du menu du **vrai clic droit** et de la confirmation (alignement, noms longs tronqués proprement, thème clair et sombre) ; la tabulation, Entrée et Échap dans la feuille ; la saisie réelle d'un nom accentué ; l'annonce vocale et les libellés lus par **VoiceOver** ; **l'actualisation par le vrai ⌘R après `Scripts/demo-library.sh --refresh` (geste 8, non fait)** ; le comportement de la feuille et de la confirmation dans une fenêtre réelle (focus à la fermeture, application en arrière-plan) ; l'ouverture du dossier `/tmp/...` depuis le sélecteur de dossier.

## 5. Critères de réussite : preuve et limite

| Critère | Preuve automatisée | Limite |
|---|---|---|
| SC-001 : 2 gestes | `testCreatingFromTheFilterGivesTheRow…` (`beginSavingCollection`, `submitCollectionDraft`) | gestes comptés au niveau du modèle ; création à 8 photos **validée à la main** (contrôle 2), nombre de gestes non chronométré |
| SC-002 : collection = filtre | `testSelectingACollectionShowsExactlyTheFilterPhotos…`, `testACollectionGridIsExactlyTheFilterGrid…` | réouverture, navigation et `P` **validés à la main** (contrôle 3) |
| SC-003 : relancement, 0 fichier relu | `testCollectionsSurviveARelaunch…` (`read_at` inchangés, lectures = [0]) | « collection conservée après ⌘Q et relance » : **validé à la main** (contrôle 4) ; « 0 fichier relu » n'est que dans le test |
| SC-004 : 8 → 7 | `testRefreshingFollowsTheFilesFromEightToSeven…` | le « autre outil » est `mutateForRefresh` ; **non essayé à la main** |
| SC-005 : octets identiques, empreinte | `testDeletingNeverTouches…`, `testNothingIsEverWrittenInThePhotoFolder…`, `testCreatingRenamingAndDeletingNeverTouch…` | octets et empreinte : tests seulement ; « renommage puis suppression sans perte de photos ni de décisions » : **validé à la main** (contrôle 5) |
| SC-006 : une seule table | `testMigrationAddsOnlyTheCollectionTable…`, `RelaunchTests`, `KeywordCatalogTests` | — |
| SC-007 : règle inconnue, zéro | `testAnUnrecognizedRule…`, `testACollectionWhoseKeywordDisappears…` | — |
| SC-008 : disposition | `CollectionLayoutTests` (7) | géométrie de la hiérarchie, **pas** un rendu graphique ni un clic réel |
| SC-009 : moins de 10 gestes, une commande | script essayé une fois, `quickstart.md` en 8 gestes | parcours des gestes 1 à 7 **réalisé par l'utilisateur** (section 3) ; geste 8 non fait |

## 6. Limites ouvertes

- Rendu graphique détaillé, VoiceOver : non consignés (section 4). Les cinq contrôles manuels ont passé, mais ne détaillent pas ces points.
- **Performances** : non mesurées (un `COUNT` indexé par collection à chaque écriture de photo de l'indexeur ; une seule observation pour toute la section, voir `research.md`, section 5).
- **Identité** : une collection intelligente ne référence aucune photo et n'aggrave rien ; l'identité d'une photo reste son chemin. Les collections manuelles (slice suivante) devront la traiter.
- Les limites des slices 001 à 003 (IPTC non lu, performances, identité durable, rendu, VoiceOver) ne sont pas traitées ici.
- GRDB n'observe pas les écritures d'une autre connexion SQLite : si un autre outil écrivait directement dans le catalogue de l'application, la liste ne se mettrait pas à jour avant un changement de bibliothèque (les tests en tiennent compte). Aucun autre outil n'écrit dans ce catalogue.
- La règle ne peut aujourd'hui que filtrer par **un** mot-clé ; une version future de l'application lira les règles actuelles (version 1) ; une règle d'une version inconnue reste intacte et inerte.
