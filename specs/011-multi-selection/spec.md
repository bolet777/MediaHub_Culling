# Feature Specification: Sélection multiple et actions groupées

**Feature Branch**: `011-multi-selection`

**Created**: 2026-12-02

**Status**: **Close le 2026-12-02** : implémentée et testée automatiquement ; **cinq contrôles manuels réalisés et réussis par l'utilisateur le 2026-12-02** (sans détail communiqué, distincts des tests, voir `verification.md`). Commit local dédié, aucun push. Slice qui suit la **010** (comparaison, close et commitée le 2026-12-02, `58c0952`) et la **005** (collections manuelles) ; elle **réutilise** les décisions de la **002**, la grille de la **001** et les transitions de la **009** et de la **010** sans en changer les règles (sauf celles que la section « Seules modifications de règle existante » énumère).

**Input**: User description : « Je peux sélectionner plusieurs photos dans la grille pour leur appliquer une décision ou les ajouter à une collection manuelle, sans modifier les fichiers originaux. » Périmètre : sélection par clic, ⌘-clic, ⇧-clic et ⌘A ; compteur ; désélection simple ; décisions groupées (Conserver, À revoir, Rejeter, Sans décision) ; ajout groupé à une collection manuelle sans doublons. **Hors périmètre** : suppression de fichiers, déplacement, export, glisser-déposer, modification de métadonnées, **retrait groupé d'une collection (reporté, voir D1)**, extension au clavier par ⇧ + flèches (reportée, voir D2), « nouvelle collection avec la sélection » (reporté, voir D3).

Cette slice n'ajoute **ni table, ni migration, ni préférence, ni écriture sur un fichier** : le catalogue reste en `v7`. Les décisions s'écrivent dans `cull_decision` et les appartenances dans `cull_member`, **comme aujourd'hui**, mais **plusieurs photos par transaction**.

## Vocabulaire (à tenir dans les textes, le code et les tests)

- **Sélection** : l'ensemble des photos que la personne a désignées dans la grille. **Jamais** une photo qui n'est pas affichée (invariant S1). Elle est **en mémoire seulement**, jamais enregistrée, jamais confondue avec la marque « À comparer », une décision ou une collection.
- **Photo principale** : **une** photo de la sélection, celle que montrent l'aperçu et les panneaux de la photo (mots-clés, personnes, informations). C'est **la photo sélectionnée** des slices 001 à 010 (`selectedPhotoID`). Avec une seule photo sélectionnée, la photo principale **est** la sélection : rien ne change pour la personne. Avec plusieurs, elle est signalée par un **cadre épais** ; les autres photos de la sélection portent une **pastille cochée** (jamais la couleur seule).
- **Ancre** : la photo à partir de laquelle ⇧-clic calcule une plage. Toujours une photo de la sélection (S3).
- **Cible** : la liste **ordonnée et sans doublon** des identifiants que reçoit une action groupée, **fixée au déclenchement** (FR-015). Elle n'est jamais relue ensuite.
- **Action groupée** : une décision (Conserver, À revoir, Rejeter, Sans décision) ou un ajout à une collection manuelle, appliqués à une cible de **deux photos ou plus**. Avec une seule photo, le chemin de la 002 et de la 005 reste **le même** (FR-030).
- **État mixte** : la cible n'a **pas** toutes la même décision. Il est dit comme tel (FR-021).
- **Message de résultat** : la ligne **non modale**, au-dessus de la grille, qui dit ce qu'une action groupée a fait, avec les photos ignorées, et qui porte « Annuler » pour une décision (FR-027).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Sélectionner plusieurs photos, voir combien, revenir à une seule (Priority: P1) 🎯 MVP

Dans la grille, **clic** sélectionne **une** photo (comme aujourd'hui). **⌘-clic** ajoute ou retire une photo. **⇧-clic** sélectionne **la plage** entre l'ancre et la photo cliquée, dans l'ordre de la grille affichée ; **⌘⇧-clic** ajoute la plage à la sélection. **⌘A**, la grille ayant le focus, sélectionne **toutes les photos affichées** (vue et filtre courants). Un **compteur** dit « 12 photos sélectionnées sur 240 affichées ». **Échap** revient à la photo principale seule. Les flèches, sans modificateur, **ramènent à une seule photo** : celle qui suit la photo principale, comme aujourd'hui.

L'aperçu et les panneaux de photo montrent la **photo principale**, nommée comme telle (« Photo principale : nom »). Rien n'est écrit : cette histoire **ne touche ni décision, ni collection, ni fichier**.

**Why this priority** : sans sélection fiable, aucune action groupée n'est sûre. Essayable seule : elle ne produit aucune écriture.

**Independent Test** : sur la démonstration de `quickstart.md`, sélectionner par clic, ⌘-clic, ⇧-clic et ⌘A, lire le compteur, appuyer sur Échap ; le catalogue et le dossier n'ont **pas changé** (écritures comptées à zéro, empreinte du dossier).

**Acceptance Scenarios** :

1. **Given** une photo A sélectionnée, **When** l'utilisateur clique une photo B, **Then** la sélection est `{B}`, B est principale et ancre (comportement actuel).
2. **Given** `{A}`, **When** l'utilisateur ⌘-clique B puis C, **Then** la sélection est `{A, B, C}`, **C est principale** (la dernière ajoutée) et ancre.
3. **Given** `{A, B, C}` avec C principale, **When** l'utilisateur ⌘-clique C, **Then** C quitte la sélection, **la principale devient B** (la plus récemment ajoutée encore présente), l'ancre aussi. Si l'utilisateur ⌘-clique la **dernière** photo restante, la sélection est **vide** (plus de photo principale, l'aperçu se vide comme aujourd'hui).
4. **Given** l'ancre sur la photo n° 3 de la grille affichée, **When** l'utilisateur ⇧-clique la photo n° 7, **Then** la sélection est les photos n° 3 à 7 **dans l'ordre de la grille affichée** (filtre appliqué), la n° 7 est principale, **l'ancre reste la n° 3**. Un second ⇧-clic sur la n° 5 **remplace** la plage par les n° 3 à 5. Avec une ancre à droite de la cible, la plage est la même, prise **à l'envers**.
5. **Given** `{A}` et la photo n° 20 cliquée avec ⌘⇧, **Then** la plage de l'ancre à la n° 20 est **ajoutée** à la sélection existante ; la n° 20 est principale, l'ancre ne change pas.
6. **Given** aucune ancre (rien de sélectionné, ou ancre sortie de la grille), **When** l'utilisateur ⇧-clique une photo, **Then** le geste vaut un clic simple.
7. **Given** la grille avec le focus, **When** l'utilisateur appuie sur ⌘A, **Then** **toutes** les photos affichées sont sélectionnées ; la photo principale **ne change pas** si elle existe, sinon c'est la **première** photo affichée ; l'ancre est la principale ; l'aperçu ne bascule sur aucune autre photo. Une grille vide : rien. Un champ de saisie actif, une feuille, un panneau modal, ou le focus ailleurs que dans la grille : **⌘A ne touche pas la sélection** (FR-026).
8. **Given** une sélection de plusieurs photos, **When** l'utilisateur appuie sur Échap (sans marque « À comparer »), **Then** la sélection devient la **photo principale seule**. Avec une marque, Échap **retire d'abord la marque** (règle de la 010) ; un second Échap réduit la sélection.
9. **Given** une sélection de plusieurs photos, **When** l'utilisateur appuie sur une flèche (sans modificateur), **Then** la sélection devient **la seule voisine de la photo principale** (calculée comme aujourd'hui), la grille défile. **⇧ + flèche** se comporte **comme la flèche seule** (D2) ; aucune plage ne s'étend au clavier.
10. **Given** un clic sur une zone vide de la grille, **Then** la sélection est vidée (comportement actuel) ; avec ⌘ ou ⇧ tenu, **rien ne change**.
11. **Given** une sélection de plusieurs photos, **Then** le compteur est visible **et** annoncé à l'accessibilité ; le panneau de droite affiche la **même** valeur ; avec une seule photo, **aucun compteur** n'apparaît (rien de plus qu'aujourd'hui).

---

### User Story 2 - Décider pour toutes les photos sélectionnées, en voyant l'état de départ (Priority: P2)

Avec **deux photos ou plus** sélectionnées, `P` (Conserver), `R` (À revoir), `X` (Rejeter) et `U` (Sans décision), ou les **quatre boutons** du panneau de droite, appliquent la décision **à toutes les photos de la cible**, en **une seule transaction**. Le panneau de droite ne montre plus la décision d'**une** photo : il montre l'**état du groupe**, soit « Toutes : conservées », soit « **Décisions variées** : conservées 5 · à revoir 2 · sans décision 3 ». Aucun bouton n'est présenté comme actif quand l'état est mixte.

Un **message de résultat** dit ce qui s'est passé (« 12 photos rejetées. 3 l'étaient déjà. ») et propose **Annuler** (rétablit les décisions d'avant pour **ces** photos, tant qu'aucune autre décision n'a été écrite). **Aucune avance automatique** ne suit une action groupée ; la sélection **ne change pas**.

**Why this priority** : c'est le gain principal de la demande (trier vite). Elle dépend de la sélection de l'US1.

**Independent Test** : sélectionner 6 photos d'états différents (démonstration), lire l'état mixte, appuyer sur `X`, relire les décisions : les 6 sont rejetées, **aucune autre** photo n'a changé, l'avance n'a rien déplacé ; « Annuler » rétablit les 6 états d'avant.

**Acceptance Scenarios** :

1. **Given** 6 photos sélectionnées dont 2 conservées, 1 à revoir et 3 sans décision, **When** le panneau s'affiche, **Then** il dit « Décisions variées : conservées 2 · à revoir 1 · sans décision 3 » et **aucun** des quatre boutons n'est marqué actif.
2. **Given** 6 photos toutes conservées, **Then** le panneau dit « Toutes : conservées » et « Conserver » est marqué actif.
3. **Given** la sélection ci-dessus, **When** l'utilisateur appuie sur `X`, **Then** les 6 photos sont rejetées **dans une seule transaction**, **aucune** autre photo n'a changé (même pas une voisine), la sélection est **inchangée**, l'option d'avance **n'a aucun effet** (sa valeur enregistrée n'est pas touchée), le message dit « 6 photos rejetées. », et le clavier reste à la grille.
4. **Given** 5 photos déjà rejetées sur 6, **When** `X`, **Then** une **seule** photo est écrite, les 5 autres ne sont **pas réécrites** (date intacte) ; le message dit « 6 photos rejetées. 5 l'étaient déjà. » ; **aucune** écriture ne se produit si les 6 le sont déjà (« Rien à changer : les 6 photos étaient déjà rejetées. »).
5. **Given** 6 photos de décisions variées, **When** `U` (Sans décision), **Then** **seules** les lignes de décision de ces 6 photos sont retirées : **ni** appartenance à une collection, **ni** mot-clé, **ni** fichier, **ni** autre photo n'est touché.
6. **Given** une erreur d'écriture, **When** une action groupée est lancée, **Then** **aucune** des photos n'est modifiée (transaction annulée), le message d'erreur non modal dit « Les décisions n'ont pas pu être enregistrées : … Aucune des 6 photos n'a été modifiée. », la sélection et l'état affiché sont inchangés.
7. **Given** une action groupée terminée, **When** l'utilisateur change la sélection, **Then** le **message de résultat reste** et « Annuler » vise **toujours les mêmes photos** (la cible fixée), pas la sélection actuelle.
8. **Given** « Annuler » disponible, **When** une **autre** décision est écrite (une photo ou un groupe), ou la bibliothèque change, ou le message est fermé, **Then** « Annuler » **disparaît** : on ne rétablit jamais par-dessus une décision plus récente.
9. **Given** une seule photo sélectionnée, **When** `P` `R` `X` `U`, **Then** le comportement de la 002 est **identique** (écriture d'une photo, avance automatique si l'option est active) ; **aucun** message de résultat n'apparaît.
10. **Given** un champ de saisie actif, une feuille ou un panneau modal ouverts, la fenêtre inactive, ou une répétition de touche, **When** l'utilisateur appuie sur `P` `R` `X` `U`, **Then** **rien** ne se passe (même garde que la 002).

---

### User Story 3 - Ajouter toutes les photos sélectionnées à une collection manuelle (Priority: P3)

Avec plusieurs photos sélectionnées, le bloc « Collections » du panneau de droite devient **« Ajouter la sélection à une collection »** : un menu liste les collections manuelles de la bibliothèque. Choisir une collection ajoute **toutes** les photos de la cible, **sans doublon**, en **une seule transaction**. Le message dit « 12 photos ajoutées à « Lieux ». 3 y étaient déjà. ». La sélection et la vue **ne changent pas**.

**Le retrait groupé n'existe pas dans cette slice** (D1) : avec plusieurs photos, **aucun** bouton « Retirer » ne s'applique à la seule photo principale (FR-024).

**Why this priority** : c'est la seconde moitié de la demande ; elle réutilise le mécanisme de l'US2 (cible fixée, transaction, message). Séparable de l'US2 : **point de coupe** de `tasks.md`.

**Independent Test** : créer une collection manuelle, sélectionner 8 photos dont 2 déjà membres, ajouter : 6 membres de plus, **0 doublon**, les 2 membres gardent leur date d'ajout ; les décisions et les fichiers sont inchangés.

**Acceptance Scenarios** :

1. **Given** 8 photos sélectionnées dont 2 déjà dans « Lieux », **When** l'utilisateur choisit « Lieux », **Then** 6 sont ajoutées, **aucun doublon**, les 2 membres existants gardent **date et chemin copié**, le message dit « 6 photos ajoutées à « Lieux ». 2 y étaient déjà. ».
2. **Given** les 8 photos déjà membres, **Then** rien n'est écrit et le message dit « Rien à ajouter : les 8 photos sont déjà dans « Lieux ». ».
3. **Given** une collection **affichée** comme vue courante, **When** on y ajoute la sélection, **Then** la grille affichée s'enrichit **par l'observation existante** ; la sélection n'est **pas modifiée** (les photos ajoutées étaient déjà affichées ailleurs, jamais ici).
4. **Given** une collection supprimée ou devenue non manuelle entre l'ouverture du menu et le choix, ou une photo d'une **autre** bibliothèque, **Then** **rien** n'est ajouté (transaction annulée), le message le dit : « Rien n'a été ajouté. ».
5. **Given** une photo de la cible disparue du catalogue entre la sélection et l'ajout, **Then** elle est **ignorée et dite** (« 1 photo n'existe plus : ignorée. »), les autres sont ajoutées.
6. **Given** une seule photo sélectionnée, **Then** le bloc « Collections » de la 005 est **identique** à aujourd'hui (liste, « Retirer », menu « Ajouter à une collection… »).

---

### User Story 4 - Rester correct quand la vue, les photos ou les écrans changent (Priority: P4)

La sélection **ne survit jamais en cachette** : changer de vue, de filtre, de bibliothèque ou actualiser ne laisse **jamais** une photo invisible dans la cible. La vue agrandie et la comparaison restent **à une seule photo** et ne changent pas silencieusement.

**Why this priority** : ce sont les garanties qui rendent l'US1 à l'US3 sûres. Elles sont testées dès l'US1 ; cette histoire les regroupe pour la vérification et le point d'arrêt.

**Acceptance Scenarios** :

1. **Given** une sélection de plusieurs photos, **When** l'utilisateur change de **bibliothèque, période, collection, personne ou filtre de mot-clé**, **Then** la sélection devient **la photo principale seule si elle est affichée dans la nouvelle vue, sinon vide** ; **jamais** une photo masquée n'y reste (S1).
2. **Given** une sélection de plusieurs photos, **When** une **actualisation** (arrivée ou disparition de fichiers, observation de la collection) change la grille affichée, **Then** la sélection devient **son intersection avec la grille affichée** : les photos disparues en sortent, les autres restent, **aucune photo n'est ajoutée** ; si la photo principale a disparu, la principale devient la photo la plus récemment ajoutée **encore présente**, jamais une photo hors de la sélection.
3. **Given** une sélection de plusieurs photos, **When** l'utilisateur appuie sur Espace ou double-clique une photo, **Then** la **vue agrandie** s'ouvre sur la photo principale (ou la photo double-cliquée, devenue seule sélectionnée par le premier clic) et **la sélection devient cette seule photo** (documenté, D4) ; la vue agrandie reste **à une seule photo**, ses touches et ses décisions sont celles de la 009.
4. **Given** une sélection de plusieurs photos, **When** l'utilisateur appuie sur `C`, **Then** **rien** ne se passe (la comparaison porte sur **une** photo marquée et **une** photo choisie) ; la marque existante n'est **ni posée ni retirée** ; avec **une** seule photo sélectionnée, `C` agit comme dans la 010.
5. **Given** la comparaison ouverte, **Then** la sélection est **la photo active seule** (C2 de la 010) ; ⌘A et les gestes de la grille ne sont pas disponibles (la grille n'est pas affichée).
6. **Given** une action groupée lancée, **When** la sélection, la vue ou la bibliothèque changent pendant ou après l'écriture, **Then** les photos écrites sont **exactement** celles de la cible fixée au déclenchement (FR-015).
7. **Given** une photo de la cible absente du catalogue au moment de l'écriture, **Then** elle est ignorée **et dite**, les autres sont écrites ; aucun succès partiel **silencieux** (FR-018).

### Edge Cases

- **⌘A sur une grille de 20 000 photos** : le temps n'est ni garanti ni asserté ; **mesuré sur demande** (T004). La limite à 100 000 photos est **non vérifiée**.
- **Sélection d'une photo illisible ou indisponible** (état de la 001) : elle peut être sélectionnée et décidée ou ajoutée comme aujourd'hui (la décision ne dépend pas du fichier) ; le message ne distingue pas ces états.
- **Photo mise à part et en attente de rapprochement** (008) : une décision ou un ajout la concerne **comme aujourd'hui** (aucune règle de la 008 n'est modifiée).
- **Doublons dans la cible** : impossibles (ensemble) ; l'API les écarte quand même (premier gagne).
- **Cible vide ou d'une seule photo** : aucune action groupée ; le chemin de la 002 et de la 005 s'applique.
- **Même touche répétée (`X` maintenue)** : la répétition est ignorée par la garde (comme la 002).
- **Focus dans le panneau** (clic sur un bouton ou le menu) : les boutons agissent sur la cible ; **aucune touche** de la slice n'agit tant que le focus n'est pas à la grille ; le clavier **revient à la grille** après chaque action (comme la 002).
- **Fenêtre à la largeur minimale** : le panneau de groupe, le compteur et le message tiennent **sans chevauchement** (états mixtes à quatre valeurs, nom de collection long, tronqué).
- **Défilement** : ⇧-clic hors zone visible n'est pas possible ; la plage peut couvrir des photos **non visibles** (elles sont affichées, donc dans la grille) ; le compteur le dit.

## Requirements *(mandatory)*

### Functional Requirements

**Sélection (US1)**

- **FR-001** : un **clic** sélectionne la seule photo cliquée (sélection `{p}`, principale `p`, ancre `p`).
- **FR-002** : un **⌘-clic** ajoute la photo (elle devient principale et ancre) ou la retire (la principale devient la photo la plus récemment ajoutée encore présente, avec l'ancre ; sélection vidée si c'était la dernière).
- **FR-003** : un **⇧-clic** remplace la sélection par la plage ancre → photo cliquée, **dans l'ordre de la grille affichée**, des deux sens ; la photo cliquée est principale, l'ancre ne change pas. **⌘⇧-clic** ajoute la plage à la sélection. Sans ancre valide, le geste vaut un clic.
- **FR-004** : **⌘A**, la grille étant le premier répondeur et la garde de FR-026 satisfaite, sélectionne **toutes les photos affichées**, sans changer la photo principale existante (sinon la première photo affichée). L'action **Édition > Tout sélectionner** suit **le même chemin**.
- **FR-005** : un **compteur** « n photos sélectionnées sur N affichées » est visible dès **deux photos**, jamais avec une seule, et accessible (valeur annoncée).
- **FR-006** : **Échap** réduit la sélection à la photo principale (après le retrait d'une marque « À comparer », s'il y en a une) ; un clic en zone vide vide la sélection ; ⌘ ou ⇧ tenu, ce clic ne change rien.
- **FR-007** : l'**aperçu et les panneaux de photo** (mots-clés, personnes, informations) montrent **la photo principale** ; avec plusieurs photos, ils portent l'étiquette « Photo principale : nom ». Aucun **contrôle d'écriture** d'un panneau de photo ne vise la seule principale quand la sélection en compte plusieurs (FR-024).
- **FR-008** : la photo **principale** et les photos **sélectionnées non principales** se distinguent **sans la couleur seule** (cadre épais / pastille cochée) ; l'accessibilité de chaque vignette dit « sélectionnée » (et « photo principale »).
- **FR-009** : les **flèches sans modificateur** ramènent la sélection à **la voisine de la photo principale** (calcul de la 001) et font défiler la grille. **⇧ + flèche** se comporte comme la flèche seule (D2).
- **FR-010** : **aucune avance automatique** après une action groupée ; la valeur enregistrée de l'option **n'est jamais modifiée** ; avec **une** photo, la règle de la 002 (et sa garde de la 010 pendant la comparaison) est **inchangée**.

**Transitions (US4)**

- **FR-011** : Espace et double-clic ouvrent la vue agrandie sur la photo principale ; **la sélection devient cette photo seule** à l'ouverture (D4). La vue agrandie reste à une seule photo.
- **FR-012** : `C` n'agit **que** si la sélection compte **une** photo ; avec plusieurs, il **ne pose ni ne retire** la marque. Ouvrir la comparaison fixe la sélection à la photo active (C2). La marque reste un identifiant, indépendant de la sélection, et garde ses règles de la 010 (effacée à tout changement de vue).
- **FR-013** : après un **changement de vue** (bibliothèque, période, collection, personne, filtre de mot-clé), la sélection devient **la photo principale seule si elle est affichée, sinon vide**. Après une **actualisation**, la sélection devient **son intersection avec la grille affichée** (principale : voir US4, 2). **Jamais** une photo n'est ajoutée à la sélection par un changement de la grille.
- **FR-014** : la sélection ne contient **jamais** une photo qui n'est pas affichée (S1) ; la photo principale appartient à la sélection ; l'ancre aussi (S2, S3).

**Actions groupées (US2, US3)**

- **FR-015** : une action groupée vise la **cible** : les identifiants de la sélection **au moment du déclenchement**, ordonnés comme la grille affichée, sans doublon. La cible est **copiée** : aucune modification ultérieure de la sélection, de la vue ou de la bibliothèque ne change les destinataires, le compte du message ni la cible de « Annuler ».
- **FR-016** : `P` `R` `X` `U` et les quatre boutons appliquent la décision à la cible quand elle compte **deux photos ou plus**, **sous la garde de la 002** (FR-026). Avec une photo, le chemin de la 002 est **inchangé**.
- **FR-017** : une action groupée s'écrit en **une seule transaction** : toutes les photos de la cible **ou aucune**. Une erreur d'écriture **ne modifie aucune photo**, ne déplace pas la sélection, n'avance pas, et affiche un message non modal qui le dit et donne le nombre de photos de la cible.
- **FR-018** : une photo de la cible **absente du catalogue** au moment de l'écriture est **ignorée** (pas une erreur) et **dite** dans le message ; les autres sont écrites. Une cible **entièrement** absente n'écrit rien et le dit.
- **FR-019** : « Sans décision » **retire uniquement** les lignes de décision de la cible : ni appartenance, ni mot-clé, ni fichier, ni photo hors cible.
- **FR-020** : une photo qui porte **déjà** la décision demandée **n'est pas réécrite** (date intacte) ; le message distingue « changées » et « déjà ».
- **FR-021** : le panneau de droite montre l'**état du groupe** : « Toutes : … » ou « Décisions variées : … » avec les comptes **non nuls** ; **aucun bouton actif** quand l'état est mixte ; jamais la décision de la seule principale présentée comme celle du groupe.
- **FR-022** : **« Annuler »** (bouton du message, **Édition > Annuler** et ⌘Z lorsque la grille a le focus) rétablit, **en une transaction**, les décisions que la cible avait **juste avant** l'action (relevées **dans la transaction d'écriture**, pas avant). Il n'existe **qu'un niveau**, **en mémoire**, valable **tant qu'aucune autre décision n'a été écrite** (une photo, un groupe ou un rétablissement), qu'aucune bibliothèque n'a changé et que le message n'est pas fermé. Une photo disparue entre-temps est ignorée et dite.
- **FR-023** : l'**ajout à une collection manuelle** s'écrit en une transaction, **sans doublon** (une photo déjà membre garde sa date et son chemin copié), avec les gardes de la 005 (collection existante et manuelle, photo de la bibliothèque de la collection) appliquées **à toute la cible**. Une photo disparue est ignorée et dite ; toute autre erreur **annule tout**. La sélection et la vue ne changent pas.
- **FR-024** : avec plusieurs photos sélectionnées, **aucun contrôle « Retirer de la collection »** ne vise la seule principale : les croix du bloc « Collections » ne sont pas présentées, et « Retirer de la collection » de la barre est **grisé avec explication**. Le retrait groupé est **reporté** (D1).
- **FR-025** : **aucune écriture** sur un fichier original, un sidecar ou un dossier de la bibliothèque ; **aucune migration** (le schéma reste `v1` à `v7`) ; les caches et le catalogue gardent leurs propriétaires (constitution III et IV).
- **FR-026** : `P` `R` `X` `U` **et ⌘A** n'agissent **que** sous la garde de la 002 (aucun ⌃ ou ⌥ ; **⌘ seul pour ⌘A**, **aucun** modificateur pour les autres ; pas de répétition ; la grille est le premier répondeur ; fenêtre principale et active ; ni feuille ni panneau modal ; une sélection existe, sauf ⌘A qui n'en exige pas). **⌘A dans un champ de saisie** garde son sens habituel (le texte).
- **FR-027** : le **message de résultat** est **non modal**, **ne vole pas le focus** ; il reste jusqu'à la prochaine action groupée, une fermeture, ou (pour une erreur) comme la bannière d'erreur de décision de la 002. Il est annoncé à l'accessibilité (limite : non vérifié avec VoiceOver).
- **FR-028** : avec deux photos ou plus, le panneau de droite remplace **le bloc de décision** et **le bloc « Collections »** par le **panneau de groupe** (compteur, état, quatre boutons, menu d'ajout) ; l'aperçu et les autres panneaux restent à la **photo principale** (FR-007).
- **FR-029** : une écriture groupée est **une** transaction ; la vitesse sur de très grandes sélections (⌘A puis décision à 20 000 photos) est **mesurée sur demande** (T004), **non garantie**. Si la mesure dépasse **100 ms** pour l'écriture, elle quitte le fil d'interface **avec la cible déjà copiée** (FR-015 le permet) ; sinon elle reste synchrone comme la décision d'une photo (`research.md`, section 6).
- **FR-030** : **aucune règle existante ne change** pour **0 ou 1 photo sélectionnée** : même sélection, mêmes flèches, mêmes décisions, avance, vue agrandie, comparaison, collections. Les tests de caractérisation écrits **avant** de toucher le code le prouvent ; **aucune assertion existante n'est affaiblie**.

### Seules modifications de règle existante

1. La grille accepte **plusieurs** photos sélectionnées (`allowsMultipleSelection`) ; **ses autres comportements** (flèches, défilement, double-clic, garde) sont inchangés pour une photo.
2. `AppModel.decide` : si la sélection compte **deux photos ou plus**, l'action est groupée ; sinon le corps actuel s'exécute **sans changement**.
3. `C` et Espace / double-clic : voir FR-011 et FR-012 (rien ne change avec une seule photo).
4. Le bloc de décision et le bloc « Collections » du panneau de droite sont **remplacés** par le panneau de groupe **seulement** avec deux photos ou plus.

### Key Entities

- **SelectionState** (en mémoire) : photos sélectionnées, photo principale, ancre, ordre d'ajout. Règles pures (`data-model.md`).
- **GroupTarget** (en mémoire) : la cible fixée d'une action groupée.
- **GroupDecisionSummary** (en mémoire) : comptes par état de la cible, « uniforme » ou « mixte ».
- **GroupResult** (en mémoire) : photos changées, déjà dans l'état demandé, ignorées (absentes) ; support du message et de « Annuler ».
- **Décision** (`cull_decision`) et **Appartenance** (`cull_member`) : **inchangées** ; seule nouveauté, l'écriture de plusieurs lignes dans une transaction.

## Success Criteria *(mandatory)*

- **SC-001** : après toute séquence de gestes (au moins 500 séquences pseudo-aléatoires à graine fixe), la sélection ne contient **que** des photos affichées, la principale et l'ancre appartiennent à la sélection, et `selectedPhotoID` est la principale.
- **SC-002** : les plages ⇧ sont **identiques** à celles que calcule un modèle de référence indépendant, dans les deux sens et sur une grille filtrée.
- **SC-003** : une action groupée écrit **exactement** la cible fixée : un test qui modifie la sélection entre le déclenchement et l'écriture relit les décisions et trouve les destinataires d'origine.
- **SC-004** : une erreur d'écriture injectée **au milieu** d'un groupe laisse **toutes** les photos dans leur état d'avant (relecture du catalogue).
- **SC-005** : les photos **non sélectionnées** gardent décision, appartenances et dates (relevé avant / après).
- **SC-006** : « Sans décision » ne retire **aucune** appartenance, aucun mot-clé.
- **SC-007** : un groupe de photos aux décisions variées affiche l'état mixte avec les bons comptes ; aucun bouton actif ; un groupe uniforme affiche l'état et le bouton actif.
- **SC-008** : l'ajout à une collection n'ajoute **aucun doublon**, conserve date et chemin des membres existants, et annule tout sur une erreur injectée.
- **SC-009** : ⌘A, `P` `R` `X` `U` n'agissent pas avec un champ de saisie actif, une feuille, un panneau modal, une répétition, une fenêtre inactive ; **cas par cas** testés.
- **SC-010** : **aucun fichier** du dossier de démonstration ne change (empreinte avant / après) ; le schéma reste `v1` à `v7`.
- **SC-011** : les suites existantes (clavier, comparaison, collections, vue agrandie, décisions) passent **sans changement d'assertion**, hors règle modifiée consignée.
- **SC-012** : « Annuler » rétablit les états d'avant **exactement** et disparaît dès qu'une autre décision est écrite.

## Assumptions

- La grille affichée (`displayedPhotos`) est **la** liste de référence de l'ordre et des plages ; elle contient déjà le filtre, la période, la collection et la personne.
- Les décisions écrites par l'application restent **seules** sources de `cull_decision` ; l'observation de la 002 rafraîchit les décisions affichées.
- La **mémoire** de la sélection n'est **pas** persistée : relancer l'application ne la restaure pas (comme la photo sélectionnée aujourd'hui, selon la restauration de la 001 inchangée).
- Les choix **D1 à D6** sont **à relire** (`research.md`, section 10) ; **aucun** ne bloque la rédaction.
- **Non vérifié, déclaré d'avance** : VoiceOver, très grandes sélections (100 000 photos), écrans à échelle non entière, vraies photos, ⌘Z quand le focus est dans un autre contrôle.
