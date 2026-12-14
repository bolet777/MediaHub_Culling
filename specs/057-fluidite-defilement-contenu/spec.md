# Feature Specification: Fluidité du défilement après une recherche Contenu

**Feature Branch**: `057-fluidite-defilement-contenu` (répertoire de la spécification ; cette commande n'a pas créé de branche git)

**Created**: 2026-12-14

**Status**: Close avec réserves le 2026-12-14 (voir [verification.md](verification.md))

**Input**: Après une recherche par « Contenu », le défilement vertical de la galerie devient lent et saccadé, à la descente comme à la remontée. Il reste fluide en mode « Nom ». La latence de la recherche elle-même est hors périmètre. La cause n'est pas établie.

**Périmètre** : une fois les résultats « Contenu » affichés et stabilisés, le défilement vertical de la galerie (descente et remontée), à charge comparable au mode « Nom ». La slice s'arrête avant toute modification du temps de recherche, du classement, du nombre de résultats montrés, des filtres, de l'indication des correspondances faibles, de la sélection, ou de l'ancrage au changement de largeur.

**Constat (rapporté)** : après une recherche par « Contenu », faire défiler la galerie verticalement est lent et saccadé, dans les deux sens. Le même geste en mode « Nom » reste fluide. On ne sait pas encore si le premier passage et les passages suivants se comportent de la même façon, ni si une indexation tourne encore au moment du geste.

**Lien** : recherche par contenu [042](../042-recherche-par-contenu/spec.md) ; correspondances faibles et « Afficher 200 de plus » [046](../046-rien-ne-ressort/spec.md) ; ancrage au changement de largeur [055](../055-grille-ancrage-defilement-largeur/spec.md). Les originaux et les sidecars restent intacts (constitution, principe III).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Défiler un résultat Contenu déjà stabilisé (Priority: P1)

Une personne a lancé une recherche « Contenu ». Les photos sont affichées, le classement ne bouge plus, et l'indication d'état ne montre plus un classement en cours. Elle fait défiler la galerie vers le bas, puis vers le haut, plusieurs fois sur les mêmes rangées. Le défilement suit le geste sans saccades perceptibles, dans les deux sens, comme en mode « Nom » sur une bibliothèque comparable, avec la même fenêtre et des vignettes de même taille.

**Why this priority** : c'est le défaut rapporté. Le scénario prioritaire est le résultat déjà stabilisé, pas le temps d'attente de la recherche.

**Independent Test** : même bibliothèque, même fenêtre, même taille de vignettes ; un ensemble « Nom » et un ensemble « Contenu » de taille comparable ; attendre que le résultat « Contenu » ne change plus ; plusieurs allers-retours sur les mêmes rangées ; comparer la fluidité ressentie et une mesure de défilement (par exemple durée des à-coups) entre les deux modes, en distinguant le premier passage des suivants.

**Acceptance Scenarios**:

1. **Given** un résultat « Contenu » affiché et stabilisé, avec un nombre de photos comparable à un parcours « Nom » dans la même fenêtre et la même taille de vignettes, **When** la personne fait défiler verticalement vers le bas puis vers le haut, **Then** le défilement reste sans saccades perceptibles dans les deux sens, au même titre que le mode « Nom ».
2. **Given** ce résultat stabilisé, **When** la personne refait le même aller-retour sur les mêmes rangées, **Then** les passages suivants restent fluides, comme le premier une fois les vignettes de ces rangées déjà montrées.
3. **Given** le mode « Nom » sur un ensemble comparable, **When** la personne fait le même geste, **Then** ce mode reste fluide : la correction du mode « Contenu » ne le ralentit pas.

---

### User Story 2 - Garder le résultat Contenu tel qu'il est (Priority: P1)

Pendant et après la correction, la personne retrouve le même résultat qu'aujourd'hui : photos classées par pertinence, pagination « Afficher 200 de plus », filtres combinés, indication des correspondances faibles (y compris lorsqu'elle choisit de les afficher), sélection des photos, et ancrage de la vue quand la largeur de la galerie change. Rien n'est masqué en montrant moins de photos ou en retirant une de ces fonctions.

**Why this priority** : une galerie plus fluide qui tronque le résultat ou retire une indication ne corrige pas le défaut.

**Independent Test** : après une recherche « Contenu » stabilisée, vérifier l'ordre de pertinence, le bouton « Afficher 200 de plus » lorsqu'il s'applique, un filtre, l'indication de correspondances faibles, une sélection, puis un changement de largeur qui doit conserver l'ancrage déjà livré.

**Acceptance Scenarios**:

1. **Given** un résultat « Contenu » stabilisé, **When** la personne parcourt les photos, **Then** l'ordre reste celui de la pertinence déjà livrée, sans score affiché si l'interface n'en montrait pas.
2. **Given** plus de résultats que la page affichée, **When** la personne choisit « Afficher 200 de plus », **Then** la page suivante s'ajoute comme aujourd'hui, et le défilement redevient fluide une fois cette page stabilisée.
3. **Given** des correspondances faibles, **When** elles sont signalées ou affichées, **Then** l'indication reste présente et le défilement de cette grille reste fluide une fois le résultat stabilisé.
4. **Given** une photo sélectionnée dans ce résultat, **When** la largeur de la galerie change (inspecteur, fenêtre ou barre latérale), **Then** l'ancrage déjà livré par la slice 055 tient toujours.
5. **Given** des filtres actifs en plus de la recherche « Contenu », **When** le résultat filtré est stabilisé, **Then** le défilement reste fluide et les filtres continuent de restreindre les photos comme avant.

---

### User Story 3 - Ne pas confondre avec la recherche encore en cours (Priority: P2)

La personne distingue un classement encore en cours d'un résultat stabilisé. Le défaut à corriger en priorité est le défilement une fois le résultat stabilisé. Le temps pour obtenir ce résultat (latence de la recherche) ne fait pas partie de cette slice. Si une indexation continue en arrière-plan alors que la liste affichée ne change plus, le défilement de cette liste reste fluide.

**Why this priority** : sans cette distinction, une mesure prise pendant le classement serait attribuée à tort au défilement.

**Independent Test** : lancer une recherche « Contenu » ; observer l'indication d'état tant que le classement n'est pas fini ; n'évaluer la fluidité qu'après stabilisation ; noter si une indexation est encore annoncée à ce moment-là.

**Acceptance Scenarios**:

1. **Given** une recherche « Contenu » dont le classement n'est pas terminé, **When** la personne regarde l'état affiché, **Then** elle peut voir que le résultat n'est pas encore le résultat stabilisé.
2. **Given** le résultat ensuite stabilisé, **When** elle fait défiler, **Then** la fluidité demandée à l'histoire 1 s'applique, que l'indexation de fond soit terminée ou encore annoncée.
3. **Given** la même recherche, **When** on mesure seulement le temps jusqu'à l'affichage des photos, **Then** cette latence n'est ni un critère de réussite ni un échec de cette slice.

---

### Edge Cases

- Résultat « Contenu » trop court pour défiler : la slice ne crée pas de saccade ; la comparaison avec « Nom » porte sur un ensemble qui défile réellement.
- Premier passage sur des rangées jamais affichées, puis passages suivants sur les mêmes rangées : les deux sont évalués séparément. Le défaut rapporté concerne aussi la remontée.
- Correspondances faibles affichées (grille atténuée) et correspondances nettes : les deux restent fluides une fois stabilisées.
- « Afficher 200 de plus » vient d'ajouter des photos : le défilement est jugé après que cette page ne change plus.
- Changement de largeur pendant le défilement : l'ancrage de la slice 055 reste prioritaire sur toute optimisation de fluidité.
- Mode « Nom » avec un filtre de nom qui réduit fortement la liste : la référence de fluidité est un ensemble de taille comparable, pas une liste minuscule face à un grand résultat.
- Passage de « Contenu » à « Nom » et l'inverse : chaque mode retrouve son comportement, sans laisser le défilement saccadé en « Nom ».
- Fermeture ou changement de bibliothèque pendant le défilement : pas de travail qui modifierait les originaux ou les sidecars.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Une fois un résultat « Contenu » affiché et stabilisé, le défilement vertical de la galerie suit le geste sans saccades perceptibles, vers le bas et vers le haut.
- **FR-002** : À fenêtre égale, vignettes de même taille et nombre de photos comparable, cette fluidité est du même ordre que le mode « Nom » sur la même bibliothèque.
- **FR-003** : Plusieurs allers-retours sur les mêmes rangées restent fluides. Le premier passage et les suivants sont tous les deux sans saccades perceptibles une fois les vignettes de ces rangées déjà montrées ; un premier passage ne doit pas, à lui seul, laisser les suivants saccadés.
- **FR-004** : Le mode « Nom » conserve la fluidité qu'il a aujourd'hui. La correction ne le dégrade pas.
- **FR-005** : Le classement par pertinence, la pagination « Afficher 200 de plus », les filtres, l'indication des correspondances faibles, la sélection et l'ancrage lors d'un changement de largeur (slice 055) restent inchangés dans leur résultat visible.
- **FR-006** : La correction ne consiste pas à montrer moins de photos, à désactiver une fonction existante, ni à retirer l'indication des correspondances faibles pour rendre le défilement plus léger.
- **FR-007** : La latence de la recherche (temps jusqu'à l'affichage du résultat) est hors périmètre : elle n'est ni améliorée ni dégradée comme objectif de cette slice.
- **FR-008** : Lorsque la liste affichée est stabilisée, le défilement reste fluide même si une indexation est encore annoncée en arrière-plan.
- **FR-009** : Aucun original ni sidecar n'est modifié, créé ou supprimé.
- **FR-010** : Aucun texte visible nouveau n'est ajouté (constitution, principe VII). Les libellés déjà au catalogue restent mot pour mot.

### Key Entities

- **Résultat Contenu stabilisé** : liste de photos issue d'une recherche « Contenu », affichée, dont l'ordre et le contenu ne changent plus (classement terminé pour cette requête).
- **Classement en cours** : état où la recherche « Contenu » n'a pas encore livré cette liste stable. Distinct du défilement.
- **Correspondance faible** : photo signalée comme peu pertinente, avec l'indication déjà livrée, éventuellement affichée atténuée si la personne choisit de la voir.
- **Charge comparable** : même bibliothèque, même taille de fenêtre, même taille de vignettes, ensembles de photos de taille voisine entre « Nom » et « Contenu ».
- **Aller-retour** : descente puis remontée sur les mêmes rangées, répétée pour séparer le premier passage des suivants.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Sur un résultat « Contenu » stabilisé, au moins deux allers-retours verticaux sur les mêmes rangées se font sans saccade perceptible, à la descente comme à la remontée.
- **SC-002** : Le même parcours en mode « Nom », à charge comparable, reste le repère : le mode « Contenu » n'est pas jugé fluide s'il reste visiblement plus saccadé que « Nom », et « Nom » ne devient pas plus saccadé qu'avant la correction.
- **SC-003** : Une mesure de défilement, relevée dans les mêmes conditions avant et après correction (par exemple durée des à-coups, ou photos dont la vignette n'est pas prête au moment où la rangée est montrée), montre un rapprochement du mode « Contenu » vers le mode « Nom » sur le résultat stabilisé. La latence de la recherche n'entre pas dans cette mesure.
- **SC-004** : Classement par pertinence, « Afficher 200 de plus », filtres, correspondances faibles, sélection et ancrage au changement de largeur se comportent comme avant cette slice.
- **SC-005** : Aucun original ni sidecar n'est modifié. Aucun libellé nouveau n'apparaît.
- **SC-006** : La fluidité n'est déclarée tenue que si l'essai a lieu dans la vraie fenêtre. Un contrôle hors écran, seul, ne suffit pas.

## Assumptions

- « Saccade perceptible » désigne un à-coup que la personne voit en suivant les rangées, par contraste avec le défilement continu du mode « Nom » à charge comparable. Le plan fixera la mesure chiffrée (durée d'à-coup ou vignettes hors budget) sans changer ce critère vu par la personne.
- « Stabilisé » signifie que la liste affichée pour la requête ne change plus. Un classement encore en cours n'est pas le scénario prioritaire.
- La cause n'est pas supposée. Le diagnostic comparera « Nom » et « Contenu » avant toute modification.
- La bibliothèque de l'essai manuel est celle déjà ouverte par la personne ; les tests automatisés restent sur des dossiers temporaires.
- La slice ne change pas le modèle de recherche, le seuil de correspondance faible, ni la taille de page de 200.
- Aucun amendement constitutionnel n'est requis.

## Hors périmètre

- Latence de la recherche « Contenu » (temps jusqu'au premier résultat ou jusqu'à la fin du classement).
- Qualité du classement, du modèle, ou des correspondances.
- Réduction du nombre de résultats, désactivation des correspondances faibles, ou autre allègement qui masquerait le défaut.
- Modification des originaux, des sidecars, ou du catalogue d'une autre application.
- Ancrage au changement de largeur (slice 055), sauf pour vérifier qu'il ne régresse pas.
- Fluidité d'autres vues (vue agrandie, comparaison, inspecteur).
