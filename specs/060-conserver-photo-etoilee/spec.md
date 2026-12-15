# Feature Specification: Conserver une photo à laquelle on attribue des étoiles

**Feature Branch**: `060-conserver-photo-etoilee` (répertoire de la spécification ; cette commande n'a pas créé de branche git)

**Created**: 2026-12-14

**Status**: Close le 2026-12-14 (essai manuel réussi, distinct des tests)

**Input**: Quand la personne attribue explicitement 1 à 5 étoiles, la photo passe de « Sans décision » ou « À revoir » à « Conservée ». « Conservée » et « Rejetée » restent. La même règle vaut pour chaque photo visée par une notation groupée, avec les ciblages déjà livrés. Retirer les étoiles, lire une note, actualiser ou ouvrir une photo déjà notée ne décide pas. Aucun rattrapage au démarrage. Un rattrapage explicite, après un décompte par bibliothèque visible, ne conserve que les photos « Sans décision » dont la note effective connue est de 1 à 5.

**Périmètre** : le geste qui pose 1 à 5 étoiles, et une commande séparée qui rattrape les photos déjà notées. La décision ajoutée reste dans le catalogue. Elle n'est pas écrite dans la photo, ne crée pas de sidecar et ne demande pas d'autorisation. L'écriture des notes dans les fichiers reste celle d'aujourd'hui.

**Lien** : la note personnelle et la décision sont déjà distinctes ([018-star-rating](../018-star-rating/spec.md)). Une note ne fait pas avancer ([018](../018-star-rating/research.md), section 3). L'avance automatique ne suit que le geste de décision ([002-photo-decisions](../002-photo-decisions/spec.md)). La notation groupée et son annulation protégée sont livrées ([011-multi-selection](../011-multi-selection/spec.md), [018](../018-star-rating/spec.md)).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Attribuer des étoiles conserve la photo (Priority: P1)

La personne parcourt ses photos avec ou sans « Avance automatique ». Elle attribue 1, 2, 3, 4 ou 5 étoiles à la photo visée par le geste déjà livré (grille, inspecteur, vue agrandie, comparaison). Si la photo était « Sans décision » ou « À revoir », elle devient « Conservée » et la coche apparaît. La sélection ne change pas : l'application ne passe pas à la photo suivante. Si la photo était déjà « Conservée » ou « Rejetée », seule la note change.

**Why this priority** : c'est le geste quotidien. Une étoile veut dire que la photo mérite d'être gardée, sans perdre la place dans la grille.

**Independent Test** : une photo « Sans décision », « Avance automatique » activée, attribuer une étoile. La coche de conservation apparaît et la même photo reste sélectionnée. Répéter pour « À revoir », « Conservée » et « Rejetée ».

**Acceptance Scenarios**:

1. **Given** une photo « Sans décision », **When** la personne lui attribue de 1 à 5 étoiles, **Then** la photo est « Conservée », la note est celle demandée, et la sélection ne change pas.
2. **Given** une photo « À revoir », **When** la personne lui attribue de 1 à 5 étoiles, **Then** la photo est « Conservée » et la sélection ne change pas.
3. **Given** une photo « Conservée » ou « Rejetée », **When** la personne change ses étoiles, **Then** la décision reste celle d'avant.
4. **Given** « Avance automatique » activée, **When** la personne attribue une étoile, **Then** la coche apparaît sans passage à la photo suivante.
5. **Given** une photo déjà notée du même nombre et encore « Sans décision » ou « À revoir », **When** la personne choisit à nouveau ce nombre, **Then** la photo devient « Conservée ».
6. **Given** la vue agrandie ou la comparaison, **When** la personne note la photo que ce geste vise déjà, **Then** la même règle s'applique à cette photo seulement, et la comparaison ne fait toujours pas avancer.

---

### User Story 2 - Notation groupée et annulation (Priority: P1)

La personne note d'un coup les photos que la notation groupée vise déjà (grille, inspecteur, vue agrandie, comparaison). Chaque photo suit la règle de l'histoire 1. L'annulation de ce geste remet les notes et les décisions que ce geste avait modifiées. Une modification faite après le geste n'est pas écrasée : l'annulation de ce geste ne s'applique plus.

**Why this priority** : la notation groupée est le même geste, sur plusieurs photos. L'annulation doit défaire ce qu'il a vraiment changé.

**Independent Test** : un groupe mélangeant les quatre états ; attribuer 3 étoiles ; vérifier chaque décision ; annuler ; vérifier le retour des notes et des seules décisions changées ; refaire le geste puis modifier une photo et vérifier que l'annulation ne revient pas en arrière.

**Acceptance Scenarios**:

1. **Given** un groupe dont les photos sont « Sans décision », « À revoir », « Conservée » et « Rejetée », **When** la personne leur attribue le même nombre d'étoiles, **Then** les deux premières deviennent « Conservée », les deux dernières gardent leur décision, et toutes reçoivent cette note.
2. **Given** ce geste vient de modifier des notes et des décisions, **When** la personne l'annule avant toute autre modification, **Then** les notes d'avant reviennent et les décisions modifiées par ce geste reviennent, dans le même retour.
3. **Given** ce geste est encore annulable, **When** une note ou une décision est enregistrée ensuite, **Then** l'annulation ne rétablit ni les notes ni les décisions de ce geste.
4. **Given** les cibles déjà livrées en grille, dans l'inspecteur, en vue agrandie et en comparaison, **When** la personne note, **Then** les photos visées sont les mêmes qu'avant cette slice.

---

### User Story 3 - Ce qui ne doit pas décider (Priority: P1)

Retirer les étoiles, lire une note dans un fichier, actualiser la bibliothèque ou ouvrir une photo déjà notée ne change aucune décision. Les photos notées avant cette slice restent dans l'état où elles sont, jusqu'à un geste nouveau ou jusqu'au rattrapage de l'histoire 4.

**Why this priority** : une lecture ou une ouverture ne doit pas réécrire le tri déjà fait, ni inventer une décision pour d'anciennes notes.

**Independent Test** : une photo « À revoir » notée ; retirer les étoiles et vérifier que la décision reste. Une photo « Sans décision » dont le fichier porte 4 étoiles ; lire ce fichier, actualiser, ouvrir la photo ; la décision reste absente.

**Acceptance Scenarios**:

1. **Given** une photo décidée, **When** la personne retire ses étoiles, **Then** la décision ne change pas.
2. **Given** une photo « Sans décision » et une note de 1 à 5 lue dans son fichier, **When** cette note est enregistrée par une lecture, **Then** la décision reste absente.
3. **Given** une photo déjà notée, **When** la personne actualise la bibliothèque ou ouvre la photo, **Then** aucune décision n'est ajoutée ni remplacée à cause de la note.
4. **Given** le démarrage ou l'installation de l'application, **When** le catalogue s'ouvre, **Then** aucune décision n'est ajoutée pour les photos déjà étoilées.

---

### User Story 4 - Rattraper les photos déjà étoilées (Priority: P2)

La personne lance elle-même une commande, une seule fois pour toutes les bibliothèques encore visibles. Avant de confirmer, elle voit combien de photos sont concernées dans chaque bibliothèque. Après confirmation, seules les photos « Sans décision » dont la note effective connue du catalogue est de 1 à 5 étoiles deviennent « Conservée ». Une note seulement locale et une note seulement lue du fichier comptent toutes les deux. Une note indéterminée ne compte pas. « À revoir », « Conservée » et « Rejetée » restent. Les notes, les originaux et les sidecars ne changent pas. Une décision posée entre l'aperçu et l'écriture est conservée. Une seconde exécution ne change rien.

**Why this priority** : les photos déjà notées ne bougent pas toutes seules. Le rattrapage est utile, mais il doit être choisi et chiffré avant d'agir.

**Independent Test** : deux bibliothèques visibles et une retirée ; mélanger les quatre décisions, une note locale, une note de fichier, une note indéterminée et un effacement explicite ; lire le décompte ; confirmer ; vérifier les décisions et l'absence de changement de note ; confirmer une seconde fois et vérifier que rien ne change.

**Acceptance Scenarios**:

1. **Given** des bibliothèques visibles, **When** la personne ouvre la commande, **Then** elle voit, avant toute écriture, le nombre de photos concernées dans chaque bibliothèque visible.
2. **Given** ce décompte, **When** elle confirme, **Then** les photos encore « Sans décision » avec une note connue de 1 à 5 deviennent « Conservée », et les autres décisions restent.
3. **Given** une note indéterminée, ou un effacement explicite, ou une bibliothèque retirée de la liste, **When** la commande s'exécute, **Then** ces photos ne sont pas conservées par ce rattrapage.
4. **Given** une décision posée après l'aperçu et avant l'écriture, **When** l'écriture a lieu, **Then** cette décision reste.
5. **Given** un rattrapage déjà appliqué, **When** la personne le lance une seconde fois, **Then** aucune décision ni aucune note ne change.
6. **Given** la confirmation, **When** l'écriture a lieu, **Then** les notes, les originaux et les sidecars sont inchangés, et aucune autorisation d'écriture n'est demandée.

---

### Edge Cases

- Attribuer à nouveau le même nombre d'étoiles conserve quand même une photo « Sans décision » ou « À revoir ».
- Une note locale de 1 à 5 reste une note connue même si le fichier contredit. Une note seulement lue compte seulement lorsqu'elle est un nombre certain de 1 à 5.
- Un rejet de note, une valeur invalide, une contradiction sans note locale, une lecture impossible ou un format non pris en charge ne sont pas une note de 1 à 5.
- Un effacement explicite (« Sans note » choisi) n'est pas une note de 1 à 5, même si le fichier porte encore des étoiles.
- Une photo absente au moment du geste n'est pas décidée.
- Si l'enregistrement du geste échoue, ni la note ni la décision de ce geste ne restent à moitié écrites.
- Une notation d'une seule photo ne gagne pas d'annulation : aujourd'hui ce geste n'en a pas. La décision qu'il a posée se change avec les commandes de décision.
- Le rattrapage ne modifie pas une photo « À revoir », même si elle a des étoiles. Seul le geste d'attribution le fait.
- Aucune bibliothèque visible et aucun cas concerné : la commande le dit et n'écrit rien.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Attribuer explicitement 1 à 5 étoiles à une photo « Sans décision » ou « À revoir » DOIT la passer à « Conservée ».
- **FR-002**: Attribuer 1 à 5 étoiles à une photo « Conservée » ou « Rejetée » NE DOIT PAS changer sa décision.
- **FR-003**: Ce geste NE DOIT PAS passer à la photo suivante, y compris lorsque « Avance automatique » est activée.
- **FR-004**: La note demandée et le changement de décision de ce geste DOIVENT être enregistrés ensemble. Un échec ne laisse ni l'un ni l'autre.
- **FR-005**: La même règle DOIT s'appliquer à chaque photo visée par une notation groupée. Les photos visées en grille, dans l'inspecteur, en vue agrandie et en comparaison DOIVENT rester celles d'aujourd'hui.
- **FR-006**: L'annulation d'une notation groupée DOIT rétablir les notes et les décisions modifiées par ce geste, ensemble. Elle NE DOIT PAS écraser une note ou une décision enregistrée après ce geste.
- **FR-007**: Retirer les étoiles NE DOIT PAS changer la décision.
- **FR-008**: Lire une note depuis un fichier, actualiser la bibliothèque, ouvrir une photo déjà notée, démarrer ou installer l'application NE DOIT PAS ajouter ni remplacer une décision à cause d'une note.
- **FR-009**: La décision posée par cette slice DOIT rester dans le catalogue. Elle NE DOIT PAS être écrite dans la photo ni dans un sidecar, et NE DOIT PAS demander d'autorisation. L'écriture des notes dans les fichiers DOIT rester celle d'aujourd'hui.
- **FR-010**: Une commande explicite DOIT proposer un rattrapage unique sur les bibliothèques visibles. Avant confirmation, elle DOIT afficher le nombre de photos concernées par bibliothèque.
- **FR-011**: Le rattrapage NE DOIT retenir que les photos « Sans décision » dont la note effective connue du catalogue est de 1 à 5, qu'elle soit locale ou lue du fichier. Il DOIT ignorer les notes indéterminées et DOIT laisser « À revoir », « Conservée » et « Rejetée ».
- **FR-012**: Après confirmation, le rattrapage DOIT écrire seulement « Conservée » dans le catalogue, sans modifier les notes, les originaux ni les sidecars. Il DOIT revérifier les critères au moment de l'écriture. Une seconde exécution NE DOIT rien changer.

### Key Entities

- **Note effective connue** : un nombre de 1 à 5 déjà retenu par le catalogue. La note locale de 1 à 5 est connue. Sinon, la note lue du fichier compte lorsqu'elle est un nombre certain de 1 à 5. Une note indéterminée et un effacement explicite ne sont pas une note de 1 à 5.
- **Décision** : « Sans décision » (absence), « Conservée », « À revoir », « Rejetée ». Cette slice n'ajoute pas de cinquième état.
- **Geste de notation** : l'attribution explicite de 1 à 5 étoiles, y compris à nouveau le même nombre. Le retrait des étoiles n'est pas ce geste.
- **Rattrapage** : une commande choisie, avec un décompte puis une confirmation, sur les bibliothèques encore visibles.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur une photo « Sans décision » ou « À revoir », attribuer une étoile avec « Avance automatique » activée montre la coche de conservation et laisse la même photo sélectionnée.
- **SC-002**: Sur les quatre états, un essai du geste donne exactement les décisions de FR-001 et FR-002, et le retrait des étoiles laisse la décision en place.
- **SC-003**: Une note lue depuis un fichier, une actualisation et l'ouverture d'une photo déjà notée laissent la décision telle qu'elle était avant ces actions.
- **SC-004**: L'annulation d'un groupe mixte remet les notes et les seules décisions changées par ce geste. Après une modification ultérieure, cette annulation ne change plus rien.
- **SC-005**: Le rattrapage affiche un nombre par bibliothèque visible avant d'écrire. Après confirmation, seules les photos encore admissibles sont « Conservée ». Les notes et les fichiers sont identiques. Une seconde exécution change zéro photo.

## Assumptions

- « Conservée », « À revoir », « Rejetée » et « Sans décision » sont les quatre états déjà livrés. « À revoir » n'est pas repris par le rattrapage : seule une nouvelle attribution d'étoiles le fait passer à « Conservée ».
- Les photos visées par la notation restent celles du ciblage actuel. Cette slice n'élargit pas la sélection, le couple, la vue agrandie ni la comparaison.
- Une notation d'une seule photo continue de ne pas proposer d'annulation. L'annulation protégée reste celle du groupe.
- Une note locale de 1 à 5 est connue même si le fichier est en désaccord. Sans note locale, seules les lectures certaines de 1 à 5 comptent pour le rattrapage.
- Les bibliothèques visibles sont celles encore présentes dans la liste. Une bibliothèque retirée n'entre pas dans le décompte ni dans l'écriture.
- La commande de rattrapage est dans le menu Fichier. Elle n'apparaît pas au démarrage et n'est pas lancée par l'installation.
- Poser à nouveau la même note est une attribution explicite. Ce n'est pas le cas d'une lecture, d'une actualisation ou de l'ouverture.
