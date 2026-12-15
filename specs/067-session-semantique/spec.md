# Feature Specification: Extraire la session sémantique de l'application

**Feature Branch**: `067-session-semantique` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: Les fichiers `AppModel+Semantic*.swift` (indexation, démarrage automatique, pause, débit) séparent le texte mais pas la propriété de l'état : 28 propriétés stockées, 5 tâches et la portée du run d'analyse vivent dans `AppModel`. Donner à cette session un objet dédié qui possède tâches, jetons, progression, pause, conditions système, débit et compte à rebours. Aucun changement de modèle, d'index, de classement ni d'écriture.

**Références** : [audit de complexité](../../docs/06-audit-complexite-et-slices.md), slice 067 ; slice [044](../044-analyse-arriere-plan/spec.md) (analyse en arrière-plan, démarrage automatique, pause et reprise) ; [063](../063-isoler-projection-bibliotheque/spec.md), [065](../065-session-filtres/spec.md) ; [constitution](../../.specify/memory/constitution.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Analyser comme avant (Priority: P1)

La personne lance l'analyse de la bibliothèque, la met en pause, la reprend, change de bibliothèque, revient, laisse le démarrage automatique partir après son délai, voit la progression, l'estimation de durée, la pause système (batterie, chaleur) et la reprise automatique. Puis elle lance une recherche par contenu. Tout se comporte comme avant.

**Why this priority**: l'analyse tourne en arrière-plan pendant le tri ; une régression (analyse qui repart malgré une pause, progression d'une autre bibliothèque) se verrait tout de suite et coûterait du temps machine.

**Independent Test**: les suites sémantiques existantes passent sans modification d'assertion.

**Acceptance Scenarios**:

1. **Given** une analyse en cours, **When** la personne met en pause, **Then** l'analyse s'arrête à la fin du lot en cours, la pause est mémorisée et rien ne repart tout seul.
2. **Given** une analyse en cours, **When** la personne change de bibliothèque, **Then** l'analyse est annulée et ses rappels tardifs sont ignorés ; le démarrage automatique est replanifié pour la nouvelle bibliothèque.
3. **Given** le démarrage automatique activé et du travail en attente, **When** le délai expire, **Then** l'analyse démarre une seule fois.
4. **Given** une pause système (batterie faible), **When** les conditions redeviennent bonnes, **Then** l'analyse reprend après le délai de reprise, sauf pause de la personne.
5. **Given** aucun modèle et aucun index, **When** la personne ouvre le mode Contenu, **Then** les panneaux et messages sont ceux d'aujourd'hui.

---

### User Story 2 - Une session qui possède son état (Priority: P1)

Le jeton et la portée du run, la bibliothèque du run, l'état publié de l'indexation, l'instantané de progression, la planification et le compte à rebours du démarrage automatique, les raisons de pause et de ralentissement système, la reprise forcée, la reprise automatique, la surveillance des conditions système, la pause coopérative demandée par la personne, le suivi du débit et l'estimation vivent dans `SemanticSearchSession`. `AppModel` lui fournit le contexte (catalogue, bibliothèque affichée, disponibilité du modèle) et applique ses effets d'affichage.

**Why this priority**: c'est le bénéfice demandé par l'audit : un seul propriétaire pour les tâches et l'état de la session.

**Independent Test**: tests de la session avec un hôte factice, sans `AppModel` ni catalogue.

**Acceptance Scenarios**:

1. **Given** la session et un hôte factice, **When** on démarre, annule, met en pause, reprend, reçoit des décisions de conditions système, **Then** jetons, raisons et planifications suivent les règles actuelles.
2. **Given** un rappel d'un run annulé, **When** il arrive après l'annulation, **Then** il est ignoré.
3. **Given** la session arrêtée (`shutDown`), **When** on attend, **Then** aucune de ses tâches ne tourne encore (surveillance, démarrage automatique, compte à rebours, reprise automatique, débit).

---

### User Story 3 - Une horloge factice fiable (Priority: P2)

L'horloge factice des tests ne réveille que les attentes échues et n'avance pas d'elle-même. `testFakeAutoStartClockAdvances` cesse d'être instable.

**Why this priority**: prérequis de l'audit ; les tests de démarrage automatique et de reprise reposent sur cette horloge.

**Independent Test**: le test passe 20 fois de suite.

**Acceptance Scenarios**:

1. **Given** une attente jusqu'à t+45, **When** l'horloge avance de 10 puis de 40, **Then** l'attente se termine et l'horloge vaut t+50, quel que soit l'ordre d'inscription.

### Edge Cases

- Retrait de la bibliothèque en cours d'analyse : run annulé, autres bibliothèques non touchées.
- Pause de la personne pendant une pause système : la pause de la personne l'emporte ; aucune reprise automatique.
- Conditions système qui changent pendant une reprise forcée : la reprise forcée est levée.
- Fin d'un run annulé par une décision système : raison de pause posée, reprise automatique planifiée.
- Analyse terminée : raisons levées, démarrage automatique replanifié.
- Démarrage alors qu'une analyse tourne : l'ancienne est annulée, une seule tourne.
- Démarrage refusé (catalogue indisponible, bibliothèque hors ligne) : message actuel, aucun run.
- Arrêt de l'application : toutes les tâches de la session sont annulées.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Comportement, textes, délais (démarrage automatique 45 s, reprise système 30 s) et accessibilité de l'analyse DOIVENT rester identiques.
- **FR-002** : `SemanticIndex`, `SemanticIndexingCoordinator`, le classement, les modèles et leurs paquets NE DOIVENT PAS changer. Aucun accès réseau, aucune écriture de photo.
- **FR-003** : `SemanticSearchSession` (`@MainActor`, `ObservableObject`) DOIT posséder l'état et les tâches listés en US2, ainsi que la lecture et l'écriture de la politique d'analyse (`SemanticAnalysisPolicy`) dans les préférences.
- **FR-004** : La session NE DOIT PAS lire `AppModel` directement. Elle lit son contexte et applique ses effets par un protocole d'hôte étroit (`SemanticSessionHost`).
- **FR-005** : Chaque rappel du run DOIT porter le jeton, la portée et la bibliothèque du run, et être ignoré s'ils ne sont plus courants.
- **FR-006** : `shutDown()` DOIT annuler toutes les tâches de la session : run, démarrage automatique, compte à rebours, reprise automatique, surveillance système, débit. (Aujourd'hui la surveillance système et le compte à rebours survivent à l'arrêt du modèle.)
- **FR-007** : Les effets d'affichage (panneau du mode Contenu, message de démarrage refusé, préparation du modèle, corpus de la recherche par contenu) RESTENT dans `AppModel`.
- **FR-008** : L'API d'`AppModel` utilisée par les vues et la production (`startSemanticIndexing`, `pauseSemanticAnalysis`, `semanticIndexingStatus`, …) reste disponible comme façade d'une ligne.
- **FR-009** : Les crochets de test (horloge, délais, compteurs) sont portés par la session ; les tests y accèdent par `model.semanticSession`.
- **FR-010** : `FakeAutoStartClock` NE DOIT réveiller que les attentes dont l'échéance est atteinte et NE DOIT PAS avancer l'heure lors d'un réveil.
- **FR-011** : Aucun texte nouveau, aucune clé de traduction ajoutée ou retirée.

### Key Entities

- **SemanticSearchSession** : run (jeton, portée, bibliothèque), état publié, instantané de progression, démarrage automatique, conditions système, pause coopérative, débit, confirmation de reprise forcée.
- **SemanticSessionHost** : catalogue, accès, erreur fatale, bibliothèque affichée et listée, services, préparation du modèle, effets d'affichage, sessions de dossier.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : 100 % des suites citées dans `quickstart.md` passent sans modification d'assertion (seuls les chemins d'accès aux crochets de test changent).
- **SC-002** : `AppModel` ne déclare plus aucune des 28 propriétés stockées de la session (inventaire de research §1).
- **SC-003** : Les trois fichiers `AppModel+Semantic{AutoStart,Pause,Throughput}.swift` disparaissent ; `AppModel+SemanticIndexing.swift` ne garde que les lectures et opérations d'index (lecture servie, effacement, changement d'espace, récupération).
- **SC-004** : Tests de la session avec hôte factice ajoutés, dont l'arrêt de toutes les tâches.
- **SC-005** : `testFakeAutoStartClockAdvances` passe 20 fois de suite.
- **SC-006** : `MediaHubCullingApp.swift` ne grossit pas ; aucun fichier nouveau au-dessus de 500 lignes.
- **SC-007** : La passe complète réussit.

## Assumptions

- **Hors périmètre, reporté** (research §3) : l'état du modèle et de l'import (`semanticModelReadiness`, `contentSearchModelAvailability`, import, remplacement, restauration) et le corpus de la recherche par contenu (jeton figé, cache, sondage). Ils appartiennent à la gestion du modèle et au contrôleur de recherche, pas au run d'analyse ; les déplacer ensemble multiplierait le risque. La session les lit par l'hôte.
- `semanticServices` reste dans `AppModel` : la configuration du modèle le remplace ; la session le lit par l'hôte au démarrage d'un run.
- `AppModel` relaie les changements de la session (comme pour 065), pour que les vues qui l'observent restent à jour.
