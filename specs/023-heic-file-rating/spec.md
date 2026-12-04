# Feature Specification: Écrire la note dans un HEIC

**Feature Branch**: `023-heic-file-rating`

**Created**: 2026-12-04

**Status**: **livrée le 2026-12-04, avec réserves** : la note (`xmp:Rating` de 1 à 5, ou absence) s'écrit dans l'item XMP de l'image principale d'un HEIC dont la structure est prise en charge, par les protections de la 022 ; amendement 2.4.0 appliqué. **Livraison acceptée par l'utilisateur ; checklist manuelle sur copies non rapportée/non exécutée.** Cette acceptation est distincte des 1 472 tests (52 ignorés, 0 échec) et des essais de l'agent sur trois copies temporaires de HEIC réels. Réserves : trois fichiers réels seulement, toutes les classes HEIC ne sont pas promises ; une note Exif (`Rating`, `RatingPercent`) bloque le fichier, elle n'est jamais écrite ; une profondeur au-delà de 8 bits, une structure, des propriétés ou des rattachements hors de ce qui a été vu sont refusés ; HDR : seuls les pixels de l'image principale et la carte de gain décodée sont comparés (ImageIO), le rendu HDR n'est pas validé ; l'analyseur d'écriture et celui des vérifications sont le même ; ni Photos ni digiKam n'ont été essayés. T008 à T011, écrites pour l'ancien parcours expérimental, ne sont pas réalisées et restent non cochées. Historique antérieur à la livraison (jalon synthétique du même jour, aujourd'hui dépassé) : aucune classe acceptée, (état d'alors : non livrée, chantier ouvert). `retrait-remplacement` efface la note sur les synthétiques produits et garde les payloads, y compris deux images distinctes. Les marques de compatibilité changent. `balise-nulle` ne retire pas la note. `xmp-en-place` ne trouve pas de `xpacket`. T008 à T011 restent non exécutées. Compte rendu : [verification.md](verification.md).

**Input**: Écrire les étoiles dans le HEIC lui-même, seulement si le conteneur peut être modifié sans réencoder l'image. La lecture des indicateurs et une conversion SDR ne comptent pas comme cette preuve. Tant que la voie sûre est inconnue, la note reste locale et le format est refusé. Aucun sidecar de repli.

## User Scenarios & Testing

### User Story 1 - Prouver ou refuser sur des fichiers fabriqués (Priority: P1)

Un essai fabrique des HEIC synthétiques, classe par classe. Il tente d'y poser une note, de la remplacer, puis de l'effacer. Deux lecteurs relisent le résultat. Le compte rendu compare les données d'image compressées, pas seulement les pixels décodés. Une classe qui ne passe pas ce compte rendu reste refusée.

**Why this priority**: Aucune preuve actuelle ne dit qu'une réécriture de conteneur HEIC laisse l'image intacte.

**Independent Test**: Fichiers fabriqués dans un dossier temporaire. Aucune copie personnelle. Le compte rendu nomme chaque classe et dit acceptée ou refusée. L'application livrée ne change pas.

**Acceptance Scenarios**:

1. **Given** un HEIC fabriqué d'une classe nommée, **When** l'essai pose 4, puis 2, puis retire l'étoile, **Then** chaque valeur est relue par le lecteur de l'application et par un lecteur indépendant déjà présent, ou la classe est refusée.
2. **Given** le même fichier, **When** les pixels décodés de l'image principale sont identiques, **Then** cela ne suffit pas à accepter la classe.
3. **Given** une classe dont les données compressées, les images auxiliaires ou une métadonnée hors note ne peuvent pas être comparées, **When** l'essai se termine, **Then** la classe est refusée. La note dans Culling resterait locale. Aucun sidecar n'est proposé.

---

### User Story 2 - Répéter seulement une classe déjà prouvée, sur des copies autorisées (Priority: P1)

Si, et seulement si, une classe a passé l'essai fabriqué, la même preuve est refaite sur des copies temporaires que la personne a désignées. Les originaux ne sont pas ouverts.

**Why this priority**: Un fichier fabriqué de 8×8 ne représente pas un HEIC d'appareil.

**Independent Test**: Copies dans un dossier temporaire, puis suppression de ces copies. Le compte rendu dit si la classe fabriquée tient encore sur ces copies. Une classe qui n'a pas passé l'histoire 1 n'entre pas ici.

**Acceptance Scenarios**:

1. **Given** une classe acceptée sur fichier fabriqué, **When** la même opération est faite sur une copie explicitement autorisée, **Then** le contrat de préservation est de nouveau exigé.
2. **Given** une classe refusée à l'histoire 1, **When** des copies existent, **Then** elles ne sont pas écrites pour « voir ».

---

### User Story 3 - Intégrer plus tard, seulement après les deux arrêts (Priority: P2)

La file, l'autorisation mémorisée, la sauvegarde, la reprise et la restauration déjà livrées pour le JPEG ne s'ouvrent au HEIC qu'après les deux comptes rendus. Cette histoire n'est pas le travail de cette préparation.

**Why this priority**: Brancher le geste avant la preuve réécrirait des conteneurs non vérifiés.

**Independent Test**: Aucun. Cette histoire attend une autorisation ultérieure. L'application continue de refuser le HEIC.

**Acceptance Scenarios**:

1. **Given** les deux arrêts non franchis, **When** quelqu'un change les étoiles d'un HEIC dans l'application, **Then** la note reste locale et la ligne dit que le format est refusé.
2. **Given** une classe dont les deux comptes rendus passent, **When** une slice ultérieure est autorisée, **Then** seulement cette classe peut rejoindre la file déjà livrée. Les autres restent refusées.

---

### Edge Cases

- L'encodeur du système ne produit pas une classe : elle reste refusée. Une autre classe ne la remplace pas.
- Une carte de gain ou une image auxiliaire est présente mais son contenu compressé ne se relit pas : la classe est refusée.
- Plusieurs images, ou un HEIF qui n'est pas un HEIC à une image : la relation entre les images doit être nommée et leurs données compressées comparées. Sinon refus.
- Une profondeur annoncée au-delà de 8 bits : la profondeur du conteneur doit être comparée. Un décodage qui affiche 8, 10 ou 16 bits ne prouve pas qu'elle est intacte.
- Mots-clés, personnes, orientation, couleur et toute métadonnée qui n'est pas la note : si l'un d'eux ne peut pas être comparé, le fichier de cette classe est refusé.
- « Sans note » retire l'étoile. L'absence d'intention n'est pas un effacement. La valeur écrite n'est jamais un rejet.
- Un groupe, l'ouverture et l'actualisation n'écrivent pas, y compris le jour où une classe serait intégrée.

## Requirements

### Functional Requirements

- **FR-001**: Aucune classe HEIC n'est prise en charge par cette préparation. HEIC simple, HDR ou carte de gain, profondeur au-delà de 8 bits, et plusieurs images ou HEIF restent refusés tant que leur propre compte rendu ne les accepte pas.
- **FR-002**: L'écriture ne passe pas par une conversion SDR ni par un réencodage de l'image.
- **FR-003**: Les données compressées de l'image primaire et celles des images auxiliaires, y compris une carte de gain, restent octet pour octet. Les pixels décodés identiques ne remplacent pas cette comparaison.
- **FR-004**: La profondeur, l'orientation, la couleur, les relations entre images, les mots-clés, les personnes et les métadonnées qui ne sont pas la note restent. Un élément non comparé interdit d'accepter la classe.
- **FR-005**: Poser 1 à 5, remplacer cette valeur, et l'effacement explicite sont les trois opérations de l'essai. L'effacement retire l'étoile. Il n'écrit pas la valeur de rejet.
- **FR-006**: Chaque résultat est relu par le lecteur de l'application et par un lecteur indépendant déjà installé. Les deux lectures doivent concorder, ou la classe est refusée.
- **FR-007**: Une classe non préservée ou non vérifiée est refusée. La note dans Culling reste locale. Aucun sidecar n'est créé.
- **FR-008**: Le premier travail est l'essai sur fichiers fabriqués. Les copies temporaires viennent ensuite, et seulement pour une classe déjà acceptée. L'intégration dans l'application attend ces deux arrêts et une autorisation ultérieure.
- **FR-009**: La file, l'autorisation mémorisée, la sauvegarde, la reprise et la restauration de la 022 ne sont réutilisées qu'après ces arrêts, et seulement pour une classe acceptée.
- **FR-010**: Aucune dépendance nouvelle n'est téléchargée ni installée. Une dépendance déjà présente est nommée avec sa licence et sa contrainte de sandbox avant d'être retenue. Si aucune voie sûre n'est trouvée, le compte rendu dit que la voie est inconnue.

### Key Entities

- **Classe**: HEIC simple, HDR ou carte de gain, profondeur au-delà de 8 bits, plusieurs images ou HEIF. Chaque classe a son propre compte rendu.
- **Inventaire de conteneur**: ce qui est relevé avant l'écriture et comparé après. Il porte les données compressées, pas un bitmap décodé.
- **Note écrite**: 1 à 5, ou l'absence d'étoile pour l'effacement explicite. Distincte de la note locale.

## Success Criteria

- **SC-001**: Le compte rendu de l'essai fabriqué existe et donne, pour chaque classe, acceptée ou refusée, avec la comparaison qui a manqué le cas échéant.
- **SC-002**: Aucune classe n'est déclarée prise en charge seulement parce que des pixels décodés se ressemblent, ou parce qu'une conversion SDR a produit des indicateurs.
- **SC-003**: L'application livrée, la constitution et les droits de sandbox sont inchangés à la fin de cette préparation et à la fin du premier arrêt.
- **SC-004**: Aucun original, aucun catalogue personnel, aucun catalogue digiKam et aucune base Facet n'est ouvert pour cet essai.

## Assumptions

- La constitution, version 2.3.0, autorise seulement un JPEG dont la structure est prise en charge. Un amendement ultérieur serait nécessaire avant d'intégrer une classe HEIC. Cette préparation ne l'écrit pas.
- Le lecteur indépendant déjà disponible est ExifTool 13.36, déjà installé. Il n'est pas mis à jour. Il n'entre pas dans l'application livrée.
- La voie d'écriture qui préserverait les données compressées est inconnue au 2026-12-04. Le document ne choisit pas un outil pour combler ce vide.
- La commande d'ouverture reste `./Scripts/run-app.sh`. Cette préparation ne lance pas l'application.
