# Feature Specification: Lecture technique de quelques photos

**Feature Branch**: `013-technical-reading`

**Created**: 2026-12-02

**Status**: **Close le 2026-12-03.** Calculs Swift natifs, pas une exécution de Facet ni une analyse IA. La voie Python est non retenue ([experiment-report.md](experiment-report.md)). L'essai Swift est dans [native-experiment-report.md](native-experiment-report.md). **Validation manuelle de l'utilisateur le 2026-12-03** (panneau et cinq contrôles), séparée des tests : [verification.md](verification.md). L'invalidation après remplacement d'un fichier n'est pas présentée comme essayée à la main. JPEG et PNG seulement.

**Input**: User description : « Je peux demander une analyse technique sur quelques photos sélectionnées, consulter ses résultats et conserver mes décisions manuelles indépendamment. » L'exemple donné était un indicateur de netteté. Le périmètre validé est la paire **netteté** et **exposition**. Aucun autre indicateur.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Lire la netteté et l'exposition des photos sélectionnées (Priority: P1)

La personne sélectionne quelques photos, demande une lecture technique, puis voit, pour chacune, la variance du laplacien et les indicateurs d'exposition (luminance moyenne, part des tons sombres, part des tons clairs). Elle peut comparer ces photos lorsque les conditions de calcul enregistrées sont les mêmes. Ces nombres ne classent pas les photos.

**Why this priority**: c'est le plus petit renseignement utile pour trier quelques prises, et il se consulte sans attendre une analyse de toute la bibliothèque.

**Independent Test**: sélectionner entre une et douze photos, demander la lecture, retrouver pour chaque photo réussie sa netteté et son exposition, rattachées à cette photo.

**Acceptance Scenarios**:

1. **Given** une à douze photos sélectionnées dans la vue affichée, **When** la personne demande la lecture technique, **Then** chaque photo réussie montre une netteté et une exposition, et la personne voit quelle photo porte quelle paire.
2. **Given** une demande en cours, **When** la personne consulte les résultats au fur et à mesure, **Then** une photo déjà lue montre ses deux mesures, et une photo pas encore lue ne montre pas les mesures d'une autre.
3. **Given** des résultats déjà obtenus, **When** la personne quitte l'application et la rouvre sur la même bibliothèque, **Then** elle retrouve les mêmes mesures pour les mêmes photos.
4. **Given** plus de douze photos sélectionnées, ou aucune, **When** la personne demande la lecture, **Then** aucune lecture ne démarre et le refus dit pourquoi.
5. **Given** une photo sombre ou volontairement douce et une photo nette, **When** la personne lit les indicateurs, **Then** elle voit les nombres et leurs conditions de calcul, et aucun texte ne déclare une photo mauvaise, floue au sens d'un défaut, ou mal exposée.
6. **Given** deux lectures obtenues avec des conditions de calcul différentes, **When** la personne les consulte, **Then** elles ne sont pas présentées comme comparables.

---

### User Story 2 - Garder les décisions manuelles indépendantes (Priority: P2)

La lecture éclaire le tri. Elle ne choisit pas à la place de la personne. Conserver, à revoir, rejeter ou sans décision restent exactement ce qu'ils étaient.

**Why this priority**: une mesure qui écraserait une décision rendrait l'outil inutilisable pour un tri déjà commencé.

**Independent Test**: noter les décisions des photos avant la demande, lancer la lecture, décider encore pendant qu'elle avance, puis comparer : les décisions sont celles que la personne a posées, et les mesures ne portent aucun libellé de décision.

**Acceptance Scenarios**:

1. **Given** des photos déjà décidées, **When** la lecture se termine, **Then** chaque décision est inchangée, y compris l'absence de décision.
2. **Given** une lecture en cours, **When** la personne pose ou change une décision, **Then** cette décision est enregistrée et reste celle qui est affichée à la fin.
3. **Given** une photo avec ses deux mesures, **When** la personne les consulte, **Then** elles sont présentées comme des mesures, jamais comme conserver, à revoir ou rejeter, et aucune photo n'est désignée comme la meilleure.
4. **Given** une nouvelle lecture des mêmes photos, **When** elle se termine, **Then** les mesures de ces photos sont remplacées par les nouvelles, et les décisions restent celles de la personne.

---

### User Story 3 - Savoir quand la lecture n'a pas eu lieu (Priority: P3)

Si le moteur n'est pas disponible, si une photo ne peut pas être lue, si la personne annule, ou si elle change de bibliothèque pendant la demande, l'application le dit. Elle ne montre pas un résultat inventé, ni le résultat d'une autre bibliothèque.

**Why this priority**: une mesure fausse ou mélangée serait pire que pas de mesure. Le tri sans analyse doit continuer.

**Independent Test**: tenter la lecture sans moteur ; échouer une photo au milieu d'une sélection ; annuler ; changer de bibliothèque pendant une demande. Dans chaque cas, les décisions et les photos de la bibliothèque affichée restent cohérentes, et l'état affiché dit ce qui s'est passé.

**Acceptance Scenarios**:

1. **Given** l'application sans programme externe, **When** la personne demande la lecture, **Then** le calcul a lieu dans l'application. Parcourir, sélectionner et décider restent possibles sans cette demande. Un fichier illisible ne produit aucun nombre.
2. **Given** une sélection dont une photo ne peut pas être lue, **When** la demande se termine, **Then** cette photo est signalée sans mesure, et les autres photos réussies ont les leurs.
3. **Given** une demande en cours, **When** la personne l'annule, **Then** l'annulation est visible, les mesures déjà obtenues pour cette demande restent consultables, et aucune mesure n'arrive ensuite pour une photo pas encore lue.
4. **Given** une demande en cours sur une bibliothèque, **When** la personne en affiche une autre, **Then** les résultats de la première ne s'affichent pas comme ceux de la seconde, et les décisions de la seconde ne changent pas à cause de cette demande.

---

### Edge Cases

- Une seule photo sélectionnée : la lecture a lieu, avec une netteté et une exposition.
- La douzième photo est acceptée ; la treizième sélectionnée fait refuser la demande avant qu'elle ne commence.
- Une photo quitte la sélection pendant la lecture : la demande continue pour les photos qui en faisaient partie au moment de la demande.
- Une photo disparaît du dossier pendant la lecture : elle est signalée sans mesure ; les autres continuent.
- Deux demandes d'affilée : la seconde attend que la première soit finie ou annulée ; il n'y a pas deux lectures en même temps.
- Changer de vue (période, collection, filtre, personne) ne mélange pas les mesures : chaque mesure reste attachée à sa photo.
- Une bibliothèque absente ou illisible : la demande ne démarre pas, les décisions déjà enregistrées restent lisibles.
- Relancer l'application pendant une demande : au retour, les mesures déjà obtenues sont là ; la demande interrompue ne reprend pas toute seule.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: La personne DOIT pouvoir demander une lecture technique des photos **sélectionnées** dans la vue affichée, de **une à douze** photos. Au-delà, ou sans sélection, la demande est refusée avant de commencer, avec la raison.
- **FR-002**: Pour chaque photo réussie, la lecture DOIT fournir la variance du laplacien et les trois indicateurs d'exposition (luminance moyenne, proportion de tons sombres, proportion de tons clairs), rattachés à cette photo. Ce ne sont pas une note sur 10. Ils ne sont comparables entre photos que lorsque `formula_id` et `parameter_id` sont les mêmes.
- **FR-003**: La personne DOIT voir, pour la photo qu'elle consulte, ses deux mesures quand elles existent, et un état explicite quand la photo est en attente, impossible à lire, ou sans lecture.
- **FR-004**: Les mesures DOIVENT rester consultables après fermeture et réouverture de l'application, pour la même bibliothèque et les mêmes photos.
- **FR-005**: Une mesure NE DOIT PAS être présentée comme une décision, ni désigner une photo comme meilleure qu'une autre. Le texte NE DOIT PAS déclarer une photo mauvaise, ratée, floue au sens d'un défaut, ou mal exposée. Une image sombre ou volontairement douce garde ses indicateurs sans verdict.
- **FR-006**: Les décisions manuelles DOIVENT rester exactement celles de la personne avant, pendant et après la lecture, y compris une décision posée pendant la demande et une photo laissée sans décision.
- **FR-007**: Une nouvelle lecture des mêmes photos DOIT remplacer leurs mesures précédentes, et ne DOIT PAS modifier leurs décisions.
- **FR-008**: La demande DOIT porter sur les photos sélectionnées **au moment où elle est lancée**. Un changement de sélection ensuite ne retire pas une photo déjà prise dans la demande, et n'y ajoute rien.
- **FR-009**: Les originaux, les fichiers compagnons, et les données des autres applications NE DOIVENT PAS être modifiés par cette lecture.
- **FR-010**: Le calcul DOIT se faire dans le processus de l'application. Aucun Python, aucune roue et aucun modèle ne sont exigés. Parcourir, sélectionner et décider DOIVENT rester possibles sans lancer de lecture.
- **FR-011**: Une photo impossible à lire DOIT être signalée sans mesure inventée. Les autres photos de la même demande gardent leur propre résultat.
- **FR-012**: La personne DOIT pouvoir annuler une demande en cours. L'annulation est visible. Les mesures déjà obtenues pour cette demande restent. Aucune mesure nouvelle n'est ajoutée ensuite.
- **FR-013**: Un résultat calculé pour une bibliothèque NE DOIT PAS être affiché comme le résultat d'une autre bibliothèque, même s'il arrive après le changement.
- **FR-014**: Une seconde demande NE DOIT PAS démarrer tant que la première n'est pas terminée ou annulée.
- **FR-015**: Chaque lecture affichée DOIT montrer d'abord quatre lignes compactes : netteté (indice sans seuil), luminance moyenne (niveau), tons sombres et tons clairs (pourcentages). Les explications, la taille analysée, le redressement, `formula_id` et `parameter_id` sont dans « Détails du calcul », fermé par défaut. Deux indicateurs NE DOIVENT PAS être présentés comme comparables lorsque ces conditions diffèrent. Ils NE DOIVENT PAS être présentés comme les colonnes d'un balayage Facet. Il n'y a pas de note sur 10, ni de seuil de qualité.

L'intégration couvre l'affichage, l'annulation, la persistance et le changement de bibliothèque. La validation manuelle du 2026-12-03 est dans [verification.md](verification.md).

### Key Entities

- **Lecture technique** : pour une photo, la variance du laplacien, la luminance moyenne, les deux proportions de tons, les tailles, l'orientation, `formula_id` et `parameter_id`. C'est une réimplémentation Swift, pas une sortie du moteur Facet. Elle n'est pas une décision. La version essayable la range dans `ai_technical`, à part des décisions. L'état en attente reste en mémoire et n'est pas une ligne.
- **Décision manuelle** : conserver, à revoir, rejeter, ou l'absence de décision. Elle existe déjà. Cette slice la lit et la laisse écrire par les gestes déjà connus. Elle ne la déduit jamais d'une mesure.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Sur une sélection de une à douze photos lisibles, la personne obtient une netteté et une exposition pour **chacune**, rattachées à la bonne photo, et peut les revoir après avoir quitté et rouvert l'application.
- **SC-002** : Après une lecture, y compris une décision posée pendant la demande, **toutes** les décisions manuelles sont identiques à celles que la personne a posées. Aucune décision n'apparaît ou ne disparaît à cause de la lecture.
- **SC-003** : Aucune mesure n'est libellée conserver, à revoir ou rejeter. Aucune photo n'est désignée comme la meilleure, ni déclarée mauvaise, floue au sens d'un défaut, ou mal exposée. Les conditions de calcul sont visibles. Deux lectures aux conditions différentes ne sont pas présentées comme comparables.
- **SC-004** : Une demande au-delà de douze photos ou sans sélection ne démarre pas. Le refus est visible. Le parcours et les décisions restent utilisables sans lecture.
- **SC-005** : Sur une sélection mêlant photos lisibles et une photo impossible, les lisibles ont leurs deux mesures et l'impossible est signalée sans mesure.
- **SC-006** : Après un changement de bibliothèque pendant une demande, aucune mesure de la bibliothèque quittée n'est présentée comme celle de la bibliothèque affichée.

## Assumptions

- **Périmètre validé le 2026-12-02**, précisé le même jour : indicateurs natifs de netteté et d'exposition, une à douze photos. Pas une note Facet sur 10. L'indicateur de netteté était l'exemple. Aucun indicateur supplémentaire. Les séries et le meilleur cliché restent hors de cette slice.
- **Douze photos** est le plafond de « quelques ». Une photo seule est acceptée.
- **L'expérimentation** a calculé et vérifié. L'intégration essayable écrit la lecture dans le catalogue privé, séparée des décisions, et l'affiche sous « Indicateurs techniques ». Les droits ne changent pas.
- La base, les réglages et le code installé du Facet personnel ne sont pas utilisés. Les formules sont réécrites ; les identifiants `culling-swift/...` le disent.
- Texture, bruit, éclairage et intention artistique influencent les mesures. Elles ne promettent pas un classement universel.
- La sélection multiple, les décisions et le changement de bibliothèque gardent les règles déjà livrées (slices 002, 011 et 012).
- Hors de cette slice : séries, meilleur cliché, esthétique, visages, similarité, mots-clés proposés par l'analyse, filtre ou collection fondés sur une mesure, note sous chaque vignette de toute la bibliothèque, export, écriture dans les fichiers.
