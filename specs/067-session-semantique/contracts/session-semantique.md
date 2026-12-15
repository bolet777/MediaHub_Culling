# Contrat — session sémantique

## Propriété

- La session est le seul propriétaire du run d'analyse, de ses tâches et de son état publié. `AppModel` ne stocke aucune de ces valeurs.
- La session ne lit ni n'écrit de photo. Elle ne lit le catalogue que par l'hôte, pour vérifier qu'une bibliothèque est en ligne et qu'il reste du travail ; le travail lourd reste dans `SemanticIndexingCoordinator`, hors du fil principal.

## Rappels

- Un rappel du coordinateur (état, progression, fin, préparation, démarrage refusé) n'a d'effet que si `runToken`, `runScope` et la bibliothèque affichée sont ceux du run, et que la bibliothèque est encore listée.
- Une fin de run annulé par la personne lève la pause coopérative sans planifier de reprise ; annulé par une décision système, elle pose la raison de pause et planifie la reprise automatique.

## Priorités

- La pause de la personne l'emporte sur toute reprise automatique, système ou démarrage automatique.
- La reprise forcée est levée dès que la raison système change.

## Arrêt

- `shutDown()` annule run, démarrage automatique, compte à rebours, reprise automatique, surveillance système et débit. Après l'arrêt, aucune tâche de la session ne touche l'hôte.

## Façade d'`AppModel`

Inchangée pour les vues et la production : `semanticIndexingStatus`, `isSemanticResumeDespiteSystemConfirmationPresented` (liaison), `startSemanticIndexing`, `cancelSemanticIndexing`, `pauseSemanticAnalysis`, `resumeSemanticAnalysis`, `resumeSemanticAnalysisDespiteSystemConditions`, `request/confirm/cancelResume…`, `setSemanticAutoAnalyzeEnabled`, `setSemanticSkipAnalysisOnBattery`, `cancelSemanticAutoStartFromUser`, `loadSemanticAnalysisPolicy`, `saveSemanticAnalysisPolicy`, `scheduleSemanticAutoStartIfNeeded`, `semanticAutoStartCountdownSeconds`, `tickSemanticSystemConditions`, `handleSemanticWorkerCapDecision`, `semanticIndexingServicesWithPolicy`, `semanticIndexingWillChangeDisplayedLibrary`, `semanticIndexingWillWithdrawLibrary`, `semanticAutoStartNote…`.
