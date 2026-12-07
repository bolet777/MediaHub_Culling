# Diagnostic : pourquoi le DNG n’apparaît pas

**Date** : 2026-12-07  
**Machine** : macOS 26.7.3 (build 25G342)  
**Méthode** : lecture du parcours, puis un test temporaire sur un dossier et un catalogue créés pour l’essai. Le test a été retiré ensuite. Aucun fichier personnel, aucun script, aucune installation.

## Parcours inspecté

| Étape | Ce qui se passe aujourd’hui |
|---|---|
| Découverte | Le parcours ne retient une extension qu’après l’avoir mise en minuscules. La liste acceptée est `jpg`, `jpeg`, `heic`, `heif`, `png`, `tif`, `tiff`, `gif`, `webp`. `dng` n’y est pas. Le contrôle est dans `SupportedFormats` (`Sources/CullingCore/Photo.swift`) et il est appliqué dans `Sources/CullingMedia/Discovery.swift` avant tout décodage. |
| Identité | `src_asset.ext` refuse `dng` par une contrainte du catalogue (`Sources/CullingCore/Catalog.swift`). `upsertPhotos` refuse aussi l’extension avant l’écriture. |
| Filtre de format | `FileFormat` ne connaît pas le DNG (`Sources/CullingCore/FilterCriteria.swift`). Un DNG ne peut donc pas être une valeur de ce filtre. Ce n’est pas le motif de l’absence : le fichier n’arrive jamais jusqu’au filtre. |
| Résultat publié | La grille publie les photos du catalogue, y compris une photo d’extension acceptée mais illisible. Le message de dossier vide dit que les RAW ne sont pas pris en charge (`Sources/MediaHubCulling/LibraryWindow.swift`). |
| Vignette | Pour une photo acceptée, un refus de décodage laisse la cellule : l’état `unreadable` ne lance pas le décodage, et un échec sur une photo `present` marque la vignette sans retirer la ligne (`Sources/MediaHubCulling/PhotoGrid.swift`). |
| Regroupement | Aucune relation de couple n’existe. Deux fichiers ne sont pas fusionnés parce qu’ils partagent un nom ou une heure. Le seul rapprochement de nom voisin est celui des sidecars `nom.xmp` : il ne s’applique qu’aux photos déjà acceptées. |

## Essai temporaire

Dossier temporaire, catalogue temporaire, découverte réelle.

| Fichier | Contenu | Découvert | Dans le catalogue | Déchiffrable par le lecteur d’images | Filtré | Groupé |
|---|---|---|---|---|---|---|
| `prise/IMG_1001.JPG` | JPEG synthétique | oui | oui | oui | non (aucun filtre posé) | non |
| `prise/IMG_1001.DNG` | les mêmes octets JPEG, nom en `.DNG` | **non** | **non** | **oui** (type annoncé `public.jpeg`, vignette produite) | non atteint | non |
| `prise/IMG_1002.DNG` | les mêmes octets, DNG seul | **non** | **non** | **oui** | non atteint | non |
| `autre/IMG_1001.JPEG` | autre JPEG, même nom, autre dossier | oui | oui, identité distincte | oui | non | non |
| `prise/illisible.jpg` | texte, extension acceptée | oui | oui, état illisible | non | non | non |

La découverte a compté 3 fichiers, en a retiré 0, et n’a rien écrit dans le dossier. L’insertion d’un `dng` par le catalogue lève `unsupportedExtension`. Une insertion SQL directe de `ext = 'dng'` est refusée par la contrainte. Le catalogue final ne contient que les trois JPEG.

Le lecteur d’images de cette machine annonce aussi `com.adobe.raw-image` parmi les types qu’il sait ouvrir, ainsi que de nombreux RAW propriétaires. Ce constat ne prouve pas qu’un DNG d’appareil se décode : le fichier nommé `.DNG` de l’essai était un JPEG renommé, et le lecteur l’a classé `public.jpeg`.

## Cause

Le DNG est **non découvert**. Il est écarté par l’extension, puis barré une seconde fois par le catalogue. Il n’est ni filtré, ni regroupé, ni masqué par un échec de vignette.

Un refus de décodage ne fait pas disparaître un fichier déjà accepté : `prise/illisible.jpg` reste dans le catalogue et dans le résultat. Le couple DNG de l’essai était déchiffrable et a tout de même disparu, donc l’absence n’est pas un échec d’affichage.

## Conséquence pour la slice

Accepter `.dng` quelle que soit la casse fait entrer le fichier dans le catalogue, y compris s’il est illisible. Le regroupement vient ensuite : aujourd’hui, deux JPEG de même nom dans deux dossiers restent deux photos, et rien ne les réunit.

Indexer les deux fichiers d’un couple changera le rattachement actuel de `nom.xmp` : ce sidecar ne se lie qu’à l’unique photo de même nom. Dès qu’il y en a deux, il devient ambigu. La spécification empêche cette arrivée de priver le JPEG d’un sidecar déjà retenu, sans copier ce sidecar vers le DNG.

## Limites

- Aucun vrai DNG d’appareil n’a été ouvert. Le décodage, l’aperçu embarqué, la couleur et l’orientation d’un DNG réel restent à essayer sur des copies temporaires.
- Les octets JPEG sous un nom `.DNG` ne sont pas un DNG. Ils servent seulement à prouver que le fichier est écarté avant le décodage.
- Le test `DNGCoupleDiagnosticTests` a été supprimé après lecture. La suite du dépôt n’est pas allongée par ce diagnostic.
