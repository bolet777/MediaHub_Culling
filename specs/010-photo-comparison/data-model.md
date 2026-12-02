# Modèle de données : comparer deux prises (slice 010)

**Statut** : préparé le 2026-12-02, aucun code. **Rien n'est stocké** : le catalogue reste en `v7` (`v1` à `v7` inchangées), aucune table, aucune colonne, aucune préférence, aucun fichier, aucun cache disque. Tout vit **en mémoire** et disparaît à la fermeture de l'application.

## 1. États en mémoire

### Marque

```text
CompareMark = photoID: Int64 | aucune          // AppModel, publié ; une seule
```

Effacée : par `C` sur la photo marquée ; Échap dans la grille ; ouverture de la comparaison ; tout `replaceScope` (bibliothèque, période, collection, personne, filtre) ; retrait de la photo de la grille affichée (actualisation) ; `shutDown`.

### Comparaison

```text
CompareState (CompareController, @MainActor)
  left:   PaneState     // la photo marquée
  right:  PaneState     // la photo choisie en second
  active: Side          // .left | .right ; commence à .right
  session: Int          // incrémenté à chaque ouverture ; périme les résultats d'une session précédente

PaneState = un ViewerController de la 009 (une instance par volet)
  photoID, level (dérivé), fit, full, fitStatus, fullStatus, isActualRequested, aim, fitToken, fullToken
```

Les volets **n'ont aucune donnée partagée** hors le **limiteur commun** et le **budget partagé** (section 3). Le `ViewerController` de la 009 est réutilisé **sans changement de comportement** (un volet = une vue agrandie sans barre).

### Invariants

| # | Invariant | Garanti par |
|---|---|---|
| **C1** | `left.photoID ≠ right.photoID` à tout instant | marque sur la marquée = retrait ; flèches sautent la photo de l'autre volet ; la règle de sélection extérieure (research.md, section 2) |
| **C2** | `selectedPhotoID == photoID(active)` tant que la comparaison est ouverte | toute activation et tout remplacement passent par `CompareController` qui fixe la sélection |
| **C3** | une décision écrite pendant la comparaison l'est sur `photoID(active)` **capturé au geste** | `AppModel.decide` inchangé (id lu à l'appel) |
| **C4** | `decide` ne déplace jamais la sélection pendant la comparaison | seule modification de la 002 : `advanceAfterDecision && !isComparing` ; la valeur enregistrée n'est jamais modifiée |
| **C5** | un résultat n'est publié que si **(volet, photoID, génération du volet, session)** sont courants | gardes de la 009 par volet + session |
| **C6** | les générations d'un volet ne changent pas quand **l'autre** volet remplace sa photo | `ViewerController` distincts |
| **C7** | à tout instant, au plus un décodage de pleine résolution ; `Σ réservations ≤ budget` | limiteur et registre communs (section 3) |
| **C8** | à la sortie, aucune image, aucune tâche, aucune réservation ne subsiste | `close()` des deux volets ; registre vide |
| **C9** | la photo inactive n'est jamais modifiée par un geste fait sur l'active (décision, niveau, position, image) | C3, C5, C6 + tests des gestes |
| **C10** | l'état de la comparaison ne contient **aucune** donnée à persister | revue du diff, schéma inchangé |

## 2. Règles pures (testables sans fenêtre)

`ComparePairRules` (pur, sans AppKit, dans `CullingMedia`) :

```text
markAction(mark, selected) -> .mark(selected) | .unmark | .open(left: mark, right: selected)
    mark = nil                 -> .mark(selected)
    mark == selected           -> .unmark
    mark ≠ selected            -> .open(left: mark, right: selected)

neighbour(of activeID, other otherID, in displayedIDs, step ±1) -> id | nil
    la suivante (ou précédente) de activeID dans displayedIDs, en sautant otherID ;
    nil aux extrémités ; nil si activeID n'est pas affichée ; jamais otherID, jamais activeID.

afterExternalSelection(newID, left, right, active) -> .none | .activate(side) | .replace(active, newID) | .close
```

La **géométrie** et le **dessin** à 100 % sont ceux de `ViewerGeometry` et `ViewerDrawing` (009) : **aucune nouvelle règle**. Chaque volet a sa **zone** (largeur du volet, hauteur sous son en-tête) et son facteur d'échelle d'écran.

## 3. Budget partagé et limiteur commun

```text
ViewerSharedResources (CullingMedia, injectés dans les deux chargeurs)
  fullLimiter: ConcurrencyLimiter(limit: 1)   // un seul décodage de pleine résolution à la fois
  fitLimiter:  ConcurrencyLimiter(limit: 2)   // plafond GLOBAL des décodages d'images ajustées, annulés compris
  budget:      ViewerMemoryBudget (classe à verrou, PAS un acteur : la libération est synchrone)

ViewerMemoryBudget
  total: Int                                  // 100 000 000 pixels pondérés par défaut (= defaultPixelLimit)
  reservations: [Ticket: (owner, weighted, state: .pending | .settled)]   // un BILLET par demande
  refusal(forWeight:owner:) -> (requested, others, total)?   // pré-contrôle : ne compte que les billets .settled de l'autre volet
  reserve(_ weighted:, owner:) -> .granted(Ticket) | .refused(requested:, others:, total:)
  settle(ticket)  release(ticket)  releaseSettled(owner:)
  var inUse, peakInUse, isEmpty, journal
```

Règles (**écarts de réalisation** avec la première rédaction, qui parlait d'un acteur et d'une réservation « remplacée » par propriétaire) :

- Le **chargeur** lit l'en-tête, refuse la taille d'une photo seule (009), fait un **pré-contrôle** du budget (sans rien réserver : l'autre volet ne compte que par ses billets *livrés*), attend le limiteur de pleine résolution, puis **réserve** de façon définitive **après** l'avoir obtenu, décode, et passe le billet à `settled` quand l'image est livrée. Un décodage annulé libère son billet **à sa fin réelle** (ImageIO ne s'interrompt pas) ; le billet d'une image jetée comme périmée est rendu tout de suite.
- Un billet *settled* d'un volet est **remplacé** quand ce volet réserve de nouveau ; il est rendu quand le volet repasse en ajusté, change de photo ou ferme (`release`).
- Un décodage **d'image ajustée** n'entre pas dans le budget en pixels, mais **sa concurrence est bornée globalement à 2**, décodages annulés compris (mesures M5 / M5 bis).
- Le chargeur d'une vue agrandie **seule** (009) n'a **aucune** ressource partagée : **comportement identique à la 009**, ses tests inchangés.
- `refused(requested:others:total:)` porte les chiffres du texte de refus (`contracts/comparaison.md`).

## 4. Niveau affiché d'un volet

Identique au `ViewerLevel` de la 009 (provisoire, ajusté n %, chargement de la pleine résolution, 100 %, refus de taille, échec de la pleine résolution, illisible, indisponible, disparue) **plus** :

| Niveau ajouté | Quand | Texte |
|---|---|---|
| `refusedBudget(requested, others, total)` | `reserve` refusé | « 100 % indisponible pour cette photo : … » (contrat, section 3) |
| *(état de volet, pas un niveau)* `removedFromList` | la photo **inactive** n'est plus dans la grille affichée après une actualisation : `CompareController.removedPanes` ; le volet ne peut plus devenir actif | « Cette photo n'est plus dans la liste. » (en-tête du volet, à la place de l'indication de niveau) |

Le niveau **« 100 % » n'est affiché que** pour une image non réduite à l'échelle 1 pixel pour 1 pixel physique, comme en 009 (FR-011).

## 5. Ce qui n'est pas stocké (rappel)

Ni la marque, ni la paire, ni le côté actif, ni le niveau des volets, ni la position. Un relancement revient à la grille, sans marque. Les décisions posées pendant la comparaison sont **les décisions habituelles** (`setDecision`), dans leur table existante.
