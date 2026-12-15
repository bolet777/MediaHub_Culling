# Research — slice 067

## 1. Inventaire de l'état à déplacer

28 propriétés stockées d'`AppModel` (`MediaHubCullingApp.swift`), toutes écrites par `AppModel+Semantic{Indexing,AutoStart,Pause,Throughput}.swift` :

| Groupe | Propriétés |
|---|---|
| Run | `semanticScope`, `semanticRunToken`, `semanticRunLibraryID`, `semanticIndexingStatus` (`@Published`), `semanticIndexingProgressSnapshot` |
| Démarrage automatique | `semanticAutoStartTask`, `semanticAutoStartScheduleToken`, `semanticAutoStartScheduledFireDate`, `semanticAutoStartCountdownTask`, `semanticAutoStartCountdownTick` |
| Conditions système | `semanticSystemConditionMonitoring`, `semanticSystemThrottleReason`, `semanticSystemPauseReason`, `semanticForceResumeDespiteSystem`, `semanticSystemAutoResumeTask`, `semanticSystemMonitorTask`, `semanticLastWorkerCapDecision`, `semanticCooperativePauseRequestedByUser`, `isSemanticResumeDespiteSystemConfirmationPresented` (`@Published`) |
| Débit | `semanticThroughputTracker`, `semanticThroughputLastRecordedDone`, `semanticThroughputCachedETA`, `semanticThroughputTrackTask` |
| Crochets de test | `testingSemanticAutoStartClock`, `testingSemanticAutoStartDelay`, `testingSemanticAutoStartDidFire`, `testingSemanticIndexingStartCount`, `testingSemanticSystemAutoResumeDelay` |

Lectures hors des quatre fichiers : `semanticRunToken != nil` (4 endroits : `AppModel` ×2, `ContentSearchStatePanel`, `AppModel+ContentSearchModel`), présentation de l'analyse (`AppModel+ContentSearchAnalysisPresentation` : compte à rebours, raisons, instantané, estimation), `shutDown` (`semanticScope`).

**Décision** : tout passe dans `SemanticSearchSession`. `semanticRunToken != nil` devient `semanticSession.isRunning`. La présentation lit la session.

## 2. Dépendances vers `AppModel` (protocole d'hôte)

Lues ou appelées par la logique déplacée :

- contexte : `catalog`, `access`, `fatalError`, `selectedLibraryID`, `libraries` (bibliothèque listée), `semanticServices`, préparation du modèle (`semanticModelReadiness`, `contentSearchModelAvailability`) ;
- effets : `applySemanticModelReadiness`, effets d'affichage d'un nouvel état (`contentSearchAnalysisStartBlockedMessage`, corpus, panneau du mode Contenu), `publishContentSearchAnalysisStartBlocked`, effacement du message de démarrage refusé, `refreshContentSearchPanelPresentation` ;
- sessions de dossier (`sessions[id]`) pour les rappels du coordinateur.

**Décision** : protocole `SemanticSessionHost` (`@MainActor`, `AnyObject`), implémenté par `AppModel` dans une extension. La session le tient en `weak`. Les préférences sont injectées à la construction (constantes).

`applySemanticIndexingStatus(_:)` reste l'entrée d'`AppModel` (appelée par des tests) : la session enregistre l'état, puis `AppModel` applique ses effets d'affichage (`semanticSessionDidRecordStatus`).

## 3. Périmètre de l'audit réduit : modèle, import, corpus

L'audit cite aussi « état de modèle/import » et « corpus ». Ils restent dans `AppModel` :

- modèle et import (`AppModel+ContentSearchModel.swift`) : préparation, disponibilité, source, import, remplacement, restauration et `semanticServices` forment la gestion du modèle ; ils changent quand la personne choisit un dossier, pas pendant un run ;
- corpus (`contentSearchFrozenCorpusToken`, `contentSearchCorpusCache`, sondage) : propriété de la recherche par contenu, déjà liée à `ContentSearchController`.

Les déplacer dans la même slice doublerait la surface (≈ 600 lignes de plus) sans protéger davantage le run. Ils sont notés comme reste dans le plan d'audit.

## 4. Fuites à l'arrêt

`AppModel.shutDown` annule le run et la portée, mais pas `semanticSystemMonitorTask` (boucle d'une seconde, `[weak self]`), ni `semanticAutoStartTask`, `semanticAutoStartCountdownTask`, `semanticSystemAutoResumeTask`, `semanticThroughputTrackTask`. La boucle de surveillance continue tant que le modèle vit (les tests gardent souvent le modèle jusqu'à la fin de la classe).

**Décision** : `SemanticSearchSession.shutDown()` annule les six tâches ; `AppModel.shutDown` l'appelle. Changement de comportement voulu, invisible (après l'arrêt aucune vue ne lit la session).

## 5. Horloge factice instable

`FakeAutoStartClock.advance(by:)` réveille **toutes** les attentes ; l'attente réveillée avance ensuite l'heure jusqu'à sa propre échéance (`if date > current { current = date }`). Dans `testFakeAutoStartClockAdvances`, si `sleep(until: t+45)` s'inscrit avant `advance(10)`, l'heure saute à 45 puis 85 au lieu de 50.

**Décision** : garder des paires (échéance, continuation) ; `advance` ne réveille que les échéances atteintes ; l'attente ne touche plus l'heure. Les autres usages (`SemanticAutoStartTests`, `SemanticPauseResumeTests`, `SemanticTextEncoderLifecycleTests`) avancent d'au moins le délai attendu ; à vérifier par leurs suites.

## 6. Observation

Deux propriétés publiées (`status`, `isResumeDespiteSystemConfirmationPresented`) passent dans la session. `AppModel` relaie `objectWillChange` (motif de 065) et garde `semanticIndexingStatus` en façade ; aucune vue n'a besoin d'observer la session directement.
