# Data Model : Sélection multiple et actions groupées

**Date** : 2026-12-02. **Statut** : brouillon à relire. **Aucune table, aucune migration** : le catalogue reste en `v7`. Tout ce qui suit est **en mémoire** (états, règles pures) ou une **nouvelle fonction de catalogue** sur les tables existantes `cull_decision` et `cull_member`.

## 1. États en mémoire

### `SelectionState` (`CullingMedia`, pur, `Equatable`)

| Champ | Type | Sens |
|---|---|---|
| `order` | `[Int64]` | Photos sélectionnées dans l'**ordre d'ajout**, sans doublon. Le **dernier** est la photo principale. |
| `anchor` | `Int64?` | Pivot des plages ⇧. `nil` si et seulement si la sélection est vide. |
| `primary` | `Int64?` (calculé) | `order.last`. |
| `ids` | `Set<Int64>` (calculé) | `Set(order)`. |
| `count` | `Int` (calculé) | `order.count`. |

Vide : `order = []`, `anchor = nil`. Une photo : `order = [p]`, `anchor = p`.

### Invariants de sélection (testés par séquences pseudo-aléatoires, SC-001)

- **S1** : après **tout** point d'entrée qui change la sélection ou la grille affichée, `ids ⊆ displayed`.
- **S2** : `primary = order.last` ; sélection vide ⇔ `primary = nil`.
- **S3** : `anchor ∈ ids` ou `anchor = nil` (et `nil` ⇔ vide).
- **S4** : `order` sans doublon.
- **S5** : `AppModel.selectedPhotoID == selection.primary` à chaque instant observable (après le `didSet`). Toute **écriture directe** de `selectedPhotoID` hors de `applySelection` ramène la sélection à `{id}` (ou vide si `nil`).
- **S6** : vue agrandie ou comparaison ouverte ⇒ `count ≤ 1`.
- **S7** : une cible est **incluse dans** la sélection au déclenchement, **dans l'ordre de la grille**, et **immuable** ensuite.
- **S8** : aucun geste de sélection ne **lit ni n'écrit** le catalogue (compteur d'écritures à zéro).

### `SelectionGesture`

`click(id)`, `command(id)`, `shift(id)`, `commandShift(id)`, `emptyArea(commandOrShiftHeld: Bool)`, `selectAll`, `escape`, `collapse`. (`collapse` : Échap avec sélection multiple, Espace, double-clic, flèche.)

## 2. Règles pures (`SelectionRules`)

`apply(_ gesture, to state, displayed: [Int64]) -> SelectionState`. `displayed` = identifiants de la grille affichée **dans l'ordre**. Un identifiant hors de `displayed` est **ignoré** (état inchangé).

| Geste | Résultat |
|---|---|
| `click(p)` | `order = [p]`, `anchor = p` |
| `command(p)`, `p ∉ ids` | `order + [p]`, `anchor = p` |
| `command(p)`, `p ∈ ids` | `order − [p]` ; `anchor = nouvelle principale` (ou `nil` si vide) |
| `shift(p)` avec ancre valide `a` | `order = plage(a…p)` **dans l'ordre de la grille**, `p` déplacé en **dernier** ; `anchor = a` |
| `shift(p)` sans ancre valide | comme `click(p)` |
| `commandShift(p)` avec ancre valide | `order = order` (sans les photos de la plage déjà présentes) `+ plage(a…p)` (`p` dernier) ; `anchor = a` |
| `commandShift(p)` sans ancre | comme `click(p)` |
| `emptyArea(false)` | vide |
| `emptyArea(true)` | **inchangé** |
| `selectAll` | `order = displayed` avec la **principale actuelle déplacée en dernier** ; sinon la **première** photo affichée est principale (placée en dernier) ; `anchor = principale` ; une photo absente du résultat n'est pas conservée ; résultat vide : **sélection vide** |
| `escape`, `collapse` | `order = [primary]`, `anchor = primary` ; vide : inchangé |

`plage(a…p)` : indices de `a` et `p` dans `displayed`, du plus petit au plus grand, **bornes incluses** ; si `a` ou `p` n'est pas affiché, le geste vaut `click(p)` (si `p` est affiché) ou **ne fait rien**.

**Après un événement de grille** (non des gestes) :

- `afterViewChange(state, displayed)` : si `primary ∈ displayed` → `[primary]`, `anchor = primary` ; sinon **vide**.
- `afterRefresh(state, displayed)` : `order` filtré par `displayed` (ordre conservé) ; `anchor` conservé s'il reste, sinon la nouvelle principale ; **jamais** d'ajout.
- `target(state, displayed) -> [Int64]` : `ids` triés **dans l'ordre de `displayed`**.

Tous ces résultats satisfont S1 à S4 (propriété testée).

## 3. Cible et résumé

### `GroupTarget` (`MediaHubCulling`, valeur)

`ids: [Int64]` (ordre de la grille, sans doublon, ≥ 2), `capturedAt: Int` (compteur de révision de la sélection au déclenchement, pour les tests). **Copie** : aucune référence vers `SelectionState`.

### `GroupDecisionSummary` (`CullingMedia`, pur)

| Champ | Type | Sens |
|---|---|---|
| `counts` | `[PhotoDecision?: Int]` (affichage : conservées, à revoir, rejetées, sans décision) | comptes par état |
| `total` | `Int` | taille de la cible |
| `isUniform` | `Bool` | un seul état présent |
| `uniformDecision` | `PhotoDecision??` | l'état commun, si uniforme (`.some(nil)` : toutes sans décision) |

`make(ids:decisions:)` : une photo absente du dictionnaire `decisions` compte « sans décision ». **O(n)**.

### `GroupResult` (`MediaHubCulling`, valeur de présentation)

`kind` (`decision(DecisionAction)` ou `collection(name)`), `total`, `changed`, `alreadyInState`, `missing`, `undoAvailable`. Le texte est produit par `GroupActionText` (`contracts/selection-groupee.md`).

## 4. Catalogue (`CullingCore`)

```swift
public struct DecisionChange: Equatable { public let photoID: Int64; public let decision: PhotoDecision? }   // nil : « Sans décision »
public struct PreviousDecision: Equatable { public let photoID: Int64; public let decision: PhotoDecision? }

public struct GroupDecisionResult: Equatable {
    public let changed: [Int64]          // ordre de l'entrée
    public let unchanged: [Int64]        // déjà dans l'état demandé : NON réécrites
    public let missing: [Int64]          // absentes de src_asset
    public let previous: [PreviousDecision]   // pour les photos de `changed`, relevées DANS la transaction
}

public struct GroupMemberAddResult: Equatable {
    public let added: [Int64]
    public let alreadyMember: [Int64]    // date et chemin copié INTACTS
    public let missing: [Int64]
}

extension Catalog {
    @discardableResult
    public func setDecisions(_ changes: [DecisionChange], at date: Date = Date()) throws -> GroupDecisionResult
    @discardableResult
    public func addPhotos(_ ids: [Int64], toCollection collectionID: Int64, at date: Date = Date()) throws -> GroupMemberAddResult
}
```

**Contrats** (testés, `CullingCoreTests`) :

- **K1 — Atomicité** : une seule `pool.write` ; une erreur à **n'importe quel** élément annule **tout** (aucune ligne écrite, aucun `updated_at` modifié).
- **K2 — Entrée normalisée** : les doublons sont écartés (**premier gagne**) ; une entrée vide ne fait **rien** et ne lève pas.
- **K3 — Non-réécriture** : une photo déjà dans l'état demandé est `unchanged` ; sa ligne et son `updated_at` ne sont **pas** touchés.
- **K4 — Photo absente** : `missing`, sans erreur, les autres sont écrites.
- **K5 — « Sans décision »** : `DELETE FROM cull_decision WHERE asset_id = ?` **seulement** ; **aucune** autre table n'est lue en écriture (test : appartenances, mots-clés, photos intacts).
- **K6 — `previous`** : relevé **dans** la transaction, avant l'écriture ; `setDecisions(previous)` rétablit exactement l'état d'avant (aller-retour).
- **K7 — Ajout** : gardes de collection **une fois** (existante, manuelle → sinon `CollectionError.notFound` / `.notManual`, **rien** d'ajouté) ; photo d'une autre bibliothèque → `CollectionError.photoInOtherLibrary`, **tout annulé** ; `INSERT OR IGNORE` → `alreadyMember` sans changer date ni chemin.
- **K8 — Équivalence** : `setDecisions([une seule])` produit **la même ligne** que `setDecision` (test croisé) ; `addPhotos([une seule])` la même que `addPhoto`. Les fonctions d'une photo **ne changent pas** de comportement ni de signature.
- **K9 — Originaux** : aucune fonction n'ouvre un fichier de photo (empreinte du dossier de démonstration identique).

## 5. États de l'`AppModel` ajoutés

| Membre | Rôle |
|---|---|
| `@Published private(set) var selection: SelectionState` | l'ensemble ; `selectedPhotoID` en est la principale |
| `var selectedPhotoIDs: Set<Int64>` / `selectionCount` | lecture pour la grille et le panneau |
| `@Published private(set) var groupResult: GroupResult?` | message de résultat (non modal) |
| `private(set) var decisionRevision: Int` | compteur ; **+1** à toute écriture de décision réussie |
| `let undoManager: UndoManager` | un niveau, vidé par une nouvelle action groupée, un changement de bibliothèque, une autre décision |
| `func applySelectionGesture(_:)` / `selectAllDisplayed()` / `reduceSelectionToPrimary()` | passent par `SelectionRules` puis `applySelection` |
| `func decideGroup(_ action: DecisionAction)` | **seule** nouvelle voie d'écriture de décision ; appelée par `decide` quand `selectionCount ≥ 2` |
| `func addSelection(toCollection:)` | ajout groupé |
| `func undoGroupDecision()` / `dismissGroupResult()` | « Annuler », fermeture |
| `var beforeGroupWrite: (() -> Void)?` | **point d'observation de test** : appelé **entre** la capture de la cible et l'écriture ; absent en production (nul) |

`decide` : `if selectionCount >= 2 { decideGroup(action); return }` **avant** le corps actuel, qui reste **tel quel**.

## 6. Ce qui ne change pas

`cull_decision`, `cull_member`, `src_asset`, `cull_collection` (colonnes, index, contraintes), `Catalog.setDecision`, `addPhoto`, `removePhoto` (signatures et comportement), `DecisionAction`, `PhotoDecision`, `ViewScope`, `CompareController`, `ViewerController`.
