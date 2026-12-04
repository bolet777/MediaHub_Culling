# Feature Specification: Décision digiKam dans l'image

**Feature Branch**: `025-digikam-pick-label`

**Created**: 2026-12-04

**Status**: **implémentée le 2026-12-04, à essayer**. La compatibilité digiKam n'est pas vérifiée : l'application n'est pas installée. Voir [verification.md](verification.md).

**Input**: Lire et écrire la décision de tri dans `digiKam:PickLabel`, garder une copie dans le catalogue, et synchroniser sans bloquer l'ouverture.

## Ce que la slice livre

- Lecture et écriture de `digiKam:PickLabel` (`http://www.digikam.org/ns/1.0/`) dans le paquet XMP intégré d'un JPEG `.jpg` ou `.jpeg` qui n'a qu'un paquet XMP standard.
- Valeurs : `0` sans décision, `1` rejeter, `2` à revoir, `3` conserver. L'absence du champ, `0` et une valeur hors `0`…`3` restent trois cas.
- Copie dans `cull_pick_sync` pour l'affichage et le filtre, qui continuent de lire `cull_decision`.
- Synchronisation après la découverte, hors du fil d'interface. Les photos déjà connues et inchangées ne sont pas ouvertes. Les photos visibles passent devant. Deux lectures d'en-tête à la fois. Écriture du catalogue par lots. Annulation en quittant la bibliothèque ou l'application.
- « Actualiser » (⌘R) relit les JPEG pris en charge même si la taille et la date n'ont pas changé.
- Une ligne discrète pendant la vérification. Un conflit ou un échec d'écriture reste visible, avec un choix ou « Réessayer ».

## Règles

1. Un champ absent ne retire pas une décision déjà enregistrée dans Culling. La personne peut l'enregistrer dans l'image.
2. « Sans décision » écrit `0`. Le champ n'est pas supprimé.
3. Le dernier couple (étiquette, décision) dit quel côté a bougé. Un seul côté qui change est suivi. Les deux côtés vers le même sens sont alignés. Les deux côtés vers des sens différents restent un conflit : rien n'est choisi à la place de la personne.
4. Une valeur invalide n'est pas une décision et ne s'adopte pas.
5. L'écriture réutilise le signet d'écriture des notes, la copie hors du dossier, le remplacement temporaire et la relecture. Les étoiles, les autres métadonnées et le scan compressé ne changent pas.
6. Sans signet, `P`, `R`, `X` et `U` n'ouvrent pas le panneau. « Enregistrer dans l'image », « Garder Culling » et « Réessayer » le demandent, comme une note.
7. L'annulation d'un groupe réécrit l'étiquette précédente, `0` s'il n'y avait pas de décision.
8. HEIC, PNG, TIFF, GIF, WebP, RAW, DNG, XMP étendu et second paquet XMP standard : décision locale seulement. Aucun sidecar.

## Reports

- Lecture et écriture HEIC de `PickLabel`.
- Fichiers compagnons `.xmp`, même s'ils contiennent le champ.
- Résolution automatique d'un conflit.
