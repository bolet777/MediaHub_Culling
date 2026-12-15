# Feature Specification: Extraire la session de rapprochement

**Feature Branch**: `061-extraire-session-rapprochement` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-14

**Status**: Close le 2026-12-14 — implémentation et validation manuelle réussies

**Input**: Extraire d’`AppModel` la session de rapprochement vers un `RelocationModel` dédié, observable et tenu sur l’acteur principal, sans changer l’usage, les règles ni les données de rapprochement.

**Références**: [audit de complexité](../../docs/06-audit-complexite-et-slices.md), [slice 008](../008-photo-relocation/spec.md), [constitution](../../.specify/memory/constitution.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Retrouver le même parcours de rapprochement (Priority: P1)

Après une actualisation, la personne voit les mêmes avis et propositions qu’aujourd’hui. Elle ouvre « Rapprochements », parcourt toutes les pages, recherche une photo, examine une proposition, choisit les données à conserver lorsqu’un conflit existe, confirme ou refuse, puis peut défaire prudemment un rapprochement.

**Why this priority**: l’extraction n’a de valeur que si tous les comportements livrés par la slice 008 restent utilisables et identiques.

**Independent Test**: sur un catalogue et un dossier synthétiques temporaires, produire un historique, des mises à part et des propositions au-delà d’une page ; parcourir, rechercher, confirmer, refuser et défaire ; comparer les états, totaux, messages et fichiers au comportement existant.

**Acceptance Scenarios**:

1. **Given** un historique, des propositions et des mises à part, **When** la personne ouvre la feuille et charge les pages suivantes, **Then** les mêmes éléments, totaux exacts et commandes sont accessibles dans le même ordre.
2. **Given** une proposition sans conflit, **When** la personne l’examine puis confirme, **Then** rien n’est appliqué avant la confirmation et le résultat catalogue est identique au comportement actuel.
3. **Given** un conflit de décision ou de note, **When** la personne choisit explicitement un côté puis confirme, **Then** le choix, le relevé et la possibilité de défaire restent identiques.
4. **Given** une proposition, **When** la personne la refuse, **Then** ce refus reste mémorisé selon les règles actuelles.
5. **Given** un rapprochement dont les données ont changé depuis, **When** la personne demande de le défaire, **Then** l’annulation prudente est refusée et expliquée comme aujourd’hui.

---

### User Story 2 - Quitter un contexte sans résultat périmé (Priority: P1)

La personne peut fermer la feuille, lancer ou terminer une actualisation, ou changer de bibliothèque pendant qu’une page ou des propositions sont calculées. Le travail devenu sans objet est annulé ou ignoré ; aucun brouillon, résultat ou avis de l’ancienne bibliothèque n’apparaît dans la nouvelle.

**Why this priority**: déplacer la propriété des tâches et subscriptions ne doit ni prolonger leur cycle de vie ni permettre à un résultat tardif de contaminer un autre contexte.

**Independent Test**: ouvrir une proposition dans une première bibliothèque, retarder le calcul, changer de bibliothèque puis laisser finir l’ancien travail ; vérifier que la feuille et le brouillon sont fermés, que seuls les résultats de la seconde bibliothèque sont visibles et qu’aucune écriture n’a eu lieu.

**Acceptance Scenarios**:

1. **Given** une proposition ou une recherche ouverte, **When** la feuille se ferme, **Then** le brouillon et la recherche sont abandonnés sans écriture et le focus revient à la grille.
2. **Given** un calcul de propositions en cours, **When** la bibliothèque affichée change, **Then** l’ancien calcul ne publie aucun résultat dans la nouvelle bibliothèque.
3. **Given** une confirmation préparée, **When** une lecture de bibliothèque est en cours, **Then** les gestes d’écriture restent inactifs comme aujourd’hui.
4. **Given** une bibliothèque quittée puis revisitée, **When** sa session est reprise, **Then** elle repart de l’état courant du catalogue, sans page, brouillon ni refus d’interface conservé de la visite précédente.

---

### User Story 3 - Limiter l’observation au rapprochement (Priority: P2)

Les vues de rapprochement suivent un modèle consacré à leur session. Le reste de l’application ne porte plus les pages, brouillons, tâches ni subscriptions de ce domaine ; il n’intervient que lorsqu’une action doit actualiser la bibliothèque affichée ou la grille.

**Why this priority**: c’est le bénéfice de maintenabilité recherché par l’audit ; déplacer seulement le code ou les déclarations ne réduit pas la responsabilité d’`AppModel`.

**Independent Test**: vérifier la structure et le comportement de la fenêtre : les vues de rapprochement observent le sous-modèle, celui-ci possède et réinitialise son état, et les effets visibles hors rapprochement passent par une façade bornée.

**Acceptance Scenarios**:

1. **Given** la fenêtre de bibliothèque, **When** les états de rapprochement changent, **Then** `RelocationSheet` et `RelocationProposalViews` les obtiennent du sous-modèle et non d’`AppModel`.
2. **Given** une fermeture, un changement de bibliothèque ou l’arrêt de l’application, **When** le cycle de vie correspondant se termine, **Then** le sous-modèle annule ses tâches et libère ses subscriptions.
3. **Given** une confirmation, une annulation ou un geste sur le volume qui change le catalogue affiché, **When** la grille ou la bibliothèque doivent être actualisées, **Then** une façade minimale demande cet effet à l’application sans donner au sous-modèle l’accès en écriture à l’état privé d’`AppModel`.

### Edge Cases

- Une page demandée juste avant la fermeture ou un changement de bibliothèque termine en retard.
- Une subscription de l’ancienne bibliothèque publie après l’installation de celle de la nouvelle.
- La photo ou la proposition change entre l’affichage du brouillon et la confirmation.
- La recherche reçoit une nouvelle requête après plusieurs pages chargées : elle repart de la première page.
- Une liste a un total exact supérieur à sa page, y compris les propositions non encore chargées.
- Plusieurs candidats partagent une proposition ; charger davantage ne change ni leur ordre ni les choix déjà affichés.
- La feuille se ferme pendant une confirmation, une recherche ou une demande d’annulation.
- L’application s’arrête avec une tâche de proposition et une subscription actives.
- Une actualisation produit un avis de dossier suspect, de volume différent ou de lecture incomplète.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Tous les avis, libellés, états, commandes et résultats visibles du rapprochement DOIVENT rester identiques.
- **FR-002**: La pagination de l’historique, des mises à part, des groupes de propositions, des candidats et de la recherche DOIT conserver ses totaux exacts, ses tailles actuelles et l’accès à toutes les entrées.
- **FR-003**: Les règles actuelles de proposition, confirmation, conflit, refus mémorisé, rattachement manuel et annulation prudente DOIVENT rester inchangées.
- **FR-004**: Les calculs devenus périmés après fermeture, changement de bibliothèque ou remplacement de session NE DOIVENT publier aucun résultat ni provoquer aucune écriture.
- **FR-005**: Les tâches et subscriptions propres au rapprochement DOIVENT être annulées ou libérées à la fermeture du contexte, au changement de bibliothèque et à l’arrêt.
- **FR-006**: Un modèle de rapprochement dédié, observable et tenu sur l’acteur principal DOIT posséder réellement l’état de la feuille, les pages, les propositions, les brouillons, la recherche, les demandes d’annulation, les tâches et les subscriptions de rapprochement.
- **FR-007**: `AppModel` NE DOIT PLUS posséder les tâches, pages, limites de candidats, brouillons, recherche, propositions ni subscriptions propres au rapprochement.
- **FR-008**: Les vues de rapprochement DOIVENT observer le modèle dédié pour leur état et leurs actions propres ; elles NE DOIVENT PLUS observer `AppModel` à cette fin.
- **FR-009**: `AppModel` PEUT conserver uniquement une façade minimale pour fournir le contexte de bibliothèque et demander une actualisation de la bibliothèque ou de la grille lorsqu’un résultat de rapprochement l’exige.
- **FR-010**: L’extraction NE DOIT PAS élargir globalement les accès privés, exposer en écriture l’état d’`AppModel`, ajouter d’API publique ni introduire d’abstraction générique spéculative.
- **FR-011**: Une simple extension ou séparation en fichiers NE satisfait PAS cette slice : la propriété de l’état et du cycle de vie DOIT être transférée au modèle dédié.
- **FR-012**: Aucun algorithme, schéma, requête métier, catalogue, identité de photo ni règle de sélection de candidats NE DOIT changer.
- **FR-013**: Aucune lecture supplémentaire du contenu des images NE DOIT être effectuée ; les observations de fichiers existantes restent bornées aux faits déjà utilisés.
- **FR-014**: Aucun original, sidecar, fichier `.mediahub/` ou catalogue externe NE DOIT être créé, modifié, déplacé, renommé ni supprimé.
- **FR-015**: Les assertions métier existantes des suites de rapprochement DOIVENT être préservées ; une assertion ne peut changer que pour viser le nouveau propriétaire de l’état, sans affaiblir le comportement vérifié.
- **FR-016**: Une caractérisation du changement de bibliothèque pendant une proposition DOIT être ajoutée uniquement si l’examen des tests confirme que ce risque n’est pas déjà couvert.
- **FR-017**: Tous les tests et essais DOIVENT utiliser exclusivement des catalogues, dossiers et données synthétiques temporaires, avec attentes asynchrones bornées.
- **FR-018**: L’application DOIT rester compilable et utilisable après chaque étape d’extraction prévue.

### Key Entities

- **Session de rapprochement**: état temporaire associé à la bibliothèque affichée : visibilité de feuille, pages, propositions, recherche, confirmation, demande d’annulation, avis et travail en cours.
- **Contexte de bibliothèque**: identité de la bibliothèque active, accès au catalogue et disponibilité des gestes pendant une lecture.
- **Résultat de rapprochement**: résultat structuré d’un geste susceptible d’exiger une actualisation hors de la session, sans accès direct à l’état privé de l’application.
- **Génération de session**: identité logique du contexte courant permettant d’ignorer un résultat produit pour une bibliothèque ou une session quittée.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Les suites `RelocationModelTests`, `RelocationProposalModelTests`, `RelocationLimitsModelTests` et les suites catalogue associées conservent 100 % de leurs assertions métier et passent sur données temporaires.
- **SC-002**: Dans la caractérisation « proposition en cours puis changement de bibliothèque », zéro brouillon, proposition, avis ou écriture de l’ancienne bibliothèque apparaît dans la nouvelle.
- **SC-003**: Les cinq familles de pagination atteignent 100 % de leurs entrées et présentent les mêmes totaux exacts qu’avant l’extraction.
- **SC-004**: Les vues de rapprochement ont zéro observation d’`AppModel` pour leur état propre ; `AppModel` a zéro tâche, page, brouillon ou subscription de rapprochement.
- **SC-005**: Un parcours manuel ouvre la feuille, charge une page supplémentaire, annule une proposition et ferme pendant un calcul sans différence visible ni blocage.
- **SC-006**: La compilation finale et l’unique passe complète de clôture prévues par la constitution réussissent, sans lecture de bibliothèque réelle ni modification d’original.

## Assumptions

- Le comportement de référence est celui de la slice 008, y compris ses corrections de pagination et d’oubli prudent.
- Le modèle dédié reste dans la couche application ; le catalogue et les règles de `CullingCore` ne changent pas.
- Un changement de bibliothèque termine la session courante plutôt que de conserver un cache de session par bibliothèque.
- Les messages restent fournis par le catalogue de localisation existant ; aucun texte visible nouveau n’est nécessaire.
- Les mesures de performance et la réduction des publications globales sont des sujets séparés : aucun gain d’exécution n’est revendiqué par cette extraction.
- La suppression complète d’une collection, l’identité durable au-delà des règles actuelles et les rapprochements entre bibliothèques restent hors périmètre.
