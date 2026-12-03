# Feature Specification: Notation par étoiles

**Feature Branch**: aucune. Documents sur l'arbre courant, répertoire `specs/018-star-rating`. Pas de branche, pas de commit. Le commit local `6828bb0` (barre latérale) reste en place.

**Created**: 2026-12-03

**Status**: Préparée. Non implémentée.

**Input**: Attribuer une note personnelle de 1 à 5 étoiles aux photos, distincte des décisions Conserver / À revoir / Rejeter et des indicateurs techniques. Rangée de cinq étoiles sous les trois boutons de décision, conforme à la maquette. État « Sans note » distinct de toute note. Attribution, modification et effacement. Raccourcis 1–5 et 0 pour effacer, seulement dans les contextes appropriés. Notation de la photo principale en vue agrandie et du volet actif en comparaison. Notation groupée en sélection multiple, état mixte explicite et annulation protégée. Persistance dans le catalogue privé, sans écriture dans les images ou les sidecars. La note Culling reste distincte d'éventuelles étoiles de métadonnées : ne pas les importer ni les écraser implicitement. Par défaut, une notation ne fait pas avancer, afin de pouvoir noter puis décider. Prévoir la migration, les tests temporaires et une démonstration courte. Aucun filtre par étoiles ni nouvelle règle de collection intelligente dans cette slice.

## Vocabulaire

- **Note** : la note personnelle posée dans Culling. Ses états sont « Sans note », ou une valeur entière de 1 à 5.
- **Étoiles** : les cinq commandes de cette note, sous les boutons de décision.
- **Décision** : Conserver, À revoir, Rejeter, ou « Sans décision ».
- **Étoile de fichier** : une éventuelle note déjà écrite dans une image ou un sidecar. Cette slice ne la lit pas et ne l'écrit pas.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Noter la photo sélectionnée (Priority: P1)

La personne regarde une photo et lui donne une note de 1 à 5 étoiles, change cette note, ou la retire. La rangée est sous les trois boutons Conserver, À revoir et Rejeter. « Sans note » est un état visible, différent d'une note et différent de « Sans décision ». La décision déjà posée ne bouge pas. La photo reste sélectionnée : noter ne fait pas passer à la suivante.

**Why this priority**: Sans cette rangée, la notation n'existe pas. C'est le geste que la maquette montre dans le bloc de décision, et celui qui permet de noter puis de décider.

**Independent Test**: Sur une photo sans note et sans décision, un clic sur la troisième étoile affiche trois étoiles et le texte « 3 étoiles ». La décision reste « Sans décision ». La touche 5 passe à cinq étoiles. La touche 0, ou le bouton « Sans note », revient à « Sans note ». Avec l'option d'avance cochée, la sélection ne change pas.

**Acceptance Scenarios**:

1. **Given** une photo sélectionnée sans note, **When** on clique l'étoile de rang n, **Then** les étoiles 1 à n sont pleines, les suivantes sont vides, et le texte dit « 1 étoile » ou « n étoiles ».
2. **Given** une photo notée 2, **When** on clique la quatrième étoile, **Then** la note devient 4. L'ancienne note n'est plus affichée.
3. **Given** une photo notée 4, **When** on clique « Sans note » ou on presse 0, **Then** les cinq étoiles sont vides et le texte dit « Sans note ». Ce texte ne dit pas « zéro ».
4. **Given** une photo déjà notée 3, **When** on redemande 3, **Then** l'affichage reste « 3 étoiles » et l'enregistrement n'est pas réécrit.
5. **Given** une photo « Conservée » et notée 2, **When** on passe la note à 5, **Then** la décision reste « Conservée ». **When** on efface la décision, **Then** la note reste 5.
6. **Given** l'option « Passer à la photo suivante après une décision » cochée, **When** on note ou on efface une note, **Then** la même photo reste sélectionnée. **When** on choisit ensuite Conserver, À revoir ou Rejeter, **Then** l'avance existante a lieu une fois, comme aujourd'hui.
7. **Given** le clavier dans un champ de saisie, une feuille ouverte, un panneau modal, une fenêtre qui n'est pas au premier plan, aucune photo sélectionnée, une répétition de touche, ou une touche Commande, Option ou Contrôle, **When** on produit 1, 2, 3, 4, 5 ou 0, **Then** aucune note ne change. Dans un champ, le chiffre est saisi.
8. **Given** la grille au clavier, une photo sélectionnée, et aucune des situations du scénario 7, **When** on produit 1, 2, 3, 4 ou 5, **Then** la note correspondante est posée. **When** on produit 0, **Then** la note est effacée.
9. **Given** l'enregistrement échoue, **When** la note vient d'être demandée, **Then** un message non modal le dit, la note affichée reste celle déjà enregistrée, et la sélection ne change pas.
10. **Given** la fenêtre à sa taille minimale, **When** la rangée est visible, **Then** elle reste sous les trois boutons et au-dessus de « Sans décision », et la fenêtre ne s'élargit pas.

---

### User Story 2 - Retrouver la note, sans toucher aux fichiers (Priority: P2)

La personne quitte l'application et la rouvre. Chaque note est encore là, sur la même photo. Une photo jamais notée est « Sans note ». Les photos, les sidecars et les dossiers n'ont pas changé. Une étoile déjà écrite dans un fichier ne devient pas la note Culling, et la note Culling n'est pas écrite dans le fichier.

**Why this priority**: Une note qui disparaît au relancement, ou qui réécrit un fichier, trahit le tri. La séparation avec les métadonnées évite d'écraser le travail fait dans un autre outil.

**Independent Test**: Noter trois photos, en effacer une, quitter, rouvrir le même catalogue : les deux notes restantes sont là, la troisième est « Sans note », les décisions sont identiques, et les fichiers du dossier ont les mêmes octets. Une photo dont le fichier contient déjà une étoile s'ouvre « Sans note » tant que personne ne la note dans Culling.

**Acceptance Scenarios**:

1. **Given** des notes posées dans une session, **When** on rouvre le catalogue, **Then** chaque photo notée montre la même note, et chaque photo non notée montre « Sans note ».
2. **Given** un catalogue déjà utilisé avant cette fonction, **When** on l'ouvre, **Then** toutes les photos sont « Sans note » et chaque décision précédente est inchangée.
3. **Given** une séance de notations, **When** on compare le dossier de photos à son état de départ, **Then** aucun fichier n'a été modifié, ajouté, renommé ni supprimé.
4. **Given** une photo dont le fichier ou le sidecar porte une étoile, **When** on l'affiche avant toute note Culling, **Then** l'état est « Sans note ». Cette étoile de fichier n'est ni affichée comme note Culling, ni modifiée.
5. **Given** une note Culling de 4 et une étoile de fichier différente, **When** on change la note Culling, **Then** le fichier et le sidecar restent intacts.
6. **Given** deux bibliothèques qui contiennent le même nom de fichier, **When** on note une photo de l'une, **Then** l'autre bibliothèque ne reçoit pas cette note.

---

### User Story 3 - Noter dans la vue agrandie et dans la comparaison (Priority: P3)

La personne note sans revenir à la grille. En vue agrandie, la note est celle de la photo affichée. En comparaison, la note est celle du volet actif. L'autre volet ne change pas.

**Why this priority**: Le tri se fait souvent en grand ou côte à côte. Une note posée sur la mauvaise photo serait pire que l'absence de note dans ces vues.

**Independent Test**: Ouvrir une photo, presser 4 : la note 4 est celle de cette photo au retour à la grille. Ouvrir une comparaison, activer le second volet, presser 2 : seul ce volet passe à 2. Aucun de ces gestes ne change la photo sélectionnée au titre de l'avance automatique.

**Acceptance Scenarios**:

1. **Given** la vue agrandie d'une photo, **When** on note 4 par le clic ou par la touche 4, **Then** cette photo est notée 4. Au retour à la grille, la même note est affichée.
2. **Given** une comparaison, **When** le volet actif change, **Then** la rangée montre la note de ce volet, ou « Sans note » s'il n'en a pas.
3. **Given** deux volets notés différemment, **When** on note le volet actif, **Then** l'autre volet garde sa note.
4. **Given** la vue agrandie ou la comparaison, **When** on note, **Then** la sélection n'avance pas. Les décisions déjà possibles dans ces vues restent possibles et continuent de suivre leurs règles, y compris l'avance après une décision au retour dans la grille.
5. **Given** les mêmes interdictions que pour la grille (champ, feuille, panneau, modificateur, répétition, fenêtre inactive), **When** on presse un chiffre, **Then** aucune note ne change.

---

### User Story 4 - Noter un ensemble, voir un mélange, pouvoir annuler (Priority: P4)

La personne sélectionne plusieurs photos et leur donne la même note, ou retire leur note, en un geste. Si les notes de départ diffèrent, l'écran le dit et ne présente aucune étoile comme si elle était celle de tout le monde. Si le geste a changé au moins une note, elle peut annuler. Cette annulation ne réécrit rien si une note ou une décision a été enregistrée entre-temps.

**Why this priority**: La sélection multiple existe déjà pour les décisions. Sans état mixte, une rangée pourrait mentir. Sans annulation protégée, un raccourci sur un grand ensemble effacerait des notes distinctes.

**Independent Test**: Sélectionner une photo notée 5, une notée 1 et une sans note. Le texte annonce un mélange et aucune étoile n'est marquée comme choix commun. Presser 3 note les trois à 3 et propose Annuler. Annuler les rend à 5, 1 et « Sans note ». Noter ensuite une seule de ces photos, puis annuler le groupe : les notes restent celles d'après ce dernier enregistrement.

**Acceptance Scenarios**:

1. **Given** au moins deux photos sélectionnées avec des notes différentes, ou certaines sans note, **When** on regarde la rangée, **Then** aucune étoile n'est le choix du groupe, « Sans note » n'est pas marqué comme choix du groupe, et le texte énumère les notes présentes avec leur nombre.
2. **Given** ce mélange, **When** on choisit 4, **Then** chaque photo encore présente de la sélection du geste passe à 4. Celles qui étaient déjà à 4 ne sont pas réécrites.
3. **Given** un groupe tout entier à 2, **When** on regarde la rangée, **Then** elle montre 2 étoiles, comme pour une seule photo notée 2.
4. **Given** un groupe tout entier sans note, **When** on regarde la rangée, **Then** « Sans note » est l'état du groupe.
5. **Given** une notation de groupe qui a changé au moins une photo, **When** on annule avant tout autre enregistrement de note ou de décision, **Then** chaque photo retrouve sa note d'avant, y compris « Sans note ».
6. **Given** une annulation encore proposée, **When** une note ou une décision est enregistrée après le geste, **Then** l'annulation ne modifie plus rien.
7. **Given** une photo de la cible absente au moment d'écrire, **When** le geste s'applique aux autres, **Then** les autres sont notées et l'absence est dite. **Given** une erreur d'enregistrement, **When** le geste échoue, **Then** aucune photo du geste n'a changé de note.
8. **Given** une sélection de deux photos ou plus, **When** on note le groupe, **Then** la sélection ne se réduit pas et n'avance pas.
9. **Given** une seule photo sélectionnée, **When** on note, **Then** le comportement est celui de l'histoire 1, sans bouton d'annulation de groupe.

---

### Edge Cases

- Aucune photo sélectionnée : la rangée ne pose rien. Les touches 0 à 5 ne posent rien.
- La photo disparaît entre le geste et l'enregistrement : rien n'est écrit pour elle, le message le dit, la sélection ne change pas.
- « Sans note » sur une photo déjà sans note : rien n'est réécrit.
- 0 sur un groupe où certaines photos sont déjà sans note : seules les photos notées changent ; l'annulation n'est proposée que si au moins une a changé.
- Une notation d'une seule photo ne propose pas l'annulation de groupe. Une décision groupée et une notation groupée ne s'annulent pas l'une l'autre : seul le dernier geste groupé qui a changé quelque chose reste annulable, et seulement tant qu'aucun enregistrement de note ou de décision n'a suivi.
- Deux bibliothèques, le même nom de fichier : les notes ne se mélangent pas.
- Fichier renommé ou déplacé au point de devenir une autre photo : la nouvelle photo est « Sans note ». L'ancienne note, s'il en reste une hors écran, n'est pas réattribuée. Un fichier remplacé sur place sans avoir été vu absent garde sa photo et donc sa note. Ce sont les limites d'identité déjà connues, inchangées.
- Un rapprochement qui conserve le même identifiant de photo conserve la note, y compris après un renommage ou un déplacement déjà reconnu. Un rattachement manuel qui trouve deux notes différentes les présente avant d'écrire : rien n'est écrasé en silence. Une seule des deux notes est gardée telle quelle. Deux notes égales gardent celle du départ et mettent l'autre de côté. Défaire restitue la note mise de côté. Défaire refuse, sans rien écrire, si une modification ultérieure rendrait cette restitution conflictuelle. Une note plus ancienne que l'observation qui a écarté la photo n'est pas appliquée au fichier retrouvé. Un nouvel identifiant, sans rattachement, reste « Sans note ».
- Changement de bibliothèque, de vue, de filtre, de collection ou de personne : la note affichée est celle des photos de la vue, jamais celle d'une autre bibliothèque.
- Indicateurs techniques, mots-clés, personnes, collections : une notation ne les modifie pas, et leur lecture ne pose pas de note.
- La maquette montre aussi des étoiles sous les vignettes, des filtres et une collection « cinq étoiles ». Cette slice ne les réalise pas.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Le bloc de décision montre une rangée de cinq étoiles sous les trois boutons Conserver, À revoir et Rejeter, et au-dessus de « Sans décision ». La rangée est celle de la maquette pour cet emplacement : des étoiles, pas un verdict de qualité et pas un indicateur technique.
- **FR-002**: Les seuls états de note sont « Sans note » et une note entière de 1, 2, 3, 4 ou 5. « Sans note » n'est pas une note de zéro, n'est pas « Sans décision », et n'est pas une étoile vide comptée comme valeur.
- **FR-003**: La personne peut poser une note, la remplacer par une autre, et l'effacer. Le clic sur l'étoile de rang n pose n. Le bouton « Sans note » et la touche qui produit 0 effacent. Redemander l'état déjà enregistré ne réécrit pas.
- **FR-004**: Les raccourcis de note sont les caractères produits 1, 2, 3, 4, 5 et 0. Ils agissent seulement quand le clavier sert à trier : vue qui porte le clavier au premier plan, une photo sélectionnée, ni champ de saisie, ni feuille, ni panneau modal, ni répétition, ni Commande, ni Option, ni Contrôle. Maj n'est pas à elle seule une interdiction, afin qu'un clavier qui produit le chiffre avec Maj puisse noter. Dans un champ, le chiffre est du texte.
- **FR-005**: La note enregistrée est celle de la photo visée au moment du geste. Un changement de sélection pendant l'enregistrement ne déplace pas la note.
- **FR-006**: Une note et une décision sont deux faits indépendants. Poser, modifier ou effacer l'un laisse l'autre tel quel.
- **FR-007**: Une notation ne fait jamais passer à la photo suivante, que l'option d'avance soit cochée ou non, dans la grille, dans un groupe, dans la vue agrandie et dans la comparaison. L'option existante continue de ne parler que d'une décision. Aucune nouvelle option n'est ajoutée. Le texte d'aide dit qu'une note ne fait pas avancer, pour qu'on puisse noter puis décider.
- **FR-008**: En vue agrandie, la rangée note la photo affichée. En comparaison, elle note le volet actif et laisse l'autre volet inchangé. Il n'y a pas une seconde rangée.
- **FR-009**: Avec deux photos ou plus, le geste note toute la sélection fixée au moment du geste, dans l'ordre où ces photos sont affichées, sans en ajouter après coup. L'état commun se voit comme pour une seule photo. L'état mixte nomme chaque note présente et son nombre, ne marque aucune étoile comme choix du groupe, et ne marque pas « Sans note » comme choix du groupe.
- **FR-010**: Une notation de groupe qui a changé au moins une photo peut être annulée une fois, par le bouton Annuler et par l'annulation déjà offerte au clavier quand la grille l'a. L'annulation rétablit les notes d'avant, y compris « Sans note ». Elle ne modifie rien si une note ou une décision a été enregistrée depuis. Elle ne rétablit pas une décision, et l'annulation d'une décision ne rétablit pas une note.
- **FR-011**: Une photo absente au moment d'écrire est ignorée et signalée ; les autres notes du même geste sont enregistrées. Toute autre erreur annule le geste entier : aucune note de ce geste n'est enregistrée, le message est non modal, la sélection ne change pas.
- **FR-012**: Les notes sont retrouvées après fermeture et réouverture du catalogue privé. Un catalogue déjà utilisé s'ouvre avec toutes les photos « Sans note » et avec ses décisions intactes.
- **FR-013**: Noter ne modifie, ne crée, ne renomme et ne supprime aucun original, sidecar, dossier de photos ni fichier `.mediahub/`.
- **FR-014**: Une étoile lue dans un fichier ou un sidecar n'est pas importée comme note, n'est pas affichée comme note Culling, et n'est pas écrasée. La note Culling n'est pas écrite dans ces fichiers.
- **FR-015**: L'état de la note se comprend sans la couleur seule : le nombre d'étoiles pleines, le texte « Sans note » ou « n étoile(s) », et, en mélange, la phrase qui énumère les notes. « Rejeter » continue de ne pas supprimer la photo.
- **FR-016**: La taille minimale de la fenêtre et la répartition en trois colonnes restent celles d'aujourd'hui.
- **FR-017**: Le rappel des raccourcis en bas de fenêtre inclut 1 à 5 pour noter et 0 pour « Sans note », sans ajouter de filtre ni de compteur.

### Hors périmètre

- Filtre par étoiles, section « À trier » par note, compteur d'étoiles dans la barre latérale.
- Nouvelle règle de collection intelligente, y compris une collection « cinq étoiles ». Les règles par mot-clé existantes restent.
- Étoiles ou note sous les vignettes. La pastille de décision reste la seule marque de la grille.
- Lecture, affichage ou reprise d'une étoile de métadonnées. L'affichage à part et la reprise explicite restent un suivi.
- Écriture d'une note dans une image, un sidecar ou un export.
- Préférence séparée pour avancer après une note.
- Demi-étoiles, note au-dessus de 5, note en dessous de 1 autre que l'effacement.
- Annulation d'une notation d'une seule photo.
- Changement des indicateurs techniques, des mots-clés, des personnes, des collections et des décisions au-delà de ce que FR-006 et FR-007 préservent.
- Nouvelle identité des photos.

### Key Entities *(include if feature involves data)*

- **Note personnelle**: fait attaché à une photo de la bibliothèque. Absente, ou égale à 1, 2, 3, 4 ou 5. Une photo a au plus une note. Elle survit au relancement. Elle n'est ni une décision, ni un indicateur technique, ni une étoile de fichier.
- **Décision**: Conserver, À revoir, Rejeter, ou l'absence de décision. Inchangée par une note.
- **Étoile de fichier**: valeur éventuellement présente dans une image ou un sidecar. Elle n'est pas lue ni écrite par cette slice, et elle ne remplit pas la note personnelle.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur une photo sélectionnée, poser une note, la changer, puis l'effacer se fait en trois gestes, chacun visible tout de suite, sans quitter la photo.
- **SC-002**: Après fermeture et réouverture, chacune des notes posées pendant l'essai est encore affichée, et chacune des photos laissées sans note l'est encore.
- **SC-003**: Avec l'avance après décision activée, dix notations de suite laissent la sélection sur la même photo ; la décision qui suit avance encore d'une photo, une fois.
- **SC-004**: Dans une comparaison, la note du volet inactif reste identique après cinq notations du volet actif.
- **SC-005**: Un groupe dont les notes diffèrent montre un état mixte sans étoile choisie pour tout le groupe. Un geste aligne les photos encore présentes. L'annulation les rend à leurs notes de départ. Après un enregistrement ultérieur, l'annulation ne change aucune de ces notes.
- **SC-006**: Après une séance qui note au moins vingt photos, le dossier de photos a les mêmes fichiers et les mêmes octets qu'avant.
- **SC-007**: Une photo dont le fichier porte une étoile, et qu'on n'a pas notée dans Culling, s'affiche « Sans note » à l'ouverture, au relancement et après une actualisation des mots-clés.
- **SC-008**: Vingt chiffres saisis dans un champ de texte ne produisent aucune note. Les raccourcis de décision P, R, X et U restent ceux d'aujourd'hui.
- **SC-009**: Un catalogue qui avait des décisions avant cette fonction les retrouve toutes, et toutes ses photos s'ouvrent « Sans note ».
- **SC-010**: À la largeur minimale de la fenêtre, la rangée reste dans la colonne de droite, sous les trois boutons, et la fenêtre garde sa taille minimale.

## Assumptions

- Le bouton « Sans note », sous les étoiles et au-dessus de « Sans décision », est le moyen visible d'effacer. Cliquer sur l'étoile de la note actuelle ne l'efface pas : cela redemande la même note.
- L'avance après une notation est définie : elle n'a pas lieu. Ce n'est pas une question ouverte, et ce n'est pas une seconde case à cocher.
- Les étoiles sous les vignettes, le filtre et la collection intelligente sur la note sont reportés au suivi. La maquette les montre ; cette slice ne réalise que la rangée du bloc de décision.
- L'étoile de fichier n'est ni affichée ni reprise. L'afficher à part et la reprendre par un geste explicite restent au suivi.
- La note suit l'identifiant de photo déjà utilisé pour les décisions, et elle est protégée comme une décision lors d'un rapprochement : même identifiant, note conservée ; conflit présenté avant un rattachement manuel ; restitution à l'annulation ; refus si un enregistrement plus récent rendrait la restauration conflictuelle. Aucune colonne `lib_id` ou `rel_path` n'est ajoutée sur la note. La version des preuves de rapprochement ne change pas : les champs de note sont absents des preuves déjà enregistrées.
- L'annulation protégée concerne la notation groupée, sur le modèle de l'annulation des décisions groupées : un niveau, refusée sans écriture si quelque chose a été enregistré depuis. Une photo seule ne gagne pas d'annulation.
- Le chiffre reconnu est le caractère produit, pas l'emplacement physique de la touche. Les essais manuels se font sur le clavier de la personne.
- Aucune confirmation ne précède une notation de groupe. L'annulation est la protection, comme pour une décision de groupe.
- Les essais automatiques utilisent des dossiers temporaires et des images synthétiques. La démonstration est courte et ne remplace pas ces essais. La commande pour ouvrir l'application reste `./Scripts/run-app.sh`.
- L'apparence suit la maquette pour la place de la rangée et les teintes déjà utilisées par l'application. Le vert de la maquette, lié à un verdict ou à une coche, n'est pas repris pour les étoiles.
