# Cohérence — 023

**Date** : 2026-12-04. Documents seulement. Aucun code, aucun essai, aucune copie HEIC.

| Exigence | Où elle est tenue | Écart |
| --- | --- | --- |
| Aucune classe prise en charge | spec FR-001, research, contrat | Aucun. Le plan ne choisit pas d'outil pour combler le vide. |
| Pas de conversion SDR ni de réencodage | spec FR-002, contrat, T004 | Aucun. La 016 reste une lecture d'analyse. |
| Octets compressés primaires et auxiliaires | spec FR-003, contrat | Aucun. Les pixels décodés sont nommés insuffisants dans la spec, le contrat, T006 et le quickstart. |
| Profondeur, orientation, couleur, relations, mots-clés, personnes, autres métadonnées | spec FR-004, contrat | Aucun. Un élément non relevé refuse la classe (T003). |
| Pose, remplacement, effacement | spec FR-005, contrat | Aucun. L'effacement n'est pas un rejet. L'absence d'intention n'est pas un effacement. |
| Deux lecteurs | spec FR-006, T005 | ExifTool 13.36 est le second lecteur, pas une dépendance livrée. |
| Refus et note locale, sans sidecar | spec FR-007, constitution III | Aucun. La 019 avait envisagé un sidecar. La 021 et ce contrat le refusent. |
| Fabriqué, puis copies, puis arrêt | spec FR-008, plan, T007 et T011 | Aucun. L'intégration n'a pas de tâche. |
| File 022 plus tard seulement | spec FR-009, plan | Aucun. T001 interdit de la modifier pendant l'essai. |
| Pas de téléchargement | spec FR-010, research | Aucun. La licence d'ExifTool est citée. Aucune autre bibliothèque n'est ajoutée. |
| Constitution 2.3.0 inchangée | plan, T001, SC-003 | Volontaire. Intégrer un HEIC exigerait un amendement après les deux arrêts. Cette préparation ne l'écrit pas. |
| Originaux fermés | SC-004, T009 | Aucun. Les comptages 016 ne sont pas refaits. |

## Réserves laissées ouvertes

L'essai du 2026-12-04 a fabriqué un HEIC simple, une annonce à 10 bits et deux images distinctes. Il n'a pas fabriqué de carte de gain ni de `public.heif`. Le premier passage laisse les payloads `hvc1` identiques pour 4 puis 2, et `SetValueWithPath` refuse `kCFNull`. La poursuite bornée confirme l'absence réelle avec `CGImageMetadataRemoveTagWithPath` puis remplacement du paquet : les deux lecteurs concordent, les deux images distinctes gardent leur SHA-256, les cibles `cdsc` aussi, et Camille reste dans le XMP et dans ExifTool. Cette voie perd `MiHB`, `MiPr`, `MiHA` ou `miaf` selon le fichier, et ajoute `ImageDescription`, `TileWidth` et `TileLength`. `TagCreate` avec `kCFNull` ne prépare pas l'effacement. L'édition en place ne trouve pas de `xpacket` dans le fichier qu'ImageIO a écrit. Suivi : jalon synthétique terminé, aucune classe acceptée, fonction HEIC non livrée, chantier ouvert pour une reprise. T008 à T011 restent non exécutées. Détail : [verification.md](verification.md), sections du premier essai et « Poursuite bornée ».
