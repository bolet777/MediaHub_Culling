# Contrat : Validation automatisée

Chaque ligne est une preuve **automatisée avec doubles** sauf mention opt-in ou essai manuel.

| ID | Exigence | Suite / fichier prévu | FR / SC |
|----|----------|----------------------|---------|
| V-44-01 | Auto-start après délai si conditions OK | `SemanticAutoStartTests` | FR-002, SC-006 |
| V-44-02 | Pas d’auto-start si découverte active | `SemanticAutoStartTests` + fake admission | FR-002, SC-006 |
| V-44-03 | Pas d’auto-start si pause utilisateur | `SemanticPauseResumeTests` | FR-003 |
| V-44-04 | Pas d’auto-start si réglage désactivé | `SemanticAutoStartTests` | FR-001 |
| V-44-05 | Pause : pas de `valid` partiel | `SemanticPauseResumeTests` | SC-003 |
| V-44-06 | Pause persistée au relaunch | `SemanticPauseResumeTests` | US2 |
| V-44-07 | Worker cap thermique | `SemanticWorkerCapPolicyTests` | FR-005 |
| V-44-08 | Pause batterie faible | `SemanticWorkerCapPolicyTests` | FR-005 |
| V-44-09 | Présentation unique par état | `ContentSearchAnalysisPresentationTests` | FR-007, SC-005 |
| V-44-10 | Recovery inProgress → pending après kill simulé | `SemanticIndexingRecovery` tests existants + extension | FR-008, SC-004 |
| V-44-11 | Changement bibliothèque annule run | `AppModelSemanticIndexingTests` extension | FR-008 |
| V-44-12 | Analyse manuelle toujours disponible | `ContentSearchAnalysisTests` adapté | FR-012 |
| V-44-13 | **Amendement V-24** : auto-start conditionnel autorisé | `ContentSearchAnalysisTests` : scénario auto **séparé** | FR-013 |
| V-44-14 | ETA format FR | `SemanticThroughputETATests` | D-06 |
| V-44-15 | Défilement sous charge (borne ms) | `IndexingResponsivenessTests` extension ou opt-in | SC-002 |

## Opt-in Release

| ID | Mesure | Variable |
|----|--------|----------|
| M7–M10 | Débit pipeline app, contention, scroll | `MEDIAHUB_BACKGROUND_ANALYSIS_MEASURES=1` |

Corpus : `/Users/cyril/Pictures/TestMediaHubCulling` (lecture seule, empreinte).

## Essais manuels (checklist)

- VoiceOver sur S2–S6
- Session 30 min sur portable batterie
- Reprise après ⌘Q pendant analyse

Distincts des tests automatisés.