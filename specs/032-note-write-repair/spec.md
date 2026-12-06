# Feature Specification: Réparer deux écritures de note

**Feature Branch**: `032-note-write-repair` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-06

**Status**: close le 2026-12-06, avec réserves. Aucun essai dans la fenêtre. `swift build` réussit. Suite : 1 649 tests, 55 ignorés, 0 échec. Détail : [verification.md](verification.md).

**Input**: Deux méthodes de test, dix assertions, échouent déjà sur `a5b3134`. Corriger la cause établie, sans refonte du moteur d’écriture et sans confondre le rejet `xmp:Rating` −1 avec `digiKam:PickLabel`.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - La restauration remet le fichier et laisse la note locale (Priority: P1)

La personne a 4 étoiles dans Culling, une décision et une collection. L’écriture dans le JPEG est vérifiée. Elle annule cette écriture. Le fichier reprend ses octets d’avant. La photo reste la même, avec la même décision, la même collection et les mêmes 4 étoiles. Une relecture ultérieure de ce fichier remis ne retire pas ces 4 étoiles.

**Why this priority**: Le contrat d’écriture dit que la restauration ne modifie pas la note locale. Le catalogue la supprime aujourd’hui.

**Independent Test**: JPEG et catalogue temporaires. Après écriture puis restauration, la note relue dans le catalogue vaut 4. Une seconde relecture du fichier remis, sans note, laisse encore 4.

**Acceptance Scenarios**:

1. **Given** une photo notée 4, écrite puis restaurée, **When** le catalogue est relu, **Then** la décision, la collection, l’identifiant et les 4 étoiles sont encore là.
2. **Given** cet état, **When** le fichier remis est relu comme sans note, **Then** les 4 étoiles locales restent, et la relation indique que le fichier n’a plus la note de Culling.

### User Story 2 - Effacer un rejet XMP, refuser une divergence Microsoft (Priority: P1)

Un JPEG dont la seule note est `xmp:Rating` −1 peut perdre cette note. Le fichier ne reçoit ni −1 ni 0. Un JPEG qui porte en plus `MicrosoftPhoto:Rating` pendant que `xmp:Rating` vaut −1 est une divergence : l’écriture est refusée et les octets ne changent pas. Le compte rendu d’un échec nomme ce fichier, pas le fichier de l’étape précédente. `digiKam:PickLabel` n’est ni lu ni modifié par cette écriture.

**Why this priority**: La constitution distingue le rejet XMP du pourcentage Microsoft. Le test mélangeait les deux, et son diagnostic montrait le mauvais fichier.

**Independent Test**: Deux JPEG temporaires. Le premier, seulement `xmp:Rating` −1, devient sans note. Le second, `xmp:Rating` −1 et `MicrosoftPhoto:Rating` −1, reste octet pour octet et l’échec est `structure`.

**Acceptance Scenarios**:

1. **Given** un JPEG dont la seule note est `xmp:Rating` −1, **When** la personne demande « Sans note », **Then** le champ disparaît, sans −1 ni 0 écrit à sa place.
2. **Given** un JPEG avec `xmp:Rating` −1 et un champ Microsoft de note, **When** la même demande est faite, **Then** le fichier est inchangé et le refus est une structure non concordante.
3. **Given** un échec après une écriture réussie sur un autre fichier, **When** le message de test est produit, **Then** il décrit le fichier en échec.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Une restauration adoptée remet les octets sauvegardés et retire l’état « vérifiée ». Elle ne retire pas la note locale, la décision ni la collection, et elle garde le même identifiant de photo.
- **FR-002**: Après cette restauration, une relecture du fichier remis qui retrouve la même note que celle observée à la restauration ne remplace pas la note locale par l’absence ou par une autre valeur.
- **FR-003**: Un JPEG pris en charge dont la seule note est `xmp:Rating` −1 accepte l’effacement. Le résultat ne contient pas cette valeur, et il n’écrit pas 0 à la place.
- **FR-004**: Un champ `MicrosoftPhoto:Rating` présent en même temps qu’un `xmp:Rating` −1 reste une divergence. L’écriture est refusée avant remplacement. Les octets, les autres métadonnées et `digiKam:PickLabel` restent.
- **FR-005**: Le diagnostic d’un échec de ces essais désigne le fichier soumis à l’assertion, pas le relevé laissé par un fichier précédent.
- **FR-006**: Une relecture où seul le fichier a changé, en dehors d’une restauration faite par l’application, continue d’adopter la note du fichier. Cette tranche ne change pas cette règle.

### Key Entities

- **Note locale**: les étoiles de Culling, distinctes de l’état d’écriture.
- **Fichier remis**: les octets d’avant l’écriture, après restauration.
- **Rejet XMP**: `xmp:Rating` −1. Ce n’est pas `digiKam:PickLabel`.
- **Divergence Microsoft**: un pourcentage Microsoft présent alors que le rejet XMP n’a pas de pourcentage.

## Success Criteria *(mandatory)*

- **SC-001**: Les deux méthodes qui échouaient passent, deux fois de suite, sans autre assouplissement que le refus documenté de la divergence Microsoft.
- **SC-002**: Les essais d’écriture, de relecture et de restauration déjà en place passent.
- **SC-003**: `swift build` réussit et une passe complète est rapportée avec son nombre d’échecs réel.

## Assumptions

- Le contrat en vigueur est la constitution (note JPEG 2.3.0, précision 2.9.0) et la tranche 021 : la restauration ne change pas la note locale.
- Le remplacement d’un zéro XMP par 2 étoiles est déjà conforme. Il n’est pas repris.
- Hors périmètre : cache de vignettes, refonte du moteur, nouveau format, essai manuel dans la fenêtre de digiKam, écriture de `digiKam:PickLabel`.
