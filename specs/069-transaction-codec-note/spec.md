# Feature Specification: Séparer transaction fichier et codec JPEG/XMP

**Feature Branch**: `069-transaction-codec-note` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: `RatingFileWrite.swift` (1 219 lignes) enchaîne la transaction prudente d'écriture de note (empreinte, sauvegarde, journal, remplacement, relecture, constat, restauration) et contient aussi le parseur JPEG/Exif, le mini-parseur et éditeur XMP, la reconstruction JPEG et la vérification de préservation. Séparer ces responsabilités derrière la même façade publique. Aucun format admis de plus, aucun changement de champs, de conversions ni de diagnostic. Automatiser les contrôles B et C de la slice 062.

**Références** : [audit de complexité](../../docs/06-audit-complexite-et-slices.md), F6 et slice 069 ; slice [062](../062-extraire-ecritures-note/verification.md) (contrôles B et C simulés) ; [constitution](../../.specify/memory/constitution.md), principe III.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une note écrite exactement comme avant (Priority: P1)

Poser, remplacer ou retirer une note dans un JPEG, un HEIC, un PNG ou un TIFF donne les mêmes octets qu'avant. Les refus (format fermé, structure non comprise, changement externe, accès) gardent la même raison et le même diagnostic.

**Why this priority**: l'écriture touche les originaux de l'utilisateur ; tout écart d'un octet est une régression du principe III.

**Independent Test**: toute la famille d'écriture de note et de protection passe sans modification.

**Acceptance Scenarios**:

1. **Given** un JPEG sans XMP, **When** on écrit 4 étoiles, **Then** le résultat est identique octet pour octet à celui d'avant le découpage.
2. **Given** un fichier modifié depuis l'empreinte, **When** on écrit, **Then** refus `externalChange`, aucune sauvegarde, fichier intact.
3. **Given** une interruption après remplacement, **When** les octets sont encore les nôtres, **Then** la sauvegarde est remise ; sinon le fichier externe est gardé.

---

### User Story 2 - Une transaction lisible séparément des formats (Priority: P1)

La transaction de remplacement vit dans une unité qui ne connaît ni la syntaxe XMP ni les segments JPEG ; le codec JPEG/XMP ne connaît ni sauvegarde, ni journal, ni remplacement ; la vérification de préservation est une unité à part.

**Why this priority**: c'est le bénéfice demandé par l'audit (F6) ; relire la transaction critique ne doit plus imposer 800 lignes de parseur.

**Independent Test**: inventaire public identique ; la transaction est testée directement sur des octets quelconques, sans codec ni `AppModel`.

**Acceptance Scenarios**:

1. **Given** le module `CullingMedia`, **When** on liste les déclarations publiques d'écriture de note, **Then** la liste est identique.
2. **Given** l'unité de transaction, **When** on cherche une référence à XMP, aux segments JPEG ou au codec, **Then** il n'y en a aucune.
3. **Given** l'unité de codec, **When** on cherche une référence à `FileManager`, à la sauvegarde ou au remplacement, **Then** il n'y en a aucune.

---

### User Story 3 - Contrôles de 062 et symétrie TIFF automatisés (Priority: P2)

Les contrôles B (désactivation des notes pendant une écriture retenue avant remplacement) et C (fichier modifié ailleurs pendant cette attente) sont des tests automatisés. Les sorties refus/restauration de la transaction sont caractérisées pour TIFF comme pour JPEG et HEIC.

**Why this priority**: 062 les a seulement simulés par une sonde hors dépôt.

**Independent Test**: nouveaux tests verts ; une mutation de la garde de changement externe les fait échouer (copie jetable).

**Acceptance Scenarios**:

1. **Given** une note retenue avant remplacement, **When** les notes sont désactivées puis l'écriture relâchée, **Then** le fichier est intact et la note locale reste en attente.
2. **Given** une note 4 retenue avant remplacement, **When** le fichier est modifié ailleurs puis l'écriture relâchée, **Then** le fichier externe est gardé, l'état est `failed` / `externalChange`, la note locale 4 n'est pas présentée comme écrite.
3. **Given** un TIFF, **When** chaque injection de la transaction est jouée, **Then** les sorties sont celles du JPEG.

### Edge Cases

- Sauvegarde demandée dans le dossier de la photo : refus `access` avant toute écriture.
- Journal qui échoue : sauvegarde retirée, refus `access`, fichier intact.
- Fichier disparu avant relecture : `unreadable`, sauvegarde non réécrite.
- Constat de préservation négatif : restauration seulement si les octets écrits sont encore présents.
- `JPEGStandardPacket` (mots-clés) et les writers TIFF/PNG utilisent des fonctions XMP partagées : comportement inchangé.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Les octets produits, les raisons d'échec, les diagnostics et les constats NE DOIVENT PAS changer, pour tous les formats.
- **FR-002** : La surface publique de `RatingFileWrite` et de ses types DOIT rester identique.
- **FR-003** : La transaction (sauvegarde hors du dossier de la photo, journal, injections d'essai, relectures, remplacement par temporaire voisin, restauration prudente) DOIT vivre dans une unité interne qui reçoit les octets préparés et une fonction de constat, sans connaître aucun format.
- **FR-004** : Le codec JPEG (segments, Exif, MPF, reconstruction, paquet standard) DOIT vivre dans une unité interne sans accès disque.
- **FR-005** : L'analyse et l'édition XMP de la note DOIVENT vivre dans une unité interne partagée par JPEG, TIFF, PNG et mots-clés.
- **FR-006** : La vérification de préservation (note, pixels, contenu compressé, images auxiliaires, métadonnées étrangères) DOIT vivre dans une unité interne.
- **FR-007** : L'ordre des étapes de `ecrire` (lecture, format, empreinte, dossier de sauvegarde, préparation, sauvegarde, journal, relecture, remplacement, relecture, constat, confirmation) NE DOIT PAS changer.
- **FR-008** : Aucun format, aucune structure ni aucun champ admis en plus ; aucun sidecar.
- **FR-009** : Des tests automatisés DOIVENT couvrir les contrôles B et C de 062, les sorties de la transaction appelée directement et la symétrie TIFF.
- **FR-010** : Aucun fichier source au-dessus de 500 lignes.

### Key Entities

- **RatingFileWrite** (public, inchangé) : façade ; détection et routage des formats, préparation, appel de la transaction.
- **NoteFileTransaction** (interne) : sauvegarde, journal, remplacement, relectures, restauration.
- **JPEGNoteCodec** (interne) : segments JPEG, paquet XMP éditable, reconstruction.
- **XMP de note** (interne) : champs de note, insertion, retrait, normalisation.
- **NotePreservationCheck** (interne) : constat de préservation.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : 100 % des suites de `quickstart.md` passent sans modification des tests existants.
- **SC-002** : L'inventaire `public` est identique avant et après (diff vide).
- **SC-003** : `RatingFileWrite.swift` passe sous 500 lignes ; aucun fichier nouveau au-dessus de 500.
- **SC-004** : L'unité de transaction ne mentionne ni XMP, ni segment, ni codec ; le codec ne mentionne ni `FileManager`, ni sauvegarde.
- **SC-005** : Une mutation de la garde de relecture avant remplacement (copie jetable) fait échouer au moins un nouveau test.
- **SC-006** : La passe complète réussit.

## Assumptions

- Les writers HEIC, PNG et TIFF existants restent tels quels (déjà délégués).
- `FileWriteCoordination`, `DirectFileWriteExecution` et le coordinateur de 062 ne changent pas.
- Aucune optimisation de décodage (audit : à mesurer séparément).
