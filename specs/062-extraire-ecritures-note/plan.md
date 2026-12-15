# Implementation Plan: Extraire la coordination des écritures de note

**Branch**: `062-extraire-ecritures-note` (répertoire documentaire ; branche git actuelle `main`) | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/062-extraire-ecritures-note/spec.md`

## Summary

Transférer réellement d’`AppModel` à un `NoteWriteCoordinator` `@MainActor` la file `DirectFileWriteQueue`, les époques de note, la valeur en cours, la tâche de drainage et le rebase des intentions encore en attente. `AppModel` prépare des intentions immuables et applique les conséquences visibles et catalogue. Les vues continuent de l’observer. Le patron de `RelocationModel` est réutilisé pour la propriété, l’injection et le cycle de vie de la tâche ; il n’est pas réutilisé pour l’observation par les vues ni pour la remise à zéro au changement de bibliothèque. Les règles d’écriture restent dans `DirectFileWriteExecution` et `RatingFileWrite`.

## Technical Context

**Language/Version**: Swift 5, application macOS existante

**Primary Dependencies**: AppKit pour les dialogues déjà présents dans `AppModel` ; `CullingCore` ; `CullingMedia` (`RatingFileWrite`, `FileWriteCoordination`, `FileActivitySerializer`). Le coordinateur n’importe pas SwiftUI.

**Storage**: catalogue SQLite existant via `Catalog` ; aucune table, migration ni champ nouveau

**Testing**: XCTest ; suites modèle, activation, fraîcheur, groupe, couple et protection média déjà présentes

**Stratégie de tests** (constitution, principe VI) : conserver les assertions de `FileWriteModelTests`, `NotesWriteActivationTests`, `FileWriteFreshnessTests`, `InspectorNoteGroupTests`, `GroupActionModelTests`, `FileWriteProtectionTests`, `HEICFileWriteProtectionTests` et `FileWriteIntegrationTests`. Ajouter une seule caractérisation « portée active + écriture en attente + changement de bibliothèque ». Les intentions rapides, la désactivation avant remplacement, le résultat périmé, le refus et la restauration sont déjà couverts : ne pas les dupliquer. Pendant le développement, filtres ciblés ; à la clôture, une compilation et une passe `full`, répétées seulement après échec ou modification. Aucune campagne de mutations : les protections d’octets, de restauration et de changement externe restent celles des suites média, et cette slice ne change pas ces règles. Attentes asynchrones bornées. Essais manuels consignés à part, sur copies temporaires.

**Target Platform**: macOS 14 et versions ultérieures

**Project Type**: application native macOS

**Performance Goals**: aucun gain revendiqué ; le remplacement reste hors du thread d’interface et sérialisé par `FileActivitySerializer` ; une intention suivante est acceptée pendant qu’un remplacement est retenu

**Constraints**: comportement, diagnostics et enregistrements identiques ; époque et accord relus avant remplacement ; originaux intacts ; aucun accès privé élargi en bloc ; aucune API publique ni protocole générique d’écriture ; application compilable après chaque étape

**Scale/Scope**: un coordinateur, la façade correspondante d’`AppModel`, les types de file et d’exécution déjà présents, et les suites citées. Les vues ne changent pas de source d’observation.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- **I. Trier et retrouver avant l’analyse** : le parcours de note déjà livré reste essayable après chaque étape. Aucune analyse n’est ajoutée.
- **II. Application native et autonome** : le coordinateur reste dans l’application macOS. Aucune dépendance externe. Les dialogues et le focus restent dans `AppModel`.
- **III. Originaux intacts** : les exceptions de note, de décision et de mots-clés restent séparées. `RatingFileWrite` et les champs écrits ne changent pas. Aucun original personnel n’est utilisé.
- **IV. Catalogue propre et données non confondues** : la note locale, la note lue et l’état d’écriture restent trois faits. Le coordinateur ne les fusionne pas. Les enregistrements passent par les mêmes appels catalogue.
- **V. Interface réactive** : le remplacement reste détaché du thread d’interface, dans le sérialiseur de travaux fichier déjà utilisé. La tâche a un propriétaire. Un résultat dont l’époque a avancé ne modifie pas l’état nouveau. Changer de bibliothèque ne crée pas une publication supplémentaire.
- **VI. Essais proportionnés** : une caractérisation manquante, suites ciblées, puis une passe complète et une compilation. Données temporaires seulement.
- **VII. Textes visibles** : aucune clé ni formulation nouvelle. Les diagnostics continuent d’être traduits par la façade actuelle.
- **VIII. Évolution progressive** : `AppModel` est déjà un hotspot au-delà de 800 lignes. Cette slice lui retire une responsabilité au lieu d’en ajouter une. Le coordinateur est un type à responsabilité unique dans `MediaHubCulling`. Le découpage ne vise pas un quota de lignes. `FileWriteEpochs` conserve son `@unchecked Sendable` existant, justifié par la lecture de l’époque depuis le travail détaché ; aucun contournement nouveau n’est ajouté. Les accès privés d’`AppModel` ne sont pas élargis en bloc. Aucune abstraction spéculative.

**Gate avant recherche** : PASS. Aucune exception constitutionnelle.

**Recontrôle après conception** : PASS. Le coordinateur reçoit le catalogue, l’accès, l’observateur de fichiers, le dossier de sauvegarde et deux fermetures faibles. Il ne reçoit pas `AppModel`. Les vues ne le voient pas. Le changement de bibliothèque ne réutilise pas `deactivate()` du rapprochement. Le rebase de la file reste interne au coordinateur ; `AppModel` applique le message, l’enregistrement d’échec et le bilan de groupe.

## Project Structure

### Documentation (this feature)

```text
specs/062-extraire-ecritures-note/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── intention.md
│   ├── resultat.md
│   └── facade-app.md
└── checklists/requirements.md
```

### Source Code (repository root)

```text
Sources/MediaHubCulling/
├── MediaHubCullingApp.swift
├── NoteWriteCoordinator.swift
├── DirectFileWriteQueue.swift
└── DirectFileWriteExecution.swift

Sources/CullingMedia/
└── RatingFileWrite et FileWriteCoordination (inchangés)

Tests/MediaHubCullingTests/
├── FileWriteModelTests.swift
├── NotesWriteActivationTests.swift
├── FileWriteFreshnessTests.swift
├── InspectorNoteGroupTests.swift
└── GroupActionModelTests.swift

Tests/CullingMediaTests/
├── FileWriteProtectionTests.swift
├── HEICFileWriteProtectionTests.swift
└── FileWriteIntegrationTests.swift
```

**Structure Decision**: ajouter un fichier applicatif pour le propriétaire de la file. Laisser la file, l’exécution et l’écriture des octets dans leurs fichiers actuels. Ne pas créer de module ni de protocole partagé avec les décisions ou les mots-clés.

## Design et séquencement

Le détail des choix est dans [research.md](research.md). Les contrats sont dans [contracts/](contracts/).

1. **Caractériser avant déplacement** : ajouter le scénario manquant avec deux bibliothèques temporaires. La première a une portée active et une écriture de note retenue avant remplacement. La seconde est affichée avant la fin. Le test prouve que les fichiers et les notes affichées de la seconde restent intacts, que l’enregistrement vise la photo d’origine, et que quitter la bibliothèque n’annule pas l’accord des notes.
2. **Introduire le propriétaire** : créer `NoteWriteCoordinator` avec la file, les époques, la valeur en cours et la tâche. Y déplacer le drainage, l’abandon du travail pas commencé, le rebase et les interrogations d’état. `AppModel` le crée une fois, avec les dépendances de [contracts/facade-app.md](contracts/facade-app.md).
3. **Brancher la façade** : `AppModel` construit l’intention immuable de [contracts/intention.md](contracts/intention.md), appelle le coordinateur, et applique le résultat de [contracts/resultat.md](contracts/resultat.md). Les menus, le signet, les dialogues, le focus, les bilans et les trois faits de note restent dans `AppModel`.
4. **Retirer les relais** : supprimer d’`AppModel` la file, les époques de note, la valeur en cours, la tâche et la boucle. Les indicateurs `fileWriteInFlight` et `fileWriteLaunches` restent les propriétés déjà lues par les tests ; seule la façade les met à jour, à partir des signaux du coordinateur.
5. **Adapter les harnais sans affaiblir les assertions** : le test unitaire de `DirectFileWriteQueue` reste sur ce type. Les suites modèle continuent de passer par `AppModel`. Les suites média ne changent pas.
6. **Clôturer** : filtres ciblés, trois contrôles de [quickstart.md](quickstart.md), puis compilation et unique passe complète selon `Tests/README.md`.

À la fin de chaque étape, `swift build` ou le filtre ciblé pertinent doit réussir avant l’étape suivante. Aucun état de file n’a deux propriétaires durables. Les relais éventuels d’`AppModel` disparaissent à l’étape 4.

## Complexity Tracking

Aucune violation à justifier.
