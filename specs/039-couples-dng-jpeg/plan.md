# Implementation Plan : Couples DNG+JPEG

**Branch**: `039-couples-dng-jpeg` (répertoire de la spécification ; aucune branche git créée) | **Date**: 2026-12-07 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/039-couples-dng-jpeg/spec.md`

**Statut** : spécifié et planifié le 2026-12-07. Pas d’implémentation.

## Summary

Le DNG est absent parce que l’extension n’est pas acceptée à la découverte, puis refusée par le catalogue. Ce n’est ni un filtre, ni un regroupement, ni un échec de vignette ([diagnostic.md](diagnostic.md)).

La slice accepte `.dng` quelle que soit la casse, garde le fichier même s’il est illisible, et publie une entrée unique pour un couple DNG+JPEG non ambigu. Les deux identités restent. Le JPEG sert au parcours. Le DNG n’est pas écrit. Un filtre qui ne laisse passer qu’un membre publie ce membre seul, pour qu’une action ne le touche pas en silence.

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14 (machine de diagnostic : macOS 26.7.3).

**Primary Dependencies** : ImageIO pour la lecture seule des candidats (en-tête et, à la consultation, l’image du fichier demandé) ; GRDB 7.12.1 pour la migration. Aucune dépendance nouvelle. Pas de `CIRAWFilter`, pas d’ExifTool dans l’application.

**Storage** : catalogue SQLite privé. Migration `v19-dng-couple` : élargir la contrainte d’extension de `src_asset` en conservant les identifiants, et ajouter `cull_capture_pair`. Aucun fichier à côté des photos.

**Testing** : XCTest, dossiers et catalogues temporaires. Tests ciblés pendant le travail ; une passe `swift test` et un `swift build` à la fin. Pas de mutation sur le checkout : l’invariant critique (octets du DNG, absence de sidecar, données de l’autre membre) est couvert par des assertions directes. Les essais de [quickstart.md](quickstart.md), VoiceOver et les vrais DNG restent distincts.

**Stratégie de tests** (constitution, principe VI) : règles pures de couple et de veto ; migration et identifiants conservés ; découverte (casse, couple, DNG seul, illisible, RAW propriétaire encore ignoré, dossier inchangé) ; publication, compteurs, filtres et cible sans doublon ; consultation et échec de décodage ; écriture JPEG selon les règles actuelles et DNG inchangé ; arrivée tardive, disparition, collection, relance. `DiscoveryTests.testRejectsRawSidecarsHiddenFilesAndOtherExtensions` change parce que la règle change : `.dng` sort de la liste rejetée, les autres RAW y restent. Ce changement sera consigné dans le `verification.md` de l’implémentation, pas avant.

**Target Platform** : macOS 14+, application sandboxée.

**Project Type** : application de bureau native.

**Performance Goals** : le veto ne s’ouvre que pour un candidat (même bibliothèque, même dossier, même nom, un DNG et un JPEG). Les fichiers sans homonyme ne sont pas lus pour une date de prise de vue. La grille continue de ne pas décoder les cellules hors écran.

**Constraints** : pas d’écriture DNG, pas de sidecar, pas de copie de métadonnées, pas de conversion. `Scripts/run-app.sh` et `Scripts/install-app.sh` inchangés. Pas d’installation dans `/Applications`. Pas de bibliothèque personnelle. La navigation par dossiers `AAAA/MM` ne devient pas une navigation par date de prise de vue.

**Scale/Scope** : découverte, relation de couple, entrées publiées, inspecteur, sélection, filtres, collections, glisser-déposer, bilan d’écriture par membre. Les indicateurs techniques ne gagnent pas le DNG.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Verdict |
|---|---|
| I. Trier et retrouver | **Conforme** : une prise DNG+JPEG se trie sans analyse. |
| II. Application native | **Conforme** : Swift, AppKit pour la grille, SwiftUI pour l’inspecteur. Aucune dépendance vers MediaHub, Timeline ou Facet. |
| III. Originaux intacts | **Conforme** : le DNG n’entre dans aucune exception d’écriture. Le JPEG garde les exceptions 2.3.0, 2.5.0 et 2.10.0, sans les élargir. Aucun sidecar, aucun déplacement. |
| IV. Données non confondues | **Conforme** : deux identités. Les notes, décisions et mots-clés restent sur chaque photo. Le regroupement ne les recopie pas. L’état local du DNG n’est pas présenté comme un fichier écrit. |
| V. Interface réactive | **Conforme** : la lecture de veto et le décodage restent hors du fil d’interface, annulables, et limités aux candidats ou à la photo consultée. |
| VI. Essais proportionnés | **Conforme** : temporaires, ciblés, une passe complète en fin de slice, pas de campagne de mutations, vrais DNG et essai manuel séparés. |

Re-contrôle après [research.md](research.md), [data-model.md](data-model.md) et [contracts/](contracts/) : **inchangé**. Aucun principe n’est écarté. Aucun amendement.

**Écart signalé** (constitution, gouvernance) : [docs/02-architecture.md](../../docs/02-architecture.md) propose, pour tout RAW, l’aperçu embarqué, `CIRAWFilter` à la demande, et une décision commune à la paire. [docs/04-analyze-architecture.md](../../docs/04-analyze-architecture.md) dit que l’application ne lit pas les RAW. [docs/03-plan.md](../../docs/03-plan.md) parle d’une décision commune RAW+JPEG. Ces documents ne sont pas réécrits. Cette slice est plus étroite : seul le DNG, pas de rendu développé, pas d’uniformisation des valeurs déjà différentes, et un membre exclu du résultat n’est pas modifié. La résolution est cette spécification, pas un nouvel alinéa de l’étude.

## Project Structure

### Documentation (this feature)

```text
specs/039-couples-dng-jpeg/
├── diagnostic.md
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── tasks.md
├── checklists/requirements.md
├── checklists/regroupement.md
├── contracts/regroupement.md
├── contracts/publication.md
├── contracts/consultation.md
└── contracts/ecriture.md
```

`verification.md` se rédige à l’implémentation, pas dans cette commande.

### Source Code

```text
Sources/CullingCore/
├── Photo.swift                      # MODIFIÉ : SupportedFormats inclut dng
├── FilterCriteria.swift             # MODIFIÉ : FileFormat.dng
├── Catalog.swift                    # MODIFIÉ : migration v19
├── CapturePair.swift                # NOUVEAU : règles pures de candidat et de veto
└── CatalogCapturePair.swift         # NOUVEAU : table cull_capture_pair

Sources/CullingMedia/
├── Discovery.swift                  # inchangé dans son appel : il suit SupportedFormats
├── SidecarMatching.swift            # MODIFIÉ : nom.xmp reste au JPEG du couple
└── CaptureMetadata.swift            # NOUVEAU : lecture seule des champs de veto

Sources/MediaHubCulling/
├── MediaHubCullingApp.swift         # MODIFIÉ : entrées publiées, cibles, bilan
├── LibraryWindow.swift              # MODIFIÉ : message de dossier vide
├── PhotoGrid.swift                  # MODIFIÉ : badge, entrée stable
├── PhotoPreview.swift               # MODIFIÉ : format consulté et commandes
├── FilterBar.swift                  # MODIFIÉ : compteur prises de vue / fichiers
└── GroupActionPanel.swift           # MODIFIÉ : compte sans doublon

Tests/CullingCoreTests/              # règles, migration, persistance
Tests/CullingMediaTests/             # découverte, veto lu, sidecar, octets
Tests/MediaHubCullingTests/          # publication, consultation, filtres, collections
```

Les listes d’écriture de `RatingFileWrite.swift`, `KeywordFileWrite.swift` et `PickLabel.swift` n’acceptent pas `dng`.

**Structure Decision** : les règles de couple et de veto sont pures, dans `CullingCore`. La persistance ne fait que relier deux identités déjà existantes. La publication construit des entrées au-dessus des photos ; les notes, décisions, mots-clés et collections restent adressés par identité de photo. Le décodage demandé pour « Voir le DNG » ouvre le fichier DNG, jamais le JPEG voisin.

## Complexity Tracking

Aucune exception à la constitution.
