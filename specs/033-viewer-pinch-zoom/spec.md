# Feature Specification: Zoom par pincement dans la vue agrandie

**Feature Branch**: `033-viewer-pinch-zoom` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-06

**Status**: **close le 2026-12-06** : tests automatisés verts ; validation manuelle de l'utilisateur le même jour ([verification.md](verification.md)). Réserve : Magic Mouse non essayée ; exactitude Retina non mesurée à la main.

**Input**: Dans la vue de consultation d’une photo (vue agrandie, slice 009), permettre un zoom et un dézoom **continus** et fluides au trackpad par pincement à deux doigts, en conservant le point observé et en respectant les limites et raccourcis existants. Prévoir une voie distincte pour souris / Magic Mouse (sans supposer un pincement matériel). La grille de vignettes ne change pas.

**Périmètre** : vue agrandie d’**une** photo ouverte depuis la grille (`Espace`, double-clic, etc.). **Hors périmètre** : taille des vignettes de la grille, comparaison côte à côte (slice 010), zoom au-delà de **100 %**, recadrage, nouveaux raccourcis « + / − », persistance du niveau de zoom entre sessions, modification des métadonnées ou des décisions par le geste de zoom.

**Lien** : étend la slice [009-photo-viewer](../009-photo-viewer/spec.md), qui avait exclu le « zoom libre » ; cette slice ajoute un zoom **continu borné** entre le niveau **ajusté** et **100 %**.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Pincer pour zoomer au trackpad (Priority: P1)

Une personne examine une photo en vue agrandie sur un Mac avec trackpad intégré ou Magic Trackpad. Elle écarte ou rapproche deux doigts sur la photo : l’image grossit ou rétrécit **en continu**, de façon fluide, en restant centrée autant que possible sur le point situé sous les doigts (pas de saut visible du contenu).

**Why this priority** : c’est le geste demandé et le plus naturel sur le matériel cible.

**Independent Test** : ouvrir une photo plus grande que la fenêtre en vue agrandie ; pincer pour dépasser le niveau ajusté sans atteindre 100 % ; vérifier que le pourcentage affiché évolue et qu’un repère visuel sous les doigts reste stable.

**Acceptance Scenarios**:

1. **Given** une photo affichable en vue agrandie, niveau ajusté, **When** la personne pince vers l’extérieur sur la zone photo, **Then** le zoom augmente progressivement jusqu’à la limite **100 %** (un pixel d’image = un pixel physique lorsque la pleine résolution est disponible).
2. **Given** un zoom intermédiaire ou à 100 %, **When** la personne pince vers l’intérieur, **Then** le zoom diminue progressivement jusqu’au niveau **ajusté** (jamais en dessous : l’image ne devient pas plus petite que le mode ajusté actuel).
3. **Given** un pincement en cours, **When** les doigts se déplacent pendant le geste, **Then** le point de l’image initialement sous le centre du pincement reste visuellement fixe sous ce point, dans la mesure permise par les bords et la fenêtre.
4. **Given** une photo déjà entièrement visible à l’échelle ajustée (ajusté = 100 %), **When** la personne pince vers l’extérieur, **Then** le zoom ne dépasse pas 100 % et le message ou comportement existant pour « déjà à 100 % » reste cohérent avec la touche Z.

---

### User Story 2 - Souris et Magic Mouse sans pincement (Priority: P1)

Une personne utilise une souris classique ou une Magic Mouse (qui envoie en pratique du défilement, pas un geste de magnification système sur la zone photo). Elle peut quand même zoomer et dézoomer dans la vue agrandie avec **⌘ + molette ou ⌘ + défilement vertical**, avec la même conservation du point sous le curseur que le pincement.

**Why this priority** : sans cette voie, une partie des utilisateurs macOS n’aurait aucun zoom continu ; il ne faut pas confondre ce geste avec le défilement habituel qui déplace l’image.

**Independent Test** : maintenir ⌘, défiler sur la photo : zoom ; défiler dans l’autre sens : dézoom ; relâcher ⌘ et défiler : seul le déplacement change (comportement actuel de la slice 009).

**Acceptance Scenarios**:

1. **Given** la vue agrandie à 100 % avec image déplaçable, **When** la personne fait défiler **sans** ⌘, **Then** l’image se déplace comme aujourd’hui (pan), sans changement de zoom.
2. **Given** la même vue, **When** la personne maintient ⌘ et fait défiler verticalement sur la zone photo, **Then** le zoom change progressivement entre ajusté et 100 %, centré sur la position du curseur lorsque c’est possible.
3. **Given** une Magic Mouse ou une souris à molette, **When** aucun geste de pincement n’est envoyé par le système, **Then** le zoom continu reste accessible via ⌘ + défilement (pas d’obligation d’avoir un trackpad).

---

### User Story 3 - Cohabitation avec navigation, clavier et limites (Priority: P2)

Les raccourcis et gestes déjà livrés pour la vue agrandie restent utilisables : Z, double-clic, flèches pour changer de photo, Maj + flèches pour déplacer à 100 %, décisions, étoiles, Espace / Échap pour fermer, etc. Les photos illisibles, indisponibles ou sans pleine résolution gardent les mêmes refus qu’aujourd’hui.

**Why this priority** : éviter les régressions et les conflits (défilement qui change de photo, zoom qui avance dans la liste, etc.).

**Independent Test** : enchaîner pincement, Z, navigation ← →, changement de photo ; vérifier les textes d’indication de zoom et les refus sur fichier illisible.

**Acceptance Scenarios**:

1. **Given** une photo affichable, **When** la personne appuie sur Z, **Then** le basculement ajusté ↔ 100 % fonctionne comme en slice 009 (y compris double-clic avec point visé).
2. **Given** une photo affichable, **When** la personne utilise ← ou → sans modificateur bloquant, **Then** la photo précédente ou suivante s’ouvre en mode **ajusté** ; le zoom par pincement de la photo précédente n’est pas conservé (règle 009).
3. **Given** une photo illisible, indisponible ou sans pleine résolution affichable, **When** la personne pince ou utilise ⌘ + défilement, **Then** le zoom continu n’agit pas (comme Z inactif aujourd’hui) et l’indication existante reste compréhensible.
4. **Given** une demande de 100 % refusée (taille, budget mémoire partagé), **When** la personne tente d’atteindre 100 % par pincement ou ⌘ + défilement, **Then** le même plafond et les mêmes messages que pour Z / double-clic s’appliquent ; l’image ne se bloque pas.

---

### Edge Cases

- Fenêtre redimensionnée pendant un zoom : le niveau relatif reste cohérent ; le point visé est réappliqué sans saut brutal lorsque la géométrie est recalculée.
- Photo en chargement (ajusté ou pleine résolution) : le pincement n’affiche pas une autre photo ; le geste est ignoré ou borné jusqu’à ce qu’une image exploitable soit affichée.
- Pincement ou ⌘ + défilement alors qu’un champ texte, une feuille ou un panneau modal a le focus : les gardes de raccourcis existantes s’appliquent ; le zoom ne prend pas le pas sur une saisie.
- Plusieurs écrans ou facteur d’échelle non entier : le zoom respecte la définition 009 (pixels physiques / pixels d’image) ; l’exactitude Retina en main reste une limite ouverte comme en 009.
- Trackpad : défilement à deux doigts sans ⌘ continue de **déplacer** l’image lorsque le déplacement est autorisé (100 % ou zoom intermédiaire plus grand que la zone), sans changer le facteur de zoom.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : En vue agrandie, sur une photo **affichable** (états équivalents à ceux où le zoom 009 est actif), le système **DOIT** accepter un geste de **magnification trackpad** (pincement) pour modifier le facteur de zoom de façon **continue** entre le niveau **ajusté** actuel et **100 %**, inclusivement.
- **FR-002** : Pendant un zoom continu, le système **DOIT** ajuster le déplacement de l’image pour que le point de l’image situé sous l’ancre du geste (centre du pincement ou position du curseur pour ⌘ + défilement) reste sous cette ancre, sous réserve des **bornes** de déplacement existantes.
- **FR-003** : Le système **NE DOIT PAS** proposer un zoom **supérieur** à 100 % ni **inférieur** au niveau ajusté de la photo dans la zone actuelle.
- **FR-004** : Le défilement **sans** touche ⌘ sur la zone photo **DOIT** conserver le comportement actuel de **déplacement** lorsque le déplacement est permis ; il **NE DOIT PAS** modifier le facteur de zoom.
- **FR-005** : Avec la touche **⌘** enfoncée, le défilement vertical (molette ou trackpad) sur la zone photo **DOIT** modifier le facteur de zoom comme le pincement, avec ancrage sur la position du curseur lorsque c’est possible.
- **FR-006** : L’indication de zoom dans la barre de la vue agrandie **DOIT** refléter les niveaux intermédiaires (pourcentage réel selon les règles d’affichage de la slice 009 : jamais « 100 % » tant que le facteur n’est pas exactement 1 avec l’image adéquate).
- **FR-007** : Les commandes **Z**, **double-clic**, **Maj + flèches**, navigation **← / →**, décisions et fermeture **DOIVENT** rester disponibles et cohérentes avec la slice 009 ; le passage à une autre photo **DOIT** rouvrir en **ajusté** sans conserver le zoom par pincement.
- **FR-008** : Pour les photos **illisibles**, **indisponibles**, **disparues** ou sans pleine résolution utilisable, le zoom continu **NE DOIT PAS** s’appliquer ; les textes et refus alignés sur Z restent en vigueur.
- **FR-009** : Atteindre ou quitter la pleine résolution (100 %) par pincement ou ⌘ + défilement **DOIT** respecter les mêmes règles de chargement, de refus (taille, budget) et de messages que le passage à 100 % par Z ou double-clic.
- **FR-010** : La grille de vignettes et ses tailles **NE DOIVENT PAS** changer ; seule la vue agrandie est concernée.

### Key Entities

- **Niveau ajusté** : plus grand facteur de zoom tel que l’image tient dans la zone sans être agrandie au-delà de sa taille logique pour ce mode (comme slice 009).
- **Niveau 100 %** : un pixel d’image correspond à un pixel physique, image décodée sans réduction lorsque c’est possible.
- **Zoom affiché** : facteur continu entre ajusté et 100 %, avec point visé et origine bornée.
- **Ancre de geste** : point en coordonnées de la zone (pincement ou curseur) pour le calcul de conservation du point observé.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Sur un Mac avec trackpad, une personne peut passer du niveau ajusté à un niveau intermédiaire puis à 100 % **uniquement** par pincement, sans utiliser Z, en moins de **5 secondes**, sans saut visible du sujet centré sous les doigts.
- **SC-002** : Avec souris ou Magic Mouse, la même progression est réalisable par **⌘ + défilement**, et un défilement **sans** ⌘ ne change pas le facteur de zoom (contrôle A/B en une session).
- **SC-003** : Les tests automatisés de géométrie et de contrôleur couvrant la conservation du point visé, les bornes min/max et la cohabitation avec Z / navigation **passent** ; les tests existants de la slice 009 **restent verts** sauf adaptation documentée d’une règle volontairement étendue.
- **SC-004** : La checklist manuelle de [quickstart.md](quickstart.md) est exécutée sur le matériel disponible ; chaque item est **réussi** ou **explicitement marqué non exécutable** (matériel absent), avec réserves consignées dans `verification.md` à la clôture.

## Assumptions

- Le zoom continu reste **borné** entre ajusté et 100 % ; il ne remplace pas la feuille de route « zoom synchronisé » de la comparaison (slice 010), reportée pour une slice ultérieure.
- Entre ajusté et la disponibilité de la pleine résolution, l’affichage peut s’appuyer sur la meilleure image déjà décodée (comme aujourd’hui pour l’ajusté), avec un rééchantillonnage à l’affichage ; la qualité à 100 % reste celle de la slice 009.
- Les événements système de **magnification** (`magnify`) couvrent le pincement trackpad sur macOS 14+ ; la Magic Mouse n’émet en général **pas** ces événements sur la vue photo — d’où **FR-005**.
- Aucune préférence utilisateur nouvelle : sensibilité du pincement alignée sur les conventions macOS des applications de photos, ajustable seulement si un défaut manifeste apparaît en essai.