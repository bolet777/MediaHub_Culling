# Feature Specification: Montrer les étoiles sur la grille

**Feature Branch**: `020-star-presentation`

**Created**: 2026-12-03

**Status**: Close le 2026-12-04. Implémentée le 2026-12-03. Validation manuelle de l'utilisateur le 2026-12-04 : les trois contrôles de [quickstart.md](quickstart.md) passent, distincte des tests.

**Input**: Bouton « Étoiles » en haut de la grille, près de « Mots-clés », qui réutilise le filtre déjà livré. Étoiles cuivre et pêche sous chaque vignette, informatives, à partir de la note déjà calculée. Pas de score, pas de badge « Meilleur choix ». La notation reste dans le panneau et aux raccourcis.

## User Scenarios & Testing

### User Story 1 - Choisir les étoiles depuis le haut de la grille (Priority: P1)

La personne veut limiter la grille aux photos sans note, à celles qui ont au moins un certain nombre d'étoiles, ou à celles dont la note est à vérifier. Elle le fait depuis le haut de la grille, à côté de « Mots-clés », sans chercher la section dans la barre latérale. Le choix en cours se voit, et se retire d'un geste.

**Why this priority**: Le filtre existe déjà. Le manque est de le trouver et de voir qu'il est actif, au même endroit que les autres filtres de la grille.

**Independent Test**: Avec des photos déjà notées dans un dossier temporaire, ouvrir « Étoiles », choisir « Au moins 3 étoiles », puis « Retirer le filtre ». La grille et la section « NOTES » montrent le même ensemble, puis de nouveau toute la bibliothèque.

**Acceptance Scenarios**:

1. **Given** une bibliothèque affichée, **When** la personne regarde le haut de la grille, **Then** un bouton « Étoiles » est à côté de « Mots-clés ».
2. **Given** ce bouton, **When** elle l'ouvre, **Then** elle retrouve exactement les sept choix déjà proposés : « Sans note », « Au moins 1 étoile », « Au moins 2 étoiles », « Au moins 3 étoiles », « Au moins 4 étoiles », « Au moins 5 étoiles » et « À vérifier », avec les mêmes nombres que la section « NOTES ».
3. **Given** un de ces choix, **When** elle le sélectionne, **Then** la grille est celle du filtre déjà livré pour ce choix. Le bouton fermé montre ce choix. La barre dit « Filtre : … · n photos sur N », au singulier pour une photo, et propose « Retirer le filtre ».
4. **Given** le filtre actif, **When** elle retire le filtre, **Then** toute la bibliothèque revient, le bouton redevient « Étoiles », et la section « NOTES » ne montre plus de choix actif.
5. **Given** le filtre d'étoiles actif, **When** elle choisit un mot-clé, une personne, une période ou une collection, **Then** le filtre d'étoiles est quitté et le bouton redevient « Étoiles ». L'inverse quitte l'autre vue. Choisir une étoile ferme la liste des mots-clés si elle était ouverte.

---

### User Story 2 - Lire la note sous la vignette (Priority: P1)

En parcourant la grille, la personne voit la note de chaque photo sans ouvrir le panneau. Les étoiles sont sous la photo, en cuivre et pêche, comme la référence visuelle. Une photo sans note et une photo dont la lecture est indéterminée ne se ressemblent pas. La pastille de décision reste visible et ne couvre pas l'image davantage qu'aujourd'hui.

**Why this priority**: La note est aujourd'hui réservée à la photo sélectionnée. La grille ne permet pas de comparer les notes d'un coup d'œil.

**Independent Test**: Trois photos temporaires, l'une à 4 étoiles, l'une sans note, l'une dont la note est à vérifier. Sous les vignettes : quatre étoiles pleines et une vide, cinq étoiles vides, et le texte « À vérifier » sans étoile. La pastille de décision de chacune reste à sa place. Cliquer une étoile ne change pas la note.

**Acceptance Scenarios**:

1. **Given** une photo dont la note affichée est de 1 à 5, **When** sa vignette est visible, **Then** cinq étoiles sont sous la photo : le nombre affiché est plein, le reste est vide. La couleur est le cuivre et la pêche déjà utilisés. Aucun chiffre n'accompagne les étoiles.
2. **Given** une photo « Sans note », y compris un effacement ou un zéro de fichier déjà compté ainsi, **When** sa vignette est visible, **Then** les cinq étoiles sont vides. Ce n'est pas le même signe que « À vérifier ».
3. **Given** une photo « À vérifier » (rejet, note invalide, notes contradictoires, lecture impossible ou note intégrée non lue), **When** sa vignette est visible, **Then** la bande montre « À vérifier », sans étoile et sans score. La raison précise reste dans le panneau de la photo sélectionnée.
4. **Given** une photo qui a une décision, **When** les étoiles sont affichées, **Then** la pastille de décision reste sur la photo, au même endroit et avec le même sens. Les étoiles sont sous l'image : elles ne la recouvrent pas, ni la pastille, ni la coche d'une sélection multiple.
5. **Given** les étoiles sous une vignette, **When** la personne clique cette bande ou appuie sur 1, 2, 3, 4, 5 ou 0, **Then** le clic suit le geste de sélection déjà en place, et seules les touches et le panneau changent la note. La bande suit ensuite la nouvelle note affichée.

---

### Edge Cases

- La bande a la même hauteur pour cinq étoiles et pour « À vérifier », afin que les rangées ne sautent pas d'une photo à l'autre.
- Pendant qu'une lecture de métadonnées est en cours, la vignette montre la note déjà connue, la même que le panneau au même instant. Elle n'ajoute pas un troisième signe d'attente.
- Une photo dont l'image est illisible ou indisponible garde sa marque actuelle. La bande de note reste sous l'image et ne remplace pas cette marque.
- Changer la note d'une photo met à jour sa bande. Le défilement ne saute pas, et la sélection n'est pas remplacée.
- Une photo qui sort du filtre disparaît avec sa bande. Aucune étoile ne reste sur une case vide.
- Un groupe montre la note de chaque photo, pas une moyenne.
- La vue agrandie et la comparaison ne gagnent pas de bande d'étoiles. Leur note reste dans le panneau.
- Aucune photo de la grille n'affiche un score chiffré ni un badge « Meilleur choix ».
- Sans bibliothèque, le bouton « Étoiles » ne propose pas un filtre.
- Au relancement, le filtre n'est pas restauré et le bouton est « Étoiles ». Les notes, elles, restent.

## Requirements

### Functional Requirements

- **FR-001**: Le haut de la grille propose « Étoiles » à côté de « Mots-clés ». Le bouton ouvre les sept choix du filtre déjà livré, avec les mêmes noms et les mêmes nombres. Il n'en crée pas de nouveaux.
- **FR-002**: Choisir un de ces choix active le filtre existant, et seulement celui-là. Le bouton fermé montre le choix actif par son nom, pas seulement par une couleur. La barre existante indique le choix, le compte et « Retirer le filtre ».
- **FR-003**: « Retirer le filtre » est le seul geste de retrait. Il rend la bibliothèque entière et ramène le bouton à « Étoiles ». La section « NOTES » et le bouton disent toujours la même chose.
- **FR-004**: Le filtre d'étoiles reste exclusif du mot-clé, de la personne, de la période et de la collection. Choisir une étoile ferme la liste des mots-clés. Aucun raccourci nouveau n'est ajouté. Le bouton ne crée pas de collection.
- **FR-005**: Sous chaque vignette, une bande montre la note affichée déjà calculée pour cette photo. Une note de 1 à 5 donne ce nombre d'étoiles pleines, en cuivre et pêche, et des étoiles vides pour le reste. « Sans note » donne cinq étoiles vides. « À vérifier » donne ce texte, sans étoile. Les trois états se distinguent sans s'appuyer sur la seule couleur.
- **FR-006**: La bande utilise la note déjà décidée pour la bibliothèque. Elle ne relit pas le fichier, ne recalcule pas quelle note l'emporte, et ne lance pas une lecture propre à chaque vignette. Deux endroits, la bande et le panneau, montrent la même note au même moment.
- **FR-007**: Les étoiles de la vignette sont informatives. Cliquer la bande ne note pas : le clic, le clic avec la touche de commande et le clic avec la majuscule restent les gestes de sélection déjà en place. La note se change dans le panneau et avec les raccourcis déjà existants.
- **FR-008**: La pastille de décision, la coche d'une sélection multiple et la marque d'une photo illisible ou indisponible restent sur la photo. La bande est sous l'image. Elle ne recouvre pas la photo. Elle ne porte ni score, ni badge « Meilleur choix », ni seconde coche.
- **FR-009**: La sélection multiple, le défilement et les flèches continuent de viser les photos. La bande ne prend pas le clavier. Une note modifiée met à jour la bande de sa photo sans déplacer le défilement ni choisir une autre photo. La fenêtre minimale et les trois colonnes restent utilisables.
- **FR-010**: Aucune image, aucun sidecar, aucun catalogue extérieur et aucun droit d'accès au dossier ne sont modifiés. La constitution ne change pas. `./Scripts/run-app.sh` reste la seule commande d'ouverture.

### Key Entities

- **Note affichée**: la note déjà décidée pour une photo, de 1 à 5, « Sans note » ou « À vérifier ». Cette slice la montre. Elle n'en définit pas une autre.
- **Choix d'étoiles**: l'un des sept choix du filtre existant. Le bouton et la section « NOTES » en partagent un seul à la fois.
- **Bande de note**: la ligne sous la vignette. Elle traduit la note affichée et n'est pas un bouton de notation.

## Success Criteria

### Measurable Outcomes

- **SC-001**: Depuis le haut de la grille, à côté de « Mots-clés », une personne atteint les sept choix et voit le choix actif sans ouvrir la barre latérale.
- **SC-002**: « Retirer le filtre » ramène toute la bibliothèque en un geste, et le bouton ne montre plus de choix.
- **SC-003**: Chaque vignette visible montre la même note que le panneau : 1 à 5 étoiles, cinq étoiles vides, ou « À vérifier ». Une personne distingue l'absence de note d'une lecture indéterminée sans ouvrir le panneau.
- **SC-004**: Les étoiles sont sous la photo, en cuivre et pêche. La pastille de décision reste lisible sur la photo. Aucun score et aucun « Meilleur choix » n'apparaissent.
- **SC-005**: Cliquer les étoiles ne change pas la note. Les raccourcis et le panneau le font encore, et la bande suit.
- **SC-006**: Après l'ajout de la bande, une sélection de plusieurs photos, un défilement et les flèches atteignent les mêmes photos qu'auparavant. Changer une note ne fait pas sauter le défilement.
- **SC-007**: Afficher les étoiles ne change la date d'aucun fichier du dossier ouvert.

## Assumptions

- Les sept choix, leurs nombres et la règle qui décide la note affichée sont ceux de la slice 019. Cette slice ne les modifie pas.
- « À vérifier » sous la vignette reprend le nom du filtre. La raison détaillée reste dans le panneau, où elle est déjà écrite.
- Le cuivre et la pêche sont les accents déjà utilisés. Les étoiles pleines sont pleines ; les étoiles vides sont le même dessin, non rempli, lisible sur le fond sombre.
- La vue agrandie et la comparaison ne sont pas dans cette slice.
- Les essais futurs restent sur des dossiers temporaires. Aucune bibliothèque réelle n'est ouverte. La sandbox ne change pas.
- `./Scripts/run-app.sh` reste la commande d'ouverture. La démonstration existante `--stars` peut servir plus tard. Elle n'est pas lancée pour écrire cette spécification.
