# Feature Specification: Règle unique de relecture des notes

**Feature Branch**: `072-regle-unique-relecture` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15 (contrôle manuel réussi)

**Input**: deuxième slice de la simplification des notes (après [071](../071-clic-silencieux/spec.md)). Demande de l'auteur : « fichier modifié ailleurs : une règle simple à la relecture, pas de choix à chaque clic ». Décisions du 2026-12-15 :

- **Le dernier changement gagne, et Culling n'écrit jamais sur une version ancienne.**
- digiKam écrit les métadonnées **dans le fichier** ; **Culling ne gère pas les fichiers `.xmp`** : la note d'une photo est celle de l'image.

**Constitution** : la règle contredit l'exception 2.7.0 du principe IV (« une note locale en attente et une note de fichier différente restent toutes les deux visibles »). La slice l'amende : version **3.0.0** (MAJOR, une règle change de sens).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une note changée ailleurs est adoptée sans question (Priority: P1)

Une photo notée 3 ★ dans Culling (écriture pas faite : format non écrit, écriture désactivée) passe à 4 ★ dans digiKam. À la relecture, Culling montre 4 ★. Aucun conflit, aucun choix.

**Independent Test**: règles pures `RatingSyncRules.reconcile` ; catalogue `recordReadRatings`.

**Acceptance Scenarios**:

1. **Given** une note locale en attente (3 ★) et un fichier vu à 2 ★, **When** une relecture voit 4 ★, **Then** la note de Culling devient 4 ★, état d'accord « synchronisé ».
2. **Given** une note locale écrite puis changée dans Culling (en attente) et un fichier changé ailleurs, **When** la relecture voit la note du fichier, **Then** la note du fichier est adoptée.
3. **Given** une note locale en attente et un fichier dont la note n'a pas changé, **When** une relecture a lieu, **Then** la note locale reste (en attente).
4. **Given** un fichier dont la note devient illisible, contradictoire ou non prise en charge, **When** la relecture a lieu, **Then** la note locale n'est pas remplacée (inchangé).

---

### User Story 2 - L'écriture ne passe jamais sur une note plus récente (Priority: P1)

Au clic, Culling retient l'identité légère du fichier (taille, date, inode) et la note du fichier qu'il connaît. Au moment d'écrire, il relit la note du fichier :

- fichier inchangé depuis le clic : Culling écrit, même si sa lecture était périmée (le fichier avait changé ailleurs **avant** le clic) : le clic est le dernier changement ;
- fichier changé depuis le clic, même note qu'au clic : Culling écrit à partir des octets actuels (une retouche faite ailleurs est conservée) ;
- fichier changé depuis le clic, note différente ou inconnue de Culling au clic : la note du fichier est plus récente ; Culling n'écrit pas, sans message, et adopte cette note.

Si le fichier change pendant l'écriture elle-même, Culling refait un essai ; au second changement, c'est un échec (message).

**Acceptance Scenarios**:

1. **Given** un clic 4 ★, **When** le fichier reçoit ailleurs un autre changement que la note avant l'écriture, **Then** le fichier finit à 4 ★ et garde ce changement ; aucun échec.
2. **Given** un clic 4 ★, **When** le fichier passe ailleurs à 1 ★ avant l'écriture, **Then** le fichier reste à 1 ★, Culling montre 1 ★, aucun échec, aucun message.
3. **Given** un fichier passé ailleurs à 5 ★ avant le clic, sans relecture par Culling, **When** on clique 2 ★, **Then** le fichier finit à 2 ★.

---

### User Story 3 - Les fichiers `.xmp` ne comptent pas (Priority: P2)

Un fichier annexe `.xmp` à côté de la photo ne change ni la note affichée ni la note adoptée. La note est celle de l'image, comme dans digiKam réglé « dans le fichier ».

**Acceptance Scenarios**:

1. **Given** une image à 2 ★ et un `.xmp` à 5 ★, **When** la photo est lue, **Then** Culling montre 2 ★.
2. **Given** une note enregistrée avant 072 avec une note de fichier annexe, **When** l'application l'affiche, **Then** seule la note de l'image compte.

---

### User Story 4 - Les conflits existants sont réglés une fois (Priority: P2)

À l'ouverture du catalogue mis à jour, chaque photo dont l'accord est « conflit » est rapprochée avec la nouvelle règle : la note du fichier vue en dernier est adoptée.

### Edge Cases

- Note du fichier jamais lue au clic : si le fichier a changé depuis le clic, sa note gagne ; sinon Culling écrit.
- Écritures successives sur la même photo : après une écriture réussie, l'intention suivante attend la note que Culling vient d'écrire.
- Une note à vérifier dans le fichier au moment d'écrire (illisible, contradictoire…) : refus existant inchangé.
- Clic sur une note affichée périmée pendant que l'écriture est désactivée, puis relecture : la note du fichier est adoptée (la relecture ne connaît pas le geste). Cas accepté ; l'écriture, elle, compare au geste.

## Requirements *(mandatory)*

- **FR-001** : `RatingSyncRules.reconcile` ne produit plus `conflict` ; une note de fichier lisible qui a changé depuis la dernière lecture remplace la note locale.
- **FR-002** : la note externe d'une photo est celle de l'image ; les jetons de fichier annexe sont ignorés et ne sont plus lus pour la note.
- **FR-003** : une écriture de note compare l'identité du fichier et sa note au moment d'écrire à celles retenues au clic (US2).
- **FR-004** : une écriture abandonnée parce que le fichier est plus récent n'enregistre aucun échec ; la note lue est enregistrée et adoptée (`Catalog.adoptFileRatings`).
- **FR-005** : un changement détecté pendant l'écriture donne un second essai, puis un échec.
- **FR-006** : migration : les accords « conflit » existants sont rapprochés avec la règle FR-001.
- **FR-007** : code d'affichage du conflit et de la différence retiré (phrase de conflit, contenu de différence, champs morts de `NoteCompactInput`).
- **FR-008** : constitution 3.0.0.

## Success Criteria *(mandatory)*

- **SC-001** : aucun chemin de code ne produit `RatingRelation.conflict` (test de propriété sur les règles).
- **SC-002** : scénarios US2 vérifiés sur de vrais fichiers JPEG en test (note changée ailleurs, autre changement, changement avant le clic).
- **SC-003** : passe complète verte.
