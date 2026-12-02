# Research : Sélection multiple et actions groupées

**Date** : 2026-12-02. **Statut** : slice close le 2026-12-02 (validation manuelle de l'utilisateur consignée dans `verification.md`). Les constats de la section 1 viennent de la **lecture** du code d'avant la slice ; T003 a tranché les deux hypothèses AppKit avant de s'en servir.

## 1. Ce que le code fait aujourd'hui (constats)

| Sujet | Constat | Conséquence |
|---|---|---|
| Sélection du modèle | `AppModel.selectedPhotoID: Int64?` (`@Published`, `didSet` : mots-clés, appartenances, vue agrandie, comparaison). Écrit par la grille (liaison), `selectPhoto(after:)`, la comparaison, le retrait de collection (voisine). | **Une seule** valeur lue par toute la 009 et la 010. On **la garde comme photo principale** : aucun lecteur ne change. |
| Grille | `GridCollectionView` (`NSCollectionView`) : `allowsMultipleSelection = false`, `allowsEmptySelection = true`. `selectedID` = `selectionIndexPaths.first` ; `moveSelection` part de `selectionIndexPaths.first` ; `hasSelection` = `!selectionIndexPaths.isEmpty`. | Avec plusieurs index, **`.first` d'un `Set` est arbitraire** : chaque lecture de `.first` devient un bogue possible (section 3). |
| Clic | `mouseDown` appelle `super` puis traite `clickCount == 2` (ouvre la vue agrandie, sous la garde). La sélection d'un clic est celle d'`NSCollectionView`. | On **prend la main** sur le clic pour calculer ancre et principale. |
| Flèches | `GridMove(keyCode:)` si aucun modificateur bloquant (`blockingModifiers`) ; **⇧ n'est pas bloquant** : ⇧ + flèche = flèche. | Reste vrai ; D2 le documente. |
| Garde | `DecisionShortcut.isAllowed` : aucun ⌘ ⌃ ⌥, pas de répétition, grille premier répondeur, fenêtre principale et active, ni feuille ni modal, sélection existante. | ⌘A **a** le modificateur ⌘ : il faut une **variante** de la garde (section 4). |
| Décision | `AppModel.decide` : `catalog.setDecision` (**une** transaction, un identifiant), résultat `changed / unchanged / photoNotFound`, avance si option et `!isComparing`, erreur → `decisionError` (bannière non modale). | Modèle à imiter pour le groupe : même garde, même bannière, même retour du focus. |
| Écriture d'une décision | `Catalog.setDecision` : lit la photo (`src_asset`), compare à l'existant, **n'écrit pas** si identique, copie `lib_id` et `rel_path`, supprime la ligne pour « Sans décision ». | **Extraire** ce corps en fonction statique partagée : le groupe l'appelle dans **sa** transaction. |
| Collections | `Catalog.addPhoto(_:toCollection:)` : une photo, gardes (collection existante, manuelle, photo de la bibliothèque), `INSERT OR IGNORE` (date et chemin d'un membre existant intacts), erreurs typées `CollectionError`. `removePhoto` : `DELETE` de l'appartenance. | L'ajout groupé **boucle** sur `insertMember` dans une transaction. |
| Panneau de droite | `PhotoPreview` : aperçu, `DecisionPanel`, `CollectionMembershipPanel` (croix « Retirer » par collection, menu d'ajout, « Nouvelle collection… »), `KeywordPanel`, `PersonPanel`. Boutons `focusable(false)`. | Le panneau de groupe **remplace** les deux blocs de décision et de collections avec deux photos ou plus. |
| Changement de vue | `replaceScope` ferme la vue agrandie et la comparaison, efface la marque, puis `recomputeDisplayedPhotos` : **la photo sélectionnée reste si elle est encore affichée, sinon la sélection est vidée** ; elle ne passe jamais d'elle-même à une autre. | La règle multi **étend** celle-là (section 5) : principale seule si affichée, sinon vide. |
| Actualisation | `recomputeDisplayedPhotos` est aussi appelé par les observations (collection, arrivée de photos). Aucun signal ne distingue aujourd'hui « changement de vue » de « actualisation ». | Un drapeau posé par `replaceScope` / `select(libraryID:)` avant le recalcul (section 5). |

## 2. Modèle : principale, ensemble, ancre

**Choix** : `selectedPhotoID` reste **la photo principale** et la seule source de vérité de l'aperçu ; l'ensemble (`SelectionState`) vit **à côté**, en mémoire, avec l'ancre et l'ordre d'ajout. Les règles sont **pures** (`SelectionRules`, `CullingMedia`, sans AppKit), comme `ComparePairRules`.

Pourquoi pas un `Set` seul : la photo principale doit être **déterministe** (aperçu, mots-clés, vue agrandie) ; `Set.first` ne l'est pas. Pourquoi pas une liste « principale en tête » : l'ordre d'ajout sert à choisir la nouvelle principale après un ⌘-clic de retrait (« la plus récemment ajoutée »), ce qui est ce que la personne attend (la dernière photo qu'elle a touchée).

**Une seule porte d'écriture** : `AppModel.applySelection(_ state: SelectionState)`. Toute **écriture directe** de `selectedPhotoID` hors de cette porte (liaison de la grille, `selectPhoto(after:)`, comparaison, voisine après retrait) **ramène la sélection à `{id}`** : c'est exactement ce que ces écritures signifient aujourd'hui (une seule photo). Un drapeau `isApplyingSelection` évite l'écho. Cela garde **tous** les appelants existants **inchangés** (FR-030).

**Ancre** : photo de la sélection (S3). ⌘-clic d'**ajout** : l'ancre devient la photo ajoutée. ⌘-clic de **retrait** : l'ancre devient la nouvelle principale. ⇧-clic : l'ancre ne change pas (Finder, Photos : la plage pivote autour de l'ancre).

**⇧-clic remplace, ⌘⇧-clic ajoute** : convention du Finder. Alternative écartée : ⇧-clic qui ajoute toujours (Photos de macOS) — moins sûr : on ne retire jamais une plage par erreur dans l'autre sens.

## 3. La grille AppKit

- `allowsMultipleSelection = true` **uniquement** pour que la collection **dessine** plusieurs cellules sélectionnées. Le **calcul** de la sélection ne vient **pas** du comportement natif d'`NSCollectionView` (ancre et principale propres à l'application) : `GridCollectionView.mouseDown` lit `event.modifierFlags`, trouve l'index sous le pointeur (`indexPathForItem(at:)`) et appelle un rappel `onSelectionGesture(.click / .command / .shift / .commandShift / .emptyArea, id)`. Le modèle applique `SelectionRules` ; la grille **reflète** l'état (`selectionIndexPaths = target`, écho coupé par `isApplying`, comme `applySelection(_ id:)` aujourd'hui).
- Le double-clic reste : le **premier** clic a déjà ramené la sélection à la photo ; le second ouvre la vue agrandie **sous la garde, sans modificateur** (`isAllowed(modifiers: [])`, inchangé). Un double-clic avec ⌘ ou ⇧ n'ouvre rien.
- **Inventaire T002** (avant modification) : `selectedID` et `moveSelection` lisaient `selectionIndexPaths.first`. `hasSelection` lisait `isEmpty`, pas `.first`. Ces deux lectures de `.first` ont été retirées : `selectedID` est la principale transmise par le modèle (sans gestionnaire de geste, l'indice le plus petit, pour les tests à une photo) ; `moveSelection` part de la principale. `selectedPhotoID` reste la principale et toute écriture directe hors `applySelection` ramène la sélection à `{id}`.
- **`NSCollectionView.selectAll(_:)`** (T003, `SelectionSpikeTests`, macOS) : avec `allowsMultipleSelection = true`, `selectAll(_:)` sélectionne toutes les vignettes **sans le modèle**. Un `keyDown` ⌘A remis à la vue est reçu. `performKeyEquivalent` de la fenêtre atteint le premier répondeur. Un champ de saisie premier répondeur ne livre ⌘A ni en `keyDown` ni en `selectAll` à la grille. Réalisation : `keyDown` et `selectAll(_:)` surchargée, même garde (`selectAllKey` : ⌘ seul, pas de répétition, grille premier répondeur, fenêtre active, ni feuille ni modal), **sans** `super`. On n'intercepte pas quand la grille n'est pas le premier répondeur.
- Pas de **rectangle de sélection** (`NSCollectionView` n'en dessine pas) ; **pas de glisser-déposer** : `isDraggable` reste faux (hors périmètre ; un test le vérifie).
- Dessin : la cellule reçoit `isSelected` **et** `isPrimary`. Principale : cadre épais (comme aujourd'hui). Sélectionnée non principale : cadre fin **et** pastille cochée. Le texte d'accessibilité de la vignette ajoute « sélectionnée » / « photo principale ».

## 4. Flèches, avance, raccourcis, garde

- **Flèches sans modificateur** : la cible de `GridMetrics.target` part de la **principale** ; la sélection devient `{voisine}`. **⇧ + flèche** : inchangé (flèche seule) — **D2**. Étendre au clavier demande l'ancre mobile, la plage recalculée à chaque pas, le défilement, les bords : coût moyen, risque moyen, **pas** demandé dans la liste de la personne ; reporté.
- **Avance automatique** : jamais après une action groupée. Raison : la sélection est **le travail en cours** (on enchaîne souvent « Rejeter » puis « Ajouter à… » sur le même groupe) ; avancer la perdrait. Même mécanisme que la 010 : **garde unique dans `decide`**, qui ne touche **pas** à la valeur enregistrée de l'option ; la case est grisée avec explication quand la sélection compte plusieurs photos (comme pendant la comparaison).
- **Garde** : `DecisionShortcut.Environment` inchangé. On ajoute `selectAllKey(keyCode:characters:modifiers:isRepeat:environment:)` : **modificateurs = exactement ⌘** (pas ⌘⇧, ⌘⌥, ⌘⌃), pas de répétition, grille premier répondeur, fenêtre principale et active, ni feuille ni modal. **Sans** l'exigence de sélection existante (⌘A sert aussi à partir de rien). `P` `R` `X` `U` gardent `isAllowed` **tel quel**.
- **Saisie de texte** : le champ de saisie est premier répondeur, donc `window.firstResponder !== grille` : ni ⌘A ni les lettres ne passent. **Panneau** : les boutons sont `focusable(false)` ; un clic ne déplace pas le premier répondeur (la grille garde le focus) ; le menu d'ajout rend le focus par `requestGridFocus()` (comme `addSelectedPhoto`). Le **test de garde** couvre les cinq cas : champ de saisie, feuille, modal, fenêtre inactive, répétition.

## 5. Sélection après changement de vue, de filtre, de bibliothèque, actualisation

Deux événements, **deux règles** (un test par règle) :

| Événement | Règle | Raison |
|---|---|---|
| **Changement de vue** voulu par la personne : `replaceScope`, `select(libraryID:)` (bibliothèque, période, collection, personne, filtre de mot-clé) | `SelectionRules.afterViewChange` : principale seule **si affichée**, sinon vide ; ancre = principale | Une sélection de 40 photos dont 10 seulement restent affichées est **piégeuse** : on agirait sur ce qu'on ne voit pas. Réduire est lisible. |
| **Actualisation** : arrivée ou disparition de photos, observation de la collection, rescan | `SelectionRules.afterRefresh` : **intersection** avec la grille affichée ; si la principale est partie, la plus récemment ajoutée encore présente ; ancre idem | Un rescan **ne doit pas défaire** le travail de sélection ; une photo disparue sort simplement. Rien n'est **ajouté**. |

Réalisation : `replaceScope` et `select(libraryID:)` posent un drapeau `pendingViewChange` **avant** `recomputeDisplayedPhotos` ; celui-ci lit et efface le drapeau, puis appelle l'une ou l'autre règle. Le résultat passe par `applySelection`. **Le message de résultat et « Annuler »** ne sont **pas** liés à la vue (ils visent une cible fixée), sauf le changement de **bibliothèque** qui les ferme.

## 6. Écriture groupée : API, transaction, fil d'exécution

**Catalogue** (`CullingCore`, aucune migration) :

- `Catalog.setDecisions(_ changes: [DecisionChange], at: Date) throws -> GroupDecisionResult` : **une** `pool.write`. Pour chaque changement : même corps que `setDecision` (extrait en `static`), **sans** sous-transaction. `GroupDecisionResult` : `changed`, `unchanged`, `missing` (ordre de la cible), et `previous` (décision d'avant des photos **changées**, relevée **dans** la transaction : base de « Annuler », sans fenêtre de course).
- `Catalog.addPhotos(_ ids: [Int64], toCollection: Int64, at: Date) throws -> GroupMemberAddResult` : **une** `pool.write` ; gardes de collection **une fois** ; par photo : absente de `src_asset` → `missing` ; d'une autre bibliothèque → **lève** `photoInOtherLibrary` (annule tout) ; sinon `insertMember`.
- Sémantique d'une erreur SQL en cours de boucle : GRDB annule la transaction, **rien** n'est écrit. Un test injecte l'erreur par un **déclencheur SQL** (`RAISE(ABORT)`) sur le catalogue **temporaire** du test, au **milieu** de la cible (SC-004, SC-008).
- Le paramètre SQL n'est jamais « une liste d'identifiants » : on boucle ligne par ligne **dans** la transaction, donc **aucune limite de variables SQLite** (999 / 32 766) ne s'applique.

**Fil d'exécution** : l'écriture groupée est **synchrone** sur le fil principal. `SelectionMeasureTests` (M1, M2) et la mesure M3 de la grille ne partent que si `CULLING_SELECTION_MEASURE=1` ; la passe ordinaire les saute et **n'asserte aucune durée**. Seuil documenté : 100 ms. Sans mesure demandée, le choix reste l'écriture synchrone, la cible étant déjà copiée avant l'écriture.

## 7. Photo disparue, erreurs, messages

- **Photo disparue** (absente de `src_asset` à l'écriture) : **ignorée et dite**, les autres écrites (**D6**). Alternative écartée : tout annuler dès qu'une photo manque. Sur une cible de 200 photos dont **une** a disparu à cause d'un rescan, annuler obligerait à tout recommencer sans rien apporter de plus sûr : l'écriture d'une photo absente est **déjà** un « rien écrit » dans la 002 (`photoNotFound`). La photo disparue sort de la sélection **par l'observation** (règle d'actualisation), pas par l'action.
- **Erreur d'écriture** (disque, base verrouillée, corruption) : **tout est annulé** ; la bannière dit « Aucune des N photos n'a été modifiée. ». Pas d'avance, pas de changement de sélection.
- **Erreurs de collection** (supprimée, non manuelle, photo d'une autre bibliothèque) : **tout est annulé** ; textes de `CollectionText` réutilisés, « Rien n'a été ajouté. ».
- **Textes** : un module pur `GroupActionText` (comme `CompareText`) : pluriels, accord (« conservées », « rejetées »), « l'étaient déjà », « n'existent plus ». Test des **libellés exacts** de `contracts/selection-groupee.md`.

## 8. « Annuler » (D5)

- **Pourquoi** : `⌘A` puis une touche de décision par erreur écraserait des **milliers** de décisions **différentes** sans retour possible. Une confirmation systématique casserait le flux de tri ; la **confirmation seulement** si des décisions différentes sont écrasées reste une alternative (écartée : elle interrompt justement le geste le plus fréquent, trier un lot aux états variés).
- **Mécanisme** : le modèle possède un `UndoManager` dédié ; `GridCollectionView.undoManager` le renvoie, ce qui active **Édition > Annuler** et ⌘Z **par la chaîne de répondeurs d'AppKit** (aucun `keyDown` à intercepter). Titre du menu : « Annuler Rejeter 12 photos ». Le bouton du message appelle le même `undo()`. Un niveau : une nouvelle action groupée `removeAllActions()` puis enregistre la sienne.
- **Rétablissement** : `Catalog.setDecisions` avec les décisions d'avant (`previous`) — **la même** fonction transactionnelle. Il incrémente le compteur de révision **comme** toute écriture de décision.
- **Péremption** : `decisionRevision` (compteur du modèle) augmente à **toute** écriture de décision réussie (une photo, un groupe, un rétablissement). L'annulation enregistrée porte la révision **après** son écriture ; si elle diffère, `removeAllActions()` a déjà été appelé et le bouton n'existe plus. Fermer le message, changer de bibliothèque : même effet.
- **T003 (b)** : surcharger `undoManager` sur la **vue** fait que `firstResponder.undoManager` renvoie ce gestionnaire (c'est lui que le menu Édition consulte). `NSWindow.undoManager` ne le renvoie **pas**. Quand le focus est un champ de saisie, ⌘Z utilise le gestionnaire du champ et **n'annule pas** le groupe. On n'intercepte pas ⌘Z dans `keyDown`. Le bouton « Annuler » appelle `model.undoManager.undo()` : c'est le chemin explicite, y compris quand le focus n'est pas la grille.
- **Retirable sans dommage** : `D5` peut être retiré (les tâches T023 à T025 sont **un bloc isolé**) ; le reste de la slice ne dépend pas de lui.

## 9. Panneau de groupe, état mixte, accessibilité

- Avec deux photos ou plus, `PhotoPreview` insère en haut : « **N photos sélectionnées** », l'état du groupe, les quatre boutons, le menu « Ajouter la sélection à une collection ». L'aperçu, les mots-clés et les personnes restent à la **principale**, sous le titre « Photo principale : nom ». `DecisionPanel` et `CollectionMembershipPanel` **ne sont pas** montrés (FR-028, FR-024).
- `GroupDecisionSummary.make(ids:decisions:)` (pur, `CullingMedia`) : comptes par état à partir du dictionnaire `decisions` **observé** (jamais d'une copie optimiste) ; O(n). Une photo absente du dictionnaire = « sans décision ».
- Un état mixte ne marque **aucun** bouton ; un état uniforme marque le bouton correspondant. Texte : « Décisions variées : conservées 5 · à revoir 2 · sans décision 3 » (comptes non nuls seulement). L'accessibilité du groupe lit la même phrase.
- **Disposition** : à la largeur minimale du panneau, les quatre comptes passent à la ligne ; noms de collection tronqués sur une ligne (règle déjà en vigueur, pas de `.fixedSize(horizontal: false, …)`). Test de disposition comme `CompareLayoutTests` ; **le rendu n'est pas vérifié** sans essai graphique.

## 10. Décisions à relire (D1 à D6) et seules décisions bloquantes

| | Sujet | Recommandation | Coût / risque |
|---|---|---|---|
| **D1** | **Retrait groupé d'une collection** | **Reporté** (slice suivante) | Coût **moyen**, risque **moyen**, valeur **plus faible** que l'ajout. Voir ci-dessous. |
| **D2** | ⇧ + flèches (extension au clavier) | **Reporté** ; ⇧ + flèche = flèche | Coût moyen ; non demandé ; chaque cas ajoute des bords. |
| **D3** | « Nouvelle collection avec la sélection » | **Reporté** ; créer la collection puis ajouter | Demande une opération catalogue **créer + ajouter** atomique (nouvelle protection à tester). |
| **D4** | Espace / double-clic avec plusieurs photos | La sélection **devient la photo principale seule**, la vue agrandie s'ouvre | Prévisible et testé ; la sélection est perdue (« Annuler » ne la rend pas). Alternative : Espace sans effet avec plusieurs photos. |
| **D5** | « Annuler » une décision groupée | **Inclus** (bloc isolé T023 à T025) | Coût faible à moyen (`UndoManager`, compteur de révision) ; protège contre ⌘A + touche. |
| **D6** | Photo disparue pendant une action groupée | **Ignorée et dite**, les autres écrites | Alternative : tout annuler. Voir section 7. |

**Retrait groupé (D1), analyse** : (a) dans la collection **affichée**, la grille **rétrécit** : il faut une règle de sélection après retrait (aucune photo restante ? voisine de quoi ? la sélection vient de disparaître de la vue), puis `refreshMemberScopeNow`, défilement, vue agrandie ouverte ; la 005 a **déjà** une règle pour **une** photo (voisine), qui ne se généralise pas à N ; (b) les membres **mis à part en attente de rapprochement** (008) doivent rester ; (c) le retrait n'a **pas** de « Annuler » (l'ajout non plus) ; (d) l'oubli des introuvables (`forgetMissingMembers`) a déjà sa confirmation. Valeur : on retire rarement un groupe ; on **recommence** une collection. Reporté sans perte pour la demande (« ajouter à une collection »).

**Décisions réellement bloquantes** : **aucune** ne bloque la **rédaction** ; deux changeraient la liste de tâches si la relecture les renverse : **D5** (si « Annuler » est refusé : supprimer T023 à T025, SC-012, FR-022, le titre « Annuler » du message) et **D4** (si Espace doit rester sans effet avec plusieurs photos : un test et un garde changent, la spec FR-011 aussi). Les **défauts** ci-dessus s'appliquent sans réponse.

## 11. Découpage (si la relecture juge le chantier trop large)

Une slice, **quatre histoires**, **point de coupe** après l'US2 : US1 (sélection) + US2 (décisions) forment une première livraison **utile**. L'US3 (ajout à une collection) tient en **un menu et une fonction catalogue** une fois l'US2 faite (mêmes cible, transaction, message). Si l'US1 révèle une grille plus fragile que prévu (T002), l'ordre de repli : (1) ne livrer que l'US1 avec ses garanties, **sans** action groupée ; (2) le reste dans une 011b. Le **retrait groupé** et **⇧ + flèches** forment la **012** probable.

## 12. Tests, mutations, démonstration

- **Tout est temporaire** : catalogues et dossiers créés par le test, supprimés ensuite ; **aucune bibliothèque, image, sidecar ni application installée réels** ; événements `NSEvent` construits et **remis directement à la vue** (jamais `CGEvent`, jamais au système).
- **Caractérisation avant** (T002) : photo sélectionnée seule, flèches, avance, vue agrandie, comparaison, collections : **verts sur le code actuel**, puis inchangés.
- **Mutations** (trois au plus, sur copie jetable, somme SHA-256 avant et après), uniquement pour des protections **critiques** : **G01** la cible lue **après** coup (la sélection actuelle remplace la cible fixée) ; **G02** une écriture groupée **sans** transaction commune (un échec laisse un succès partiel) ; **G03** une photo **masquée** reste dans la sélection après un changement de vue. Les comportements restants sont couverts par des tests qui observent le résultat.
- **Démonstration** : `Scripts/demo-library.sh --selection [dossier]` crée `/tmp/culling-demo-selection` : 36 photos synthétiques `vue-01` à `vue-36` (nom et couleur lisibles dans la vignette), plus `vue-37-a-supprimer.jpg`. `--selection-move <dossier> disparition` supprime **cette seule** image, **une fois**. Mêmes refus que les démonstrations précédentes : marqueur, lien symbolique, hors temporaire, dossier non vide, aucun `rm -rf`. Les décisions et la collection se créent **dans l'application** (c'est ce que l'on essaie).

## 13. Reports et limites déclarées

⇧ + flèches (D2) ; retrait groupé (D1) ; nouvelle collection avec la sélection (D3) ; glisser-déposer ; sélection par rectangle ; sélection persistée entre deux lancements ; annuler un **ajout** à une collection ; annuler plusieurs niveaux ; actions groupées sur mots-clés ou personnes ; VoiceOver réel ; sélections de plus de 20 000 photos ; écrans à échelle non entière.
