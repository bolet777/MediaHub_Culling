# Feature Specification: Navigation par années et mois

**Feature Branch**: `007-year-month-navigation`

**Created**: 2026-12-02

**Status**: **Close le 2026-12-02** : implémentée, 694 tests automatisés, **cinq contrôles manuels réalisés et réussis par l'utilisateur le même jour** (`verification.md`, section 5, à distinguer des tests) ; commit local dédié, aucun push ; VoiceOver et un vrai démontage de volume non vérifiés. Périmètre validé par l'utilisateur le 2026-12-02 avec trois ajustements, repris partout : **années de la plus récente à la plus ancienne**, **mois croissants** dans chaque année, **années reconnues de `0001` à `9999`** (aucune borne historique : un classement par **nom de dossier**, pas une validation de date de prise de vue).

**Input**: User description : « Je peux parcourir rapidement une bibliothèque organisée en dossiers `AAAA/MM`, choisir une année ou un mois et retrouver les photos correspondantes, sans modifier l'organisation de mes fichiers. » Périmètre : un arbre repliable sous la bibliothèque affichée (années, puis mois, en ordre chronologique), des libellés lisibles, des compteurs cohérents, la vue d'une année ou d'un mois, le retour simple à la bibliothèque entière, les décisions, collections et données indexées conservées, l'actualisation après découverte de nouveaux dossiers ou fichiers.

Cette slice suit la **006** (section de barre latérale, vue exclusive, barre de portée, nombre « provisoire »), la **005** et la **004** (collections, `leaveActiveScope()`), la **003** (actualisation) et la **001** (découverte, catalogue des photos). Elle n'ajoute **ni lecture de fichier, ni table, ni migration** : tout se déduit des chemins relatifs que le catalogue connaît déjà. Elle est aussi la première à devoir **ranger cinq façons de choisir la vue** (bibliothèque, période, personne, filtre, collection) **sous une seule logique** ; c'est son risque d'architecture principal (`plan.md`, « Conception »).

## Vocabulaire (à tenir dans les textes, le code et les tests)

- **Période de dossier** : l'année, ou l'année et le mois, **lus dans les noms des dossiers** `AAAA` et `AAAA/MM` placés **au début du chemin relatif** de la photo. C'est ce que cette slice appelle une « période » à l'écran (« Période », « Mars 2024 »).
- **Date de prise de vue** : la date écrite **dans** le fichier (EXIF `DateTimeOriginal` et voisins). Cette slice **ne la lit pas, ne l'affiche pas, ne l'utilise pas**. Une photo rangée dans `2024/03/` peut avoir été prise en 2019 : elle est de **mars 2024** pour cette slice, et le texte le dit (infobulle de la barre, `contracts/periodes-barre-laterale.md`). Un tri ou une vue par date de prise de vue serait une autre slice.
- **Classement** d'une photo : `mois` (année et mois reconnus), `année sans mois` (année reconnue, mois absent ou non reconnu), `hors structure` (année non reconnue). Toute photo a **exactement un** classement. C'est un classement par **nom de dossier** : `1080` ou `2160` sont des années au même titre que `2024`, parce que leur nom est quatre chiffres ASCII de `0001` à `9999`. Ce n'est **pas** une validation de date de prise de vue et on ne juge pas qu'une année est « plausible ».
- **Dossier parent** : l'utilisateur ajoute le dossier **qui contient les dossiers d'années** (`Photos/`, qui contient `2023/`, `2024/`…). Si le dossier ajouté est lui-même une année (`…/2024`, avec `01`, `02`…), l'année n'est **pas** lue dans le nom de ce dossier : tout est « hors structure » et aucun arbre n'apparaît. Cette slice ne déduit **jamais** une année du nom de la racine (voir « Edge Cases »).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Parcourir par année et par mois (Priority: P1)

L'utilisateur affiche une bibliothèque rangée en `2022/12`, `2023/01`, `2023/07`, `2024/03`… Sous la ligne de la bibliothèque, un arbre se déplie : les **années** de la plus récente à la plus ancienne (« 2024 », « 2023 », « 2022 »), chacune avec son nombre de photos ; une année dépliée montre ses **mois** dans l'ordre du calendrier, de janvier à décembre (« Janvier », « Juillet »…), chacun avec son nombre. Il clique « Mars » de 2024 : la grille montre **exactement** les photos de ce mois, y compris celles de ses sous-dossiers, dans l'ordre de la bibliothèque, avec la sélection, l'aperçu, les pastilles de décision, les flèches et les touches de tri habituels. Une barre rappelle « Période (dossiers) : mars 2024 · 8 photos sur 29 » et propose « Toute la bibliothèque ». Il clique « 2024 » : la grille montre toute l'année. D'un geste, il revient à la bibliothèque entière.

**Why this priority** : c'est l'usage demandé, et il ne dépend ni du lecteur de métadonnées, ni de la découverte des autres stories. Essayable seul sur un dossier rangé par années et mois.

**Independent Test** : sur la bibliothèque temporaire de `research.md`, section 11 : l'arbre montre, dans cet ordre, 2160 (1), 2024 (11), 2023 (11), 2022 (2), 1080 (1) puis Hors structure (3) ; « Mars » de 2024 montre 8 photos (5 + 3 d'un sous-dossier profond) ; « 2024 » montre 11 ; le nombre de la ligne, celui de la barre et celui de la grille sont égaux ; « Toute la bibliothèque » rend 29 photos sans toucher à rien d'autre.

**Acceptance Scenarios** :

1. **Given** des photos sous `2023/01/`, `2023/07/` et `2024/03/`, **When** la bibliothèque est affichée, **Then** l'arbre liste 2024 puis 2023 (la plus récente d'abord) ; l'année 2023 dépliée liste Janvier puis Juillet (janvier d'abord).
2. **Given** un mois contenant des sous-dossiers (`2024/03/Export/Retouchees/x.jpg`), **When** l'utilisateur choisit « Mars » de 2024, **Then** les photos des sous-dossiers, à toute profondeur, y figurent et comptent.
3. **Given** un mois choisi, **When** l'utilisateur choisit l'année, **Then** la grille montre les photos de **tous** les mois de l'année **et** celles de « Sans mois » de cette année.
4. **Given** une période affichée, **When** l'utilisateur choisit « Toute la bibliothèque », **Then** la grille montre toutes les photos de la bibliothèque, la sélection est conservée (sa photo y est), le clavier revient à la grille.
5. **Given** une photo sélectionnée dans « Juillet 2023 », **When** l'utilisateur choisit « Mars 2024 », **Then** la sélection est vidée, l'aperçu aussi, aucune autre photo n'est choisie à sa place (même règle que les autres vues).
6. **Given** une photo sélectionnée dans « Mars 2024 », **When** l'utilisateur choisit l'année 2024, **Then** la sélection est conservée.
7. **Given** une photo rangée en `2024/03/` dont la date de prise de vue est 2019, **When** l'arbre est construit, **Then** elle compte en mars 2024 et n'apparaît nulle part en 2019.

---

### User Story 2 - Aucune photo cachée, même hors structure (Priority: P2)

L'utilisateur a une bibliothèque en partie seulement rangée : des photos à la racine, des dossiers `Archive/2021/05`, un dossier `2024/Divers`, un dossier `2023/13`, un dossier `2024-05`. **Aucune** de ces photos ne disparaît : celles d'une année reconnue sans mois reconnu sont dans « Sans mois » de cette année ; les autres sont dans « Hors structure », à la fin de l'arbre. Les nombres s'additionnent : mois + « Sans mois » = année ; années + « Hors structure » = nombre de la bibliothèque, celui de l'en-tête.

**Why this priority** : un arbre qui n'additionne pas, ou qui masque ce qu'il ne comprend pas, fait douter de la bibliothèque. C'est la contrepartie de l'US1, pas son préalable.

**Independent Test** : sur la même bibliothèque : « Sans mois » de 2023 = 2 (`2023/13/`, `2023/3/`), de 2024 = 2 (`2024/racine.jpg`, `2024/Divers/`) ; « Hors structure » = 3 ; la somme est 29, l'en-tête dit 29.

**Acceptance Scenarios** :

1. **Given** `2023/13/x.jpg` (mois invalide) et `2023/3/x.jpg` (un seul chiffre), **When** l'arbre est construit, **Then** les deux photos sont dans « Sans mois » de 2023.
2. **Given** une photo directement dans `2024/`, **When** l'arbre est construit, **Then** elle est dans « Sans mois » de 2024.
3. **Given** `Archive/2021/05/x.jpg`, `0000/x.jpg`, `10000/x.jpg`, `2024-05/x.jpg` et une photo à la racine, **When** l'arbre est construit, **Then** toutes sont dans « Hors structure » (`0000` et `10000` ne sont pas quatre chiffres de `0001` à `9999` ; une autre forme de nom n'est pas reconnue ; une année sous `Archive/` n'est pas en tête du chemin).
3 bis. **Given** `1080/x.jpg` et `2160/x.jpg`, **When** l'arbre est construit, **Then** ce sont les années 1080 et 2160, chacune avec sa ligne « Sans mois » : le classement lit le **nom** du dossier, sans juger de la vraisemblance d'une date.
4. **Given** « Hors structure », **When** l'utilisateur la choisit, **Then** la grille montre exactement ces photos, avec la même barre et la même sortie qu'une période.
5. **Given** une bibliothèque où **aucune** photo n'a d'année reconnue, **When** elle est affichée, **Then** aucun arbre n'est montré (pas même une ligne « Hors structure » seule) et rien d'autre ne change.

---

### User Story 3 - Suivre les changements du dossier et du volume (Priority: P3)

Un autre outil ajoute un dossier `2024/04`, une année `2025`, des photos dans `2024/03`. L'utilisateur actualise (⌘R, déjà là) : le nouveau mois et la nouvelle année apparaissent à leur place (la plus récente d'abord pour les années), les nombres sont à jour, la période affichée reste affichée. Si une période perd toutes ses photos, sa vue reste ouverte et vide, avec sa sortie ; sa ligne disparaît de l'arbre. Si le dossier de la bibliothèque devient absent ou inaccessible, l'arbre reste navigable d'après le catalogue, **sans lire le disque**, et le dit. Au relancement, on retrouve la bibliothèque entière et l'arbre replié ; décisions, collections, mots-clés et personnes sont intacts.

**Why this priority** : l'arbre est dérivé ; il doit rester juste quand les fichiers changent. Mais l'US1 est utile sans cela.

**Independent Test** : `research.md`, section 11 : après l'ajout de `2024/04` (2 photos), `2025/01` (1) et `2024/03/nouvelle.jpg`, une actualisation donne, dans cet ordre, 2160 (1), 2025 (1), 2024 (14 : Mars 9, Avril 2, Novembre 1, Sans mois 2), 2023 (11), 2022 (2), 1080 (1), Hors structure (3), en-tête 33. Le dossier de la bibliothèque déplacé : les clics sur l'arbre répondent encore ; un nouveau modèle sur le même catalogue montre la bibliothèque entière.

**Acceptance Scenarios** :

1. **Given** une actualisation qui découvre un nouveau mois entre deux mois existants, **When** elle se termine, **Then** le mois apparaît entre eux, avec son nombre, sans replier ni changer la période affichée.
2. **Given** une période affichée dont les photos disparaissent toutes, **When** l'actualisation se termine, **Then** la grille est vide avec « Aucune photo dans cette période » et un bouton de sortie ; la vue n'est pas quittée toute seule.
3. **Given** une bibliothèque `missing` ou `inaccessible`, **When** l'utilisateur choisit une période, **Then** la vue s'ouvre d'après le catalogue, aucune photo n'est retirée, les photos restent « indisponibles », l'arbre dit « d'après le catalogue ».
4. **Given** un relancement, **When** le modèle rouvre le catalogue, **Then** la bibliothèque est entière, l'arbre est replié, et **aucun** fichier n'a été relu pour construire l'arbre.
5. **Given** une découverte en cours, **When** l'arbre est montré, **Then** les nombres portent le suffixe « … » (provisoires) jusqu'à la fin, comme les collections et les personnes.

---

### User Story 4 - Une seule vue à la fois, sans rien perdre (Priority: P4)

Choisir une période remplace le filtre par mot-clé, la collection (intelligente ou manuelle) ou la personne affichés ; choisir l'un d'eux remplace la période. Il n'y a **jamais** deux vues à la fois et **pas** de combinaison de critères (« mars 2024 **et** Camille » n'existe pas dans cette slice). Les décisions, les collections et leurs appartenances, les mots-clés et les personnes ne sont ni modifiés ni recalculés par la navigation ; les nombres de l'arbre comptent toujours la bibliothèque entière, pas la vue qui serait affichée.

**Why this priority** : c'est la règle qui garde l'interface compréhensible et le code simple ; elle ne produit pas d'usage nouveau, mais elle ne doit casser aucun des quatre existants.

**Independent Test** : pour chacune des quatre autres vues, passer de la période à elle et inversement : une seule vue active, grille et nombres exacts, sélection selon la règle, aucune décision ni appartenance changée ; les tests des slices 003 à 006 passent **inchangés**.

**Acceptance Scenarios** :

1. **Given** un filtre par mot-clé affiché, **When** l'utilisateur choisit un mois, **Then** le filtre n'est plus actif (sa barre disparaît), la vue est celle du mois.
2. **Given** une période affichée, **When** l'utilisateur choisit une collection manuelle, une collection intelligente, une personne ou un mot-clé, **Then** la période n'est plus active, sa ligne n'est plus marquée, la nouvelle vue est exacte.
3. **Given** une période affichée, **When** l'utilisateur pose une décision (`P`, `R`, `X`, `U`), **Then** ce geste agit comme avant ; la décision s'affiche sur la photo dans la période et partout ailleurs.
4. **Given** une période affichée, **When** l'utilisateur change de bibliothèque, **Then** la période n'est conservée pour aucune autre bibliothèque, ni au retour.

---

### Edge Cases

- **Bibliothèque vide, ou sans photo prise en charge** : aucun arbre ; message existant inchangé.
- **Dossier d'année ou de mois vide**, ou ne contenant que des fichiers non pris en charge (`.txt`, RAW) : **aucune ligne** (l'arbre est fait des photos connues, pas des dossiers). Limite déclarée ; vérifiable avec `2023/09/` (vide) et `2024/06/` (fichiers non pris en charge).
- **Mois hors 01 à 12** (`2023/13`, `2023/00`), **un seul chiffre** (`2023/3`), **autre forme** (`2023/03-Vacances`, `03 mars`, `Mars`) : « Sans mois » de l'année.
- **Année** : exactement quatre chiffres ASCII de **`0001` à `9999`**, sans borne historique arbitraire. `1080`, `2160`, `0001`, `9999` sont des années (nom de dossier). `0000`, `10000`, `202`, `2024-05`, `2024 ` (espace), `Vacances 2024`, `２０２４` (pleine chasse), `٢٠٢٤` (arabo-indiens) : non reconnus → « Hors structure ». Un dossier `1080` de captures d'écran sera donc une année « 1080 » : c'est le prix d'une règle sans devinette, et la photo n'est pas perdue.
- **Bibliothèque choisie au niveau d'une année** (le dossier ajouté est `…/2024`, ses sous-dossiers sont `01`, `02`…) : l'année n'est pas dans les chemins relatifs, donc **tout est « Hors structure »** et aucun arbre n'apparaît (US2, scénario 5). **Il faut sélectionner le dossier parent qui contient les années.** L'année n'est jamais déduite du nom de la racine dans cette slice (ce serait deviner). Limite déclarée, voir `research.md`, section 2.
- **Années très nombreuses** (une quarantaine) : l'arbre défile avec la barre latérale, replié par défaut.
- **Chemin en forme décomposée** (accents) : le catalogue stocke la forme NFC ; la reconnaissance ne dépend pas des accents.
- **Majuscules, minuscules** : sans objet pour les chiffres ; « Hors structure » et « Sans mois » sont des libellés, jamais des noms de dossier.
- **Deux photos de même nom dans deux mois** : deux photos, deux classements ; aucune fusion.
- **Photo déplacée d'un mois à l'autre par un autre outil** : c'est une **nouvelle photo** dans le nouveau mois (l'identité reste le chemin ; aucun rapprochement automatique ; la décision de l'ancienne reste attachée à l'ancien identifiant, comme depuis la 002).
- **Photo non lisible** (`unreadable`) ou **indisponible** : elle compte, comme dans l'en-tête de la bibliothèque.
- **Bibliothèque d'un autre volume absent** : le catalogue est la source ; aucun accès disque au clic (US3).
- **Actualisation pendant une période affichée** : la période reste ; les nombres et la grille se mettent à jour ; la sélection obéit à la règle de la vue.
- **Mois ou année affichés qui n'existent plus dans l'arbre** : la vue reste ouverte, sa ligne n'est plus dans l'arbre ; elle se quitte par la barre.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : la période se déduit **uniquement** des chemins relatifs déjà connus du catalogue ; la date de prise de vue n'est ni lue, ni affichée, ni utilisée ; **aucun fichier n'est ouvert, lu ou énuméré** pour construire l'arbre, le montrer, le déplier ou choisir une période.
- **FR-002** : formes reconnues, seules : le **premier** segment de dossier du chemin relatif est une année (quatre chiffres ASCII, `0001` à `9999`) ; le **deuxième** segment de dossier est un mois (deux chiffres ASCII, 01 à 12). La comparaison porte sur le nom **entier** ; le nom du fichier n'est jamais un segment. Toute autre forme est non reconnue.
- **FR-003** : toute photo a exactement un classement : **mois** (`AAAA/MM/…`), **année sans mois** (`AAAA/fichier`, `AAAA/non-mois/…`), **hors structure** (le reste, dont les photos à la racine).
- **FR-004** : les sous-dossiers, à toute profondeur, sous `AAAA/MM` appartiennent à ce mois ; sous `AAAA/non-mois`, à « Sans mois » de l'année.
- **FR-005** : **aucune photo n'est masquée** : « Sans mois » (par année) et « Hors structure » existent dès qu'ils contiennent au moins une photo, se choisissent comme une période, et comptent.
- **FR-006** : compteurs : nombre d'un mois = ses photos ; d'une année = mois + « Sans mois » ; de la bibliothèque = années + « Hors structure » = **le nombre de l'en-tête**. Ils comptent les photos **connues du catalogue**, quel que soit leur état (présente, illisible, indisponible). Suffixe « … » tant qu'une découverte ou une lecture est en cours.
- **FR-007** : l'arbre est montré **sous la bibliothèque affichée**, repliable (la ligne de la bibliothèque porte le chevron) ; années de la plus récente à la plus ancienne ; mois de janvier à décembre ; « Sans mois » après les mois ; « Hors structure » après les années ; libellés français (« Janvier » à « Décembre ») ; une année est repliée par défaut, sauf celle de la période affichée.
- **FR-008** : aucun arbre si aucune photo de la bibliothèque n'a d'année reconnue ; aucune ligne pour un dossier sans photo.
- **FR-009** : choisir une année, un mois, « Sans mois » ou « Hors structure » affiche **exactement** ses photos, dans l'ordre de la bibliothèque ; le nombre de la ligne, celui de la barre et celui de la grille sont égaux. La sélection est conservée si sa photo est dans la vue, vidée sinon (aperçu compris), jamais déplacée vers une autre photo ; le clavier revient à la grille.
- **FR-010** : une barre, comme celle des autres vues, nomme la période, dit « n photos sur N », indique « résultat partiel » pendant une découverte ou une lecture, et propose « Toute la bibliothèque » (un geste) ; cliquer la ligne de la bibliothèque affichée quitte aussi la période, comme pour une collection ou une personne ; la barre dit, en infobulle, que la période vient des **dossiers** et non de la date de prise de vue. Quitter conserve la sélection.
- **FR-011** : **une seule vue à la fois** parmi : bibliothèque entière, période, personne, filtre par mot-clé (avec sa collection intelligente éventuelle), collection manuelle. Toute entrée dans une vue remplace la précédente ; **aucune combinaison de critères**. Les cinq entrées et les sorties passent par **une seule** logique de choix de vue (`contracts/vue-exclusive.md`). Les nombres de l'arbre comptent toujours la bibliothèque entière.
- **FR-012** : changer de bibliothèque quitte la période et replie l'arbre ; elle n'est conservée pour aucune autre bibliothèque ni au retour.
- **FR-013** : une actualisation ou une découverte qui change les chemins met l'arbre à jour sans action de l'utilisateur ; la période affichée **reste** affichée même si elle devient vide (message et sortie) ; l'état déplié des années est conservé.
- **FR-014** : bibliothèque `missing` ou `inaccessible` : l'arbre et les vues restent disponibles d'après le catalogue ; aucune photo n'est retirée ; le texte distingue le **catalogue** de la **disponibilité du volume** (« d'après le catalogue », photos « indisponibles »).
- **FR-015** : au relancement, la bibliothèque est entière et l'arbre replié ; la période et l'état déplié ne sont **pas** conservés (comme le filtre, la collection et la personne) ; aucun fichier n'est relu pour l'arbre.
- **FR-016** : aucune écriture : ni fichier, ni dossier (aucun n'est créé, déplacé, renommé ou supprimé), ni table, ni migration ; décisions, collections, appartenances, mots-clés et personnes ne sont ni lus différemment ni modifiés par la navigation.
- **FR-017** : aucune refonte d'identité (`Photo.id` reste lié à la bibliothèque et au chemin), aucun rapprochement automatique de fichiers renommés ou déplacés.
- **FR-018** : accessibilité : chaque ligne a un libellé complet (« 2024, 11 photos, repliée », « Mars 2024, 8 photos, sélectionnée ») ; l'état sélectionné et déplié est annoncé ; la section ne casse ni la taille minimale de la fenêtre, ni les trois colonnes.
- **FR-019** : textes : on dit « période », « dossiers », « sans mois », « hors structure » ; on ne dit jamais « prise le », « daté de » ou « date de la photo ».

### Key Entities

- **Période de dossier** : année, ou année et mois, lus dans les dossiers de tête du chemin relatif. Dérivée, jamais stockée.
- **Classement** : `mois(année, mois)`, `annéeSansMois(année)` ou `horsStructure`, pour chaque photo.
- **Arbre des périodes** : pour la bibliothèque affichée, années → mois, « Sans mois » par année, « Hors structure », avec les nombres ; recalculé à chaque changement de la liste des photos.
- **Vue de période** : une des cinq vues exclusives ; porte la période choisie (année, mois, sans mois, ou hors structure).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : sur la bibliothèque temporaire de référence (29 photos), l'arbre donne exactement, dans cet ordre, 2160 (1 : Sans mois 1), 2024 (11 : Mars 8, Novembre 1, Sans mois 2), 2023 (11 : Janvier 3, Juillet 6, Sans mois 2), 2022 (2 : Décembre 2), 1080 (1 : Sans mois 1), Hors structure (3), total 29.
- **SC-002** : pour **chaque** ligne de l'arbre, le nombre affiché, celui de la barre et celui de la grille sont égaux, et la grille contient exactement les photos attendues, dans l'ordre de la bibliothèque.
- **SC-003** : quelle que soit la liste de chemins (jeu fixe et jeux tirés au hasard), mois + « Sans mois » = année et années + « Hors structure » = nombre de la bibliothèque.
- **SC-004** : le dossier de la bibliothèque supprimé ou déplacé **après** la découverte, l'arbre et les vues de période répondent, aux mêmes nombres, sans erreur et sans retirer de photo.
- **SC-005** : l'empreinte du dossier de photos est identique avant et après toute navigation (aucun fichier créé, modifié ou supprimé) ; décisions, appartenances, mots-clés et personnes identiques.
- **SC-006** : après une actualisation qui ajoute un mois, une année et un fichier, l'arbre montre les nombres attendus (33 photos : 2024 passe à 14, 2025 à 1) dans l'ordre de l'arbre (2025 entre 2160 et 2024), sans geste autre que l'actualisation.
- **SC-007** : les tests des slices 001 à 006 passent **sans modification de leurs assertions** après la mise en commun de la logique de choix de vue ; si une modification est nécessaire, elle est listée avec sa raison dans `verification.md`.
- **SC-008** : sur 50 000 chemins synthétiques, la construction de l'arbre et le choix d'une période sont mesurés et consignés ; objectif : sans gêne perceptible (de l'ordre de 100 ms), **non promis** ; au-delà, le calcul sort du thread principal (`plan.md`, « Risques »).
- **SC-009** : un contrôle manuel de cinq gestes au plus (`quickstart.md`) est réussi par l'utilisateur ; il reste distinct des tests.

## Assumptions

- Une bibliothèque rangée par `AAAA/MM` a ces dossiers **directement sous le dossier choisi**. Les dossiers imbriqués plus bas (`Archive/2021/05`) ne sont pas reconnus : c'est le prix d'une règle unique et sans devinette.
- Années : de la plus **récente** à la plus ancienne (choix de l'utilisateur, 2026-12-02). Mois : croissants (janvier à décembre). Chaque ordre est un tri à un seul endroit (`research.md`, section 5).
- L'utilisateur ajoute le **dossier parent** qui contient les années ; l'année n'est jamais lue dans le nom de la racine (voir « Vocabulaire »).
- L'arbre n'est montré que pour la bibliothèque **affichée** (comme les sections de collections et de personnes) ; choisir une autre bibliothèque affiche la sienne.
- Les photos d'une bibliothèque sont déjà toutes en mémoire dans le modèle (la grille en dépend) ; l'arbre et les vues en sont **calculés**, sans requête ni disque.
- La mise en page, les couleurs et les composants suivent `Maquette/maquette2.png` (lignes de la barre latérale, chevron, nombre à droite) ; la maquette ne montre pas l'arbre : on ajoute le plus simple, des lignes indentées du même style (`research.md`, section 4).
- Les formats pris en charge, la découverte, l'actualisation et le catalogue sont ceux des slices 001 à 006, **non modifiés**.
- Pas de combinaison de critères, pas de tri par date de prise de vue, pas de glisser-déposer, pas de recherche dans l'arbre, pas de mémorisation de la période après relancement : hors périmètre.
- Aucune question n'est bloquante : les défauts ci-dessus sont proposés à la relecture.
