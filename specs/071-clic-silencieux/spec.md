# Feature Specification: Clic silencieux sur les étoiles

**Feature Branch**: `071-clic-silencieux` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: l'auteur trouve que noter une photo produit trop de messages : ligne d'état qui change pendant l'écriture (« En attente », « Écriture en cours », « Écrite dans le fichier »), différences, conflits, choix de résolution, bilans d'écriture de groupe et de couple. Comportement voulu :

- clic sur une étoile : affichage immédiat ;
- écriture dans le fichier en arrière-plan, sans message ;
- un message seulement en cas d'échec ;
- fichier modifié ailleurs : une règle simple à la relecture, pas de choix à chaque clic (slice 072).

Réglage digiKam de l'auteur : métadonnées **dans le fichier**. Aucun fichier annexe n'est écrit ; la constitution ne change pas.

**Découpage décidé (2026-12-15)** : 071 clic silencieux (interface seulement), 072 règle unique de relecture (modèle), 073 écriture allégée et mesure.

**Références** : [070](../070-note-affichee-coherente/spec.md) (ligne d'écriture, remplacée ici), [040](../040-inspecteur-droit-simplifie/spec.md) (inspecteur) ; [constitution](../../.specify/memory/constitution.md), principe III.

## Périmètre

**Dans 071** : ce que l'inspecteur, le menu de note et les bandeaux disent après un clic. **Hors 071** : le modèle des notes (tables `cull_rating`, `cull_rating_clear`, état d'accord, journal d'écriture), la règle de relecture et le chemin d'écriture. Les états retirés de l'interface existent encore dans le modèle ; 072 et 073 les retirent.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une photo : la ligne ne bouge pas pendant l'écriture (Priority: P1)

Après un clic sur une étoile, la ligne sous les étoiles reste la même pendant et après l'écriture : elle dit la note (« 3 étoiles », « Sans note »). Les états d'écriture, de différence et de conflit ne sont plus montrés.

**Independent Test**: présentation compacte pour chaque état actuel ; modèle avec écriture retenue avant remplacement.

**Acceptance Scenarios**:

1. **Given** une note posée sur un JPEG écrivable, **When** l'écriture est en file, en cours puis vérifiée, **Then** la ligne reste « 3 étoiles », sans point d'attention.
2. **Given** une note locale différente de la note du fichier, ou un conflit enregistré, **When** l'inspecteur s'affiche, **Then** la ligne dit la note affichée, sans « Notes différentes » ni « En conflit », sans choix de résolution.
3. **Given** une écriture vérifiée puis un fichier modifié ailleurs, une relecture différente ou un fichier annexe qui garde la main, **When** l'inspecteur s'affiche, **Then** la ligne dit la note, sans alerte.

---

### User Story 2 - Un échec, et seulement un échec, est signalé (Priority: P1)

Un échec d'écriture garde sa ligne « Échec d'écriture », son point d'attention et « Réessayer » quand un nouvel essai a un sens. Une note de fichier à vérifier (rejetée, invalide, contradictoire, illisible, non prise en charge) a une seule ligne : « Note du fichier à vérifier », la raison précise dans le détail.

**Acceptance Scenarios**:

1. **Given** un enregistrement d'échec réessayable, **When** l'inspecteur s'affiche, **Then** « Échec d'écriture », point d'attention, et « Réessayer » dans le menu.
2. **Given** chacun des cinq cas « à vérifier », **When** l'inspecteur s'affiche, **Then** même ligne courte, raison dans le détail.
3. **Given** un fichier dont le format n'est pas écrit (DNG, RAW…), **When** on le note seul, **Then** aucun message d'échec : la note reste dans Culling, la ligne le dit dans son détail (icône cadenas, bouton d'information).

---

### User Story 3 - Menu de note réduit (Priority: P2)

Le menu « … » d'une photo seule est toujours présent et ne propose que « Sans note » (grisé sans note) et « Réessayer » (après un échec) : rien n'apparaît ni ne disparaît au clic. L'activation, la désactivation et le choix du dossier restent dans le menu Fichier (« Activer / Désactiver l'écriture des notes »), réglage de la bibliothèque. « Écrire dans le fichier », « Restaurer », « Garder ma note », « Prendre la note du fichier » et « Reprendre la note du fichier » disparaissent. Un groupe ou un couple propose « Sans note » seulement.

**Acceptance Scenarios**:

1. **Given** une photo notée sans échec, **When** on ouvre le menu, **Then** une seule entrée : « Sans note ».
2. **Given** une photo sans note et sans échec, **When** l'inspecteur s'affiche, **Then** le menu est là, « Sans note » grisé.
3. **Given** un groupe, **When** on ouvre le menu, **Then** « Sans note » seulement.

---

### User Story 4 - Groupe et couple : pas de bilan sauf échec (Priority: P2)

Après une note de groupe, le bandeau garde la phrase de note et « Annuler », sans bilan « écrites / non prises en charge / gardées dans Culling ». Un bilan n'apparaît que pour des échecs (fichier absent, accès, écriture refusée), avec « Réessayer » si utile. Le bilan par fichier d'un couple n'apparaît que si l'écriture du JPEG a échoué.

**Acceptance Scenarios**:

1. **Given** un groupe JPEG + DNG noté, écriture réussie pour les JPEG, **When** les écritures finissent, **Then** le bandeau ne change pas.
2. **Given** un groupe dont un fichier est absent, **When** les écritures finissent, **Then** le bandeau ajoute le bilan d'échec.
3. **Given** un couple noté, JPEG écrit, **When** l'inspecteur s'affiche, **Then** aucun bilan par fichier.

### Edge Cases

- Écriture désactivée, ou dossier pas accordé : la ligne reste neutre (cadenas), la raison est dans le détail ; le premier clic d'une bibliothèque jamais réglée pose encore la question d'activation, une seule fois (inchangé).
- Refus du dossier ou de l'activation au premier clic : le message actuel reste (réponse à un choix de l'usager, pas à un clic ordinaire).
- Un échec ancien suivi d'une écriture réussie : la ligne redevient neutre (inchangé).

## Requirements *(mandatory)*

- **FR-001** : la ligne d'une photo seule a trois formes : note (neutre), échec d'écriture, note du fichier à vérifier. Plus « Aucune photo sélectionnée » et la phrase de groupe.
- **FR-002** : aucune forme ne dépend de l'état d'une écriture en file, en cours ou vérifiée, ni d'une différence ou d'un conflit.
- **FR-003** : un format non écrit n'est jamais présenté comme un échec, pour une photo seule comme dans un groupe.
- **FR-004** : menu de note d'une photo seule toujours présent : « Sans note » (grisé sans note), « Réessayer » après un échec réessayable. Groupe : « Sans note ».
- **FR-005** : bandeau de groupe et bilan de couple : rien sur les écritures réussies, non prises en charge ou gardées dans Culling ; un bilan seulement pour des échecs.
- **FR-006** : modèle, catalogue et chemin d'écriture inchangés ; aucune écriture de fichier de plus ou de moins.
- **FR-007** : textes nouveaux par `L10n`, fr et en.

## Success Criteria *(mandatory)*

- **SC-001** : noter une photo JPEG puis attendre la fin de l'écriture ne change pas la ligne d'état (test modèle).
- **SC-002** : 20 statuts → 5 identifiants (`noSelection`, `note`, `writeFailed`, `fileNoteToCheck`, `groupNote`) ; 10 actions → 2 (`clearNote`, `retryWrite`).
- **SC-003** : passe complète verte.
