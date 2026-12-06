# Feature Specification: Tri et modes d'affichage

**Feature Branch**: `034-sort-display-modes` (répertoire de la spécification ; cette commande n'a pas créé de branche git)

**Created**: 2026-12-06

**Status**: Draft

**Input**: Ajouter, à droite de « Filtres », les boutons « Trier » et « Affichage » prévus par la maquette compacte et laissés volontairement hors de la slice 026. Le tri réutilise la clé de classement actuelle, fondée sur les chemins. L'affichage ajoute une liste compacte à côté de la grille de vignettes. Le choix se mémorise. La sélection, la photo principale, la navigation et les gestes déjà livrés suivent le résultat affiché.

**Périmètre** : l'en-tête de la grille, l'ordre du résultat déjà affiché, et deux présentations de ce résultat (vignettes, liste). La slice s'arrête avant tout autre critère de tri, toute colonne personnalisable, tout regroupement et tout tri par clic sur un en-tête de colonne.

**Lien** : la slice [026-compact-filter-header](../026-compact-filter-header/spec.md) a composé l'en-tête compact et a exclu ces deux commandes (son FR-014). Cette slice les introduit. Elle ne rouvre pas le panneau « Filtrer les photos », les pastilles, ni les règles de recherche et de filtrage.

**Maquettes** : la place des deux boutons, à droite de « Filtres », vient de `Maquette/filtragecompact.png`. Le fond sombre chaud, les bordures discrètes et l'accent cuivre et pêche viennent de `Maquette/maquette2.png`, référence visuelle de la constitution. `maquette2.png` ne dessine pas ces deux boutons ; elle ne leur ajoute aucune autre fonction.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Choisir le sens du tri (Priority: P1)

Une personne parcourt un résultat déjà réduit par la recherche, les filtres ou le périmètre (bibliothèque, collection, personne, période). Elle ouvre « Trier » et choisit **Croissant** ou **Décroissant**. Le croissant conserve l'ordre qu'elle a déjà. Le décroissant inverse cet ordre pour tout le résultat, y compris les photos hors de l'écran. Le menu indique le choix en cours.

**Why this priority** : sans ce choix, la liste et la grille restent figées dans le seul sens livré aujourd'hui. C'est le plus petit parcours utile de la slice.

**Independent Test**: Avec une recherche et au moins un filtre actifs, passer de Croissant à Décroissant puis revenir. Le même ensemble de photos change seulement de sens. Le menu montre le choix. Après fermeture et réouverture, le dernier sens est encore là, pour toutes les bibliothèques.

**Acceptance Scenarios**:

1. **Given** un résultat déjà affiché dans l'ordre actuel, **When** la personne ouvre « Trier », **Then** elle voit **Croissant** et **Décroissant**, et le sens en cours est indiqué autrement que par la seule couleur.
2. **Given** le sens croissant, **When** la personne choisit **Décroissant**, **Then** l'ensemble des photos reste le même, y compris celles qui ne sont pas à l'écran, et leur ordre est l'inverse exact de l'ordre croissant.
3. **Given** une recherche et des filtres actifs, dans une bibliothèque, une collection manuelle, une collection intelligente, une personne ou une période, **When** la personne change le sens, **Then** le tri s'applique au résultat entier de cette vue, après la recherche et les filtres. Le nombre de photos ne change pas.
4. **Given** plusieurs photos sélectionnées, dont la photo principale, **When** la personne change le sens, **Then** les mêmes photos restent sélectionnées, la photo principale reste la même, et elle est ramenée à l'écran lorsque la fenêtre peut la montrer.
5. **Given** le nouveau sens, **When** la personne étend la sélection par plage, parcourt avec les flèches, ou passe à la photo suivante dans la grille, la vue agrandie ou la comparaison, **Then** le parcours suit le nouvel ordre du résultat entier.
6. **Given** un sens choisi, **When** la personne quitte l'application et la rouvre, **Then** ce sens est rétabli. Changer de bibliothèque ne le remet pas au sens par défaut.

---

### User Story 2 - Passer de la grille à la liste (Priority: P1)

La même personne ouvre « Affichage » et choisit **Liste**. Chaque ligne montre au minimum une petite vignette, le nom du fichier, les étoiles et la décision de tri. **Vignettes** ramène la grille actuelle. Le menu indique le mode en cours. L'icône du bouton distingue les deux modes, dans le même langage visuel que « Filtres ».

**Why this priority** : la liste est l'autre moitié demandée. Elle n'a de valeur que si les gestes déjà connus y fonctionnent.

**Independent Test**: Basculer vers la liste puis revenir aux vignettes, avec une sélection multiple. Les mêmes photos restent sélectionnées. Dans la liste : clic, ⌘-clic, ⇧-clic, ⌘A, flèches, ouverture en grand, étoiles, décision, et glisser la sélection vers une collection manuelle.

**Acceptance Scenarios**:

1. **Given** la grille de vignettes, **When** la personne ouvre « Affichage », **Then** elle voit **Vignettes** et **Liste**, et le mode en cours est indiqué autrement que par la seule couleur.
2. **Given** le mode vignettes, **When** la personne choisit **Liste**, **Then** le même résultat s'affiche en lignes compactes. Chaque ligne visible présente une petite vignette, le nom du fichier, les étoiles et la décision. Le nom long est tronqué. Les étoiles et la décision restent lisibles.
3. **Given** la liste, **When** la personne sélectionne une photo, en ajoute avec ⌘-clic, étend avec ⇧-clic, ou presse ⌘A, **Then** la sélection suit les mêmes règles que dans la grille, sur le résultat entier et non sur les seules lignes visibles.
4. **Given** une photo ou une sélection dans la liste, **When** la personne ouvre la vue agrandie, attribue des étoiles, pose une décision, ou glisse la sélection vers une collection manuelle, **Then** l'effet est celui déjà livré depuis la grille. Une collection intelligente refuse encore le dépôt.
5. **Given** la liste, **When** la personne choisit **Vignettes**, **Then** la grille reprend la densité déjà déterminée par la largeur de la fenêtre. La sélection et la photo principale sont conservées, et la photo principale est ramenée à l'écran lorsque c'est possible.
6. **Given** un mode choisi, **When** la personne quitte et rouvre l'application, **Then** ce mode est rétabli pour toutes les bibliothèques.

---

### User Story 3 - Rester utilisable dans les cas limites (Priority: P2)

La personne travaille dans une fenêtre étroite, avec un résultat vide, ou avec une grande bibliothèque déjà ouverte. Elle utilise le clavier et VoiceOver. Le passage d'un sens ou d'un mode à l'autre ne relance pas une découverte du dossier et n'attend pas le décodage de toutes les photos.

**Why this priority** : le parcours principal est livrable sans cette histoire, mais la slice n'est pas acceptable si la liste force un décodage complet, si la fenêtre minimale coupe les commandes, ou si la grille, la vue agrandie et l'en-tête régressent.

**Independent Test**: Fenêtre à sa plus petite taille déjà admise ; filtre sans résultat ; bibliothèque synthétique déjà listée, assez grande pour que tout ne tienne pas à l'écran. Vérifier les boutons, la ligne, l'absence de nouvelle découverte, et les parcours déjà livrés en vignettes avec le sens croissant.

**Acceptance Scenarios**:

1. **Given** la plus petite fenêtre déjà admise, **When** la recherche, « Filtres », « Trier » et « Affichage » sont présents, **Then** chaque contrôle reste entier et activable dans la fenêtre. Une ligne de liste montre encore la vignette, le nom (tronqué s'il le faut), les étoiles et la décision.
2. **Given** un résultat vide, **When** la personne ouvre les deux menus et change le sens ou le mode, **Then** la zone photo reste vide, la sélection reste vide, et les menus indiquent le nouveau choix.
3. **Given** une grande bibliothèque déjà affichée, **When** la personne inverse le sens ou passe en liste, **Then** le premier écran se met à jour sans une nouvelle découverte du dossier et sans attendre une vignette pour chaque photo. Les vignettes qui quittent l'écran peuvent encore être annulées. Les budgets de cache déjà en place restent les mêmes.
4. **Given** le clavier seul, **When** la personne atteint « Trier » ou « Affichage », ouvre le menu, choisit une entrée ou l'abandonne, **Then** les flèches du menu ne déplacent pas les photos, et Échap ferme le menu sans changer le choix.
5. **Given** VoiceOver, **When** la personne lit un bouton, une entrée de menu ou une ligne, **Then** elle entend le rôle, le choix en cours, le nom du fichier, les étoiles et la décision. La couleur n'est pas la seule indication.
6. **Given** le sens croissant et le mode vignettes, **When** la personne utilise la grille, la vue agrandie et le reste de l'en-tête, **Then** leur comportement déjà livré reste le même.

---

### Edge Cases

- Deux chemins qui ne diffèrent que par la casse ASCII (`A.jpg` et `a.jpg`) : au sens croissant, la majuscule précède la minuscule, parce que les lettres sont d'abord égalées puis départagées par les caractères d'origine. Le sens décroissant inverse cette paire.
- Une lettre accentuée n'est pas traitée comme sa lettre sans accent : `e.jpg` précède `é.jpg` au sens croissant.
- Le même nom de fichier dans deux dossiers suit le chemin relatif, pas le nom affiché. `2020/b.jpg` précède `2021/a.jpg` au sens croissant.
- Choisir à nouveau le sens ou le mode déjà actif ferme le menu et laisse l'écran, la sélection et le défilement tels quels.
- Une sélection multiple comprend des photos hors écran : elles restent sélectionnées après un changement de sens ou de mode. La photo ramenée à l'écran est la photo principale.
- Aucune photo principale (sélection vide) : le changement de sens ou de mode ne choisit pas une photo à sa place.
- Une découverte encore en cours : les photos déjà connues restent dans l'ordre de la clé ; le sens choisi s'applique à cette liste, sans critère supplémentaire.
- Une photo indisponible ou illisible reste à sa place dans l'ordre, comme aujourd'hui.
- Ouvrir « Trier » ou « Affichage » ferme le panneau « Filtres » et abandonne un brouillon non appliqué. Ouvrir « Filtres » ferme le menu de présentation sans changer le sens ni le mode.
- La vue agrandie et la comparaison masquent l'en-tête, comme aujourd'hui. Elles parcourent néanmoins le résultat dans le sens choisi.
- Un nom de fichier très long, dans une fenêtre étroite : le nom cède la place ; la vignette, les étoiles et la décision restent visibles.
- Une préférence absente ou illisible équivaut au sens croissant et aux vignettes.
- Glisser depuis la liste vers une collection intelligente est refusé, comme depuis la grille. Les fichiers ne sont ni déplacés ni copiés.
- ⌘A sur un résultat vide laisse la sélection vide. ⌘A sur un grand résultat sélectionne tout le résultat, pas seulement les lignes visibles.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : L'en-tête place **Trier** immédiatement à droite de **Filtres**, puis **Affichage**. Les deux boutons ont la même taille, le même fond sombre chaud, la même bordure discrète, le même rayon et la même icône fine que **Filtres**. Le texte et l'icône passent au cuivre et à la pêche tant que leur menu est ouvert, comme **Filtres** lorsque son panneau est ouvert. Le menu fermé retrouve l'aspect au repos.
- **FR-002** : **Trier** ouvre un menu à deux entrées, **Croissant** et **Décroissant**. **Affichage** ouvre un menu à deux entrées, **Vignettes** et **Liste**. L'entrée en cours porte une marque lisible sans la couleur seule, et un état sélectionné pour l'accessibilité.
- **FR-003** : L'icône de **Trier** reste la paire de flèches haut et bas dans les deux sens. L'icône de **Affichage** représente une grille en mode vignettes et une liste en mode liste, avec la même finesse que l'icône de **Filtres**. Le nom accessible des boutons reste « Trier » et « Affichage ». Leur valeur accessible énonce le choix en cours.
- **FR-004** : Un second clic sur le bouton, un clic à l'extérieur, ou Échap ferme le menu sans changer le choix. Choisir l'entrée déjà active ferme le menu sans réordonner, sans changer la sélection et sans déplacer l'écran. Après un vrai changement, le clavier revient à la zone des photos. Pendant que le menu est ouvert, les flèches parcourent ses entrées.
- **FR-005** : Un seul volet d'en-tête est ouvert à la fois parmi le panneau **Filtres**, le menu **Trier** et le menu **Affichage**. Ouvrir **Trier** ou **Affichage** pendant que le panneau est ouvert le ferme et abandonne son brouillon non appliqué, comme un clic à l'extérieur. Ouvrir **Filtres** pendant qu'un menu de présentation est ouvert ferme ce menu sans changer le sens ni le mode.
- **FR-006** : Le sens croissant est l'ordre actuel du résultat. Le sens décroissant est l'inverse exact de cet ordre. Le nombre de photos, leur identité et les doublons éventuels ne changent pas. Aucun autre critère n'entre dans la comparaison : ni la date, ni la note, ni la décision, ni le seul nom de fichier, ni l'ordre d'ajout à une collection.
- **FR-007** : La clé est le chemin relatif de la photo dans la bibliothèque, celui qui ordonne déjà la bibliothèque. La comparaison se fait en deux temps. D'abord, les vingt-six lettres ASCII `A`–`Z` et `a`–`z` sont traitées comme la même lettre ; aucune autre lettre, y compris accentuée, ne change de casse. Ensuite, si les deux chemins sont égaux à cette étape, les caractères d'origine les départagent, du plus petit code au plus grand. Les chemins d'une bibliothèque sont uniques : le sens décroissant est donc l'inverse exact de la séquence croissante, pas une seconde clé.
- **FR-008** : Le tri s'applique à tout le résultat déjà calculé, après le périmètre (bibliothèque, collection manuelle, collection intelligente, personne ou période), après la recherche par nom et après les filtres. Il ne se limite pas aux cellules visibles.
- **FR-009** : Le mode **Vignettes** est la grille actuelle : mêmes cellules, même densité selon la largeur de la fenêtre, mêmes vignettes, noms, étoiles et décisions. Le mode **Liste** montre une seule colonne de lignes compactes. Une ligne tient en une hauteur de texte : sa vignette est nettement plus petite qu'une cellule de la grille, et plusieurs lignes sont visibles ensemble dans la zone photo de la plus petite fenêtre. Chaque ligne visible contient une petite vignette, le nom du fichier, les étoiles selon les règles déjà affichées sous les vignettes, et la décision selon les symboles déjà utilisés. Le chemin relatif peut rester une info-bulle, comme sur la grille ; il n'est pas une colonne.
- **FR-010** : La liste réutilise les gestes de la grille : sélection simple, ⌘-clic, plage avec ⇧-clic, ⌘A, flèches, ouverture de la vue agrandie, attribution des étoiles et des décisions, glisser-déposer de la sélection vers une collection manuelle. Les refus déjà livrés, notamment le dépôt sur une collection intelligente, restent en vigueur. Les actions groupées parcourent les photos sélectionnées dans l'ordre du résultat affiché.
- **FR-011** : En liste, les flèches appliquent les règles actuelles avec une seule colonne : haut et gauche vont à la photo précédente du résultat, bas et droite à la suivante, sans sortir du résultat.
- **FR-012** : Un changement de sens ou de mode conserve les mêmes photos sélectionnées, y compris hors écran, et la même photo principale. Il ne choisit pas une autre photo. La photo principale est ramenée dans la zone visible lorsque le résultat la contient encore et que la fenêtre peut la montrer. Si elle est déjà entièrement visible, l'écran ne saute pas.
- **FR-013** : La photo suivante et la photo précédente, dans la grille, la liste, la vue agrandie et la comparaison, suivent l'ordre du résultat affiché.
- **FR-014** : Le sens et le mode sont des préférences d'interface de l'application. Elles valent pour toutes les bibliothèques. Elles ne sont pas enregistrées avec les photos, les décisions, les notes ou les collections. Elles sont lues au lancement et écrites seulement lorsque la personne change le choix. Une valeur absente ou illisible se lit comme le sens croissant et les vignettes, et n'est pas réécrite tant que la personne ne choisit pas. Changer de bibliothèque, de collection, de personne ou de période ne les réinitialise pas.
- **FR-015** : Changer le sens ou le mode ne relance pas une découverte du dossier, ne modifie aucun original, aucun sidecar, aucun fichier `.mediahub/` et aucune donnée de catalogue autre que ces préférences d'interface. Les budgets du cache de vignettes restent ceux déjà en place. Le passage en liste ne demande pas une image entière par photo : une vignette n'est demandée que pour une ligne qui s'affiche, par le même cache qu'aujourd'hui, et une demande peut encore être annulée lorsque la ligne quitte l'écran.
- **FR-016** : Dans la plus petite fenêtre déjà admise, « Trier » et « Affichage » restent entiers et activables. La recherche et « Filtres » restent utilisables. Rien de l'en-tête ni d'une ligne de liste ne sort de la fenêtre. Le nom de fichier cède en premier si la place manque.
- **FR-017** : Les boutons, les menus et les lignes sont utilisables au clavier et avec VoiceOver. Chaque contrôle a un nom. Le choix en cours est annoncé. Une ligne annonce le nom du fichier, les étoiles et la décision. La couleur ne porte pas seule ces informations.
- **FR-018** : Avec le sens croissant et le mode vignettes, la grille, la vue agrandie, la comparaison et le reste de l'en-tête (nom, compteur, recherche, **Filtres**, pastilles, collection intelligente) gardent leur comportement déjà livré.

### Key Entities

- **Sens de tri** : `Croissant` ou `Décroissant`. Une seule valeur à la fois. Absent ou illisible signifie `Croissant`.
- **Mode d'affichage** : `Vignettes` ou `Liste`. Une seule valeur à la fois. Absent ou illisible signifie `Vignettes`.
- **Préférence de présentation** : le sens et le mode, ensemble, à la portée de l'application entière. Elle survit au lancement. Elle n'est pas une donnée de tri des photos.
- **Résultat affiché** : la liste ordonnée des photos déjà retenues par le périmètre, la recherche et les filtres. Le sens s'applique à cette liste entière. Le mode change seulement sa présentation.
- **Ligne de liste** : la présentation compacte d'une photo du résultat. Elle montre une petite vignette, le nom du fichier, les étoiles et la décision. Le nom affiché n'est pas la clé de tri.
- **Photo principale** : la photo que le panneau et la vue agrandie suivent déjà lorsque plusieurs photos sont sélectionnées. Un changement de sens ou de mode la conserve.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Depuis l'en-tête, la personne choisit l'autre sens en un geste. Le menu montre ce sens. Le nombre de photos reste identique et la première photo du résultat est celle attendue par l'inverse de l'ordre croissant, y compris lorsqu'une recherche et un filtre sont actifs.
- **SC-002** : Après un changement de sens ou de mode, chaque photo qui était sélectionnée l'est encore, et la photo principale est visible dans la fenêtre lorsqu'elle fait partie du résultat.
- **SC-003** : Fermer puis rouvrir l'application retrouve le dernier sens et le dernier mode, sur une autre bibliothèque comme sur la même. Une préférence jamais écrite laisse l'ordre et la grille d'aujourd'hui.
- **SC-004** : Sur un résultat déjà en mémoire d'au moins 20 000 photos, changer de sens ou passer en liste met à jour le premier écran sans parcourir à nouveau le dossier et sans attendre une vignette pour chacune des 20 000 photos.
- **SC-005** : Dans la plus petite fenêtre déjà admise, les deux boutons sont entiers et activables, et une ligne de liste laisse voir la vignette, le nom, les étoiles et la décision.
- **SC-006** : Une personne au clavier seul ouvre chaque menu, choisit une entrée, abandonne avec Échap, sélectionne tout le résultat avec ⌘A, étend une plage et déplace la photo principale avec les flèches, en grille et en liste. VoiceOver annonce le choix en cours et le contenu d'une ligne.
- **SC-007** : Avec le sens croissant et les vignettes, les parcours déjà livrés de la grille, de la vue agrandie et de l'en-tête se terminent comme avant cette slice.

## Assumptions

- Le placement des boutons suit `Maquette/filtragecompact.png`. Les couleurs suivent `Maquette/maquette2.png`. Aucune autre commande dessinée sur ces maquettes n'entre dans la slice.
- La portée des préférences suit les préférences d'interface déjà mémorisées pour toute l'application, plutôt qu'une valeur différente par bibliothèque. Le catalogue n'est pas leur lieu.
- Aucun raccourci clavier nouveau ne bascule le sens ou le mode. Le clavier agit sur les boutons et les menus lorsqu'ils ont le focus, et sur les photos lorsque la zone photo a le focus.
- « Photo principale » désigne la photo déjà suivie par le panneau et la vue agrandie. La slice ne change pas la règle qui la désigne.
- La liste n'ajoute pas de colonne au-delà de la vignette, du nom, des étoiles et de la décision. L'info-bulle de chemin, si elle reste, n'est pas une colonne.
- Les essais automatisés et l'essai manuel utilisent des données synthétiques ou temporaires. Ils n'ouvrent pas une bibliothèque personnelle.
- La slice 026 reste la référence de l'en-tête compact. Cette slice ajoute seulement les deux commandes que la 026 avait écartées. Le panneau de filtres, les pastilles et la recherche gardent leurs règles.
