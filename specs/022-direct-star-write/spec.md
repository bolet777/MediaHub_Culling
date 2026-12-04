# Feature Specification: Écrire la note en changeant les étoiles

**Feature Branch**: `022-direct-star-write`

**Created**: 2026-12-04

**Status**: Close le 2026-12-04, avec les réserves de [verification.md](verification.md). Validation manuelle du même jour, distincte des tests : les cinq contrôles passent. **1 434 tests** (43 ignorés), 0 échec. JPEG pris en charge seulement. HEIC et PNG restent locaux. Pas de validation de restauration suspendue, de HDR, d'image auxiliaire, ni d'original.

**Input**: Après une autorisation du dossier donnée une fois, changer les étoiles d'une photo JPEG prise en charge écrit cette note dans le fichier, sans confirmation à chaque photo. Les changements rapides, les échecs et l'annulation restent compréhensibles. HEIC, PNG et les autres formats restent une note locale, dite comme telle.

## User Scenarios & Testing

### User Story 1 - Changer les étoiles écrit le fichier (Priority: P1)

La personne a déjà autorisé l'écriture dans le dossier. Elle pose 4, puis 2, puis 4 sur une photo. Chaque valeur qui reste est celle du fichier, sans un second bouton et sans une question par photo. La première autorisation macOS du dossier a déjà eu lieu. Un ancien parcours en lecture seule ne devient pas une autorisation.

**Why this priority**: C'est le fonctionnement demandé après la 021. Le bouton séparé a prouvé l'écriture. Il ne doit plus être répété à chaque photo.

**Independent Test**: Sur un JPEG synthétique d'un dossier temporaire déjà autorisé, 4 puis 2 puis 4 se relisent dans le fichier. Aucune fenêtre de confirmation n'apparaît entre les trois gestes. Si le dossier n'a pas encore d'autorisation d'écriture, le panneau accepté pour ce même dossier écrit l'intention qui vient d'être posée. Annuler, ou choisir un autre dossier, n'écrit rien : la note locale reste.

**Acceptance Scenarios**:

1. **Given** un dossier déjà autorisé en écriture et un JPEG pris en charge, **When** la personne pose 4 étoiles, **Then** le fichier finit par porter 4, et la ligne nomme cette valeur écrite.
2. **Given** cette photo, **When** elle pose ensuite 2 puis 4, **Then** le fichier finit par porter 4. Les valeurs intermédiaires ne restent pas si une plus récente les a remplacées avant l'écriture.
3. **Given** un dossier seulement parcouru en lecture, **When** elle pose une étoile et accepte le panneau pour ce même dossier, **Then** cette intention figée est écrite et l'autorisation est mémorisée. **When** elle annule ou choisit un autre dossier, **Then** rien n'est écrit, la note locale reste, et le signet de lecture est inchangé.

---

### User Story 2 - La photo visée ne change pas en cours de route (Priority: P1)

La personne note une photo, puis elle en sélectionne une autre tout de suite. L'écriture concerne la première photo, pas celle qui est maintenant sélectionnée.

**Why this priority**: Une file lente ne doit pas écrire la note sur la mauvaise photo.

**Independent Test**: Deux JPEG. Noter le premier, sélectionner le second avant la fin. Le premier reçoit la note. Le second reste inchangé.

**Acceptance Scenarios**:

1. **Given** deux photos, **When** la note du premier est demandée et la sélection passe au second, **Then** seul le premier fichier est modifié.
2. **Given** plusieurs changements sur la même photo avant que l'écriture commence, **When** la file s'exécute, **Then** la dernière intention de cette photo est celle qui est écrite.

---

### User Story 3 - Un échec se voit, la note locale reste (Priority: P1)

Le fichier a changé ailleurs, le format n'est pas pris en charge, ou l'écriture est interrompue. La personne voit l'échec sur cette photo. Sa note dans Culling n'est pas annulée par l'échec.

**Why this priority**: Perdre la note locale parce que le fichier a refusé l'écriture rendrait le geste inutilisable.

**Independent Test**: Un JPEG modifié dehors, et un PNG. Le JPEG en conflit garde sa note locale et dit l'échec. Le PNG garde sa note locale et dit que le format reste local.

**Acceptance Scenarios**:

1. **Given** un JPEG dont les octets ont changé depuis la préparation, **When** l'écriture échoue, **Then** la note locale est toujours là, le fichier extérieur n'est pas écrasé, et la ligne nomme l'échec.
2. **Given** un HEIC ou un PNG, **When** la personne le note, **Then** la note reste locale. La ligne dit que ce format n'est pas écrit. Aucune promesse d'écriture future n'est affichée.
3. **Given** une écriture vérifiée, **When** la personne annule, **Then** le fichier revient aux octets d'avant cette écriture si ce sont encore ceux qui ont été écrits. Une modification externe n'est pas écrasée. Une intention encore en attente, pas commencée, est retirée de la file sans toucher au fichier.

---

### Edge Cases

- Plusieurs changements très rapides sur la même photo : une seule écriture finale, la dernière intention.
- Changement sur une autre photo pendant qu'une écriture est en cours : les deux se suivent, chacune sur sa photo.
- Sélection groupée : noter le groupe ne lance pas une écriture de fichier. Le geste reste une photo à la fois.
- « Reprendre la note du fichier » et « Sans note » : l'absence d'intention n'écrit pas. L'effacement explicite, sur un JPEG pris en charge et un dossier autorisé, est une intention d'écriture comme une valeur.
- Un groupe, la reprise groupée et l'annulation de ce groupe retirent les écritures individuelles qui n'ont pas encore remplacé les octets. Le groupe lui-même n'est pas écrit. Un remplacement d'octets déjà fait n'est pas défait par cet abandon : seule la restauration explicite remet la sauvegarde, et seulement si le fichier est encore celui qui a été écrit.
- Relance de l'application : l'autorisation mémorisée du dossier sert encore. Une écriture interrompue reprend selon les règles déjà livrées, sans en commencer une nouvelle toute seule au lancement.
- Découverte et indexation continuent de ne pas prendre le remplacement pour une nouvelle photo.

## Requirements

### Functional Requirements

- **FR-001**: Une fois le dossier autorisé en écriture, poser, modifier ou effacer la note d'une seule photo JPEG prise en charge écrit cette intention dans le fichier, sans confirmation par photo.
- **FR-002**: La première autorisation du dossier reste nécessaire. Elle est mémorisée. Si le panneau ouvert par le changement d'étoile est accepté pour le dossier de cette photo, l'intention figée de ce geste est écrite. Annuler, ou choisir un autre dossier, laisse la note locale et n'écrit rien. Un signet de lecture déjà enregistré n'est pas promu.
- **FR-003**: Les écritures se suivent une par une. Deux remplacements du même fichier ne se croisent pas, ni avec la découverte ni avec l'indexation.
- **FR-004**: La photo visée est celle du geste, pas la photo sélectionnée au moment où l'écriture atteint le fichier. L'identité légère du fichier au geste (identifiant, dossier, chemin, état, taille et date) est revérifiée avant le remplacement. Un fichier différent n'est pas écrit.
- **FR-005**: Pour une même photo, la dernière intention qui n'a pas encore remplacé les octets remplace la précédente. Une écriture dont le remplacement a commencé va au bout. Si l'intention a changé entre-temps, l'écriture suivante porte la dernière, sur le fichier que l'écriture précédente vient de produire. Un abandon ou un geste de groupe retire l'écriture qui n'a pas encore remplacé les octets.
- **FR-006**: Un échec est enregistré sur cette photo, y compris un accès ou une lecture impossible avant le remplacement. La note locale n'est pas retirée. Une autre photo n'efface pas cet échec. Aucun nouvel essai ne part tout seul.
- **FR-007**: L'annulation retire une intention qui n'a pas encore remplacé les octets, ou restaure la sauvegarde de la dernière écriture vérifiée si le fichier est encore celui qui a été écrit. Un groupe et l'annulation de ce groupe font de même pour les photos concernées, sans écrire ces fichiers. Un remplacement déjà effectué n'est pas défait par l'abandon de l'intention.
- **FR-008**: HEIC, PNG, DNG, GIF, WebP et un JPEG hors structure prise en charge restent une note locale. La ligne le dit. Aucune écriture n'est tentée pour eux dans cette slice.
- **FR-009**: Une sélection de plusieurs photos, le filtre, l'actualisation et le lancement n'écrivent pas le dossier.
- **FR-010**: La ligne continue de distinguer la valeur écrite, une valeur locale différente, l'absence d'intention et l'effacement. Elle ne déclare pas le fichier vérifié seulement parce que la note locale est égale à une lecture.

### Key Entities

- **Intention locale**: 1 à 5, effacement explicite, ou absence. L'absence n'est pas un effacement.
- **Demande d'écriture**: photo figée, intention, instant. Plusieurs demandes de la même photo se réduisent à la dernière tant que le remplacement n'a pas commencé.
- **Autorisation du dossier**: le droit d'écriture déjà distinct du parcours en lecture, mémorisé pour ce dossier.

## Success Criteria

- **SC-001**: Sur un JPEG d'essai dans un dossier déjà autorisé, trois changements d'étoiles successifs laissent dans le fichier la dernière valeur, et la personne n'a confirmé le dossier qu'une fois.
- **SC-002**: Changer de photo pendant l'écriture ne modifie pas la seconde photo.
- **SC-003**: Un conflit ou un format refusé laisse la note locale en place et le dit sur la photo concernée.
- **SC-004**: HEIC et PNG notés pendant l'essai ne sont pas modifiés.

## Assumptions

- Le mécanisme de la 021 (JPEG à un seul scan, sauvegarde, vérification, restauration, même identifiant) est réutilisé. Cette slice change le moment du geste, pas la preuve de préservation.
- Un seul SOS ne valide toujours pas le HDR ni les images auxiliaires.
- La commande d'ouverture reste `./Scripts/run-app.sh`.
