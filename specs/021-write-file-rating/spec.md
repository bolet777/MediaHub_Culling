# Feature Specification: Écrire la note choisie dans le fichier

**Feature Branch**: `021-write-file-rating`

**Created**: 2026-12-04

**Status**: Close le 2026-12-04, avec les réserves de [verification.md](verification.md), section 10. Validation manuelle du même jour, distincte des tests : le retest 4 → 2 → 4 passe. Les autres gestes de [quickstart.md](quickstart.md) ne sont pas rapportés. T012 reste ouverte. JPEG pris en charge seulement. PNG et HEIC refusés. Pas de validation HDR, ni d'image auxiliaire, ni de photothèque personnelle en écriture.

**Input**: Permettre une écriture explicite de la note choisie dans Culling, lisible par digiKam, en distinguant note locale, écriture en attente, écriture vérifiée, conflit ou échec. L'objectif est le fichier lui-même lorsque sa préservation est démontrée. Un format non fiable reste refusé. Cette préparation n'écrit rien.

L'inspection, les champs et les tâches W01 à W08 restent ceux de [019-star-filter](../019-star-filter/spec.md). Cette slice ne les recopie pas.

## User Scenarios & Testing

### User Story 1 - Prouver le format avant de l'offrir (Priority: P1)

La personne veut savoir, avant toute fonction dans l'application, si une note peut entrer dans un fichier sans abîmer le reste. L'essai commence sur des images fabriquées pour l'essai, puis, seulement après son accord, sur des copies temporaires d'un petit échantillon qu'elle désigne. Ses originaux ne sont pas ouverts pour fabriquer ces copies tant qu'elle n'a pas nommé les fichiers.

**Why this priority**: Sans cette preuve, proposer d'écrire serait présenter comme sûr un geste qui ne l'est pas.

**Independent Test**: Sur les images d'essai, puis sur les copies accordées, chaque format est soit accepté soit refusé. Le compte rendu dit ce qui a été relu, ce qui est resté identique, et ce qui n'a pas pu être garanti. Aucune interface de production n'est nécessaire.

**Acceptance Scenarios**:

1. **Given** une image d'essai, **When** on lit sa note, qu'on écrit, qu'on remplace et qu'on efface, **Then** une relecture faite par un moyen distinct de l'écriture retrouve la valeur demandée.
2. **Given** une copie qui porte déjà d'autres informations, **When** la note est écrite, **Then** les pixels ne suffisent pas : le compte rendu sépare ce qui est vérifié de ce qui ne l'est pas, notamment le contenu compressé, les images auxiliaires et les informations étrangères à la note.
3. **Given** une copie modifiée, interrompue, ou dont la vérification échoue, **Then** le fichier d'origine de la copie n'est pas déclaré mis à jour, et la restauration repart de la sauvegarde de cette copie.
4. **Given** un format dont la préservation n'est pas démontrée, **Then** il reste refusé. Aucun fichier latéral n'est créé à sa place.

---

### User Story 2 - Écrire la note choisie, et seulement elle (Priority: P1)

La personne a déjà noté dans Culling. Elle demande, par un geste séparé, que cette note soit écrite dans le fichier pour que digiKam la voie. Tant qu'elle ne le demande pas, rien n'est écrit. La note du catalogue et la note relue dans le fichier restent deux faits.

**Why this priority**: C'est le geste utile, et il ne doit pas se déclencher seul.

**Independent Test**: Après une demande, l'état visible est l'un des quatre : enregistrée localement, en attente, vérifiée, ou en conflit ou en échec. « Vérifiée » n'apparaît qu'après une relecture conforme. Poser une note, filtrer ou reprendre la note du fichier n'écrit rien.

**Acceptance Scenarios**:

1. **Given** une note de 1 à 5 enregistrée dans Culling, **When** la personne demande l'écriture et que le format est accepté, **Then** la relecture distincte retrouve cette note, et l'état devient vérifiée.
2. **Given** la même demande, **When** la vérification échoue, le format est refusé, le fichier a changé depuis l'affichage, ou l'accès en écriture manque, **Then** l'état est un conflit ou un échec, et l'interface ne dit pas que le fichier contient la note.
3. **Given** « Sans note » demandé explicitement sur une note lisible, **When** l'écriture est vérifiée, **Then** le fichier n'a plus d'étoile. Ce n'est pas un rejet. Les champs de note déjà présents et concordants suivent cette absence ; un champ de note contradictoire bloque l'écriture.
4. **Given** une note illisible, rejetée ou contradictoire, **When** aucune étoile ni aucun effacement explicite n'a été choisi, **Then** aucune écriture n'est proposée comme réussie.
5. **Given** des mots-clés, des personnes, une orientation, une couleur, un HDR ou une image auxiliaire, **When** la note est écrite, **Then** ces informations restent. Les pixels restent. Aucune autre métadonnée n'est réécrite.

---

### User Story 3 - Revenir en arrière sur un fichier précis (Priority: P2)

La personne veut une sauvegarde récupérable, un remplacement qui ne laisse pas un fichier à moitié écrit lorsque le support le permet, et une annulation qui ne restaure que le fichier concerné.

**Why this priority**: L'écriture n'est acceptable que si l'échec a une borne claire.

**Independent Test**: Interrompre, modifier le fichier entre-temps, ou annuler. Le bilan nomme le fichier, l'état, et si les octets d'avant ont été remis. Les autres photos, les décisions et les notes locales ne bougent pas avec cette restauration.

**Acceptance Scenarios**:

1. **Given** une écriture demandée, **When** le fichier change avant le remplacement, **Then** rien n'est remplacé.
2. **Given** une écriture vérifiée, **When** la personne annule cette écriture, **Then** les octets d'avant reviennent si le fichier est encore celui qui a été écrit, et l'état redevient « enregistrée localement ».
3. **Given** une restauration, **When** elle s'applique, **Then** elle ne modifie pas les décisions, les autres photos, ni la note locale, sauf à retirer le fait « vérifiée » pour ce fichier.

### Edge Cases

- Une image visuellement identique dont le contenu compressé a été réécrit n'est pas une préservation démontrée.
- « Sans note » n'écrit pas la valeur qui signifie un rejet.
- Un champ de note déjà présent et discordant bloque. Un champ de note absent n'est pas créé pour copier un second standard.
- Un champ de note d'une autre famille, non lu aujourd'hui, bloque ce fichier plutôt que d'être laissé comme seconde note.
- GIF, WebP et DNG ne sont pas dans ce premier périmètre.
- Aucune synchronisation automatique : noter, effacer, filtrer, actualiser ou relancer n'écrit pas.
- Le catalogue digiKam n'est ni lu ni écrit.
- Un sidecar déjà présent n'est pas réécrit. Cette version n'en crée pas un pour contourner un format refusé.
- Après une écriture vérifiée, la photo reste la même photo. Ses décisions et sa note locale restent. Les indicateurs qui dépendent de la taille ou de la date deviennent à recalculer. Un rapprochement ultérieur voit le fichier écrit, pas l'ancien poids.
- La préparation ne désigne pas les fichiers de l'échantillon et n'en fait pas de copies.

## Requirements

### Functional Requirements

- **FR-001**: L'écriture est un geste explicite, distinct du fait d'enregistrer la note dans Culling. Rien n'est écrit automatiquement.
- **FR-002**: Quatre états restent distincts : note locale enregistrée, écriture en attente, écriture vérifiée, conflit ou échec. Seule une relecture conforme, après les contrôles de préservation, donne « vérifiée ».
- **FR-003**: La valeur écrite est la note choisie, de 1 à 5, ou l'absence d'étoile pour « Sans note ». L'absence n'est pas un rejet.
- **FR-004**: Les champs de note déjà présents et concordants suivent la valeur écrite. Un champ discordant, ou un champ de note non pris en charge, empêche l'écriture de ce fichier. Aucun second standard n'est ajouté s'il était absent.
- **FR-005**: L'écriture ne modifie pas les pixels, les mots-clés, les personnes, l'orientation, la couleur, le HDR, les images auxiliaires, ni les autres métadonnées.
- **FR-006**: Le but est l'écriture dans le fichier. Elle n'est offerte pour un format que si l'essai en a démontré la préservation. Sinon le format est refusé. Un fichier latéral ne remplace pas cet objectif en silence.
- **FR-007**: L'essai porte d'abord sur des images fabriquées, puis sur des copies temporaires d'un échantillon désigné par la personne. Il couvre la lecture initiale, l'écriture, le remplacement, l'effacement, une relecture distincte, les contrôles de préservation, l'erreur, l'interruption, le fichier modifié entre-temps et la restauration. Il ne fournit pas d'interface de production.
- **FR-008**: Une sauvegarde récupérable précède le remplacement. Le remplacement est atomique lorsque le support le permet. Une modification externe depuis l'affichage arrête l'écriture. Le bilan nomme chaque fichier et son état. L'annulation restaure ce fichier-là, dans la borne du scénario 3 de la story 3.
- **FR-009**: Cette préparation n'écrit aucune image, aucun sidecar, aucun original et aucun catalogue. Elle ne change pas la constitution, la sandbox, ni la commande d'ouverture. L'amendement et le droit d'écriture minimal sont proposés, pas appliqués.
- **FR-010**: Le catalogue d'une autre application n'est pas ouvert. Aucune synchronisation générale n'est ajoutée.
- **FR-011**: Le geste « Écrire dans le fichier » est distinct des étoiles et de « Reprendre la note du fichier ». Il envoie la note locale, 1 à 5 ou l'effacement explicite. La ligne d'état affiche seule `local`, `pending`, `verified` ou `failed`.
- **FR-012**: La sauvegarde du geste est dans le conteneur de l'application. Le remplacement est atomique lorsque le support le permet. La vérification reprend les deux lectures et les cinq constats. Un constat contredit restaure la sauvegarde avant de conclure.
- **FR-013**: Après une écriture vérifiée ou une restauration, la photo garde son `src_asset.id`. L'observation enregistre le nouveau numéro de fichier. Les décisions, les appartenances manuelles et les règles de collections restent. Les indicateurs calculés avant l'écriture ne sont plus affichés.
- **FR-014**: Une ligne `pending` est reprise au relancement, avant la découverte. Un fichier modifié depuis l'affichage, un format refusé, une préservation contredite, une lecture impossible, une interruption ou un signet d'écriture absent concluent `failed` avec la raison correspondante.
- **FR-015**: PNG, HEIC, DNG, GIF, WebP et un JPEG hors structure prise en charge sont refusés. Aucun sidecar n'est créé ni réécrit.
- **FR-016**: L'implémentation de FR-011 à FR-015 attend l'acceptation du texte et de la sandbox de [contracts/amendement.md](contracts/amendement.md). Cette préparation ne les applique pas.

### Key Entities

- **Note locale**: la note déjà enregistrée dans Culling, de 1 à 5 ou un effacement explicite. Elle existe sans qu'aucun fichier ait été modifié.
- **État d'écriture**: enregistrée, en attente, vérifiée, ou conflit ou échec. Il décrit le fichier, pas la note locale.
- **Preuve de format**: le compte rendu qui dit, pour un format, si l'écriture dans le fichier préserve ce qui doit l'être, et ce qui reste non garanti.
- **Sauvegarde d'écriture**: les octets d'avant le remplacement, conservés hors du dossier de photos, assez longtemps pour restaurer ce fichier.

## Success Criteria

### Measurable Outcomes

- **SC-001**: Sur les images d'essai, les quatre opérations — lire, écrire, remplacer, effacer — sont relues par un moyen distinct, avec la valeur demandée, avant toute copie de photo personnelle.
- **SC-002**: Pour chaque copie de l'échantillon, le compte rendu sépare au moins cinq constats : note relue, pixels, contenu compressé ou équivalent de conteneur, images auxiliaires, métadonnées étrangères à la note. Un constat non vérifiable est écrit comme tel.
- **SC-003**: Zéro original, zéro sidecar personnel et zéro catalogue externe modifié par la préparation, puis par l'essai. Les copies vivent dans un dossier temporaire.
- **SC-004**: Un format sans preuve reste refusé dans cent pour cent des demandes. Aucune de ces demandes ne crée un fichier latéral.
- **SC-005**: Après une demande explicite sur un format accepté, la personne voit un seul des quatre états, et « vérifiée » exige la relecture conforme.
- **SC-006**: Une interruption, un fichier modifié entre-temps ou une annulation laisse un bilan exact. La restauration, lorsqu'elle a lieu, ne concerne que le fichier nommé.

## Assumptions

- L'inspection du 2026-12-03 et les tâches W01 à W08 de la slice 019 font foi. Cette slice les cite et ne les réécrit pas.
- « Sans note » signifie l'absence d'étoile, jamais la valeur de rejet.
- Les champs de note déjà observés comme concordants suivent `xmp:Rating`. Les autres familles de note, si elles apparaissent, bloquent le fichier dans cette version.
- JPEG est le premier candidat à prouver. PNG, HEIC et DNG ne sont pas promis. DNG, GIF et WebP restent hors du premier essai d'écriture.
- L'échantillon de six fichiers n'est pas la porte du geste JPEG. Le jalon des deux copies est consigné par les essais de l'agent.
- L'amendement exact et la sandbox minimale sont [contracts/amendement.md](contracts/amendement.md). Ils restent une proposition. Aucun sidecar n'est un repli.
- La commande d'ouverture reste `./Scripts/run-app.sh`. L'essai n'ouvre pas l'application sur une bibliothèque.
