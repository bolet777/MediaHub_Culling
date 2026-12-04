# Vérification : décision digiKam dans l'image (slice 025)

**État au 2026-12-04** : implémentée, **essayable**, **non validée à la main**. digiKam n'est pas installé : la compatibilité n'est pas vérifiée. Commit et push non faits.

## Mesures

Machine de développement, données synthétiques, une exécution.

| Mesure | Résultat |
|---|---|
| Plan de 100 030 lignes de catalogue, sans ouvrir de fichier | 0,007 s. Parcours : 100 030. Lectures de métadonnées prévues : 236. Inchangés : 99 764. Formats non écrits marqués sans lecture : 30. |
| Relecture forcée du même plan | Toutes les lignes JPEG prises en charge, aucune des PNG. |
| Synchronisation réelle, 2 JPEG et 1 PNG temporaires | 2 fichiers ouverts, 2 049 octets d'en-tête (moins que la taille des fichiers). Second passage : 0 ouverture. |

Le plan ne mesure pas le disque. La synchronisation réelle distingue l'ouverture du fichier et les octets d'en-tête lus.

## Tests

Passe complète : **1 515 tests**, **52 ignorés**, **0 échec** (`CullingMediaTests` 524 dont 44 ignorés, `CullingCoreTests` 369, `MediaHubCullingTests` 622). `swift build` réussi. La slice en ajoute 15. Copies et catalogues temporaires seulement. Aucun original, sidecar personnel ni catalogue personnel.

| Fichier | Ce qu'il prouve |
|---|---|
| `PickSyncRulesTests` | absence, `0`, invalide, un côté, les deux côtés, même sens. |
| `PickPlanTests` | les chiffres du tableau ci-dessus, photos visibles en tête. |
| `PickCatalogTests` | adoption, conflit non tranché, lecture périmée ignorée, échec d'écriture conservé. |
| `PickLabelFileTests` | en-tête sans le scan, étoiles et scan inchangés, sidecar ignoré, second passage sans ouverture. |
| `PickWriteModelTests` | groupe « Conserver » écrit `3`, annulation écrit `0`, mot-clé et note `4` restent. |

Assertions de schéma mises à jour parce que la règle a changé : 13 migrations, `v13-cull-pick` présente, `cull_pick_sync` dans les listes de tables, l'identifiant de migration d'index 9 est `v6-src-person`.

## Limites

- JPEG `.jpg` / `.jpeg`, un seul paquet XMP standard. XMP étendu ou second paquet : fichier non modifié.
- HEIC, PNG, TIFF, GIF, WebP, RAW, DNG : décision locale, fichier non ouvert pour cette métadonnée.
- Pas de sidecar, même s'il contient `PickLabel`.
- Une modification de contenu qui ne change ni la taille ni la date n'est vue qu'avec « Actualiser ». Une écriture ou une annulation automatique refuse le fichier si sa taille ou sa date n'est plus celle du catalogue, ou si l'étiquette a divergé : le fichier externe est laissé tel quel. « Garder Culling » est le geste qui réécrit l'étiquette sur les octets actuels. Un changement pendant le remplacement n'est pas recouvert par la sauvegarde.
- Le décodage JPEG ignore les octets de bourrage `0xFF` avant un marqueur. Sans cela, une écriture pouvait reconstruire un fichier mal lu.
- digiKam n'a pas été lancé. ExifTool n'est pas une preuve de compatibilité.
- Le rendu, VoiceOver et une photothèque réelle ne sont pas essayés.

## Écart

[docs/02-architecture.md](../../docs/02-architecture.md), section 4, décrit l'écriture des étoiles et pas `PickLabel`. Non réécrit. Constitution 2.5.0.

## Contrôles manuels

Non faits. Liste dans [quickstart.md](quickstart.md).
