# Feature Specification: Isoler la portée et la projection de la bibliothèque

**Feature Branch**: `063-isoler-projection-bibliotheque` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: Séparer de `AppModel.recomputeDisplayedPhotos` le calcul de la grille affichée (portée, filtres, ordre, couples, classements de recherche, remappage de la sélection) des effets d'interface. Le calcul devient une fonction de valeurs. `AppModel` conserve les observations, le viewer, la comparaison, le focus et les effets des recherches. Aucun comportement visible ne change.

**Références** : [audit de complexité](../../docs/06-audit-complexite-et-slices.md), slice 063 ; [constitution](../../.specify/memory/constitution.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Retrouver exactement la même grille (Priority: P1)

La personne passe de la bibliothèque à une collection, une personne, une période, un filtre de note ou un mot-clé, puis pose des filtres dans la barre et change le sens du tri. La grille montre les mêmes photos, dans le même ordre, avec les mêmes couples JPEG/DNG et le même compte « n sur N » qu'aujourd'hui.

**Why this priority**: la projection est le carrefour de toutes les vues. Une différence d'une seule photo, d'un couple ou d'un ordre serait une régression visible.

**Independent Test**: pour chaque portée, chaque combinaison filtre/sens et des couples, comparer les entrées, les photos affichées et le compte de fichiers calculés par la projection avec ceux d'aujourd'hui.

**Acceptance Scenarios**:

1. **Given** une portée active, **When** la grille est recalculée, **Then** seules les photos de cette portée sont candidates, et une seule portée est appliquée à la fois.
2. **Given** des filtres de barre, **When** la grille est recalculée, **Then** ils s'appliquent dans la portée, par ET, et le compte de fichiers est celui du résultat filtré.
3. **Given** un couple JPEG/DNG non séparé, **When** ses deux membres sont dans le résultat, **Then** il forme une seule entrée ; sinon chaque membre présent est une entrée seule.
4. **Given** le sens du tri inversé, **When** la grille est recalculée, **Then** l'ordre est inversé sans autre changement.

---

### User Story 2 - Garder la sélection et les recherches classées (Priority: P1)

La personne sélectionne des photos, puis change de portée, de filtre, lance une recherche par contenu ou une recherche de photos semblables. La sélection suit les mêmes règles qu'aujourd'hui : elle reste si ses photos restent visibles, se réduit à la principale lors d'un changement de vue, se vide si la principale disparaît. Les recherches classées gardent leur ordre et leur tri de session.

**Why this priority**: la sélection est liée au viewer, à la comparaison, au focus et aux gestes de groupe. Les recherches classées réordonnent la grille.

**Independent Test**: un filtre appliqué, une recherche par contenu active et une sélection : changer le filtre, puis le retirer, et vérifier la sélection, l'ordre classé et la requête conservée.

**Acceptance Scenarios**:

1. **Given** une sélection multiple, **When** un recalcul sans changement de vue garde ses photos, **Then** toute la sélection, la principale et l'ancre Shift sont conservées, couples remappés compris.
2. **Given** un changement de vue, **When** la principale reste affichée, **Then** la sélection se réduit à elle ; sinon elle est vidée.
3. **Given** une recherche par contenu active avec résultat, **When** un filtre retire une photo, **Then** la grille reste classée, la photo retirée n'y figure plus ni dans la sélection, et la requête n'est pas réencodée.
4. **Given** un tri de session par chemin pendant une recherche classée, **When** la grille est recalculée, **Then** les entrées classées sont triées par chemin dans le sens demandé, sans modifier la préférence de tri de la bibliothèque.
5. **Given** une recherche de photos semblables sans candidat comparable, **When** la grille est recalculée, **Then** la grille est vide comme aujourd'hui.

---

### User Story 3 - Un calcul séparé des effets (Priority: P2)

Le calcul de la grille reçoit des valeurs et rend un résultat structuré. `AppModel` applique ce résultat en un seul endroit, puis déclenche les effets existants : sélection publiée, comparaison, panneau de recherche, synchronisation et relance des classements.

**Why this priority**: c'est le bénéfice de maintenabilité demandé par l'audit. Les slices 064, 065 et 067 s'appuieront sur ce calcul stable.

**Independent Test**: tester le calcul sans monter `AppModel`, avec des photos, couples, critères et classements synthétiques.

**Acceptance Scenarios**:

1. **Given** le calcul extrait, **When** on cherche le code de portée, filtre, couples, ordre et remappage, **Then** il est dans le type de projection et non dans `AppModel`.
2. **Given** `AppModel`, **When** la grille est recalculée, **Then** une seule fonction applique la sortie de la projection.
3. **Given** le type de projection, **When** on lit ses dépendances, **Then** il ne lit ni `AppModel`, ni le catalogue, ni une vue.

### Edge Cases

- Bibliothèque vide, portée vide, filtre qui ne laisse rien.
- Couple séparé par la personne : deux entrées.
- Couple dont un seul membre passe le filtre : une entrée seule.
- Portée « note » ou critère d'étoiles : la note affichée décide, comme aujourd'hui.
- Classement par contenu plus court que le résultat (fenêtre visible) : seules les entrées classées visibles sont affichées.
- Classement dont aucune entrée n'est encore dans le résultat : la grille non classée reste.
- Classement semblable périmé (génération ou candidats différents) : la grille non classée reste et le classement est relancé.
- Sélection sur une entrée que le classement n'affiche pas : comportement actuel conservé, sans correction dans cette slice.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Les photos affichées, les entrées, leur ordre, le compte de fichiers et la sélection publiée DOIVENT rester identiques pour toute portée, tout filtre, tout sens, tout couple et tout classement.
- **FR-002** : Une seule portée DOIT être appliquée à la fois ; les filtres de barre s'appliquent dans cette portée.
- **FR-003** : Le calcul DOIT être un type sans état, qui reçoit des valeurs (photos, portée, index des périodes, critères, décisions, note affichée, couples, sens, classement) et rend un résultat structuré.
- **FR-004** : Le calcul NE DOIT lire ni `AppModel`, ni le catalogue, ni une vue, ni un contrôleur de recherche.
- **FR-005** : `AppModel` DOIT appliquer la sortie en une seule fonction. Il conserve les observations, la lecture des couples dans le catalogue, le viewer, la comparaison, le focus, la synchronisation et la relance des classements.
- **FR-006** : Le remappage de sélection DOIT rester celui d'aujourd'hui : conservation complète hors changement de vue, réduction à la principale lors d'un changement de vue, vidage si elle n'est plus affichée.
- **FR-007** : Les deux classements (contenu, semblables) DOIVENT partager une même règle de réordonnancement par identités, avec tri de session par chemin. Leur sélection d'identités et leurs effets restent propres à chacun.
- **FR-008** : Aucune requête catalogue, aucun cache, aucune règle de classement, aucune préférence de tri NE DOIT être ajouté ou modifié.
- **FR-009** : Les propriétés privées d'`AppModel` NE DOIVENT PAS être élargies pour le calcul. Aucune API publique n'est ajoutée.
- **FR-010** : Une caractérisation « filtre appliqué + recherche par contenu + sélection » DOIT être ajoutée et passer avant et après l'extraction.
- **FR-011** : Les assertions métier des suites de portée, sélection, filtres, recherche par contenu, recherche semblable et étoile-conserver DOIVENT être préservées.
- **FR-012** : Aucun texte visible nouveau. Aucun fichier de photo n'est lu ou modifié par cette slice.
- **FR-013** : L'application DOIT compiler après chaque étape. À la clôture : une compilation et une passe complète, répétées seulement après échec ou modification.

### Key Entities

- **Entrée de projection** : photos de la bibliothèque, portée active, index des périodes, critères de barre et photos du mot-clé filtré, décisions, note affichée, couples, sens du tri.
- **Projection de base** : entrées non classées, photos correspondantes, compte de fichiers du résultat.
- **Classement** : liste ordonnée d'identités d'entrées et tri de session éventuel ; absent si aucune recherche classée ne s'applique.
- **Remappage de sélection** : sélection courante, indicateur de changement de vue, entrées avant et après, identités affichées.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Les suites `ScopeTransitionTests`, `ScopeTransitionPeriodTests`, `SelectAllTests`, `FilterBarModelTests`, `ContentSearchModelTests`, `SimilarPhotoSearchModeTests`, `StarKeepModelTests` et les tests de grille par portée passent avec 100 % de leurs assertions métier.
- **SC-002** : La caractérisation « filtre + contenu + sélection » passe sur le code d'avant et d'après extraction, sans modification de son assertion.
- **SC-003** : Le calcul est testé directement, sans `AppModel`, pour chaque portée, filtre, couple, sens, classement et règle de sélection.
- **SC-004** : `recomputeDisplayedPhotos` ne contient plus de logique de portée, de filtre, de couple, d'ordre, de réordonnancement ni de remappage ; elle construit l'entrée, appelle la projection et applique le résultat.
- **SC-005** : La compilation de clôture et l'unique passe complète réussissent.

## Assumptions

- `ViewScope` et la propriété `currentScope` sont déjà la représentation explicite de la portée. Remplacer les propriétés publiées de portée par une seule valeur stockée changerait ce que les vues observent : c'est hors de cette slice.
- La lecture des couples dans le catalogue au moment du recalcul reste dans `AppModel`, inchangée. Son déplacement hors du fil d'interface relève d'une mesure séparée.
- La note affichée est calculée par `AppModel` ; la projection la reçoit comme fonction de lecture, sans la recalculer elle-même.
- Aucun gain de temps n'est revendiqué.
