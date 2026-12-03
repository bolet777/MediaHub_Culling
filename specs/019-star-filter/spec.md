# Feature Specification: Lire les étoiles, les filtrer, préparer leur écriture

**Feature Branch**: `019-star-filter`

**Created**: 2026-12-03

**Status**: Lecture et filtre clos le 2026-12-03 sur les tests automatisés. Les cinq contrôles de `quickstart.md` ne sont pas faits. L'écriture reste séparée, non autorisée et reportée. Aucune image ni aucun sidecar n'est modifié.

**Input**: Lire les étoiles présentes dans les images ou les sidecars, les rendre filtrables avec la note déjà posée dans Culling, puis préparer une écriture limitée pour que digiKam et d'autres logiciels puissent les voir. Le catalogue ne doit pas rester leur seul emplacement. Cette préparation n'écrit rien.

## User Scenarios & Testing

### User Story 1 - Voir la note qui compte (Priority: P1)

Une personne ouvre une bibliothèque. Certaines photos portent déjà une à cinq étoiles dans le fichier, d'autres ont une note posée dans Culling, d'autres n'en ont pas. La rangée et le filtre utilisent une seule note affichée, et la provenance reste visible quand la note du fichier et la note de Culling ne disent pas la même chose.

**Why this priority**: Sans cette règle, le filtre ment, ou une étoile effacée dans Culling revient à la lecture suivante.

**Independent Test**: Sur un catalogue temporaire, une photo avec `xmp:Rating` 4 et aucune note Culling s'affiche « 4 étoiles, fichier ». Une photo notée 2 dans Culling s'affiche « 2 étoiles, Culling » même si le fichier dit 5. Effacer la note Culling la laisse sur « Sans note » au rafraîchissement suivant, tant que l'étoile du fichier n'a pas changé.

**Acceptance Scenarios**:

1. **Given** une photo dont le fichier contient `xmp:Rating` de 1 à 5 et aucune intention Culling, **When** la bibliothèque est lue, **Then** cette étoile est la note affichée, avec la provenance « fichier » ou « sidecar ».
2. **Given** une note Culling de 1 à 5 déjà enregistrée par la slice 018, **When** le fichier porte une autre étoile, **Then** la note affichée reste celle de Culling et l'écart avec le fichier est visible.
3. **Given** la personne choisit « Sans note » alors qu'une étoile existe, **When** les fichiers sont relus, **Then** l'étoile externe identique ne réapparaît pas.
4. **Given** l'étoile externe change après cet effacement, **When** la bibliothèque est actualisée, **Then** l'effacement reste affiché et le changement est signalé, sans rien écrire.
5. **Given** une lecture de métadonnées impossible, **When** une intention Culling existe, **Then** elle reste affichée. **When** aucune intention n'existe mais une note externe était déjà connue, **Then** elle reste affichée et la source est marquée illisible. L'application ne la remplace pas par « Sans note ».

---

### User Story 2 - Filtrer sur la note affichée (Priority: P1)

La personne choisit « Sans note », « Au moins n étoiles » ou « À vérifier ». La grille ne montre que les photos dont la note affichée correspond. Le filtre est visible, compté, et se retire en un geste. Choisir une personne, un mot-clé, une période ou une collection quitte ce filtre, comme les autres vues s'excluent déjà. « Reprendre la note du fichier » retire seulement l'intention locale.

**Why this priority**: Le filtre est le parcours demandé. Il doit suivre la note affichée, pas une seconde définition.

**Independent Test**: Cinq photos notées 1, 3, 5, sans note, et une cinquième dont la note est inconnue. « Au moins 3 étoiles » montre les deux premières notes qui qualifient. « Sans note » ne montre pas la note inconnue. Retirer le filtre rend les cinq photos. Ouvrir un mot-clé quitte la vue des notes.

**Acceptance Scenarios**:

1. **Given** des notes affichées variées, **When** la personne choisit « Au moins n étoiles » pour n de 1 à 5, **Then** seules les photos affichées avec au moins n étoiles restent. Une note de n étoiles y entre.
2. **Given** le même ensemble, **When** elle choisit « Sans note », **Then** y entrent l'absence de note, l'effacement explicite et un `xmp:Rating` 0. N'y entrent pas une note 1 à 5, une note inconnue, une lecture devenue illisible d'une note déjà connue, un rejet `-1`, ni une contradiction entre champs de note. Ces dernières entrent dans « À vérifier » et restent dans la bibliothèque sans filtre.
3. **Given** le filtre actif, **When** la personne note ou efface une photo, **Then** la grille suit la nouvelle note affichée. Une photo qui n'y entre plus quitte la grille. La sélection ne garde que les photos encore affichées, dans l'ordre qu'elle avait.
4. **Given** le filtre actif, **When** elle choisit un mot-clé, une personne, une période ou une collection, **Then** la vue des notes est quittée. Le retour inverse quitte l'autre vue.
5. **Given** le filtre actif, **When** elle le retire, **Then** la bibliothèque entière revient. Le choix n'est pas restauré au relancement.

---

### User Story 3 - Savoir si l'étoile est dans le fichier (Priority: P2)

La personne veut que digiKam voie la même étoile. Cette story prépare l'écriture. Elle ne l'exécute pas. Une note enregistrée dans Culling et une note relue dans le fichier restent deux faits. Un échec n'est jamais affiché comme une écriture réussie.

**Why this priority**: L'emplacement dans le fichier est l'objectif, mais les essais montrent que l'écriture intégrée n'est pas acquise pour JPEG, PNG et HEIC.

**Independent Test**: Aucun essai d'écriture n'est lancé dans cette préparation. Le critère de la story, pour une slice ultérieure et seulement sur des copies temporaires, est : après une demande d'écriture, la note Culling reste posée, et l'interface ne dit « écrite dans le fichier » que si une relecture de la copie confirme la même étoile et la conservation des pixels, des autres métadonnées, des noms, des mots-clés et des images auxiliaires.

**Acceptance Scenarios**:

1. **Given** une note Culling différente de l'étoile du fichier, **When** aucune écriture n'a été demandée, **Then** l'interface ne dit pas que le fichier a été mis à jour.
2. **Given** une demande d'écriture ultérieure, **When** la vérification de la copie échoue, **Then** l'original de la copie n'est pas remplacé et le message dit que le fichier n'a pas été modifié.
3. **Given** JPEG, PNG, HEIC ou DNG, **When** l'écriture intégrée n'a pas été prouvée pour ce format, **Then** l'application ne promet pas de l'écrire dans le fichier. Le sidecar est le recours préparé, pas une garantie que digiKam le lira sans son réglage de sidecars.
4. **Given** un catalogue digiKam, **When** une écriture de note est un jour exécutée, **Then** ce catalogue n'est pas ouvert en écriture.

---

### Edge Cases

- `exif:ISOSpeedRatings` contient le mot « Rating » et n'est pas une étoile. Il est ignoré.
- L'absence d'une ligne `cull_rating` dans un catalogue déjà écrit ne prouve pas un effacement. Seule une ligne `cull_rating_clear` est un effacement volontaire. Les deux ne sont pas confondues après coup.
- Absence du champ, valeur 0 et valeur -1 sont trois états. 0 rejoint « Sans note » côté fichier. -1 est un rejet Adobe. Il a son état, son libellé et le décompte « À vérifier ». Il reste visible dans la bibliothèque entière et n'est pas classé « Sans note ».
- Une note contradictoire, invalide, rejetée ou illisible a le même traitement : état explicite, rangée « À vérifier », toujours visible sans filtre.
- « Reprendre la note du fichier » retire l'intention locale, étoiles ou effacement, et n'écrit aucun fichier. Sans ce geste, une ancienne intention continuerait de masquer un changement fait dans digiKam.
- `MicrosoftPhoto:Rating` suit 1, 25, 50, 75, 99 pour 1 à 5 étoiles. `acdsee:rating` reprend l'entier. Aucun des deux ne remplace `xmp:Rating`. S'ils le contredisent, la note externe est contradictoire et n'entre dans aucun des deux choix du filtre.
- Un sidecar qui contient `xmp:Rating` l'emporte sur l'image pour la note externe. Les deux valeurs restent conservées. Deux sidecars : le plus récemment modifié est retenu, l'autre est signalé, comme pour les autres champs.
- Le dossier d'essai recopié ne contient aucun sidecar et aucun catalogue digiKam. L'absence de sidecar n'est pas une règle générale.
- Une note de groupe et l'annulation de groupe restent celles de la slice 018. Le filtre ne crée pas un second niveau d'annulation.
- Une photo qui disparaît pendant le filtre suit la règle déjà en place : la sélection ne reçoit pas une autre photo à sa place.
- Poser une note ne fait pas avancer à la photo suivante.

## Requirements

### Functional Requirements

- **FR-001**: La note affichée est l'intention Culling lorsqu'elle existe : une note de 1 à 5, ou un effacement explicite enregistré à part. Une ligne `cull_rating` absente n'est pas réinterprétée comme un effacement. Sinon c'est la note externe lisible et non contradictoire. Sinon, si aucune note n'a jamais été lue, c'est « Sans note ». Une note externe déjà connue dont la relecture échoue reste affichée, avec la source marquée illisible. Une note rejetée, invalide, contradictoire ou illisible reste un état nommé, visible dans la bibliothèque entière.
- **FR-002**: L'effacement explicite mémorise la note externe observée au moment du geste. La même valeur, relue plus tard, ne redevient pas la note affichée. Une valeur externe différente est un conflit : l'effacement reste affiché, rien n'est écrit, la personne doit choisir.
- **FR-003**: Sans intention Culling, un changement de la note externe met à jour la note affichée. Avec une intention égale à la nouvelle note externe, l'écart disparaît. Avec une intention différente, les deux valeurs restent, le conflit est visible, et aucune des deux n'est écrasée.
- **FR-004**: Les notes déjà posées par la slice 018 sont des intentions Culling. Leur rapprochement, leur annulation et leur indépendance vis-à-vis des décisions restent ceux de cette slice. Les lire dans un fichier ne les réécrit pas.
- **FR-005**: La note externe vient du sidecar s'il contient `xmp:Rating`, sinon du champ embarqué `xmp:Rating`. Les champs Microsoft et ACDSee sont des contrôles. `ISOSpeedRatings` n'est pas une note.
- **FR-006**: Le filtre offre sept choix exclusifs : « Sans note », « Au moins n étoiles » pour n de 1 à 5, et « À vérifier ». Il porte sur la note affichée définie par FR-001. « Au moins n » inclut n. Une note inconnue, illisible, invalide, contradictoire ou un rejet -1 n'entre ni dans « Sans note » ni dans « Au moins n ». Ces photos entrent dans « À vérifier », dont le compte est affiché. Elles restent dans la bibliothèque lorsque aucun filtre n'est actif.
- **FR-006b**: « Reprendre la note du fichier » retire la note et l'effacement Culling de la sélection. Aucun fichier n'est modifié. La note affichée redevient celle des métadonnées. Le geste n'a pas de raccourci.
- **FR-007**: Le filtre est une vue exclusive, interchangeable avec le mot-clé, la personne, la période et la collection. Il affiche le choix, le compte « n photos sur N » et « Retirer le filtre ». Il n'est pas restauré au relancement. Aucun raccourci nouveau ne lui est attaché.
- **FR-008**: Entrer dans la vue ou changer de choix ne garde la sélection que si sa photo principale est encore affichée. Un changement de note pendant que le filtre est déjà actif ne garde que l'intersection, dans l'ordre précédent. La cible d'un geste de groupe est cette sélection affichée.
- **FR-009**: La préparation ne modifie pas les images, les sidecars, le catalogue digiKam, la sandbox ni la constitution. L'écriture décrite au plan reste hors de l'implémentation de cette slice.
- **FR-010**: Une slice d'écriture ultérieure ne peut dire qu'une note est dans le fichier qu'après relecture conforme de la copie vérifiée. La note du catalogue et la note du fichier restent deux faits. Les pixels, les autres métadonnées, les noms de personnes, les mots-clés et les informations HDR ne sont pas modifiés. Un format sans preuve d'écriture n'est pas présenté comme writable.
- **FR-011**: Aucune collection intelligente par note, aucun constructeur général de filtres, aucune synchronisation générale des métadonnées.

### Key Entities

- **Note affichée**: 1 à 5, « Sans note », ou un état « À vérifier » (rejet, invalide, contradictoire, illisible, note intégrée non lue), avec une provenance.
- **Intention Culling**: note 1 à 5 ou effacement explicite, déjà protégée par la slice 018 pour la note posée. L'effacement est une ligne propre. L'absence de `cull_rating` ne l'est pas. « Reprendre la note du fichier » retire les deux sans écrire de fichier.
- **Note externe**: valeur lue dans le sidecar ou dans le fichier, distincte de l'intention, avec le champ retenu et le résultat des contrôles Microsoft et ACDSee.
- **Écart**: l'intention et la note externe diffèrent, ou la note externe a changé sous un effacement. Visible, sans écriture.

## Success Criteria

- **SC-001**: Sur des fichiers temporaires, une étoile de fichier sans intention Culling est celle du filtre, et une intention Culling différente reste celle du filtre.
- **SC-002**: Effacer une note ne la fait pas revenir à la lecture suivante tant que l'étoile externe est la même. Un changement externe est signalé et n'écrit rien.
- **SC-003**: « Sans note », « Au moins n étoiles » et « À vérifier » suivent FR-006. Les notes rejetées, invalides, contradictoires et illisibles ont un décompte et restent visibles sans filtre.
- **SC-004**: Le filtre se voit, se compte, se retire, et quitte la grille quand une autre vue est choisie. Le relancement ne le restaure pas.
- **SC-005**: Noter ou effacer sous le filtre ne laisse pas dans la sélection une photo qui n'est plus affichée, et n'en ajoute pas.
- **SC-006**: Les décisions, les mots-clés, les personnes, les collections et les indicateurs techniques restent ceux d'avant le filtre. Aucun octet d'image ou de sidecar du dossier choisi n'est modifié par la slice de lecture.
- **SC-007**: Les documents d'écriture distinguent une note de catalogue d'une note relue dans un fichier, et n'annoncent pas d'écriture universelle.

## Assumptions

- La règle de priorité ci-dessus est acceptée pour la lecture et le filtre. L'écriture attend un accord séparé.
- Le filtre réutilise l'exclusion des vues existantes. Il ne les combine pas.
- La copie `/Users/cyril/Pictures/TestMediaHubCulling` a servi d'observation, en lecture seule. Elle n'est pas un dossier de test automatisé. Les tests futurs restent sur des fichiers synthétiques ou des copies temporaires.
- L'écriture, la sandbox et l'amendement de la constitution sont décrits pour une slice suivante. Ils ne font pas partie de la livraison de lecture.
- `./Scripts/run-app.sh` reste la seule commande d'ouverture. La démonstration réutilise le dossier temporaire `--stars`, auquel des fichiers synthétiques porteurs d'une étoile pourront être ajoutés. Aucune photo personnelle n'y entre.
