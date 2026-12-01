# Feature Specification: Décisions sur les photos

**Feature Branch**: `002-photo-decisions`

**Created**: 2026-12-01

**Status**: Livrée et clôturée le 2026-12-01, avec des limites ouvertes : rendu réel de la bannière d'erreur et VoiceOver, identité durable (remplacement ou déplacement de fichier), limites héritées de la slice 001. User Stories 1 à 4 implémentées et testées (143 tests automatisés) ; essais manuels validés par l'utilisateur le même jour (voir `verification.md`)

**Input**: User description: "Je peux attribuer à une photo une décision « Conserver », « Rejeter » ou « À revoir », la modifier et retrouver cette décision après fermeture puis relance."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Décider d'une photo (Priority: P1)

L'utilisateur sélectionne une photo et lui attribue une décision : « Conserver »,
« Rejeter » ou « À revoir ». Il peut la changer, ou revenir à « Sans décision ».
Les actions sont visibles dans la zone d'aperçu et ont un raccourci clavier.
La décision courante est lisible dans l'aperçu.

**Why this priority**: C'est l'usage central de l'application : trier. Sans lui,
les slices suivantes (filtres, collections) n'ont rien à exploiter.

**Independent Test**: Dans une bibliothèque temporaire d'une trentaine de photos,
sélectionner une photo, la marquer « Conserver », puis « À revoir », puis
« Rejeter », puis la ramener à « Sans décision », une fois avec les boutons et une
fois avec les raccourcis. Constater, à chaque étape, que l'aperçu montre la
décision de la photo sélectionnée, et une seule.

**Acceptance Scenarios**:

1. **Given** une photo jamais évaluée et sélectionnée, **When** l'utilisateur regarde l'aperçu, **Then** il lit « Sans décision », et cet état se distingue visiblement de « À revoir ».
2. **Given** une photo sélectionnée, **When** l'utilisateur choisit « Conserver », « À revoir » ou « Rejeter » (bouton ou raccourci), **Then** l'aperçu montre cette décision et aucune autre.
3. **Given** une photo qui porte une décision, **When** l'utilisateur en choisit une autre, **Then** la nouvelle remplace l'ancienne : une photo n'a jamais deux décisions.
4. **Given** une photo qui porte une décision, **When** l'utilisateur choisit « Sans décision », **Then** la photo revient à un état identique à celui d'une photo jamais évaluée.
5. **Given** une photo qui porte déjà « Conserver », **When** l'utilisateur choisit de nouveau « Conserver », **Then** rien ne change et la décision n'est pas retirée.
6. **Given** aucune photo sélectionnée, **When** l'utilisateur appuie sur un raccourci de décision, **Then** rien ne change, et les boutons de décision sont inactifs.
7. **Given** une photo illisible ou indisponible sélectionnée, **When** l'utilisateur choisit une décision, **Then** elle est enregistrée comme pour toute autre photo.
8. **Given** une photo « Rejetée », **When** l'utilisateur regarde la grille, **Then** la photo y est toujours, avec son indicateur. « Rejeter » ne supprime, ne déplace et ne masque rien.

---

### User Story 2 - Retrouver la décision après un relancement (Priority: P2)

L'utilisateur quitte l'application, puis la rouvre. Chaque photo retrouve la
décision qu'il lui avait donnée, et les photos qui n'en avaient pas restent
« Sans décision ».

**Why this priority**: Une décision qui ne survit pas à la fermeture n'est pas un
tri. Elle vient après l'usage de base (P1), qui est essayable seul.

**Independent Test**: Attribuer des décisions différentes à trois photos et en
ramener une quatrième à « Sans décision ». Quitter complètement, relancer. Les
trois décisions et l'absence de décision sont retrouvées sur les mêmes photos.

**Acceptance Scenarios**:

1. **Given** des photos qui portent chacune une décision, **When** l'utilisateur quitte puis relance l'application, **Then** chaque photo retrouve sa décision.
2. **Given** une photo ramenée à « Sans décision » avant la fermeture, **When** l'application est relancée, **Then** elle est toujours « Sans décision ».
3. **Given** des décisions et une bibliothèque réanalysée au relancement (découverte), **When** la découverte se termine, **Then** aucune décision n'a changé.
4. **Given** une photo décidée dont le fichier est modifié sur place (taille ou date), **When** la bibliothèque est relue, **Then** la photo garde sa décision.
5. **Given** une bibliothèque absente ou inaccessible au relancement, **When** l'utilisateur la consulte, **Then** les décisions déjà enregistrées de ses photos indisponibles restent lisibles.
6. **Given** les décisions de plusieurs bibliothèques, **When** l'utilisateur passe de l'une à l'autre, **Then** chaque grille montre uniquement les décisions de ses propres photos.

---

### User Story 3 - Repérer les décisions dans la grille (Priority: P3)

Dans la grille, chaque photo décidée porte un indicateur discret qui dit sa
décision. Une photo « Sans décision » n'en porte aucun.

**Why this priority**: Trier demande de voir où l'on en est sans ouvrir chaque
photo. Ce confort s'appuie sur P1 et P2 et ne les bloque pas.

**Independent Test**: Avec des photos portant chacune des trois décisions et
d'autres sans décision, vérifier que chaque vignette montre l'indicateur de sa
décision et que la sélection d'une vignette n'en change aucun.

**Acceptance Scenarios**:

1. **Given** des photos « Conserver », « À revoir » et « Rejeter », **When** l'utilisateur regarde la grille, **Then** chacune montre un indicateur propre à sa décision, reconnaissable sans dépendre de la seule couleur.
2. **Given** une photo « Sans décision », **When** l'utilisateur regarde la grille, **Then** elle ne porte aucun indicateur.
3. **Given** une décision changée depuis le clavier ou depuis un bouton, **When** l'utilisateur regarde la grille, **Then** l'indicateur de cette vignette est à jour sans autre action, et les vignettes voisines ne bougent pas.
4. **Given** la grille et l'aperçu, **When** une photo est sélectionnée, **Then** l'indicateur de la vignette et la décision de l'aperçu disent la même chose.

---

### User Story 4 - Passer à la photo suivante, sur demande (Priority: P4)

Par défaut, décider d'une photo ne déplace pas la sélection. L'utilisateur peut
activer, par une case visible, l'option « Passer à la photo suivante après une
décision ». Elle est désactivée tant qu'il ne l'a pas activée.

**Why this priority**: Utile pour trier vite, mais jamais nécessaire : les
flèches suffisent. Cette story peut être retirée sans toucher aux trois
premières.

**Independent Test**: Option désactivée, décider d'une photo laisse la sélection
en place. Option activée, décider d'une photo sélectionne la suivante de la
grille, une seule fois par décision.

**Acceptance Scenarios**:

1. **Given** l'option désactivée, **When** l'utilisateur décide d'une photo, **Then** la sélection et l'aperçu restent sur cette photo.
2. **Given** l'option activée, **When** l'utilisateur choisit « Conserver », « À revoir » ou « Rejeter », **Then** la photo reçoit la décision, puis la photo suivante dans l'ordre de la grille est sélectionnée.
3. **Given** l'option activée et la dernière photo de la grille sélectionnée, **When** l'utilisateur décide, **Then** la décision est enregistrée et la sélection reste sur cette photo.
4. **Given** l'option activée, **When** l'utilisateur choisit « Sans décision », **Then** la sélection ne bouge pas.
5. **Given** une application relancée, **When** l'utilisateur regarde l'option, **Then** elle a l'état qu'il lui avait donné. Elle n'est jamais activée sans son geste.
6. **Given** l'option activée et un enregistrement qui échoue, **When** l'utilisateur choisit « Conserver », « À revoir » ou « Rejeter », **Then** il est averti, la sélection ne bouge pas et l'état affiché reste celui du catalogue. L'avance n'a lieu qu'après un enregistrement réussi.

---

### Edge Cases

- Raccourci pressé avec une touche de modification (⌘, ⌃, ⌥) : il n'agit pas, ce qui laisse les raccourcis du système et des menus intacts.
- Touche maintenue enfoncée (répétition automatique) : une seule décision est appliquée.
- Zone de saisie active (aujourd'hui aucune n'existe dans la fenêtre ; la règle vaut pour la recherche à venir) : la frappe va au champ, aucune décision ne change.
- Panneau système ouvert (choix de dossier, feuille, boîte de dialogue) : les raccourcis n'agissent pas ; à sa fermeture, ils agissent de nouveau sur la photo sélectionnée.
- Application en arrière-plan ou fenêtre non active : aucune décision ne change.
- Raccourcis enchaînés rapidement, avec des flèches entre eux : chaque décision s'applique à la photo qui était sélectionnée au moment de la frappe, jamais à une autre.
- Changement de bibliothèque en cours de tri : la sélection repart de zéro (comportement de la slice 001) ; aucune décision n'est transférée d'une bibliothèque à l'autre.
- Photo décidée dont le fichier disparaît d'un dossier lisible : la photo quitte la liste (règle FR-012 de la slice 001, inchangée). Sa décision reste dans le catalogue sans être affichée ni rattachée à une autre photo. C'est une limite connue de l'identité actuelle (voir Assumptions).
- Photo déplacée ou renommée : elle est vue comme une nouvelle photo « Sans décision ». Limite connue, non traitée ici.
- Ajout du même dossier une seconde fois : une seule bibliothèque, et ses décisions sont conservées.
- Échec d'écriture dans le catalogue : l'utilisateur est averti par une bannière non modale, la décision affichée reste celle qui est réellement enregistrée, la sélection n'avance pas, et les raccourcis et les flèches continuent d'agir.
- Bibliothèque absente ou inaccessible : décider reste possible sur les photos déjà connues (une décision ne dépend pas du fichier).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: L'utilisateur DOIT pouvoir attribuer à la photo sélectionnée l'une des décisions « Conserver », « Rejeter » ou « À revoir », la modifier, et revenir à « Sans décision ».
- **FR-002**: Une photo jamais évaluée DOIT être « Sans décision ». Cet état NE DOIT PAS être confondu avec « À revoir » : il se distingue dans l'aperçu et dans la grille.
- **FR-003**: Une photo DOIT avoir au plus une décision active à tout instant. Une nouvelle décision remplace la précédente.
- **FR-004**: Choisir de nouveau la décision déjà active NE DOIT PAS la retirer. Retirer une décision se fait uniquement par « Sans décision ».
- **FR-005**: Les actions DOIVENT être visibles dans la zone d'aperçu, sous un bloc « Votre décision », avec leur raccourci indiqué, dans l'esprit de `Maquette/maquette2.png`. Un rappel des raccourcis DOIT être visible dans la fenêtre. Les libellés sont ceux de l'utilisateur : « Conserver », « Rejeter », « À revoir », « Sans décision ».
- **FR-006**: Les raccourcis par défaut DOIVENT être : `P` Conserver, `R` À revoir, `X` Rejeter, `U` Sans décision. `P` et `X` reprennent la maquette ; `R` et `U` sont des choix de cette slice (voir `research.md`, section 3).
- **FR-007**: Un raccourci NE DOIT PAS agir lorsqu'une zone de saisie reçoit la frappe, lorsqu'un panneau système, une feuille ou une boîte de dialogue est ouvert, lorsque l'application ou la fenêtre n'est pas active, lorsqu'une touche de modification (⌘, ⌃, ⌥) est enfoncée, pour une répétition automatique de touche, ni lorsqu'aucune photo n'est sélectionnée.
- **FR-008**: Une décision DOIT s'appliquer à la photo qui était sélectionnée au moment de l'action, et à aucune autre.
- **FR-009**: L'aperçu DOIT montrer la décision de la photo sélectionnée. Pour toute photo, sélection, aperçu et indicateur de la grille DOIVENT désigner la même photo et la même décision.
- **FR-010**: La grille DOIT porter, sur chaque photo décidée, un indicateur discret propre à chacune des trois décisions, reconnaissable sans dépendre de la seule couleur. Une photo « Sans décision » NE DOIT porter aucun indicateur.
- **FR-011**: Les décisions DOIVENT être enregistrées dans le catalogue privé de Culling et retrouvées après fermeture complète puis relance, sur les mêmes photos.
- **FR-012**: Une découverte, une relecture de dossier, un nouvel ajout du même dossier ou un relancement NE DOIVENT PAS modifier une décision enregistrée.
- **FR-013**: L'application NE DOIT PAS écrire dans les images, les sidecars, les fichiers annexes, ni dans les données de MediaHub, de Timeline, de Facet ou de digiKam. Les décisions n'existent que dans le catalogue de Culling.
- **FR-014**: « Rejeter » DOIT être uniquement une décision : aucune suppression, quarantaine, corbeille, déplacement, renommage ni modification de fichier, et aucun masquage de la photo. Aucun libellé ni symbole de l'interface NE DOIT suggérer une suppression.
- **FR-015**: Les décisions de deux photos DOIVENT être indépendantes : changer celle d'une photo ne modifie la décision d'aucune autre, y compris une photo de même nom dans un autre dossier ou une autre bibliothèque.
- **FR-016**: Cette slice DOIT réutiliser l'identité de photo existante (`Photo.id`) et NE DOIT PAS modifier la découverte ni le rapprochement des fichiers. Les limites de cette identité DOIVENT être documentées (voir Assumptions et `research.md`, section 4).
- **FR-017**: Par défaut, décider d'une photo NE DOIT PAS changer la sélection. Une option explicite, visible et désactivée par défaut, PEUT faire passer à la photo suivante après « Conserver », « À revoir » ou « Rejeter », **une fois l'enregistrement réussi** (jamais après « Sans décision », ni après une erreur). Aucun passage automatique n'existe sans cette option. À la dernière photo, la sélection reste en place.
- **FR-018**: Une décision DOIT pouvoir être enregistrée pour une photo de tout état (`present`, `unreadable`, `unavailable`).
- **FR-019**: Si l'enregistrement d'une décision échoue, l'application DOIT l'indiquer par un message **non modal**, visible et accessible (bannière de la fenêtre, pas une alerte), sans bloquer la fenêtre ni le clavier, et l'état affiché DOIT rester celui du catalogue. Aucune avance automatique ne suit un échec.
- **FR-020**: Les tests automatisés DOIVENT utiliser des dossiers et catalogues temporaires et NE DOIVENT PAS ouvrir de bibliothèque, d'image, de sidecar ou de catalogue réels (FR-011 de la slice 001, reconduit). Ils NE DOIVENT PAS émettre de touches système synthétiques vers d'autres applications.

### Hors périmètre

Étoiles et notes ; traitement par lot et sélection multiple ; collections ;
filtres et onglets par décision, compteurs par décision, section « À trier » ;
mots-clés, personnes et métadonnées ; analyse et IA ; annulation et journal des
décisions ; export des décisions (XMP, JSON) ; rapprochement de fichiers déplacés
ou renommés ; toute action sur les fichiers. Les raccourcis `1` à `5` de la
maquette ne sont pas créés.

### Key Entities *(include if feature involves data)*

- **Décision** : le jugement de l'utilisateur sur une photo, parmi « Conserver », « À revoir » et « Rejeter ». « Sans décision » n'est pas une décision enregistrée : c'est l'absence de décision. Une photo a au plus une décision. Elle porte la date de son dernier changement. Elle est une donnée de Culling, distincte des données lues dans les fichiers.
- **Photo** (existante, slice 001) : l'objet auquel la décision se rattache, par son identifiant interne. Une photo supprimée de la liste ne porte plus de décision visible.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur un dossier temporaire d'une trentaine de photos, l'utilisateur attribue les trois décisions à trois photos différentes, d'abord avec les boutons puis avec les raccourcis. Pour chacune, l'aperçu et l'indicateur de la grille disent la même décision.
- **SC-002**: Après fermeture complète puis relance, 100 % des décisions attribuées (au moins trois photos décidées et une ramenée à « Sans décision ») sont retrouvées sur les mêmes photos, et aucune autre photo n'a de décision.
- **SC-003**: Après dix changements de décision successifs sur une même photo, elle porte exactement la dernière, et une seule.
- **SC-004**: Une photo ramenée à « Sans décision » est indiscernable d'une photo jamais évaluée (grille, aperçu, données retrouvées après relance).
- **SC-005**: Après l'essai, chaque fichier du dossier temporaire a le même nom, la même taille et la même date de modification qu'avant, et aucun fichier ni dossier nouveau n'y est apparu (SC-005 de la slice 001, reconduit).
- **SC-006**: Pendant une frappe dans un champ de saisie de substitution (test isolé), et pendant l'ouverture du panneau de choix de dossier (essai manuel), 0 décision change.
- **SC-007**: Sur trente photos, attribuer une décision à l'une d'elles ne change aucune des vingt-neuf autres.
- **SC-008**: Après vingt sélections successives faites aux flèches avec décisions intercalées, chaque aperçu affiche la décision de la photo alors sélectionnée.
- **SC-009**: Le catalogue, après l'essai, ne contient pour cette slice que la table des décisions en plus de celles de la slice 001.

## Assumptions

- **Vocabulaire** : l'utilisateur emploie « Conserver ». La maquette emploie « Garder » et « À garder » ; l'étude emploie `keep` comme code. La spec suit l'utilisateur ; ce n'est pas un changement de décision d'architecture.
- **Symbole de « Rejeter »** : la maquette montre une corbeille. Elle est écartée, parce que « Rejeter » n'est qu'une décision (FR-014). Le choix du symbole est une affaire de plan.
- **Raccourcis `R` et `U`** : la maquette ne donne ni lettre pour « À revoir » ni pour revenir à « Sans décision ». `R` et `U` sont des défauts de cette slice, modifiables avant implémentation sans changer la spec.
- **Passage à la suivante** : la solution simple retenue est une case explicite, désactivée par défaut (FR-017). L'alternative « jamais de passage automatique » reste valable si l'option est jugée inutile : retirer la User Story 4 ne casse rien.
- **Identité** : la décision se rattache à `Photo.id`. Cet identifiant est conservé quand le même chemin est relu, y compris si la taille ou la date changent. Il n'est pas conservé quand un fichier est renommé, déplacé, ou quitte puis revient dans un dossier lisible : la photo devient alors une nouvelle photo « Sans décision ». La décision de l'ancienne photo reste dans le catalogue, inerte, sans jamais s'attacher à une autre photo. Récupérer ces décisions demande le rapprochement de fichiers (`docs/02-architecture.md`, section 7), hors de cette slice. La règle de la slice 001 qui retire du catalogue une photo disparue d'un dossier lisible reste en vigueur.
- **Fichier remplacé sur place, ou disparu puis recréé** : deux cas à ne pas confondre. Un fichier dont le contenu est remplacé au même chemin (écrasé, ou supprimé puis recréé) **sans qu'une découverte l'ait vu absent** reste la même photo et garde sa décision (l'identité est un chemin, pas un contenu). Un fichier qu'une découverte a **vu absent** d'un dossier lisible est retiré du catalogue ; recréé au même chemin, il est une nouvelle photo « Sans décision », et l'ancienne décision reste inerte. L'identité durable n'est pas résolue par cette slice. Limite connue, même chantier d'identité durable, suivi dans `specs/README.md`, « Suivi des chantiers ».
- **Colonnes `lib_id` et `rel_path`** : validées à la revue du 2026-12-01 comme contexte de récupération d'une décision orpheline, cohérent avec la photo référencée. Elles ne sont pas une identité durable et ne déclenchent aucun rapprochement automatique (`data-model.md`).
- **Dossier absent ou inaccessible** : les photos restent listées comme indisponibles (slice 001) et leurs décisions restent lisibles ; il n'y a pas de limite d'identité dans ce cas.
- **Aucune zone de saisie aujourd'hui** : la règle FR-007 sur la saisie est une protection pour la recherche à venir. Elle est vérifiée avec un champ de substitution dans un test isolé.
- **Défilement** : la photo sélectionnée reste entièrement visible, aux flèches comme après une avance automatique ou une sélection posée par le modèle.
- **Raccourcis dans la fenêtre seulement** : les raccourcis sont traités quand la grille a le focus. Ils ne sont pas des commandes globales du menu, pour ne pas intercepter la frappe d'un champ.
- **Décision déjà enregistrée, avance activée** (validé par l'utilisateur le 2026-12-01) : choisir de nouveau la décision déjà active ne change rien et ne réécrit rien (FR-004) mais n'est pas une erreur ; la sélection avance quand même. Cela permet de confirmer un choix. « Sans décision » ne fait jamais avancer, qu'il y ait ou non une décision à retirer.
- **Tests** : les essais manuels de cette slice sont faits par l'utilisateur, avec le vrai clavier. Aucun outil ne doit émettre de touches synthétiques vers le système (voir `quickstart.md`).
- **Limites non vérifiées de la slice 001** (performances, volumes externes, vraies photos HEIC et WebP, EXIF et orientation) : elles restent ouvertes et ne sont pas traitées ici.
