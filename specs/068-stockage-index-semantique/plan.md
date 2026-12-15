# Implementation Plan: Séparer le stockage interne de `SemanticIndex`

**Branch**: `068-stockage-index-semantique` (répertoire documentaire ; branche git `main`) | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

## Summary

Découper `SemanticIndex.swift` en trois unités internes (schéma, stockage SQL, cycle de vie) et deux extensions (opérations, protocole de commit) derrière la même façade publique. Corriger la fenêtre où une seconde ouverture concurrente d'un index neuf passe avant la fin des migrations de la première, avec un test déterministe.

## Technical Context

**Language/Version**: Swift 5, macOS 14+

**Primary Dependencies**: GRDB (`DatabasePool`, `DatabaseMigrator`), `CullingCore`.

**Storage**: fichier d'index par catalogue, schéma inchangé.

**Testing**: XCTest. Suites : famille `SemanticIndex*` (Core et Media : stockage, cycle de vie, mutation de fichier, reprise après crash, versions, tentatives, service v2, chemins, indexeur parallèle, annulation, plafond de workers), `SemanticSearchCorpus`, `SemanticSearchTypes`, `EmbeddedSemanticMigration`, `SemanticInvalidation`, `SemanticCoexistence`, `SemanticPriorityAdmission`, `SemanticCapturePairResolution`, `ContentSearchCorpusCache`, `AppModelSemanticIndexing`, `SemanticBackgroundRobustness`. Nouveau test déterministe dans `SemanticIndexFileMutationTests`.

**Stratégie de tests** (principe VI) : ligne de base ; inventaire public ; test déterministe écrit et rouge sur l'ancien code ; refactor par étapes avec suites ciblées ; test de concurrence 30 fois ; passe complète.

**Constraints**: aucune migration, aucun changement public, aucun test de modèle réel.

**Scale/Scope**: `SemanticIndex.swift` découpé en 6 fichiers ; `SemanticIndexPathCoordination.swift` (attente de création initiale, ordre de la boucle, crochet).

## Constitution Check

- **I.** Comportement de l'index identique ; FR-008 rend une concurrence existante fiable.
- **II.** Non concerné (Core).
- **III.** Aucune écriture de photo ; l'index n'écrit que son fichier.
- **IV.** Famille `ai_` seule ; aucun mélange.
- **V.** Travail disque toujours appelé hors fil principal par les appelants ; aucune attente nouvelle sur le fil principal hors création concurrente (bornée par la création).
- **VI.** Inventaire public, test déterministe d'abord, suites conservées, passe complète.
- **VII.** Aucun texte (Core ne produit que des codes).
- **VIII.** Un fichier de 1 343 lignes devient six fichiers sous 500.

**Gate** : PASS.

## Project Structure

```text
Sources/CullingCore/
├── SemanticIndex.swift              (types publics, handle, fermeture, façade statique)
├── SemanticIndex+Storage.swift      (nouveau : opérations → store)
├── SemanticIndex+Encoding.swift     (nouveau : protocole de commit → store)
├── SemanticIndexSchema.swift        (nouveau)
├── SemanticIndexStore.swift         (nouveau)
├── SemanticIndexLifecycle.swift     (nouveau)
└── SemanticIndexPathCoordination.swift

Tests/CullingCoreTests/SemanticIndexFileMutationTests.swift   (+1 test déterministe)
```

## Design et séquencement

1. Ligne de base, inventaire public.
2. Crochet `testingAfterInitialDatabasePoolOpen` + test déterministe ; rouge sur le code actuel.
3. `awaitInitialFileBootstrap` + ordre de la boucle ; test vert ; suites `SemanticIndex*`.
4. `SemanticIndexSchema` puis `SemanticIndexStore` ; `SemanticIndex` délègue ; suites.
5. `SemanticIndexLifecycle` ; façades statiques ; suites.
6. Extensions `+Storage` et `+Encoding` ; tailles ; inventaire public ; suites.
7. Test de concurrence 30 fois ; passe complète.

## Risques

| Risque | Garde |
|---|---|
| Transaction coupée en deux lors du déplacement | l'unité de stockage reçoit `Database`, n'ouvre jamais de transaction ; relecture du diff du protocole de commit |
| Classification d'erreur modifiée | `refusalReason` déplacé tel quel ; `SemanticIndexLifecycleTests`, `SemanticIndexVersionRecoveryTests` |
| Surface publique modifiée par inadvertance | diff de l'inventaire `public` |
| Attente infinie sur une création initiale | la création est bornée ; refus si mutation exclusive ; le test déterministe libère toujours |
| Crochet d'essai actif en production | `nil` par défaut, interne, appelé seulement pendant la création initiale |
