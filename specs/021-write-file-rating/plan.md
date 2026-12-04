# Plan — 021 écrire la note dans le fichier

**Branch**: `021-write-file-rating` | **Date**: 2026-12-04 | **Spec**: [spec.md](spec.md)

**Input**: Spécification du 2026-12-04. Slice close le même jour, réserves dans [verification.md](verification.md), section 10.

## Summary

Le jalon JPEG est fait : images fabriquées, puis JPEG-A et JPEG-B. Le geste écrit la note locale, ou l'absence d'étoile, dans un JPEG pris en charge. Après relecture, la ligne nomme la valeur écrite. Elle dit si la note de Culling a divergé, ou si la taille ou la date du fichier ne sont plus celles de l'adoption. PNG, HEIC et les autres variantes restent refusés. Aucun sidecar n'est créé.

L'inspection, l'essai synthétique déjà fait et l'amendement proposé sont dans [019-star-filter/research.md](../019-star-filter/research.md), sections 1, 6, 7 et 8. Les tâches W01 à W08 restent dans [019-star-filter/tasks.md](../019-star-filter/tasks.md). Cette slice les cite.

## Technical Context

**Language/Version**: Swift 5, macOS, application sandboxée déjà livrée.

**Primary Dependencies**: ImageIO, déjà utilisé pour la lecture. `exiftool` est déjà installé (`/opt/homebrew/bin/exiftool`). Il sert de relecture distincte. Il n'est pas téléchargé, mis à jour, ni lancé sur les originaux pendant cette préparation. `mdls` et `sips` sont aussi présents ; ils ne remplacent pas le contrôle de conteneur.

**Storage**: la note locale reste dans le catalogue privé. L'état d'écriture est un fait séparé. La sauvegarde d'octets vit hors du dossier de photos, dans un dossier temporaire de l'essai ou, plus tard, dans le conteneur de l'application.

**Testing**: XCTest. Principe VI : données synthétiques, puis copies temporaires seulement après accord. Pas de bibliothèque réelle. Pas de mutation dans cette préparation. Une mutation ciblée sur copie jetable du dépôt pourra plus tard couvrir « l'échec ne présente pas une écriture réussie » et « l'original de la copie n'est pas remplacé ». Elle n'est pas lancée ici.

**Stratégie de tests** : cette préparation n'exécute aucun test. Les tests déjà verts de la slice 020 ne sont pas relancés. Le jour de l'implémentation : tests ciblés, puis une passe `swift test` et une compilation `swift build`.

**Target Platform**: macOS sandboxé. Le jalon d'essai peut tourner hors de l'interface, dans le test, sur `/tmp`. Il ne change pas `Config/MediaHubCulling.entitlements`.

**Project Type**: application de bureau.

**Performance Goals**: une photo à la fois. Pas de file d'écriture automatique. Pas de synchronisation.

**Constraints**: ne pas modifier pixels, mots-clés, personnes, orientation, couleur, HDR, images auxiliaires, autres métadonnées. Ne pas réencoder si le constat montre que le contenu compressé change, tant que ce constat n'est pas assumé comme une non-preuve. `./Scripts/run-app.sh` reste la seule commande d'ouverture. Cette préparation ne lance pas l'application.

**Scale/Scope**: quatre états, un geste explicite, un essai par format. JPEG est le premier candidat. PNG et HEIC sont comparés et peuvent rester refusés. DNG, GIF et WebP sont hors du premier essai.

## Constitution Check

| Principe | Préparation | Plus tard, si l'essai et l'accord ont lieu |
|---|---|---|
| I Autonomie | aucun nouveau logiciel | `exiftool` déjà présent, non requis pour compiler |
| II Grille existante | pas d'interface | le geste s'ajoute au panneau de note, sans nouvelle fenêtre |
| III Originaux intacts | aucune écriture de production | bloqué tant que le paragraphe de [contracts/amendement.md](contracts/amendement.md) n'est pas accepté. JPEG pris en charge seulement |
| IV Familles distinctes | note locale et état d'écriture restent deux faits | une relecture ne remplace pas la note locale ; `cull_file_write` ne remplit pas `cull_rating` |
| V Lecture seule | sandbox inchangée | droit `read-write` et signet nouveau `write_bookmark`. Le signet de parcours reste en lecture. Aucun sidecar |
| VI Essais temporaires | jalon JPEG consigné, essais de l'agent | la suite se teste sur catalogue et JPEG synthétiques. Pas de bibliothèque personnelle |

La porte passe pour les essais déjà faits : ils n'ont pas modifié la constitution, la sandbox, ni un original. Elle ne passe pas pour T008, T009 et T014 à T018 : ces tâches attendent l'acceptation de [contracts/amendement.md](contracts/amendement.md). La preuve JPEG est déjà écrite dans [verification.md](verification.md), section 7.

## Project Structure

```text
specs/021-write-file-rating/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── essai.md
│   ├── etats.md
│   └── amendement.md
└── tasks.md
```

Code plus tard, pas dans cette préparation :

```text
Sources/CullingMedia/RatingFileWrite.swift
Tests/CullingMediaTests/RatingWriteProbeTests.swift
Sources/MediaHubCulling/DecisionCommandBar.swift
Sources/MediaHubCulling/MediaHubCullingApp.swift
```

`Config/MediaHubCulling.entitlements` et `.specify/memory/constitution.md` ne sont pas modifiés par cette préparation. Une tâche ultérieure ne les touche qu'après accord explicite.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Principe III, écriture future dans un original | digiKam ne voit pas la note si elle reste seulement dans le catalogue | Le sidecar silencieux est écarté : il manquerait l'objectif et dépendrait d'un réglage de digiKam |
| Principe V, droit d'écriture futur | Un signet de lecture ne peut pas écrire | Réutiliser le droit actuel serait mentir sur la sandbox |

Ces deux lignes sont exécutées par l'amendement 2.3.0 et le droit minimal. Le périmètre reste le JPEG pris en charge.

## Découpage

1. **Essai** — fait le 2026-12-04. JPEG pris en charge vérifié par les essais de l'agent. PNG et HEIC refusés.
2. **Suite, dans le code le 2026-12-04** — geste explicite, sauvegarde hors du dossier, vérification, restauration journalisée avant le remplacement, conflits, même identifiant de photo, indicateurs anciens invalidés par la taille et la date. Détail dans [data-model.md](data-model.md) et [contracts/etats.md](contracts/etats.md). Validation manuelle limitée au retest 4 → 2 → 4, section 10 de [verification.md](verification.md).
3. **Portes** — l'amendement 2.3.0 et le droit minimal sont appliqués ici. Les cases W01 à W08 de la slice 019 ne sont pas recochées.

## Suite préparée

Le geste appelle `RatingFileWrite.ecrire` pour une photo. La sauvegarde est dans le conteneur. Le remplacement reste un fichier temporaire du même dossier puis `replaceItemAt`. La vérification est celle déjà prouvée : deux lectures et les cinq constats. Un constat contredit restaure la sauvegarde avant de conclure `failed`.

Comme ce remplacement change en général le numéro de fichier, la transaction de catalogue qui conclut `verified` réécrit `src_file_obs` sur le même `src_asset.id`. La découverte suivante ne voit pas un autre fichier et n'applique pas R13. Les décisions et les appartenances restent. Les indicateurs techniques, comparés par taille et date, ne montrent plus les nombres calculés avant l'écriture.

Une ligne `pending` laissée par une interruption est reprise au relancement, avant la découverte.

## Commande

`./Scripts/run-app.sh`. Inchangée. Non lancée pour cette préparation.
