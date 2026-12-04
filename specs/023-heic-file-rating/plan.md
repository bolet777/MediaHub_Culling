# Plan — 023 écrire la note dans un HEIC

**Branch**: `023-heic-file-rating` | **Date**: 2026-12-04 | **Spec**: [spec.md](spec.md)

**Input**: Spécification du 2026-12-04. Jalon synthétique terminé. Aucune classe acceptée. Fonction HEIC non livrée. Chantier ouvert. T008 à T011 non exécutées. [verification.md](verification.md).

## Summary

La note d'un HEIC n'est écrite dans le fichier que si un compte rendu prouve que les données d'image compressées, primaires et auxiliaires, sont restées octet pour octet. Cette preuve n'existe pas. La voie d'écriture est inconnue. Le travail futur commence par un essai sur fichiers fabriqués, puis, pour une classe acceptée seulement, sur des copies temporaires désignées. Il s'arrête avant l'intégration.

La file, l'autorisation mémorisée, la sauvegarde, la reprise et la restauration de la 022 restent celles du JPEG. Elles ne s'ouvrent pas au HEIC dans cette slice.

## Technical Context

**Language/Version**: Swift 5, macOS, application sandboxée déjà livrée. Aucun code dans cette préparation.

**Primary Dependencies**: ImageIO, déjà lié, pour une relecture future. ExifTool 13.36 déjà installé, second lecteur seulement, hors du bundle. Aucun téléchargement.

**Storage**: Aucune table nouvelle dans cette préparation. Une note locale HEIC reste une note locale. L'état d'écriture de la 021 ne reçoit pas de ligne HEIC tant que la classe est refusée.

**Testing**: Aucun essai n'est lancé par cette préparation. Le futur essai utilise des fichiers fabriqués, puis des copies temporaires. Il ne lance pas `./Scripts/run-app.sh`.

**Target Platform**: macOS sandboxé. Les droits ne changent pas.

**Project Type**: documents de slice. Le code viendrait après les arrêts, dans une autorisation séparée.

**Performance Goals**: Hors sujet tant que l'écriture n'existe pas.

**Constraints**: Pas de conversion SDR. Pas de réencodage. Pas de sidecar. Pas d'original. Constitution 2.3.0 inchangée.

**Scale/Scope**: Quatre classes, chacune acceptée ou refusée pour elle-même.

## Constitution Check

| Principe | Cette préparation | Le jalon futur, avant intégration |
| --- | --- | --- |
| I. Trier et retrouver | Inchangé. Aucune analyse n'est ajoutée. | Inchangé. |
| II. Native et autonome | Aucun code. ExifTool reste hors du bundle. Sa licence est celle de Perl. | Il peut servir de second lecteur sur des fichiers temporaires. Il n'est pas livré. |
| III. Originaux intacts | Le HEIC reste refusé, comme l'écrit l'exception 2.3.0. Aucun sidecar. Aucun amendement. | Fichiers fabriqués, puis copies désignées. Les originaux ne sont pas les fichiers de l'essai. |
| IV. Catalogue propre | Aucune table. La note locale et l'état d'écriture restent deux faits. | Aucune ligne HEIC tant que la classe est refusée. digiKam et Facet restent fermés. |
| V. Lectures externes | Les droits d'écriture ne sont pas élargis. Un HEIC refusé ne crée pas de fichier à côté. | Une écriture d'essai n'est pas le geste de l'application. |
| VI. Essais proportionnés | Aucun test lancé. | Données fabriquées ou copies temporaires. Pas de bibliothèque personnelle. |

La constitution refuse le HEIC. Ce plan ne l'amende pas. Un amendement ne viendrait qu'après les deux arrêts, et seulement pour une classe acceptée.

## Structure

```text
specs/023-heic-file-rating/
├── spec.md
├── research.md
├── plan.md
├── contracts/preservation.md
├── tasks.md
├── quickstart.md
└── analysis.md
```

Aucun source, aucun test, aucun script.

## Jalons

1. **Essai fabriqué.** Produire chaque classe si l'encodeur du système le peut. Inventorier les données compressées. Tenter pose, remplacement et effacement sans conversion SDR ni réencodage. Relire avec le lecteur de l'application et avec ExifTool 13.36. Comparer les octets. Écrire le compte rendu. Arrêt.
2. **Copies autorisées.** Uniquement pour une classe acceptée au jalon 1. Copies temporaires désignées, puis suppression. Même contrat. Arrêt.
3. **Intégration.** Hors de cette slice. Elle réutiliserait la file de la 022 pour les classes acceptées, après un amendement explicite de la constitution. Elle n'est pas commencée ici.

## Complexity Tracking

| Écart | Pourquoi | Sortie plus simple rejetée |
| --- | --- | --- |
| Quatre classes séparées | Un HEIC 8×8 sans auxiliaire ne dit rien d'une carte de gain ni d'un fichier à deux images. | Déclarer « le HEIC » pris en charge d'un seul bloc. |
| Arrêt avant l'application | La 019 a déjà montré une note relue dans un conteneur réécrit. | Brancher la file de la 022 dès qu'une note se relit. |
| Voie d'écriture laissée inconnue | Aucun outil déjà présent n'a montré la conservation des octets compressés. | Choisir ImageIO, ExifTool ou une bibliothèque à installer comme solution. |
