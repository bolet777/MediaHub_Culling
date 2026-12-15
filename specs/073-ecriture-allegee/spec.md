# Feature Specification: Écriture de note allégée

**Feature Branch**: `073-ecriture-allegee` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15 (contrôle manuel réussi)

**Input**: troisième et dernière slice de la simplification des notes (après [071](../071-clic-silencieux/spec.md) et [072](../072-regle-unique-relecture/spec.md)). Décision du 2026-12-15 : « écriture allégée : comparer les octets au lieu de décoder les pixels, moins de lectures complètes, sauvegarde temporaire, avec une mesure de la durée d'écriture avant et après ».

**Mesure avant** (2026-12-15, build debug, JPEG fabriqué de 24 Mpx, 28,5 Mo) : **3 349 ms** du clic à l'écriture vérifiée (médiane de 6). Profil : l'analyse des segments JPEG prend 418 ms et le constat la refait six fois ; deux décodages complets des pixels prennent 256 ms. Le dossier de sauvegardes de l'auteur contient 125 fichiers, 911 Mo : aucune n'est jamais retirée.

**Constitution** : inchangée. Les phrases « l'écriture ne modifie pas les pixels » et « un échec remet le fichier d'origine lorsque cette remise est encore sûre » restent vraies ; rien n'exige de garder la sauvegarde après une écriture vérifiée.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une note s'écrit vite (Priority: P1)

Un clic sur une étoile d'un JPEG de 24 Mpx est écrit et vérifié en bien moins d'une seconde, avec les mêmes garanties : aucun réencodage, données compressées, images auxiliaires et métadonnées hors note identiques octet par octet, note relue.

**Independent Test**: `NoteWriteMeasureTests` (mesure, `CULLING_MEASURE_TESTS=1`) ; tests de préservation existants inchangés.

**Acceptance Scenarios**:

1. **Given** un JPEG de 24 Mpx et l'écriture activée, **When** on clique 3 ★, **Then** l'écriture est vérifiée et la durée médiane mesurée baisse d'au moins 80 % par rapport à la mesure avant.
2. **Given** une écriture qui change autre chose que la note (scan, image auxiliaire, métadonnée), **When** le constat est fait, **Then** il refuse comme avant et l'original est remis.

---

### User Story 2 - La sauvegarde ne reste pas (Priority: P1)

La copie de l'original faite avant le remplacement sert à reprendre une écriture interrompue et à remettre l'original après un échec. Une fois l'écriture vérifiée et enregistrée, ou l'original remis, elle est effacée.

**Acceptance Scenarios**:

1. **Given** une écriture vérifiée, **When** elle est enregistrée, **Then** le dossier de sauvegardes ne garde aucune copie de cette photo.
2. **Given** une écriture dont le constat refuse, **When** l'original est remis, **Then** la copie est effacée.
3. **Given** une écriture interrompue (journal posé, fichier remplacé ou non), **When** l'application reprend, **Then** la copie est là et sert à conclure, comme avant.
4. **Given** un échec où l'original n'a pas pu être remis, **When** l'écriture se termine, **Then** la copie reste et le message d'échec dit où elle se trouve.

---

### User Story 3 - Moins de lectures complètes (Priority: P2)

Une écriture ne relit plus le fichier entier pour en calculer une empreinte avant d'écrire, et la conclusion réutilise les octets déjà confirmés au lieu de relire le fichier et la sauvegarde.

### Edge Cases

- Fichier changé entre la relecture de sa note et le remplacement : refus `externalChange` puis second essai, comme en 072 (contrôle d'identité légère et relecture des octets avant le remplacement).
- « Restaurer la note précédente » n'est plus proposé par l'interface depuis 071 ; sans sauvegarde gardée, la fonction est retirée. La reprise d'une restauration journalisée avant 073 est gardée.
- Les sauvegardes déjà présentes (avant 073) ne sont pas effacées par l'application.

## Requirements *(mandatory)*

- **FR-001** : le constat de préservation ne décode plus les pixels ; les pixels sont déclarés identiques seulement si contenu compressé, images auxiliaires et métadonnées hors note sont identiques octet par octet.
- **FR-002** : chaque côté d'un JPEG est analysé une seule fois par constat ; l'analyse des segments cherche la fin d'un scan dans le tampon brut.
- **FR-003** : l'application ne calcule plus d'empreinte complète (lecture + condensat + lecture de note) avant d'écrire ; `RatingFileWrite.ecrire` vérifie l'empreinte sur les octets déjà lus.
- **FR-004** : la conclusion d'une écriture vérifiée réutilise les octets confirmés et l'original en mémoire.
- **FR-005** : la note d'octets en mémoire est lue sans fichier temporaire.
- **FR-006** : la sauvegarde est effacée après une écriture vérifiée et enregistrée, ou après la remise de l'original ; elle reste si l'original n'a pas pu être remis, et pendant une écriture non conclue.
- **FR-007** : restauration manuelle retirée (`restoreSelectedFileRating`, `restaurerUnePhoto`, `RatingFileWrite.restaurer`, file `.restore`).
- **FR-008** : mesure `NoteWriteMeasureTests`, hors passe complète.
- **FR-009** : un échec dont l'original n'a pas été remis nomme dans son message l'emplacement de la copie gardée (demande de l'auteur, revue du 2026-12-15).

## Success Criteria *(mandatory)*

- **SC-001** : durée médiane du clic à l'écriture vérifiée (24 Mpx, debug) en baisse d'au moins 80 %.
- **SC-002** : tests de préservation, de reprise et de symétrie des formats verts sans assertion affaiblie.
- **SC-003** : aucune sauvegarde restante après une série d'écritures vérifiées (mesure et test).
- **SC-004** : passe complète verte.
