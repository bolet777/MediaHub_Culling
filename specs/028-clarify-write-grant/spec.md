# Feature Specification: Activer l'écriture des notes

**Feature Branch**: `028-clarify-write-grant` (répertoire de la spécification ; cette commande n'a pas créé de branche git)

**Created**: 2026-12-05

**Status**: Implemented

**Coordination du 2026-12-05, parcours retenu** : la sélection du dossier à l'ajout de la bibliothèque est l'autorisation macOS. Culling y conserve deux signets : le parcours reste en lecture seule ; un second signet, sans l'option de lecture seule, est une capacité d'écriture. Aucune photo n'est modifiée avant l'activation explicite de la catégorie concernée. Les notes et les décisions (`digiKam:PickLabel`) ont chacune leur préférence. Le bouton « Activer l'écriture » et la commande « Activer l'écriture des notes » restent le choix des notes. Les décisions ont « Enregistrer les décisions dans les photos ? », « Activer l'écriture des décisions » et « Désactiver l'écriture des décisions ». Quand le signet d'écriture s'ouvre, la demande des notes est la modale « Enregistrer les notes dans les photos ? », avec « Activer l'écriture » et « Pas maintenant ». Elle ne rouvre pas le sélecteur. Une bibliothèque qui n'a que le signet de lecture, ou dont le signet d'écriture ne se résout plus après le renouvellement macOS, redemande le dossier une fois, sans boucle. Chaque préférence et le signet restent des faits distincts au redémarrage. Désactiver une catégorie empêche ses écritures pas encore remplacées de démarrer ou de reprendre.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Activer les notes sans redemander le dossier (Priority: P1)

La personne a ajouté une bibliothèque. Le dossier a déjà été désigné. Au premier besoin d'écrire une note dans un fichier compatible, Culling demande seulement si elle veut activer cette fonction.

**Why this priority**: Redemander le dossier alors que macOS a déjà accordé l'accès rend le geste incompréhensible.

**Independent Test**: Ajouter un dossier, poser une note sur un JPEG compatible. La modale nomme la bibliothèque et ne contient pas de sélecteur. « Activer l'écriture » écrit la note et les notes en attente. Une note suivante n'ouvre plus la modale.

**Acceptance Scenarios**:

1. **Given** une bibliothèque dont le signet d'écriture s'ouvre et dont la fonction n'a pas encore été choisie, **When** la personne pose, change ou retire une note qui doit être recopiée, **Then** Culling affiche « Enregistrer les notes dans les photos ? » et le texte : les notes seront enregistrées dans les fichiers compatibles de la bibliothèque nommée, sans modifier les pixels ni les autres métadonnées, et les notes en attente seront aussi écrites.
2. **Given** cette modale, **When** la personne choisit « Activer l'écriture », **Then** le choix est mémorisé pour cette bibliothèque, la note en cours et les notes en attente compatibles sont reprises, et le sélecteur de dossier ne s'ouvre pas.
3. **Given** la fonction activée, **When** la personne change une autre note compatible de la même bibliothèque, **Then** aucune modale et aucun sélecteur n'apparaissent.
4. **Given** l'ajout du dossier, **When** aucune activation n'a eu lieu, **Then** les fichiers de photos sont inchangés.

---

### User Story 2 - Remettre à plus tard, puis décider plus tard (Priority: P1)

« Pas maintenant » garde la note dans Culling et le signet d'écriture. La modale ne revient pas à chaque étoile. Une commande permet d'activer ou de désactiver ensuite.

**Why this priority**: Une demande répétée annule le bénéfice de la modale. La personne doit pouvoir changer d'avis sans perdre les notes déjà écrites.

**Independent Test**: Choisir « Pas maintenant », changer deux autres notes, relancer l'application, puis activer par la commande. Les trois notes locales partent dans les fichiers. Désactiver, changer une note : le fichier déjà écrit conserve son ancienne note, la nouvelle reste dans Culling.

**Acceptance Scenarios**:

1. **Given** la modale, **When** la personne choisit « Pas maintenant » ou appuie sur Échap, **Then** la note reste dans Culling, le fichier est inchangé, le signet d'écriture reste, et les notes suivantes de la session ne rouvrent pas la modale.
2. **Given** ce refus, **When** l'application est relancée, **Then** la préférence reste « non activée » et le signet d'écriture est toujours là. La modale ne revient pas d'elle-même.
3. **Given** la fonction désactivée ou jamais activée, et un signet d'écriture valide, **When** la personne choisit la commande « Activer l'écriture des notes », **Then** les notes en attente compatibles sont reprises, sans sélecteur.
4. **Given** la fonction activée, **When** la personne choisit « Désactiver l'écriture des notes », **Then** les prochaines notes restent dans Culling. Les notes déjà présentes dans les fichiers y restent.

---

### User Story 3 - Ancienne bibliothèque ou accès inutilisable (Priority: P1)

Une bibliothèque ajoutée avant ce parcours n'a que le signet de lecture. Un signet d'écriture périmé est d'abord renouvelé par macOS. S'il ne s'ouvre toujours pas, le dossier est redemandé une fois.

**Why this priority**: Un signet de lecture ne devient pas un signet d'écriture. Un signet seulement périmé ne doit pas être traité comme perdu.

**Independent Test**: Une bibliothèque sans signet d'écriture ouvre le sélecteur une fois. L'annulation ne le rouvre pas à la note suivante. Un signet qui se résout avec le drapeau périmé est réenregistré sans sélecteur.

**Acceptance Scenarios**:

1. **Given** une bibliothèque sans signet d'écriture, **When** une note doit être recopiée, **Then** Culling demande le dossier de cette bibliothèque, une fois. La modale d'activation ne prétend pas que l'accès est déjà obtenu.
2. **Given** ce sélecteur annulé ou un autre dossier désigné, **When** la personne change une autre note, **Then** le sélecteur ne se rouvre pas tout seul. La note reste dans Culling. Le signet de lecture est inchangé.
3. **Given** un signet d'écriture que macOS résout en le signalant périmé, **When** Culling l'utilise, **Then** il enregistre le signet renouvelé et n'ouvre pas le sélecteur.
4. **Given** un signet d'écriture qui ne se résout pas, même en laissant macOS proposer son renouvellement, **When** une note doit être recopiée, **Then** le dossier est demandé une fois. La préférence d'activation, si elle était oui, reste enregistrée à part.

### Edge Cases

- Le nom affiché est celui de la bibliothèque au moment de la demande.
- Un format ou une structure non pris en charge ne déclenche ni la modale ni le sélecteur.
- Un groupe ne produit qu'une demande pour la bibliothèque.
- Désactiver n'efface pas les notes des fichiers et ne retire pas le signet.
- Réajouter le même dossier rafraîchit les signets et conserve la préférence déjà choisie.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: L'ajout d'une bibliothèque enregistre le signet de parcours en lecture seule et, depuis la même URL choisie, un signet d'écriture sans l'option de lecture seule.
- **FR-002**: Tant que la fonction n'est pas activée, aucun fichier de photo n'est modifié.
- **FR-003**: Si le signet d'écriture s'ouvre et que la fonction n'a pas été choisie, la seule demande est la modale « Enregistrer les notes dans les photos ? », avec le nom de la bibliothèque, la phrase sur les pixels et les autres métadonnées, et la reprise des notes en attente.
- **FR-004**: « Activer l'écriture » mémorise l'activation pour cette bibliothèque et reprend les notes en attente compatibles.
- **FR-005**: « Pas maintenant » mémorise l'absence d'activation, conserve les notes locales et le signet, et ne rouvre pas la modale à chaque étoile ni au redémarrage.
- **FR-006**: Une commande accessible active ou désactive la fonction. La désactivation arrête les écritures suivantes et laisse les notes déjà écrites dans les fichiers.
- **FR-007**: La préférence et le signet d'écriture sont relus séparément au redémarrage.
- **FR-008**: Sans signet d'écriture, ou après l'échec de sa résolution puis de son renouvellement macOS, le dossier est demandé une fois, avec un libellé qui dit ce geste. Un refus ou un mauvais dossier ne lance pas de boucle.
- **FR-009**: Un signet seulement périmé est renouvelé par la résolution macOS et réenregistré avant toute nouvelle demande de dossier.
- **FR-010**: Le sélecteur d'ajout ne dit plus que le dossier ne sera jamais modifié. Il dit que les notes pourront être activées ensuite, sans modifier les pixels ni les autres métadonnées.
- **FR-011**: Les protections déjà en vigueur restent : changement externe, formats et structures refusés, messages distincts, restauration quand elle est encore sûre, aucun sidecar.
- **FR-012**: Le signet d'écriture n'autorise pas `digiKam:PickLabel`. Cette écriture attend la préférence des décisions, distincte de celle des notes. Le texte de la modale nomme la bibliothèque et les fichiers compatibles, sans le nom du champ. Ce nom reste dans l'aide détaillée et dans le diagnostic d'une valeur illisible. « Pas maintenant », puis un redémarrage, laissent le fichier inchangé après des étoiles et des décisions. Désactiver les décisions n'empêche pas les notes, et l'inverse. Une désactivation n'efface pas le champ déjà écrit.

### Key Entities

- **Signet de parcours**: lecture seule, utilisé pour afficher les photos.
- **Signet d'écriture**: accès macOS en lecture et écriture au dossier désigné. Indépendant de la préférence.
- **Préférence d'activation**: choix de la bibliothèque, oui ou non. Absente tant que la personne n'a pas répondu.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Après l'ajout, cinq changements de note sans activation laissent les fichiers identiques à l'octet près.
- **SC-002**: Avec un signet d'écriture valide, l'activation n'ouvre aucun sélecteur, et les cinq notes suivantes non plus.
- **SC-003**: « Pas maintenant », puis un redémarrage, puis deux notes : aucun sélecteur, aucun fichier modifié, les notes locales présentes.
- **SC-004**: La commande d'activation reprend les notes en attente. La commande de désactivation laisse le fichier déjà écrit tel quel.
- **SC-005**: Une bibliothèque sans signet d'écriture n'ouvre le sélecteur qu'une fois après un refus.

## Assumptions

- Le droit `com.apple.security.files.user-selected.read-write` est déjà dans l'application. Aucun accès au disque entier n'est demandé.
- Le signet de lecture n'est pas promu. Le signet d'écriture est créé pendant que l'URL du sélecteur d'ajout est encore celle accordée par macOS.
- Les formats recopiés restent ceux déjà pris en charge. La désactivation ne réécrit pas les fichiers pour en retirer les notes.
