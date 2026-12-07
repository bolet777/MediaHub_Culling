# Feature Specification: Repères de décision et sélection

**Feature Branch**: `038-reperes-decision-selection` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-07

**Status**: Draft

**Input**: Distinguer vite les décisions de tri (conserver, à revoir, rejeter, sans décision) tout en gardant l’harmonie bronze, sans confondre la décision et la sélection active. Référence visuelle : la variante du bas de [`Maquette/decision.png`](../../Maquette/decision.png), « Rejets atténués ». Les titres (« Décisions sous les photos », « Rejeter », « À revoir », « Conserver », « Rejets atténués · recommandé ») et la légende du bas sont des annotations de la planche : ils ne figurent pas dans l’application. La référence générale de l’application reste `Maquette/maquette2.png`.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Lire la décision sous les étoiles (Priority: P1)

En parcourant la grille ou la liste, la personne reconnaît conserver, à revoir et rejeter par la forme de l’icône, renforcée par une teinte bronze discrète. L’icône est sous la photo, à droite sur la ligne des étoiles. Rien n’est dessiné par-dessus la photo pour dire la décision.

**Why this priority**: C’est le repère le plus fréquent. Une pastille saturée ou posée sur l’image casse la lecture de la photo et l’harmonie bronze.

**Independent Test**: Quatre photos, une par décision, en grille puis en liste. Conserver montre une coche, à revoir une horloge, rejeter une croix, sans décision ne montre pas d’icône de décision. Aucun texte de la planche n’apparaît.

**Acceptance Scenarios**:

1. **Given** une photo conservée, **When** la personne regarde la vignette, **Then** une coche bronze teintée de vert sauge est à droite des étoiles, sur un fond légèrement teinté, et aucun badge ni texte de décision ne couvre la photo.
2. **Given** une photo à revoir, **When** la personne regarde la vignette, **Then** une horloge bronze neutre occupe le même emplacement, avec son propre fond légèrement teinté.
3. **Given** une photo rejetée, **When** la personne regarde la vignette, **Then** une croix bronze teintée de rouge occupe le même emplacement. La forme reste une croix, jamais une corbeille.
4. **Given** une photo sans décision, **When** la personne regarde la vignette, **Then** l’emplacement de l’icône reste vide, comme aujourd’hui, sans pastille colorée supplémentaire.
5. **Given** les mêmes quatre photos en mode liste, **When** la personne lit la ligne, **Then** les mêmes formes et les mêmes teintes apparaissent à côté des étoiles de la ligne, pas sur la petite vignette.
6. **Given** une fenêtre étroite puis une fenêtre large, **When** les vignettes deviennent plus petites ou plus grandes, **Then** l’icône reste un disque rond, non déformé, au même endroit relatif.

---

### User Story 2 - Voir qu’une photo est rejetée sans la perdre (Priority: P1)

Une photo rejetée est un peu plus sombre dans sa partie photo seulement. Le nom, les étoiles, l’icône de décision et le cadre de sélection gardent leur luminosité. Conserver, à revoir et sans décision restent à la luminosité normale.

**Why this priority**: Le rejet doit se voir au balayage, y compris quand l’icône est petite, sans faire croire que la cellule est inactive ni masquer une photo déjà sombre.

**Independent Test**: Deux photos également claires, l’une rejetée et l’autre conservée : seule la partie photo de la rejetée est assombrie d’environ un cinquième. Une photo sombre rejetée reste reconnaissable. L’aperçu détaillé, la vue agrandie et la comparaison de la même photo rejetée ne sont pas assombris.

**Acceptance Scenarios**:

1. **Given** une photo rejetée dont la vignette est affichée, **When** la personne la compare à une photo non rejetée de luminosité semblable, **Then** seule la partie photo est légèrement assombrie, d’environ 20 % au départ, à confirmer à l’œil dans la vraie fenêtre.
2. **Given** une photo rejetée, **When** la personne lit le nom, les étoiles et l’icône, **Then** ces éléments ont la même luminosité que sur une photo non rejetée.
3. **Given** une photo conservée, à revoir ou sans décision, **When** elle est affichée, **Then** sa partie photo n’est pas assombrie par cette slice.
4. **Given** une photo sombre rejetée, **When** elle est affichée en vignette, **Then** on reconnaît encore le sujet. L’assombrissement ne ressemble pas à une cellule désactivée.
5. **Given** une photo rejetée ouverte dans l’aperçu détaillé, la vue agrandie ou la comparaison, **When** la personne regarde l’image, **Then** cette image a la luminosité fidèle, sans l’assombrissement de la vignette.
6. **Given** le mode liste, **When** une ligne est rejetée, **Then** seule la petite vignette est assombrie. Le nom, les étoiles et l’icône de la ligne ne le sont pas.
7. **Given** une décision qui passe de rejeté à conservé, puis à sans décision, **When** la vignette se met à jour, **Then** l’assombrissement disparaît dès le premier changement et ne revient pas. La photo affichée reste la même.

---

### User Story 3 - Sélectionner sans recolorer la décision (Priority: P1)

Le cadre cuivre autour de l’image dit seulement que la photo est sélectionnée. Une photo sélectionnée peut être conservée, à revoir, rejetée ou sans décision. En sélection multiple, chaque photo garde son propre repère de décision.

**Why this priority**: Aujourd’hui le cadre et la décision peuvent se lire comme une seule information. Le tri en groupe devient faux si la couleur du cadre « dit » la décision.

**Independent Test**: Sélectionner tour à tour une photo de chaque décision, puis les quatre ensemble. Le cadre entoure l’image dans tous les cas. Les icônes ne changent pas avec la sélection. Aucune bordure verte ou rouge n’apparaît.

**Acceptance Scenarios**:

1. **Given** une photo sélectionnée, de n’importe quelle décision, **When** la personne regarde la vignette, **Then** un cadre cuivre entoure uniquement l’image.
2. **Given** une photo non sélectionnée, **When** elle porte une décision, **Then** l’icône de décision est visible et l’image n’a pas de cadre de sélection.
3. **Given** plusieurs photos sélectionnées, de décisions différentes, **When** la personne parcourt la sélection, **Then** chacune garde son icône et, si elle est rejetée, son assombrissement de photo. Le cadre ne prend pas la teinte de la décision.
4. **Given** une photo rejetée et sélectionnée, **When** la personne la regarde, **Then** le cadre cuivre reste à pleine luminosité autour de la photo assombrie.
5. **Given** une sélection de plusieurs photos, **When** la personne distingue la photo principale des autres photos sélectionnées, **Then** la distinction déjà en place (cadre plus marqué pour la principale, repère plus léger pour les autres) reste lisible, et ce repère n’est pas l’icône de décision « conserver ».
6. **Given** le focus clavier sur la grille ou la liste, **When** la personne se déplace avec les flèches, **Then** le focus ne remplace pas le cadre de sélection et ne peint pas une décision.
7. **Given** le mode liste, **When** une ligne est sélectionnée, **Then** la sélection se lit comme une sélection de ligne, cohérente avec le cadre sur la petite vignette, sans colorer la ligne selon la décision.

---

### User Story 4 - Commander la décision dans l’inspecteur (Priority: P2)

Les boutons Conserver, À revoir et Rejeter de l’inspecteur restent en bronze du thème. On distingue encore le bouton actif, le survol et l’état inactif. La ligne qui rappelle la décision de la photo utilise les mêmes teintes discrètes que les icônes des vignettes.

**Why this priority**: Les vignettes et l’inspecteur ne doivent pas raconter deux palettes. Les commandes, elles, restent des commandes bronze, pas des feux tricolores.

**Independent Test**: Avec une photo sélectionnée, activer chaque décision depuis l’inspecteur. Le bouton actif se distingue du survol et d’un bouton inactif même si l’on retire la couleur. La ligne d’état et la vignette montrent la même décision.

**Acceptance Scenarios**:

1. **Given** les trois commandes de décision, **When** aucune n’est active, **Then** leurs icônes sont le bronze du thème, et chaque commande reste nommée (Conserver, À revoir, Rejeter).
2. **Given** une commande active, **When** la personne la compare à une commande survolée et à une commande inactive, **Then** le fond, le contour, le soulignement et la disponibilité permettent de les distinguer.
3. **Given** la ligne d’état « Votre décision », **When** la photo est conservée, à revoir ou rejetée, **Then** le symbole et la teinte suivent le repère de la vignette. Sans décision, la ligne le dit sans pastille colorée de vignette.
4. **Given** une sélection multiple, **When** le panneau de groupe remplace l’aperçu d’une photo, **Then** les commandes de décision groupées suivent le même bronze et les mêmes états.

---

### User Story 5 - Annoncer, réutiliser, ne rien écrire (Priority: P2)

Un lecteur d’écran annonce la décision et la sélection comme deux faits. Après un défilement, un filtre ou un changement de mode, une cellule réutilisée ne garde pas l’assombrissement, l’icône ou le cadre de la photo précédente. Les fichiers, les images décodées et les caches ne changent pas.

**Why this priority**: Un repère faux après réutilisation, ou une annonce qui mélange décision et sélection, ferait trier la mauvaise photo. L’effet doit rester une présentation.

**Independent Test**: Décider, filtrer, défiler, revenir, changer grille et liste. La cellule qui réapparaît correspond à la photo qu’elle montre. Le libellé accessible contient la décision, y compris « Sans décision », et l’état de sélection, y compris la photo principale d’un groupe.

**Acceptance Scenarios**:

1. **Given** une vignette, **When** un lecteur d’écran la lit, **Then** la décision (Conserver, À revoir, Rejeter ou Sans décision) et l’état de sélection (non sélectionnée, sélectionnée, ou sélectionnée et photo principale) sont deux informations distinctes.
2. **Given** une cellule qui montrait une photo rejetée, **When** elle est réutilisée pour une photo conservée, à revoir ou sans décision, **Then** l’assombrissement, l’icône et le cadre sont ceux de la nouvelle photo.
3. **Given** un défilement qui annule un chargement de vignette, **When** la cellule quitte l’écran, **Then** l’annulation actuelle reste, et la cellule ne conserve pas un voile ou une icône périmés.
4. **Given** une photo rejetée, **When** on compare le fichier, l’image décodée et le cache de vignettes avant et après l’affichage, **Then** ils sont inchangés. L’assombrissement n’existe que dans la présentation.
5. **Given** les raccourcis, les clics, ⌘-clic, ⇧-clic, ⌘A, les filtres, le tri, le glisser-déposer, l’ouverture, les étoiles et l’écriture des métadonnées, **When** la personne s’en sert, **Then** leur effet est celui d’avant cette slice.

---

### Edge Cases

- Photo rejetée et sélectionnée : photo assombrie, cadre cuivre non assombri, icône non assombrie.
- Photo rejetée indisponible ou illisible : le traitement actuel d’indisponibilité ou d’erreur reste. Cette slice n’ajoute pas un second assombrissement par-dessus.
- Photo rejetée sans image encore chargée : pas de voile sur le fond vide. Le voile n’apparaît qu’avec l’image.
- Sélection multiple mêlant les quatre décisions, y compris des photos hors du premier écran ramenées au défilement.
- Photo claire et photo sombre, chacune rejetée et non rejetée.
- Passage rejeté → conservé → sans décision sans recharger une autre image.
- Changement de mode grille / liste, filtre qui retire les rejets, puis retour : aucune cellule ne garde le voile d’une autre photo.
- Focus clavier, survol des commandes, contraste augmenté et différenciation sans couleur : la forme (coche, horloge, croix, cadre plus ou moins marqué) reste lisible si la teinte s’affaiblit.
- Les annotations de [`Maquette/decision.png`](../../Maquette/decision.png) ne sont pas des libellés de l’application.
- Une capture hors écran et la planche ne prouvent pas la lisibilité dans la fenêtre réelle.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Chaque photo décidée montre une seule icône sous l’image, à droite sur la ligne des étoiles : coche pour conserver, horloge pour à revoir, croix pour rejeter.
- **FR-002**: Les teintes sont discrètes et bronze : vert sauge pour conserver, bronze neutre pour à revoir, bronze teinté de rouge pour rejeter. Le fond de l’icône est légèrement teinté de la même famille. La forme distingue la décision même si la couleur est retirée.
- **FR-003**: Aucun badge, aucune bordure verte ou rouge, ni aucun texte de décision ne couvre la photo. Sans décision, aucune pastille colorée n’est ajoutée.
- **FR-004**: La grille et la liste utilisent les mêmes repères. La liste ne dessine pas une seconde famille d’icônes.
- **FR-005**: La partie photo d’une vignette rejetée est assombrie d’environ 20 % au départ. Le nom, les étoiles, l’icône de décision et le cadre de sélection ne le sont pas. Conserver, à revoir et sans décision gardent la luminosité normale de la photo.
- **FR-006**: L’assombrissement est une présentation. Il ne modifie pas le fichier, l’image décodée, ni le cache de vignettes. L’aperçu détaillé, la vue agrandie et la comparaison restent fidèles.
- **FR-007**: En liste, l’assombrissement ne concerne que la petite vignette.
- **FR-008**: Une photo sombre rejetée reste reconnaissable. L’effet ne doit pas être celui d’une cellule désactivée. La valeur initiale d’environ 20 % se juge dans la vraie fenêtre ; un ajustement visuel reste dans une plage étroite autour de cette valeur et est consigné.
- **FR-009**: Le cadre cuivre autour de l’image indique uniquement la sélection active. Il est indépendant de la décision. Une photo rejetée sélectionnée garde ce cadre non assombri.
- **FR-010**: La distinction actuelle entre photo sélectionnée, photo principale d’un groupe et focus clavier est conservée. Le focus clavier ne devient pas un second code couleur de décision.
- **FR-011**: En liste, la sélection de ligne reste cohérente avec FR-009 : elle ne prend pas la couleur de la décision.
- **FR-012**: Les commandes de décision de l’inspecteur utilisent le bronze du thème. Les états actif, survolé et inactif restent distincts par autre chose que la seule teinte de l’icône.
- **FR-013**: La ligne d’état de la décision dans l’inspecteur reprend le symbole et la teinte discrète du repère de vignette. Les styles partagés empêchent une palette différente entre la grille, la liste et cette ligne.
- **FR-014**: Le libellé accessible énonce séparément la décision, y compris « Sans décision », et l’état de sélection, y compris « photo principale » lorsqu’il s’applique.
- **FR-015**: À la réutilisation d’une cellule, après défilement, filtrage ou changement de mode, l’assombrissement, l’icône et la sélection sont réinitialisés avant d’afficher la photo suivante. L’annulation des chargements de vignettes est conservée.
- **FR-016**: Les décisions, leurs valeurs, leur synchronisation, les étoiles et leur interaction, les clics, ⌘-clic, ⇧-clic, ⌘A, la navigation, les filtres, le tri, le glisser-déposer, l’ouverture des photos, les autorisations d’écriture et les métadonnées gardent leur comportement actuel.
- **FR-017**: Les essais prévus couvrent les quatre décisions, sélectionnées et non sélectionnées ; une sélection multiple mélangée ; des photos claires et sombres ; la grille et la liste ; des vignettes petites et grandes (fenêtre étroite et fenêtre large, et la petite vignette de liste) ; le passage rejeté → conservé → sans décision ; la réutilisation des cellules ; le focus, le survol et l’accessibilité ; l’absence d’effet dans le visualiseur et les caches.
- **FR-018**: Les captures hors écran sont distinguées des essais dans la vraie fenêtre. La planche [`Maquette/decision.png`](../../Maquette/decision.png) n’est pas présentée comme une validation de lisibilité.

### Key Entities

- **Repère de décision**: décision affichée (conserver, à revoir, rejeter, ou absence), forme (coche, horloge, croix, ou rien), teinte et fond légèrement teinté. Ce n’est pas une nouvelle valeur enregistrée.
- **Voile de rejet**: assombrissement d’environ 20 % limité à la partie photo affichée, présent seulement pour une photo rejetée dont l’image de vignette est montrée.
- **Cadre de sélection**: contour cuivre de l’image, épaisseur déjà utilisée pour la photo principale et pour les autres photos d’un groupe. Indépendant du repère de décision.
- **Commande de décision**: bouton de l’inspecteur, bronze du thème, états repos, survol, actif et inactif.
- **Annonce accessible**: deux faits séparés, décision et sélection.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Lors d’un essai dans la vraie fenêtre, une personne identifie les quatre situations (conserver, à revoir, rejeter, sans décision), avec et sans sélection, sur au moins quatre photos, sans lire une légende et sans s’appuyer sur la planche.
- **SC-002**: Sur deux photos de luminosité semblable, seule la partie photo de la rejetée est visiblement plus sombre, d’environ un cinquième, tandis que le nom, les étoiles, l’icône et le cadre restent au même niveau que sur la photo voisine.
- **SC-003**: Une photo sombre rejetée reste reconnaissable dans cet essai : ce n’est ni une cellule noire, ni le rendu d’une photo indisponible.
- **SC-004**: Une sélection qui mélange les quatre décisions montre un cadre cuivre sur chaque photo sélectionnée et le repère propre de chacune.
- **SC-005**: Le passage rejeté → conservé → sans décision met à jour l’icône et retire l’assombrissement sans changer de photo affichée et sans écrire dans le dossier.
- **SC-006**: L’aperçu détaillé, la vue agrandie et la comparaison d’une photo rejetée ne sont pas assombris par rapport à la même photo si elle était conservée.
- **SC-007**: Pour un échantillon couvrant les quatre décisions et une sélection multiple, chaque annonce accessible contient la décision et l’état de sélection comme deux faits.
- **SC-008**: Les tests automatisés sur données temporaires couvrent les cas de FR-017 qui ne dépendent pas de l’œil. Les captures hors écran sont étiquetées comme telles. L’essai manuel de [quickstart.md](quickstart.md) reste distinct et n’est pas déclaré fait par la seule existence de la planche ou des captures.

## Assumptions

- L’emplacement actuel est le bon : image, nom, puis ligne des étoiles avec l’icône à droite. Cette slice ne déplace pas le nom ni les étoiles.
- « Environ 20 % » signifie un assombrissement léger de la photo affichée, pas une cellule entière grisée. La valeur de départ est fixée dans le plan. Un réglage visuel après l’essai manuel reste entre 15 % et 25 % et est écrit dans le compte rendu ; au-delà, la spécification est reprise.
- Les vignettes « petites et grandes » sont celles que la fenêtre produit déjà (grille plus étroite ou plus large) et la petite vignette de la liste. Aucun nouveau réglage de taille n’est ajouté.
- Le cadre de sélection devient cuivre. Les étoiles restent pêche et cuivre comme aujourd’hui. Le petit repère des autres photos d’un groupe reste distinct de la coche « conserver ».
- Les commandes de l’inspecteur sont bronze pour les trois décisions. La ligne d’état, elle, suit les teintes discrètes des vignettes, pour que l’état lu et l’icône vue soient la même famille.
- Une photo indisponible ou illisible ne reçoit pas le voile de rejet en plus de son traitement actuel.
- Le focus clavier reste celui de la grille ou de la liste. Cette slice n’ajoute pas un anneau de focus par cellule.
- La variante du haut de la planche n’est pas une deuxième interface. Seule la variante du bas est la référence de cette slice.

## Hors périmètre

- Changer les valeurs des décisions, leur enregistrement, leur synchronisation ou les raccourcis.
- Changer le clic sur les étoiles, les filtres, le tri, le glisser-déposer, l’ouverture, les autorisations d’écriture ou les métadonnées.
- Assombrir l’aperçu détaillé, la vue agrandie ou la comparaison.
- Réécrire les pixels, les décodages ou les caches.
- Ajouter les titres ou la légende de la planche dans l’application.
- Installer l’application, modifier les scripts, ou toucher aux dossiers personnels.
