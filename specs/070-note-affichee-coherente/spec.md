# Feature Specification: Une note affichée cohérente

**Feature Branch**: `070-note-affichee-coherente` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: l'auteur observe des étoiles « erratiques ». Trois causes relevées dans le code :

1. **Couple JPEG + DNG.** La vignette d'un couple montre la note du JPEG (identité de l'entrée). L'inspecteur traite le couple comme un groupe de deux fichiers et résume les deux notes : si elles diffèrent, ses étoiles sont vides avec « Notes variées », alors que la vignette montre des étoiles.
2. **Note publiée en cinq morceaux.** Note locale, effacements, note lue dans le fichier, accord et état d'écriture arrivent par cinq observations séparées du catalogue. Une fin d'écriture, enregistrée en une transaction, est publiée en plusieurs temps : l'inspecteur peut voir « écrite » avec l'ancienne lecture du fichier, donc « Notes différentes ».
3. **Écriture en cours.** Pendant l'écriture que Culling vient de lancer, la ligne d'état place « Notes différentes » avant « Écriture en cours » : la note locale diffère du fichier précisément parce que l'écriture n'est pas finie.

**Décision de l'auteur (2026-12-15)** : pour un couple, **la note du JPEG partout** ; la différence avec le DNG est dite en texte dans l'inspecteur.

**Références** : slices [039](../039-couples-dng-jpeg/spec.md) (couples), [040](../040-inspecteur-droit-simplifie/spec.md) (inspecteur), [062](../062-extraire-ecritures-note/verification.md) (états transitoires observés) ; [constitution](../../.specify/memory/constitution.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Un couple montre la note de sa vignette (Priority: P1)

Un couple dont le JPEG porte 2 ★ et le DNG aucune note montre 2 ★ dans la vignette et dans l'inspecteur. L'inspecteur dit en plus que le DNG a une autre note. Poser une note sur le couple l'applique aux deux fichiers, comme aujourd'hui.

**Why this priority**: c'est le bug signalé (« étoiles vides » sur un couple).

**Independent Test**: état du panneau de groupe d'un couple seul, construit à partir des notes affichées des deux membres.

**Acceptance Scenarios**:

1. **Given** un couple JPEG 2 ★, DNG sans note, sélectionné seul, **When** l'inspecteur s'affiche, **Then** 2 ★ sont actives, aucune phrase « Notes variées », et une ligne dit « Notes différentes : JPEG 2 étoiles · DNG sans note ».
2. **Given** le même couple, **When** on clique 2 ★ dans l'inspecteur ou la vignette, **Then** la note est retirée des deux fichiers (même règle que la vignette).
3. **Given** un couple aux notes égales, **When** il est affiché, **Then** aucune ligne de différence.
4. **Given** plusieurs entrées sélectionnées, **When** l'inspecteur s'affiche, **Then** la règle de groupe actuelle (« Notes variées ») est inchangée.

---

### User Story 2 - Une fin d'écriture apparaît d'un seul coup (Priority: P1)

Note locale, effacements, lecture du fichier, accord et état d'écriture sont publiés ensemble, tels que le catalogue les contient à un instant donné.

**Why this priority**: c'est la source des passages « Notes différentes » ou « En conflit » observés juste après une écriture réussie.

**Independent Test**: observation unique du catalogue ; après une écriture vérifiée, chaque instantané reçu est cohérent (état `verified` ⇒ lecture du fichier égale à la note écrite).

**Acceptance Scenarios**:

1. **Given** une écriture vérifiée enregistrée, **When** l'application reçoit la mise à jour, **Then** l'état d'écriture et la nouvelle lecture du fichier arrivent dans la même publication.
2. **Given** un changement de bibliothèque, **When** l'observation est remplacée, **Then** aucune valeur de l'ancienne bibliothèque n'est publiée.

---

### User Story 3 - Pendant l'écriture, la ligne dit qu'on écrit (Priority: P2)

Tant qu'une écriture lancée par Culling pour cette photo est en attente ou en cours, la ligne d'état dit « En attente d'écriture » ou « Écriture en cours », pas « Notes différentes » ni « En conflit ». Les actions « Garder ma note / Prendre la note du fichier » ne sont pas proposées pendant ce temps. Après l'écriture, la règle actuelle reprend (écrite, échec, différence réelle).

**Why this priority**: état transitoire visible à chaque note posée.

**Independent Test**: présentation compacte avec écriture en cours et différence ; modèle avec écriture retenue avant remplacement.

**Acceptance Scenarios**:

1. **Given** une note 4 posée sur un JPEG noté 2 dans le fichier, écriture active, **When** l'écriture est retenue avant remplacement, **Then** la ligne d'état est « Écriture en cours » ou « En attente d'écriture ».
2. **Given** l'écriture relâchée et réussie, **When** l'état se stabilise, **Then** « Écrite dans le fichier ».
3. **Given** l'écriture des notes désactivée, **When** une note différente du fichier est posée, **Then** « Notes différentes » s'affiche comme aujourd'hui.
4. **Given** un état à vérifier (note de fichier contradictoire, illisible…), **When** une écriture est active, **Then** l'état à vérifier reste prioritaire.

### Edge Cases

- Couple dont le JPEG est « à vérifier » : l'inspecteur montre « Vérifier », sans étoile active, et la différence avec le DNG si elle existe.
- Couple dont le DNG seul a une note : aucune étoile active (comme la vignette), ligne de différence.
- Filtre de note : il reste fichier par fichier (039, SC-005). Un couple dont un seul fichier passe devient une entrée simple, dont la vignette montre déjà la note de ce fichier.
- Enregistrement `pending` seul (note retenue sans écriture en cours : écriture désactivée, dossier non accordé) : ce n'est **pas** une écriture active ; conflit et différence restent prioritaires, comme avant.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Pour un couple sélectionné seul, les étoiles de l'inspecteur DOIVENT être la note affichée de l'identité de l'entrée (le JPEG), comme la vignette.
- **FR-002** : Si la note affichée du DNG diffère, l'inspecteur DOIT le dire en texte (JPEG et DNG nommés), sans état « mixte ».
- **FR-003** : Une note posée sur un couple DOIT toujours s'appliquer aux deux membres (039, FR-009) ; écriture et bilans inchangés (039, FR-027).
- **FR-004** : La sélection de plusieurs entrées DOIT garder la règle de groupe actuelle.
- **FR-005** : Note locale, effacements, lecture du fichier, accord et état d'écriture DOIVENT être lus dans une seule observation du catalogue et appliqués ensemble.
- **FR-006** : Une écriture active pour la photo (en file ou en cours dans la session) DOIT passer avant « Notes différentes » et « En conflit » dans la ligne d'état ; un état à vérifier reste prioritaire.
- **FR-007** : Pendant une écriture active, les actions de résolution ne DOIVENT pas être proposées.
- **FR-008** : Aucun changement d'écriture de fichier, de format, de règle d'accord ni de filtre.
- **FR-009** : Textes nouveaux en français et en anglais via le catalogue ; aucun littéral dans le code.

### Key Entities

- **NoteSourcesSnapshot** (Core) : notes locales, effacements, lectures de fichier, accords, états d'écriture d'une bibliothèque, lus dans une même transaction.
- **Note d'un couple** : note affichée de l'identité + différence éventuelle du DNG.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Couple JPEG 2 ★ / DNG sans note : inspecteur 2 ★, pas « mixte », ligne de différence (test d'état).
- **SC-002** : Après une écriture vérifiée, 100 % des instantanés publiés sont cohérents (test d'observation).
- **SC-003** : Écriture retenue avant remplacement : la ligne d'état n'est jamais « Notes différentes » (test de modèle).
- **SC-004** : Suites existantes de note, couple, inspecteur et écriture vertes ; seuls les tests qui figent l'ancien comportement visé sont mis à jour, et listés.
- **SC-005** : Passe complète verte ; contrôle manuel réussi.

## Assumptions

- L'identité d'une entrée couple est son JPEG (`CapturePair`, 039).
- La relecture au retour dans l'application (photos affichées seulement) n'est pas changée ici.
