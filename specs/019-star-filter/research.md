# Recherche — 019 lire les étoiles, filtrer, préparer l'écriture

Date : 2026-12-03. Lecture seule. Aucune image du dossier d'essai n'a été modifiée. Les essais d'ImageIO ont créé des fichiers neufs sous `/tmp/culling-rating-probe`.

## 1. Ce que le dossier recopié contient

`/Users/cyril/Pictures/TestMediaHubCulling`, parcours des seuls fichiers image, sans écrire :

| Extension | Fichiers | Avec un paquet XMP | Avec une note |
|---|---:|---:|---:|
| HEIC | 3 208 | 2 084 | 56 |
| DNG | 119 | 49 | 3 |
| PNG | 76 | 56 | 1 |
| JPG | 33 | 23 | 0 |
| JPEG | 19 | 8 | 0 |

3 455 fichiers ouverts, aucune lecture ImageIO en échec. Aucun sidecar `.xmp`. Aucune base digiKam dans cet arbre. Le reste de la photothèque n'a pas été parcouru.

Les 60 notes portent ensemble `xmp:Rating`, `acdsee:rating` et `MicrosoftPhoto:Rating`. Aucune contradiction. Répartition de `xmp:Rating` : HEIC 6×1, 22×2, 25×3, 2×4, 1×5 ; DNG 2×2, 1×3 ; PNG 1×4. Microsoft suit 1, 25, 50, 75, 99. Aucune valeur 0 ni -1 dans cet échantillon. Aucun JPEG noté : l'absence de note JPEG ici ne dit pas que le format est illisible.

`exif:ISOSpeedRatings` est présent en masse et n'a aucun rapport avec les étoiles. Un lecteur qui cherche « Rating » dans le nom du champ le prendrait à tort.

## 2. Champs et standards

- **`xmp:Rating`**, espace `http://ns.adobe.com/xap/1.0/`. C'est le champ que digiKam écrit et que l'étude d'architecture cite déjà comme `file.rating`. Entier usuel : -1 rejet, 0 sans note, 1 à 5 étoiles. L'échantillon ne montre que 1 à 5. Le champ est la source externe retenue.
- **`MicrosoftPhoto:Rating`**, espace `http://ns.microsoft.com/photo/1.0`. Pourcentage : 1, 25, 50, 75, 99 pour 1 à 5. Contrôle, pas une seconde note.
- **`acdsee:rating`**, espace `http://ns.acdsee.com/iptc/1.0/`. Même entier que `xmp:Rating` dans l'échantillon. Contrôle.
- **EXIF `Rating` / `RatingPercent`** : non observés ici. IPTC n'a pas de champ d'étoiles. Ils ne sont pas lus tant qu'un fichier temporaire ne les présente.
- **Catalogue digiKam** : note séparée, dans la base de digiKam. Absente de la copie. L'étude la classe `dk_`, instantané facultatif en lecture seule. Cette slice ne l'ouvre pas, ni en lecture ni en écriture.
- **Sidecar** : l'étude (`docs/01-etude-existant.md`) retient `nom.ext.xmp`, ou `nom.xmp` en mode de compatibilité. Si « lire depuis les sidecars » est coché, digiKam lit le sidecar et ignore l'embarqué. Culling, règle déjà écrite (`docs/02-architecture.md`) : le sidecar l'emporte champ par champ lorsqu'il contient le champ. Les deux lectures restent gardées.

Adopter une étoile de fichier comme note de Culling est, dans l'architecture, un geste explicite et journalisé. La règle préparée ne copie pas l'étoile dans `cull_rating` au moment de la lecture. Elle l'affiche et la filtre tant qu'aucune intention Culling n'existe.

## 3. Lecture par format

ImageIO ouvre les cinq extensions de l'échantillon, y compris le HEIC noté. Le lecteur actuel (`MetadataReader`) extrait les mots-clés et les personnes du XMP, pas `xmp:Rating`. GIF et WebP : l'étude dit que leur XMP embarqué n'est pas lu ; leurs sidecars le sont. Ils restent hors du premier lecteur de notes.

Une note externe est :

1. la valeur `xmp:Rating` du sidecar le plus récent s'il contient ce champ ;
2. sinon la valeur embarquée ;
3. contrôlée par Microsoft et ACDSee quand ils sont présents ;
4. contradictoire si l'un de ces contrôles ne correspond pas. Elle n'alimente alors ni l'affichage ni le filtre.

## 4. Intention Culling, effacement, changement externe

La slice 018 enregistre 1 à 5 dans `cull_rating`. L'absence de ligne signifie « Sans note » et ne distingue pas un effacement d'une photo jamais notée. Cette ambiguïté devient fausse dès qu'une étoile de fichier peut remplir le vide.

Règle préparée :

- Poser 1 à 5 crée ou remplace l'intention. Elle est la note affichée.
- Choisir « Sans note » alors qu'une note affichée existe enregistre un effacement : la valeur externe observée (ou son absence) est retenue avec la date. La ligne d'étoiles peut disparaître, l'effacement non.
- Relire la même valeur externe ne retire pas l'effacement.
- Relire une autre valeur, ou voir apparaître une valeur là où il n'y en avait pas, signale un conflit. L'effacement reste la note affichée. Rien n'est écrit.
- Sans intention, la note affichée suit l'externe.
- Intention et externe deviennent égales : l'écart disparaît, une seule note est affichée.
- Lecture impossible : on ne fabrique pas « Sans note ». L'intention reste. À défaut, la dernière note externe connue reste, marquée illisible.

Les décisions conserver, à revoir et rejeter ne participent pas. Le rejet Adobe `-1` n'est pas une décision Culling.

## 5. Filtre

Une vue de plus dans `ViewScope`, exclusive comme les autres. Six choix. Le compteur reprend « n photos sur N ». « Retirer le filtre » revient à la bibliothèque. Le choix n'est pas persisté.

Entrer dans la vue ou changer de choix : `SelectionRules.afterViewChange`. Une note qui change pendant le filtre : `afterRefresh`. La cible de groupe reste `SelectionRules.target`.

Les états hors filtre (inconnue, contradictoire, `-1`) restent visibles dans la bibliothèque sans filtre. Ils ne gonflent pas « Sans note ».

Pas de collection intelligente. Pas de constructeur de filtres. Pas d'étoiles sous les vignettes.

## 6. Ce que l'écriture ferait au fichier, à l'identité et aux indicateurs

Non exécutée. Conséquences déjà visibles dans le code et l'étude :

- La sandbox autorise `files.user-selected.read-only` et des signets de lecture. Un signet de lecture ne devient pas un droit d'écriture. Écrire demanderait un droit distinct et de nouveaux signets, dans une slice qui le dirait. Ce fichier d'entitlements n'est pas modifié.
- Écrire dans le fichier change sa date et, sur les essais synthétiques, sa taille. L'identité actuelle traite le même chemin, sans disparition, comme la même photo : les décisions et la note Culling restent. Ce n'est pas une nouvelle photo.
- Les indicateurs techniques comparent taille et date. Ils deviennent périmés après une écriture, même si les pixels n'ont pas changé. C'est l'invalidation déjà prévue, pas une perte de décision. Une écriture qui ré-encoderait l'image rendrait cette invalidation mensongère, parce que le résultat recalculé décrirait une autre image.
- Un déplacement ultérieur compare la taille et la date nouvelles. Le rapprochement doit voir le fichier écrit, pas l'ancien poids.
- Relire les mots-clés après un changement de date est déjà le comportement voulu. Il n'est sain que si l'écriture a conservé les mots-clés.

## 7. Essai synthétique d'ImageIO, fichiers neufs

Fichiers 8×8 créés dans `/tmp`, puis réécrits. Aucune photo personnelle.

| Voie | JPEG | PNG | HEIC |
|---|---|---|---|
| Créer l'image avec une métadonnée de note | la note n'est pas relue | la note n'est pas relue | la note n'est pas relue |
| `CGImageDestinationAddImageFromSource` | pixels différents, note absente | pixels identiques, note absente, fichier plus gros | pixels différents, note absente |
| `CGImageDestinationCopyImageSource` avec fusion | note 5 relue, mot-clé simple relu, pixels décodés identiques, 813 octets deviennent 3 414 | fichier inchangé, note non écrite | note 5 relue, mot-clé simple relu, pixels décodés identiques, 553 octets deviennent 1 033 |

Le nom de personne posé comme balise plate n'a pas été relu. Cela ne prouve pas le sort d'une région MWG réelle. Le HEIC d'essai n'a pas de carte de gain ni de seconde image : l'égalité des pixels décodés de l'image principale ne protège pas le HDR.

Conséquence pour une slice d'écriture, qui n'est pas celle-ci :

- JPEG : candidat à une écriture intégrée, seulement après un essai sur copie temporaire d'un vrai JPEG portant d'autres métadonnées. Le conteneur est réécrit.
- PNG : la voie qui préserve le fichier n'écrit pas la note. Pas d'écriture intégrée promise. Sidecar candidat.
- HEIC : la voie qui relit la note réécrit le conteneur. Sans preuve sur les images auxiliaires, pas d'écriture intégrée. Sidecar candidat.
- DNG : lu dans l'échantillon, hors du premier périmètre d'écriture.

Le sidecar `nom.ext.xmp` évite de prendre `nom.xmp`, qui peut appartenir à un autre média du même radical. S'il existe déjà, le remplacer entier perdrait ses autres champs. L'écriture future doit refuser plutôt que réécrire un sidecar qu'elle ne sait pas amender en ne touchant que la note.

digiKam ne verra un sidecar que si sa lecture de sidecars est active. S'il ignore les sidecars, une note seulement latérale lui est invisible. L'écriture intégrée, elle, n'est pas prouvée. Aucune des deux voies n'est universelle.

## 8. Amendement proposé, non appliqué

La constitution, principe III, interdit par défaut de modifier originaux et sidecars. Le principe IV interdit à une actualisation d'écraser une décision manuelle et demande la provenance. Le principe V exige la lecture seule des sources externes et interdit de créer un fichier à côté d'elles de façon implicite.

Texte proposé, à ajouter au principe III sans retirer les phrases actuelles :

> Exception limitée à la note, après amendement explicite et slice dédiée : l'application peut écrire uniquement la note demandée par la personne, dans le champ `xmp:Rating` et dans les champs de note déjà présents qui portent la même valeur (`MicrosoftPhoto:Rating`, `acdsee:rating`), soit dans le fichier lorsque cette écriture a été prouvée pour ce format, soit dans un sidecar `nom.ext.xmp`. Cette écriture ne modifie pas les pixels, les autres métadonnées, les noms de personnes, les mots-clés ni les informations HDR. Elle ne touche pas un catalogue digiKam. Un échec, un refus de la sandbox ou une relecture différente ne sont pas présentés comme une note écrite dans le fichier. La note enregistrée dans Culling et la note relue dans le fichier restent deux faits distincts. Toute autre écriture dans un dossier de photos reste interdite sans une décision explicite nouvelle.

Phrase proposée pour le principe IV :

> Une relecture de fichier ne remplace pas une note posée dans Culling ni un effacement explicite de cette note.

Phrase proposée pour le principe V :

> Le sidecar de note du paragraphe précédent n'est pas une création implicite : il n'existe que sur un geste d'écriture de note, dans la slice qui l'autorise.

La constitution n'est pas éditée ici. La sandbox non plus.

## 9. Décisions confirmées pour la lecture

Acceptées le 2026-12-03 pour la lecture et le filtre seulement. L'écriture reste non autorisée. Deux précisions s'y ajoutent : une absence ancienne de `cull_rating` n'est pas un effacement ; les notes rejetées, invalides, contradictoires et illisibles ont un état et un décompte, et restent visibles. « Reprendre la note du fichier » retire l'intention sans écrire.

1. La note affichée et le filtre suivent l'intention Culling, y compris l'effacement explicite, et sinon la note externe.
2. Un effacement mémorise la valeur externe et ne la laisse pas revenir. Un changement externe devient un conflit visible, sans écriture.
3. `xmp:Rating` est la seule source externe. Microsoft et ACDSee ne servent qu'à la contredire. `ISOSpeedRatings` est ignoré.
4. La livraison de cette slice s'arrête à la lecture et au filtre. L'écriture attend l'amendement, un droit de sandbox distinct, et des essais sur copies temporaires. HEIC, PNG et DNG ne sont pas promis en écriture intégrée.
5. Les notes de la slice 018 restent des intentions. Elles ne sont pas recopiées dans les fichiers pendant la lecture.
