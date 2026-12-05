# Implementation Plan: En-tête compact de la grille

**Branch**: `026-compact-filter-header` (répertoire de la spécification ; cette commande n’a pas créé de branche git) | **Date**: 2026-12-05 | **Spec**: [spec.md](spec.md)

**Input**: [spec.md](spec.md), constitution 2.5.0, maquette `Maquette/filtragecompact.png`.

## Summary

L’en-tête de la grille devient deux lignes : nom et compteur, puis recherche et « Filtres ». Le panneau des critères est une surface de la même fenêtre, ancrée au bouton, sans entrer dans la pile qui mesure la grille. Les décisions, les étoiles, le mot-clé et les formats se préparent dans un brouillon du modèle. « Appliquer » les écrit. Fermer, Échap et le voile les abandonnent. Les pastilles, « Tout effacer » et la recherche restent immédiats et terminent la session pour qu’un ancien brouillon ne les annule pas.

Les deux boutons d’enregistrement ouvrent le dialogue de FR-016 lorsque le brouillon diffère, puis la feuille de nom actuelle. Aucun mode de tri ni d’affichage n’est ajouté. `FilterCriteria`, le catalogue et les scripts de lancement ne changent pas.

## Technical Context

**Language/Version**: Swift 5, macOS 14

**Primary Dependencies**: SwiftUI pour l’en-tête, le panneau et le dialogue. AppKit pour la grille déjà en place. Le panneau n’utilise pas un popover système.

**Storage**: aucun. Pas de table, pas de migration, pas de préférence. Le brouillon vit en mémoire dans `AppModel` et disparaît avec la session.

**Testing**: XCTest, `@testable import MediaHubCulling`. Transitions pures sans fenêtre. Disposition dans une fenêtre hors écran, comme `FilterBarLayoutTests`.

**Stratégie de tests** (constitution, principe VI) : tests ciblés de session et de disposition pendant le travail ; une passe `swift test` et une compilation `swift build` à la fin ; aucune mutation (pas de transaction nouvelle, pas d’écriture de fichier) ; attentes déjà bornées par les aides des tests de disposition ; l’essai visuel de [quickstart.md](quickstart.md) reste distinct des tests.

**Target Platform**: macOS, application sandboxée existante

**Project Type**: application de bureau

**Performance Goals**: ouvrir le panneau ne déplace pas la grille et ne relit pas les fichiers. Appliquer un mot-clé fait une résolution catalogue, comme aujourd’hui, pas une par frappe.

**Constraints**: taille minimale 1 020 × 640 inchangée. `Scripts/run-app.sh` et `Scripts/install-app.sh` inchangés. Pas de commit. Rien dans `/Applications`. Constitution et sandbox inchangées. Aucune écriture dans un dossier de photos.

**Scale/Scope**: un en-tête, un panneau, un dialogue. Les vues, le catalogue, la grille et les raccourcis existants restent.

## Constitution Check

*GATE: passé avant la recherche. Revu après le dessin, plus bas.*

| Principe | Avant la recherche |
|---|---|
| I Trier et retrouver | La barre actuelle reste utilisable. Le gain est la place laissée aux photos. |
| II Application native | SwiftUI pour la structure, AppKit pour la grille. Aucune dépendance nouvelle. |
| III Originaux intacts | Aucune écriture de fichier. L’enregistrement d’une collection reste virtuel. |
| IV Données non confondues | Le brouillon n’est pas une donnée du catalogue. `filters` reste le critère appliqué. |
| V Lectures externes | Aucune lecture nouvelle. La résolution du mot-clé est celle déjà faite à l’application. |
| VI Essais temporaires | Fenêtre hors écran et fonctions pures. L’essai visuel est séparé. |

Pas de violation. Le tableau de complexité ne s’applique pas.

## Project Structure

### Documentation (this feature)

```text
specs/026-compact-filter-header/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/en-tete.md
├── contracts/brouillon.md
├── spec.md
└── checklists/requirements.md
```

`tasks.md` viendra de `/speckit-tasks`. Il n’est pas créé ici.

### Source Code (repository root)

```text
Sources/MediaHubCulling/
├── FilterPanelSession.swift   # transitions pures : ouvrir, éditer, appliquer, abandonner, tenir
├── FilterBar.swift            # en-tête compact, pastilles, panneau, sections
├── KeywordFilterBar.swift     # barres de vue seulement ; plus de contrôles ni de liste inline
├── LibraryWindow.swift        # le bloc d’en-tête ; la grille ne reçoit pas le panneau dans sa pile
├── MediaHubCullingApp.swift   # session, dialogue, application du mot-clé, gardes de focus
└── CollectionSidebar.swift    # le dialogue est présenté à côté des feuilles, une seule à la fois

Sources/CullingCore/FilterCriteria.swift   # inchangé
Scripts/run-app.sh                         # inchangé
Scripts/install-app.sh                     # inchangé

Tests/MediaHubCullingTests/
├── FilterPanelSessionTests.swift   # transitions, sans fenêtre
├── FilterBarModelTests.swift       # modèle : feuille, échec de mot-clé, enregistrement réussi
├── FilterBarLayoutTests.swift      # marqueurs, taille minimale, grille immobile
├── KeywordLayoutTests.swift        # la liste ne réduit plus la grille
└── ViewerLayoutTests.swift         # l’en-tête disparaît toujours ; la session n’est pas vidée
```

**Structure Decision**: l’application existante. La logique de session est un type pur dans `MediaHubCulling`, pas dans `CullingCore`, parce qu’elle ne change pas les règles de filtre. Le catalogue reste appelé seulement au moment d’appliquer un mot-clé nouveau et au moment d’enregistrer une collection.

## Dessin

### En-tête

`LibraryContent.header` et les contrôles de `FilterControls` deviennent un bloc : ligne du nom, ligne recherche + « Filtres », pastilles s’il y en a, messages d’état s’ils ont un texte. `FlowLayout` sert aux pastilles et, sous  la largeur utile, à la seconde ligne. Le champ de recherche prend la place restante sur une ligne large. Son comportement de frappe, d’Entrée et d’Échap reste celui de `FilterSearchField`.

`KeywordFilterBar` garde les barres de vue, l’avertissement IPTC et les membres introuvables. Elle ne contient plus `FilterControls` ni `KeywordListView`.

Le bouton d’enregistrement de l’en-tête et celui du panneau appellent la même fonction. Il reste masqué quand `canSaveCollection` est faux. Le libellé court de l’en-tête a le nom accessible complet. Le marqueur `save-smart-collection` reste, déplacé dans l’en-tête.

### Panneau

Surface dans la colonne centrale, sous le bouton, au-dessus d’un voile qui couvre la grille et la barre latérale. La rangée de l’en-tête, les pastilles, la recherche et « Tout effacer » restent au-dessus du voile et reçoivent leurs clics. Hauteur maximale : espace entre le bouton et le bas de la fenêtre, avec marge. Une seule liste défilante. « Autres filtres » naît repliée ; un format du brouillon se voit sur le titre replié.

La liste des mots-clés est cette section. Sa recherche ne filtre pas la grille. Le surlignage suit le brouillon, pas `filters`, tant que la session est ouverte.

Fermer le panneau par le voile, « Fermer », Échap ou un second clic sur « Filtres » appelle abandonner. « Appliquer » appelle appliquer. Le binding n’est pas un simple interrupteur : la recherche décrit les trois issues.

### Session et dialogue

`FilterPanelSession` décide des transitions de [data-model.md](data-model.md). `AppModel` l’héberge.

- Les méthodes actuelles `toggleDecisionFilter`, `setStarFilter`, `toggleFormatFilter`, `removeFilterChip`, `clearAllFilters` et `setFilterSearchText` continuent d’écrire `filters` tout de suite. Les tests et les pastilles les utilisent.
- Le panneau écrit le brouillon. Il n’appelle ces méthodes qu’à « Appliquer », ou lorsqu’une pastille, « Tout effacer » ou la recherche termine la session.
- `requestGridFocus` refuse aussi la session ouverte et le dialogue. La feuille de nom est déjà refusée.
- `resetFilterBar` et `submitCollectionDraft`, dans le chemin qui appelle `discardFilters`, terminent la session.
- `beginSavingCollection` ne change pas. La nouvelle demande regarde d’abord la session : identique ou absente, elle l’appelle ; différente, elle ouvre le dialogue en tenant la session.
- Le dialogue est une feuille distincte de `CollectionNameSheet`, attachée au même endroit que `CollectionDialogs`, fermée avant d’ouvrir la feuille de nom.

La vue agrandie et la comparaison continuent de retirer l’en-tête. La session passe en tenue, comme `isKeywordListOpen` aujourd’hui, et le panneau revient avec l’en-tête.

### Tri et affichage

Aucun contrôle. `GridMetrics` et l’ordre par chemin relatif ne sont pas touchés.

## Fichiers et risques

| Fichier | Changement | Risque si on se trompe |
|---|---|---|
| `FilterBar.swift` | Remplace les trois popovers et le bouton Mots-clés par le bloc compact et le panneau | Doublon des anciens contrôles, ou pastilles qui lisent le brouillon |
| `KeywordFilterBar.swift` | Retire les contrôles et la liste inline | Les barres de vue disparaissent, ou la liste réduit encore la grille |
| `LibraryWindow.swift` | Branche le bloc ; le voile ne couvre pas l’en-tête | Le panneau pousse la grille ; un clic de pastille est perdu |
| `MediaHubCullingApp.swift` | Session, dialogue, garde de focus, fin de session dans `discardFilters` | Un enregistrement réussi restaure les pastilles ; le focus quitte le panneau au retour de la fenêtre |
| `CollectionSidebar.swift` | Présente le dialogue sans le mêler à `collectionDraft` | Deux feuilles à la fois, ou Échap de la feuille abandonne le brouillon |
| `FilterCriteria.swift` | Aucun | Changer les combinaisons ou le schéma |
| `FilterBarLayoutTests.swift` | Marqueurs nouveaux ; anciens boutons absents de l’en-tête fermé | Le test exige encore `decision-filter-button` dans la barre fermée |
| `KeywordLayoutTests.swift` | Ouvrir les mots-clés ne raccourcit plus la grille | On « répare » le test en remettant la liste dans la pile |
| `ViewerLayoutTests.swift` | Plus de `keyword-list-button` dans l’en-tête ; l’en-tête disparaît toujours | La vue agrandie garde un trou, ou vide le brouillon |
| `FilterBarModelTests.swift` | Les appels directs restent immédiats ; nouveaux cas de dialogue | Rendre `toggleDecisionFilter` provisoire casse la suite 024 |

Les tests qui appellent `beginSavingCollection()` directement continuent d’ouvrir la feuille sur les critères appliqués. Seuls les boutons passent par le dialogue.

Assertions réécrites parce que la règle change, à consigner dans la vérification : la liste des mots-clés ne prend plus de hauteur à la grille ; les boutons Décisions, Étoiles, Mots-clés et Plus de filtres ne sont plus dans l’en-tête fermé. Les assertions sur les décisions, les fichiers, les collections et la taille minimale ne sont pas élargies pour faire passer un échec.

## Constitution Check après le dessin

| Principe | Après le dessin |
|---|---|
| I | Parcours inchangé, en-tête plus court, panneau qui ne cache pas les critères existants. |
| II | SwiftUI et AppKit, aucun framework ajouté. |
| III | Collection virtuelle, feuille de nom actuelle. Pas d’écriture de photo. |
| IV | Brouillon en mémoire. Le catalogue ne le voit qu’après un enregistrement explicite des critères appliqués. |
| V | Pas de lecture au fil de la frappe. Le mot-clé est résolu une fois, à l’application. |
| VI | Fonctions pures, fenêtre hors écran, une passe finale, aucune mutation, essai visuel séparé. |

Pas de violation. Pas d’amendement.

## Vérifications prévues

Ciblées : [contracts/brouillon.md](contracts/brouillon.md) dans `FilterPanelSessionTests` ; le modèle pour l’échec de mot-clé, la feuille et l’enregistrement réussi ; la disposition pour la grille immobile, l’absence de pastille vide, la fenêtre étroite et le titre long.

Visuelles : [quickstart.md](quickstart.md), captures avant modification et après, panneau ouvert et fermé, fenêtre large et étroite.

Hors slice : VoiceOver au-delà des libellés accessibles déjà prévus, grande bibliothèque réelle, tri, affichage.
