# Feature Specification: En-tête compact de la grille

**Feature Branch**: `026-compact-filter-header` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-05

**Status**: Draft

**Input**: Remplacer l’en-tête de la grille par une barre compacte de recherche, filtrage, tri et affichage, conforme à `Maquette/filtragecompact.png`, sans changer les règles de recherche, de filtrage ou de culling.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Rechercher et parcourir dans un en-tête court (Priority: P1)

La personne reconnaît sa bibliothèque, lit le compteur et cherche un fichier dans un en-tête qui laisse la place aux photos.

**Why this priority**: Le gain de place est la raison de la slice. Sans cette barre, le panneau de filtres n’a pas d’appui.

**Independent Test**: Ouvrir une bibliothèque sans critère actif. Le nom, le compteur, la recherche et « Filtres » sont utilisables. La grille commence aussitôt sous cet en-tête, plus haut qu’avec l’en-tête actuel à fenêtre égale.

**Acceptance Scenarios**:

1. **Given** une bibliothèque affichée sans critère de barre, **When** la personne regarde le haut de la grille, **Then** la première ligne montre le nom à gauche et le compteur à sa suite, et la seconde ligne montre « Rechercher un fichier… » puis « Filtres ».
2. **Given** cette même situation, **When** aucun critère n’est actif, **Then** aucune rangée de pastilles n’apparaît et « Filtres » n’affiche pas de badge.
3. **Given** le champ de recherche, **When** la personne tape, efface, valide par Entrée ou quitte par Échap, **Then** le texte suit les règles actuelles : la grille se met à jour à chaque frappe, le nom du fichier est cherché avec son extension et sans son dossier, la casse est ignorée, les accents sont conservés, le texte est limité à 200 caractères, Entrée ou Échap rendent le clavier à la grille et conservent le texte.
4. **Given** une découverte, une lecture de mots-clés et de personnes, une synchronisation de décisions, un dossier indisponible ou une actualisation, **When** ces états se produisent, **Then** les mêmes messages, le même bouton « Voir » en cas de conflit et la même ligne d’actualisation apparaissent aux mêmes moments, sans rangée vide lorsqu’ils sont absents.
5. **Given** la vue agrandie ou la comparaison ouverte, **When** la grille n’est plus au centre, **Then** cet en-tête ne garde aucune place, et les critères restent en mémoire comme aujourd’hui.

---

### User Story 2 - Préparer des filtres puis les appliquer (Priority: P1)

La personne ouvre « Filtres », ajuste les critères déjà connus, puis confirme ou renonce. La grille ne bouge pas pendant la préparation.

**Why this priority**: C’est le nouveau geste. Sans lui, la barre compacte retirerait des commandes ou appliquerait des essais non voulus.

**Independent Test**: Avec un résultat déjà filtré, ouvrir le panneau, changer un critère, constater que la grille, les pastilles et le badge ne changent pas, puis appliquer et constater qu’ils changent ensemble. Recommencer et fermer sans appliquer : rien ne reste du brouillon.

**Acceptance Scenarios**:

1. **Given** des critères déjà appliqués, **When** la personne ouvre « Filtres », **Then** un panneau opaque, ancré au bouton, s’affiche par-dessus la grille. La grille ne se décale pas et ne change pas de taille. Les contrôles montrent les critères appliqués.
2. **Given** le panneau ouvert, **When** la personne change une décision, les étoiles, le mot-clé ou un format, **Then** ces changements restent provisoires : les photos affichées, les pastilles et le badge restent ceux des critères appliqués.
3. **Given** un brouillon différent, **When** la personne choisit « Appliquer », **Then** le panneau se ferme, les critères appliqués deviennent le brouillon, et les photos, les pastilles, le badge et le compteur « n photos sur N » décrivent la même combinaison.
4. **Given** un brouillon différent, **When** la personne choisit « Fermer », appuie sur Échap alors que le panneau est la surface flottante de premier plan, ou clique hors du panneau, **Then** le brouillon est abandonné. À la réouverture, les contrôles montrent les critères appliqués, sans trace des valeurs abandonnées.
5. **Given** le panneau, **When** la personne parcourt ses sections, **Then** elle retrouve les quatre décisions, les sept choix d’étoiles, la liste des mots-clés et les formats aujourd’hui proposés dans « Plus de filtres ». Aucun critère nouveau n’apparaît.
6. **Given** un format actif et la section « Autres filtres » repliée, **When** la personne regarde le titre de la section, **Then** elle voit que ce critère est actif. Le déplier montre les mêmes choix.

---

### User Story 3 - Lire et retirer les filtres appliqués (Priority: P1)

La personne voit ce qui filtre vraiment la grille et retire un critère sans passer par le panneau.

**Why this priority**: Les pastilles sont le seul rappel visible une fois le panneau fermé. Un brouillon ne doit pas les contredire ni les restaurer.

**Independent Test**: Appliquer plusieurs critères, retirer une pastille, puis rouvrir le panneau et appliquer sans rien changer d’autre : le critère retiré ne revient pas. « Tout effacer » vide les critères de la barre et laisse la vue courante.

**Acceptance Scenarios**:

1. **Given** des critères appliqués, **When** la personne lit « Filtres », **Then** le badge compte les conditions actives représentées par les pastilles. Une valeur par défaut (« Toutes les décisions », « Toutes les notes », « Tous les mots-clés », aucun format) ne compte pas. Un brouillon non appliqué ne compte pas. Zéro critère masque le badge.
2. **Given** une pastille, **When** la personne la retire, **Then** cette condition disparaît tout de suite des photos, des pastilles, du badge et du compteur.
3. **Given** le panneau déjà ouvert avec d’autres modifications provisoires, **When** la personne retire une pastille ou choisit « Tout effacer », **Then** cette action immédiate est conservée. Un « Appliquer » ultérieur ne la défait pas.
4. **Given** une collection, une personne, une période ou une autre vue affichée, **When** la personne choisit « Tout effacer », **Then** les critères de la barre disparaissent et la vue reste, comme aujourd’hui.
5. **Given** plusieurs pastilles, **When** la largeur manque, **Then** elles passent à la ligne. « Tout effacer » reste visible et actionnable à côté d’elles.

---

### User Story 4 - Garder l’ordre et la densité actuels (Priority: P2)

La personne continue de parcourir les photos dans l’ordre et la taille de grille qu’elle a déjà. La maquette montre « Trier » et « Affichage » ; le produit n’a aucune commande correspondante à regrouper.

**Why this priority**: Ajouter ces boutons vides, ou inventer des modes pour les remplir, changerait le parcours sans demande fonctionnelle. Le conserver est vérifiable seul.

**Independent Test**: Comparer l’ordre des photos et le nombre de colonnes avant et après, à fenêtre égale. Aucun menu de tri ni d’affichage n’est proposé. Les raccourcis déjà présents continuent d’agir sur leur cible actuelle.

**Acceptance Scenarios**:

1. **Given** une bibliothèque, **When** la personne parcourt la grille, **Then** l’ordre reste l’ordre actuel de la bibliothèque, du chemin relatif, sans préférence nouvelle et sans raccourci nouveau.
2. **Given** une largeur de fenêtre, **When** la grille se dispose, **Then** le nombre de colonnes suit cette largeur comme aujourd’hui. Aucune préférence de taille n’est créée.
3. **Given** la barre compacte, **When** la personne cherche un bouton « Trier » ou « Affichage », **Then** ces boutons sont absents. Les commandes de la vue agrandie, de la comparaison, du passage à la photo suivante et de la lecture technique restent à leur place actuelle.

---

### User Story 5 - Enregistrer la combinaison comme collection intelligente (Priority: P2)

La personne enregistre les critères par le bouton secondaire de l’en-tête ou par celui du panneau. Les deux ouvrent la même action, avec les mêmes règles qu’aujourd’hui.

**Why this priority**: L’enregistrement existe déjà. Le déplacer sans en changer le résultat évite une collection différente de ce que la grille montre. Un brouillon encore ouvert doit rester un choix explicite.

**Independent Test**: Avec une combinaison déjà appliquée et enregistrable, et un brouillon identique, les deux boutons ouvrent la même feuille. Avec un brouillon différent, les deux ouvrent le même dialogue à trois choix. Après un enregistrement réussi, la collection devient la vue et les pastilles s’effacent, comme aujourd’hui.

**Acceptance Scenarios**:

1. **Given** des critères appliqués que l’enregistrement actuel accepte, et un panneau fermé ou un brouillon identique à ces critères, **When** la personne utilise le bouton de l’en-tête ou celui du panneau, **Then** la même feuille s’ouvre directement, sur cette combinaison appliquée, sans dialogue supplémentaire.
2. **Given** une vue autre que la bibliothèque entière, deux mots-clés distincts en jeu, une combinaison vide ou non enregistrable, **When** la personne cherche à enregistrer, **Then** l’action n’est pas offerte, ni dans l’en-tête ni dans le panneau.
3. **Given** un mot-clé seul, **When** l’enregistrement réussit, **Then** la collection est du même type qu’aujourd’hui pour un mot-clé seul. **Given** toute autre combinaison acceptée, **When** l’enregistrement réussit, **Then** elle est du même type qu’aujourd’hui pour une combinaison. La collection devient la vue et les pastilles s’effacent.
4. **Given** un panneau ouvert dont le brouillon diffère des critères appliqués, **When** la personne utilise l’un ou l’autre bouton d’enregistrement, **Then** les deux ouvrent le même dialogue : « Des modifications de filtres ne sont pas encore appliquées. Quels critères souhaitez-vous enregistrer ? » Les trois choix sont « Appliquer puis enregistrer », « Enregistrer les critères appliqués » et « Annuler ». L’ouverture de ce dialogue laisse le brouillon, les photos, les pastilles et le badge inchangés.
5. **Given** ce dialogue, et une combinaison qui reste enregistrable une fois le brouillon appliqué, **When** la personne choisit « Appliquer puis enregistrer », **Then** le brouillon est appliqué, la grille, les pastilles et le badge s’actualisent, puis la feuille d’enregistrement s’ouvre sur les critères désormais appliqués. **When** elle annule ensuite cette feuille, **Then** aucun enregistrement n’a lieu et les filtres restent ceux qui viennent d’être appliqués.
6. **Given** ce dialogue, **When** la personne choisit « Enregistrer les critères appliqués », **Then** la feuille s’ouvre sur les critères déjà appliqués et le brouillon reste intact. **When** elle annule cette feuille, **Then** elle retrouve le panneau avec ce brouillon, et les critères appliqués n’ont pas changé.
7. **Given** ce dialogue, **When** la personne choisit « Annuler », **Then** elle retrouve le panneau avec le brouillon intact. Rien n’est appliqué et rien n’est enregistré.

---

### Edge Cases

- Nom de bibliothèque très long : le nom se tronque, le compteur et le bouton d’enregistrement restent lisibles et cliquables.
- Fenêtre étroite, jusqu’à la largeur minimale actuelle : la recherche et « Filtres » passent sur plusieurs lignes s’il le faut, sans chevauchement et sans commande hors d’atteinte. La largeur minimale de la fenêtre ne grandit pas.
- Nombreuses pastilles : elles passent à la ligne ; « Tout effacer » reste sur la même bande, actionnable.
- Panneau plus haut que l’espace libre : il reste entier dans la fenêtre et son contenu défile. Aucune section n’est coupée sans accès.
- Clic sur une pastille ou sur « Tout effacer » pendant que le panneau est ouvert : l’action immédiate a lieu, le panneau se ferme, le reste du brouillon est abandonné, et un appel ultérieur à « Appliquer » n’existe plus pour ce brouillon.
- Saisie dans « Rechercher un fichier… » pendant que le panneau est ouvert : le nom s’applique tout de suite, comme aujourd’hui. Ce clic est hors du panneau : le panneau se ferme et le brouillon des autres critères est abandonné. Le texte de recherche déjà appliqué reste.
- « Appliquer » alors que le brouillon est identique aux critères appliqués : le panneau se ferme et la grille ne se recalcule pas pour un changement nul.
- Changement de bibliothèque, relancement, ou entrée dans une vue qui remet déjà la barre à zéro : le brouillon ouvert est abandonné avec la barre, selon les règles actuelles de remise à zéro.
- Liste de mots-clés vide, en cours de lecture, ou avec l’avertissement de lecture incomplète : les mêmes textes qu’aujourd’hui apparaissent dans la section Mots-clés.
- Aucun format présent : « Autres filtres » le dit et n’offre aucun format inventé. Un format déjà choisi qui disparaît de la bibliothèque reste retirable, comme aujourd’hui.
- Dialogue de choix ou feuille d’enregistrement : leur ouverture n’est pas un clic extérieur. Le brouillon n’est pas abandonné par cette ouverture. Échap et la fermeture du dialogue équivalent à « Annuler ». Échap et l’annulation de la feuille appartiennent à la feuille.
- « Appliquer puis enregistrer » aboutit à une combinaison que les règles actuelles refusent : les filtres restent appliqués, la feuille ne s’ouvre pas, et aucune collection n’est créée.
- Résultat vide après application : le message actuel « Aucune photo ne correspond à ces filtres. » reste, sans second bouton.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: L’en-tête fermé, sans pastille et sans message d’état, tient sur deux lignes : nom de la bibliothèque et compteur à gauche ; recherche extensible puis « Filtres » en dessous. Le bouton secondaire « Collection intelligente… » occupe la droite de la première ligne lorsqu’il est offert. Son nom accessible reste « Enregistrer comme collection intelligente… ».
- **FR-002**: Le compteur garde son sens actuel. Sans critère de barre, il annonce le nombre de photos de la bibliothèque. Avec au moins un critère de barre, il annonce « n photos sur N », n étant les photos affichées et N celles de la bibliothèque. Les mentions de recherche, de lecture, de synchronisation, d’indisponibilité et d’actualisation restent associées à cet en-tête et n’occupent une ligne que lorsqu’elles ont quelque chose à dire.
- **FR-003**: La recherche par nom de fichier conserve son comportement actuel, y compris la mise à jour immédiate, l’effacement dans le champ, la pastille « Nom : … », les limites de texte et le retour du clavier à la grille. Elle ne fait pas partie du brouillon du panneau. Si le panneau est ouvert, utiliser ce champ applique le nom tout de suite, ferme le panneau et abandonne le brouillon des autres critères. Le texte de recherche déjà appliqué reste.
- **FR-004**: Les pastilles n’occupent une rangée que si au moins un critère de barre est appliqué. Chaque pastille reprend le libellé actuel du critère et se retire seule. « Tout effacer » est à proximité et n’agit que sur les critères de la barre.
- **FR-005**: « Filtres » ouvre un panneau ancré à ce bouton, opaque, avec une ombre légère, par-dessus la grille. L’ouverture ne déplace ni ne redimensionne la grille. Le panneau se referme par « Appliquer », « Fermer », Échap lorsqu’il est la surface flottante de premier plan, un clic hors de lui, ou un second appui sur « Filtres ».
- **FR-006**: Le panneau regroupe, dans cet ordre, Décision, Étoiles, Mots-clés et « Autres filtres ». Décision propose Conserver, À revoir, Rejeter et Sans décision, à sélection multiple. Étoiles propose Sans note, Au moins 1 étoile, Au moins 2 étoiles, Au moins 3 étoiles, Au moins 4 étoiles, Au moins 5 étoiles et À vérifier, un seul choix, avec le retrait déjà existant. Mots-clés reprend la liste actuelle : recherche dans la liste seulement, hiérarchie, comptes, un seul chemin, descendants compris. « Autres filtres » est repliable et contient les formats aujourd’hui offerts par « Plus de filtres », à sélection multiple. Un format actif reste visible lorsque la section est repliée.
- **FR-007**: À l’ouverture, le brouillon est une copie des critères appliqués pour les décisions, les étoiles, le mot-clé et les formats. Tant que la personne n’a pas choisi « Appliquer », ce brouillon ne change ni les photos, ni les pastilles, ni le badge, ni le compteur, ni l’enregistrement.
- **FR-008**: « Fermer », Échap sur le panneau de premier plan, un clic hors du panneau et un second appui sur « Filtres » abandonnent le brouillon. La réouverture montre les critères appliqués. Le dialogue de choix et la feuille d’enregistrement ne comptent pas comme un clic hors du panneau.
- **FR-009**: « Appliquer » remplace les critères appliqués de décision, d’étoiles, de mot-clé et de format par le brouillon, laisse le nom de fichier tel qu’il est au moment de l’application, ferme le panneau, puis aligne photos, pastilles, badge et compteur sur ces critères. Le focus revient à la grille, comme après un changement de filtre actuel.
- **FR-010**: Le badge de « Filtres » compte les pastilles des critères appliqués. Il n’existe pas de compteur distinct à réutiliser. Il est masqué à zéro. Les libellés de section qui signifient « aucun critère » ne sont pas des critères.
- **FR-011**: Retirer une pastille et « Tout effacer » agissent tout de suite sur les critères appliqués. Si le panneau est ouvert, il se ferme, le reste du brouillon est abandonné, et l’action immédiate demeure. Un brouillon déjà abandonné ne peut pas la restaurer.
- **FR-012**: Aucun geste immédiat hors du panneau ne le laisse ouvert avec un brouillon périmé. Retirer une pastille, tout effacer et utiliser la recherche ferment le panneau et abandonnent le reste du brouillon, après avoir appliqué leur propre effet immédiat.
- **FR-013**: Les combinaisons restent celles d’aujourd’hui. Une photo affichée satisfait chaque catégorie pour laquelle un critère est posé. Si plusieurs décisions sont posées, l’une d’elles suffit. Si plusieurs formats sont posés, l’un d’eux suffit. Les étoiles portent sur la note affichée. Le mot-clé inclut ses descendants. Le nom porte sur le nom de fichier. Les filtres s’appliquent dans la vue courante. « Tout effacer » retire les filtres de la barre et laisse la vue. Un changement de bibliothèque ou un relancement remet la barre à zéro.
- **FR-014**: La slice n’ajoute aucun mode de tri, aucun mode d’affichage, aucune préférence et aucun raccourci. L’ordre reste celui des chemins de la bibliothèque. La densité suit la largeur de la fenêtre. « Trier » et « Affichage » ne sont pas affichés. Les commandes déjà présentes ailleurs ne sont ni déplacées ni dupliquées.
- **FR-015**: Les barres de vue déjà présentes restent entre l’en-tête et la grille : collection intelligente, collection manuelle, personne, période, filtre de note issu de la barre latérale, filtre par mot-clé ordinaire, membres introuvables et avertissement de lecture incomplète. Le filtre d’étoiles de la barre et le filtre de note de la barre latérale restent deux gestes distincts. Le mot-clé de la barre et le filtre par mot-clé ordinaire restent deux gestes distincts.
- **FR-016**: Les deux boutons d’enregistrement déclenchent la même action et les mêmes règles qu’aujourd’hui. Le panneau fermé, ou un brouillon identique aux critères appliqués, ouvre directement la feuille existante sur ces critères. Un brouillon différent ouvre d’abord le même dialogue depuis les deux boutons : « Des modifications de filtres ne sont pas encore appliquées. Quels critères souhaitez-vous enregistrer ? » « Appliquer puis enregistrer » applique le brouillon, actualise la grille, les pastilles et le badge, puis ouvre la feuille sur les critères devenus appliqués. « Enregistrer les critères appliqués » ouvre la feuille sur les critères déjà appliqués et conserve le brouillon. « Annuler » ramène au panneau avec le brouillon intact, sans appliquer ni enregistrer. Annuler la feuille après « Appliquer puis enregistrer » laisse les filtres appliqués : ce sont deux actions successives. Annuler la feuille après « Enregistrer les critères appliqués » ramène au panneau, brouillon intact. Un enregistrement réussi suit la règle actuelle : la collection devient la vue et les pastilles s’effacent. Le brouillon conservé jusque-là ne réapplique pas ces critères. Si la combinaison issue de « Appliquer puis enregistrer » n’est pas enregistrable selon les règles actuelles, les filtres restent appliqués et la feuille ne s’ouvre pas.
- **FR-017**: L’apparence reprend le style déjà en usage : fond sombre chaud, surfaces gris brun, texte ivoire, accent cuivre et pêche pour l’actif, icônes fines déjà utilisées, contrôles compacts, bordures discrètes, angles modérés. Le bouton d’enregistrement est secondaire. Le panneau est opaque. `Maquette/filtragecompact.png` fixe la disposition de cet en-tête ; `Maquette/maquette2.png` reste la référence visuelle de l’application. La constitution n’est pas modifiée.
- **FR-018**: Sur une fenêtre large, la recherche et « Filtres » tiennent sur une ligne. Sur une fenêtre étroite, le titre long et les pastilles nombreuses ne provoquent ni chevauchement ni commande inaccessible. Les cibles restent confortables et chaque contrôle a un libellé accessible, y compris l’état actif du badge et des sections.
- **FR-019**: L’ouverture du panneau place le focus dans le panneau. La navigation au clavier y circule. La fermeture sans application rend le focus au bouton « Filtres ». « Appliquer » rend le focus à la grille. Le focus ne reste pas dans un panneau déjà fermé.
- **FR-020**: Cette slice ne modifie pas le catalogue, les décisions, les notes, les métadonnées, les collections déjà enregistrées, la sélection, la navigation, les raccourcis existants, le scan, la synchronisation avec les fichiers, ni les préférences existantes. Elle ne demande aucune migration et n’écrit rien dans un dossier de photos.
- **FR-021**: Les anciens contrôles séparés de la barre (Décisions, Étoiles, Mots-clés, Plus de filtres, recherche et enregistrement en rangée) ne restent pas en double à côté de la barre compacte.

### Correspondance des commandes

| Commande actuelle | Nouvelle place | Prise d’effet |
|---|---|---|
| Nom de la bibliothèque | Première ligne, à gauche | Affichage |
| Compteur, découverte, lecture, synchronisation, indisponibilité, actualisation | Première ligne, puis une ligne d’état seulement si elle a un contenu | Inchangé |
| Rechercher un fichier… | Deuxième ligne, champ extensible | Immédiat |
| Décisions | Panneau, section Décision | Au clic sur Appliquer |
| Étoiles | Panneau, section Étoiles | Au clic sur Appliquer |
| Liste des mots-clés | Panneau, section Mots-clés | Au clic sur Appliquer |
| Plus de filtres, formats | Panneau, Autres filtres | Au clic sur Appliquer |
| Pastilles et Tout effacer | Sous la barre, si au moins un critère est appliqué | Immédiat |
| Enregistrer comme collection intelligente… | « Collection intelligente… » dans l’en-tête, et le même libellé complet dans le panneau | Feuille directe si le brouillon est identique ou absent ; dialogue à trois choix s’il diffère |
| Barres de collection, personne, période, note latérale, mot-clé ordinaire | Entre l’en-tête et la grille | Inchangé |
| Ordre des photos | Inchangé, sans bouton Trier | Aucun choix nouveau |
| Densité de la grille | Inchangée, sans bouton Affichage | Aucun choix nouveau |

### Key Entities

- **Critères appliqués**: la combinaison qui filtre vraiment la grille et qui alimente les pastilles, le badge, le compteur et l’enregistrement. Décisions, étoiles, mot-clé, nom, formats.
- **Brouillon du panneau**: copie modifiable des décisions, des étoiles, du mot-clé et des formats. Il naît des critères appliqués à l’ouverture et disparaît à l’application ou à l’abandon. Il ne contient pas le nom de fichier.
- **Pastille**: une condition appliquée, retirable seule. Une décision, un format, le choix d’étoiles, le mot-clé ou le nom produisent chacun une pastille, dans l’ordre déjà utilisé.
- **Vue courante**: bibliothèque, collection, personne, période, filtre de note latéral ou filtre par mot-clé ordinaire. Les critères de la barre s’y ajoutent. « Tout effacer » ne la quitte pas.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: À dimensions de fenêtre et contenu équivalents, l’en-tête fermé sans pastille ni message d’état occupe moins de hauteur que l’en-tête actuel composé du titre, du compteur et de la rangée de filtres. Deux captures, avant et après, le montrent.
- **SC-002**: Sans critère de barre, la zone des pastilles et le badge sont absents : ils ne laissent ni espace vide ni chiffre.
- **SC-003**: Ouvrir et refermer le panneau laisse la première photo visible au même endroit et la grille à la même taille.
- **SC-004**: Une modification non appliquée laisse inchangés le nombre de photos affichées, le texte des pastilles et le badge. Après abandon, une réouverture retrouve exactement les critères appliqués.
- **SC-005**: « Appliquer » rend les photos affichées, les pastilles, le badge et le compteur cohérents avec une seule combinaison. La même combinaison produit les mêmes photos qu’avant cette refonte.
- **SC-006**: Retirer une pastille ou tout effacer, y compris panneau ouvert, met à jour le résultat au même geste. Un essai qui rouvre le panneau et applique le brouillon restant ne restaure pas la condition retirée.
- **SC-007**: Chaque commande de la table de correspondance a un accès visible et un libellé accessible. Aucune commande de cette table n’a deux exemplaires actifs.
- **SC-008**: Un titre long, au moins dix pastilles et la fenêtre à sa largeur minimale ne cachent aucune commande et ne les font pas se chevaucher.
- **SC-009**: Parcourir, filtrer, décider, noter, enregistrer une collection, sélectionner, scanner et synchroniser laissent les mêmes données qu’avant la refonte. Aucune photo n’est modifiée par le seul usage de l’en-tête.
- **SC-010**: La livraison ultérieure distingue les vérifications faites des essais restants. Elle comprend une compilation, les tests des transitions appliquer, abandonner, retirer une pastille et tout effacer, panneau déjà ouvert compris, et les contrôles visuels sans filtre, avec plusieurs filtres, panneau ouvert et fermé, fenêtre large et étroite, titre long et pastilles nombreuses.
- **SC-011**: Lorsque le brouillon diffère, les deux accès présentent les trois choix. « Appliquer puis enregistrer » puis une annulation de la feuille laisse les nouveaux filtres en place. « Enregistrer les critères appliqués » puis une annulation retrouve le brouillon. « Annuler » n’applique ni n’enregistre rien. Un brouillon identique ouvre la feuille directement.

## Assumptions

- Le badge n’a pas de règle de comptage antérieure. Il compte les pastilles, une par condition active.
- « Toutes les décisions », « Toutes les notes » et « Tous les mots-clés » sont les libellés fermés de l’absence de critère. Ils ne créent pas une valeur enregistrable.
- « Autres filtres » s’ouvre replié. S’il contient un format appliqué, son titre montre cet état avant le dépliage.
- Un clic hors du panneau qui touche une pastille, « Tout effacer » ou le champ de recherche exécute ce geste après l’abandon du brouillon. Le geste immédiat n’est pas perdu.
- Échap dans le champ de recherche, panneau fermé, conserve le texte et rend le clavier à la grille. Échap pendant que le panneau est la surface flottante de premier plan ferme ce panneau et abandonne son brouillon.
- Les boutons « Trier » et « Affichage » de la maquette sont une disposition visuelle. L’inspection du produit au 2026-12-05 n’a trouvé ni mode de tri choisi par la personne, ni mode d’affichage choisi par la personne, ni préférence, ni raccourci pour ces deux fonctions. Les ajouter vides ou les remplir de modes nouveaux sortirait du périmètre. Cette absence est une décision de spécification, pas une question ouverte.
- Le dialogue d’enregistrement, tranché le 2026-12-05, est la règle de FR-016. Il n’ajoute pas de quatrième façon de créer une collection : après le choix, la feuille et les règles de création restent celles d’aujourd’hui.
- La réalisation ultérieure laisse inchangés `Scripts/run-app.sh` et `Scripts/install-app.sh`, ne crée aucun commit et n’installe rien dans `/Applications`.
- Aucun amendement de la constitution n’est nécessaire : la slice ne change pas les règles de données, d’écriture ou de périmètre visuel général.
