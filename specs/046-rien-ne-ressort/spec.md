# Feature Specification : Dire quand rien ne ressort

**Feature Branch** : `046-rien-ne-ressort` (répertoire de la spécification ; cette passe ne crée pas de branche git)

**Created** : 2026-12-10

**Status** : **Spécifiée, planifiée, tâches écrites (2026-12-10)** — [measures.md](measures.md) **vierge** (structure prête) ; **aucune** implémentation dans cette passe.

**Input** : En recherche par contenu, la grille affiche toujours les 200 entrées les plus proches, même lorsqu’aucune ne correspond vraiment à la description (ex. « chien » sur une grande bibliothèque partiellement analysée, avec un gâteau d’anniversaire en tête). L’utilisateur ne peut pas distinguer « rien ne ressort nettement » de « voici les meilleures pistes ».

**Références** : [042](../042-recherche-par-contenu/spec.md) (coupe à 200, aucun score affiché, vocabulaire proximité), [043](../043-recette-image-v2/spec.md) (espace vectoriel v2 pour étalonnage), [044](../044-analyse-arriere-plan/spec.md) (couverture d’analyse, messages unifiés), [07-slices-possibles.md](../../docs/05-recherche-semantique/07-slices-possibles.md) (ligne 4 du tableau), [docs/README.md](../../docs/README.md), [tests/README.md](../../tests/README.md).

**Problème vécu (2026-12-10)** : bibliothèque `Librairie_Amateur` (~81 102 photos, ~5 248 analysées au moment du test), requête « chien » → 200 résultats dont une photo d’enfant devant un gâteau en tête ; aucun signal que la requête ne « trouve » rien de net.

## Clarifications

### Décisions proposées (recommandées — à valider par Cyril avant figement du seuil)

| ID | Sujet | Proposition | Alternative |
|----|--------|-------------|-------------|
| D-01 | **Règle de détection** | **Hybride après mesure** : seuil absolu sur le meilleur score (étalonné sur requêtes sans réponse en v2) **ET** écart relatif signifiant entre le 1er et le 10e score quand E ≥ 10. La constante `ContentWeakMatchPolicy` encode le couple retenu par [measures.md](measures.md). | Seuil absolu seul / coude relatif seul |
| D-02 | **Libellé principal** | « **Aucune photo ne ressort nettement pour cette requête.** » | Variante plus courte sans « nettement » |
| D-03 | **Bouton « Afficher quand même »** | Par défaut en cas de détection faible : **grille atténuée** (même 200 entrées classées) + bandeau avec le message et le bouton. **Un clic** retire l’atténuation et annonce l’accessibilité ; **ne recharge pas** le classement et **ne change pas** l’ordre. | Masquer la grille jusqu’au clic |
| D-04 | **Couverture faible** | Si **E < 20 % de T** (entrées éligibles sur entrées présentées dans la vue), le message **principal** parle de l’**analyse incomplète** (pourcentage analysé, lien « Actualiser » / état analyse 044) ; le message « rien ne ressort » **n’apparaît pas** tant que cette condition tient. | Seuil 10 % / 30 % |
| D-05 | **« Afficher 200 de plus »** | Étend l’affichage à k×200 entrées **sans recalculer** l’ordre global : le classement complet jusqu’à min(E, k×200) est déjà calculé en interne ; seule la **fenêtre visible** grandit. | Recalculer à chaque page |
| D-06 | **Seuil réglable** | **Hors périmètre** : une seule constante nommée, versionnée, testée par doubles. | Réglage utilisateur |

### Questions bloquantes — tranchées (Cyril, 2026-12-10)

| ID | Décision |
|----|----------|
| **BQ-046-1** | **Hybride souple C-H1** : `weak` si `s₁ < τ_abs` **ou** (`E ≥ 10` et `s₁ − s₁₀ < τ_gap`) ; valeurs numériques **uniquement** après measures.md + étiquettes validées |
| **BQ-046-2** | « **Aucune photo ne ressort nettement pour cette requête.** » |
| **BQ-046-3** | Grille **atténuée** par défaut ; « Afficher quand même » retire l’atténuation sans recalculer |
| **BQ-046-4** | Seuil couverture **20 %** : pas de bandeau « rien ne ressort » si E/T < 0,20 |

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Comprendre qu’aucune photo ne ressort nettement (Priority: P1)

L’utilisateur cherche « éléphant » dans une bibliothèque où il n’y a pas d’éléphants. Après validation, il voit un message clair : aucune photo ne ressort nettement. Les photos les plus proches restent accessibles (grille atténuée), sans score ni mot de certitude.

**Why this priority** : C’est le problème produit principal ; sans cela, la recherche par contenu paraît toujours « réussie ».

**Independent Test** : doubles déterministes : vecteurs et requête configurés pour que les scores du top-200 soient plats ou sous le seuil calibré → bandeau + atténuation ; vecteurs avec un pic net sur une requête positive → pas de bandeau.

**Acceptance Scenarios** :

1. **Given** E ≥ 20 % de T et la règle dit « faible », **When** le résultat est publié, **Then** le bandeau affiche le libellé convenu (D-02), la grille montre les mêmes entrées classées qu’aujourd’hui, atténuées jusqu’à action utilisateur.
2. **Given** la règle dit « net », **When** le résultat est publié, **Then** pas de bandeau « rien ne ressort » ; en-tête inchangé par rapport à la 042 (proximité, couverture).
3. **Given** un résultat faible affiché, **When** l’utilisateur appuie « Afficher quand même », **Then** l’atténuation disparaît, l’ordre et la sélection sont inchangés, VoiceOver annonce l’action.
4. **Given** toute recherche active, **Then** aucun score ni pourcentage n’est affiché (héritage 042).

---

### User Story 2 — Ne pas accuser « rien » quand l’analyse est insuffisante (Priority: P1)

Sur une vue où seules 6 % des photos sont analysées, l’utilisateur cherche « plage ». Le message principal explique la faible couverture d’analyse ; on ne dit pas « aucune photo ne ressort ».

**Why this priority** : Évite un faux négatif attribué au modèle alors que la cause est le manque de vecteurs.

**Independent Test** : T=1000, E=50 → message couverture ; même scores « faibles » mais E/T=0,25 → bandeau faible autorisé.

**Acceptance Scenarios** :

1. **Given** E/T < 0,20, **When** un résultat de recherche s’affiche, **Then** le texte principal cite le pourcentage analysé dans la vue et renvoie à l’analyse / « Actualiser » (cohérent 044) ; **pas** de message « rien ne ressort ».
2. **Given** E/T ≥ 0,20 et règle faible, **When** affichage, **Then** message « rien ne ressort » (sans contredire la ligne de couverture secondaire).
3. **Given** analyse qui progresse pendant un résultat figé, **When** E/T passe sous 20 % **sans** « Actualiser », **Then** le résultat affiché ne change pas (héritage 042) ; la mention « Actualiser » reste.

---

### User Story 3 — Voir davantage que 200 sans perdre l’honnêteté (Priority: P2)

L’utilisateur veut parcourir au-delà des 200 premières entrées classées lorsque beaucoup de photos sont éligibles.

**Why this priority** : Promesse du tableau des slices ; complète le bandeau sans masquer le classement.

**Independent Test** : E=600, règle net → bouton « Afficher 200 de plus » jusqu’à 400 puis 600 ; E=150 → pas de bouton au-delà de E.

**Acceptance Scenarios** :

1. **Given** E > 200, **When** l’utilisateur utilise « Afficher 200 de plus », **Then** jusqu’à 200 entrées supplémentaires apparaissent dans l’ordre de classement existant ; aucune entrée n’est retirée ni réordonnée.
2. **Given** résultat faible avec bandeau, **When** « Afficher 200 de plus », **Then** l’extension de fenêtre respecte la même règle d’atténuation (nouvelles cellules atténuées tant que « quand même » non activé).

---

### User Story 4 — Requêtes ambiguës, courtes ou sans texte utile (Priority: P2)

Comportement documenté pour requêtes vides, très courtes (« mer »), ou longues ; français courant.

**Why this priority** : Évite des faux « rien ne ressort » sur du bruit textuel.

**Independent Test** : texte vide → pas de recherche (042) ; token unique → règle peut s’appliquer mais mesures documentent le taux d’erreur.

**Acceptance Scenarios** :

1. **Given** description vide ou espaces, **When** Entrée, **Then** aucun changement (042).
2. **Given** requête d’un seul caractère ou token après troncature, **When** recherche validée, **Then** pas de crash ; la détection faible **peut** s’appliquer ; [research.md](research.md) documente le comportement tokenizer.
3. **Given** requête longue tronquée, **When** affichage, **Then** mention existante « Description raccourcie… » + détection calculée sur le vecteur effectivement encodé.

---

### User Story 5 — Étalonnage par mesure (Priority: P1)

Avant d’implémenter la constante de production, l’équipe exécute le protocole opt-in sur bibliothèque réelle **entièrement analysée** (objectif : `Librairie_Amateur` une fois l’index v2 complet). En attendant, l’outillage tourne sur `/Users/cyril/Pictures/TestMediaHubCulling`.

**Why this priority** : La règle ne doit pas être devinée.

**Independent Test** : test opt-in écrit rapport + alimente measures.md ; tests unitaires utilisent des scores injectés, pas le vrai modèle.

**Acceptance Scenarios** :

1. **Given** jeu de requêtes étiquetées (positives, négatives, ambiguës), **When** mesure opt-in, **Then** [measures.md](measures.md) contient distributions (1er, 10e, 50e, 200e, médiane, écart-type) et verdict de chaque candidat.
2. **Given** étiquettes non validées par l’utilisateur, **When** clôture implémentation, **Then** seuil **non** figé dans le code (porte bloquante).
3. **Given** `swift test` sans variables opt-in, **Then** uniquement doubles déterministes.

---

### Edge Cases

- E = 0 : refus ou panneau existant « rien d’analysé dans la vue » (042) ; pas de bandeau « rien ne ressort ».
- E entre 1 et 9 : règles relatives qui exigent le 10e score → repli documenté (absolu seul ou désactivation relative).
- Filtres restrictifs : T petit mais E/T élevé → détection autorisée.
- Tri « Croissant » / « Décroissant » : atténuation et bandeau inchangés ; ordre visuel par chemin sans cacher le signal.
- Changement de filtre avec même requête : recalcul détection sur le nouveau top-k.
- VoiceOver : bandeau et boutons avec libellés complets en français.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Après classement (042), calculer un verdict `ContentMatchStrength` ∈ {`clear`, `weak`} à partir des scores internes du top-k servi, via `ContentWeakMatchPolicy` (constante nommée).
- **FR-002** : Si `weak` et E/T ≥ 0,20, afficher le bandeau (interface § D-02) sans retirer d’entrées du classement.
- **FR-003** : Si E/T < 0,20, supprimer l’affichage du bandeau « rien ne ressort » ; prioriser message couverture analyse.
- **FR-004** : Grille atténuée par défaut quand `weak` ; bouton « Afficher quand même » selon D-003.
- **FR-005** : Bouton « Afficher 200 de plus » quand E > fenêtre affichée ; fenêtre initiale 200.
- **FR-006** : Aucun score, pourcentage de similarité, ni mot interdit (liste 042) dans les nouveaux textes.
- **FR-007** : Vocabulaire : « ressort », « se rapproche », « proximité » ; jamais « trouvé », « identifié », « correspond » au sens de certitude.
- **FR-008** : Ne pas modifier l’espace vectoriel, les vecteurs stockés, ni écrire dans les photos.
- **FR-009** : Tests par défaut : doubles ; mesures et étalonnage : opt-in `MEDIAHUB_REAL_LIBRARY_ROOT`, `MEDIAHUB_SEMANTIC_MODEL_ROOT`, `MEDIAHUB_REAL_LIBRARY_LABELS`.
- **FR-010** : Porte : measures.md rempli + validation étiquettes avant merge de la constante de seuil.

### Non-Functional Requirements

- **NFR-001** : Coût de la détection négligeable vs balayage existant (lecture des scores déjà calculés pour le top-200).
- **NFR-002** : Accessibilité : bandeau et « Afficher quand même » annonçables par VoiceOver (libellés dans contrat interface).

## Success Criteria *(mandatory)*

- **SC-001** : Sur le jeu de requêtes négatives étiquetées, taux de faux « rien » (positives classées weak) **≤** seuil accepté par Cyril après lecture de measures.md.
- **SC-002** : Sur le jeu de requêtes négatives, taux de faux « quelque chose » (négatives classées clear) **≤** seuil accepté par Cyril.
- **SC-003** : Utilisateur testant « éléphant » sans éléphants voit le bandeau sans score affiché.
- **SC-004** : Utilisateur à 6 % analysé voit message couverture, pas bandeau « rien ne ressort ».
- **SC-005** : Suite `swift test` sans opt-in reste verte avec nouveaux tests de politique injectée.

## Assumptions

- Les scores cosinus produits par `ExactScan` / `ContentRanking.rank` restent internes et stables pour une requête et un corpus figés.
- L’étalonnage absolu est pertinent dans l’espace v2 normalisé (même dimension et normalisation que 043).
- « Afficher 200 de plus » de cette slice n’implique pas de chargement réseau ni de nouvelle dépendance.

## Limite connue du seuil (décision 2026-12-16, option C)

Mesures [M6 et M7](measures.md) sur trois bibliothèques (3 455, 12 374 et 81 102 photos), avec étiquettes de l'auteur sur les meilleures photos.

- **Le bandeau ne signale que les requêtes sans aucune photo proche, et surtout sur les petites bibliothèques.** Le meilleur score monte avec le nombre de photos : sur 81 102 photos, 2 requêtes absurdes sur 8 seulement passent sous 0,085 ; « zxqv » (0,090) ne déclenche pas le bandeau.
- **Les correspondances approchantes ne sont pas détectables** : « girafe rose » → poteaux roses (0,1066) ou peluche de flamant rose (0,0868), « licorne violette » → tag mural (0,0866). Elles ont le score des vraies correspondances les plus faibles (« voiture » 0,1069, « chat » 0,0881).
- **Le modèle lit le texte dans les images** : des suites de lettres (« zxqv », « qwerty uiop ») remontent des captures d'écran, des tags ou une inscription sur un train.
- **Une même requête peut être négative sur une bibliothèque et positive sur une autre** (« éléphant » : négative sur 3 455 photos, vraie photo sur 81 102).
- Seuil selon la taille et critère relatif z₁ (écart à la moyenne en écarts-types) ont été mesurés et **écartés** : écart de 0,003 seulement entre vraie et négative sur Librairie_Amateur ; z₁ gonflé pour les requêtes absurdes.

**Conséquence** : τ_s reste 0,085 (`046-provisoire-2026-12-11`). Le bandeau reste rare sur les grandes bibliothèques ; « Afficher quand même » et le blocage de l'enregistrement en collection (slice 079) ne changent pas. Une autre approche (par exemple comparer à des requêtes de référence sans sens) relèverait d'une nouvelle slice.

**Erreur de nommage relevée** : « Problème vécu » ci-dessus et M5 de measures.md attribuent ~81 102 photos à `Librairie_Amateur` ; dans le catalogue, c'est `/Volumes/Photos/Photos/Librairie` (81 102) ; `Librairie_Amateur` en compte 12 374. Texte d'origine laissé tel quel.

## Out of Scope

- Seuil réglable par l’utilisateur dans Réglages.
- Changement de modèle, de tokenizer, ou de limite 200 par défaut dans la logique de balayage.
- Qualité de requête avancée (slice 047).
- Réécriture complète des textes 044 (seulement extension cohérente pour couverture < 20 %).