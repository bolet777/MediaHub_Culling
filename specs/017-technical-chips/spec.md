# Feature Specification: Indicateurs techniques en chips lisibles

**Feature Branch**: aucune. Documents sur l'arbre courant, répertoire `specs/017-technical-chips`. Pas de commit.

**Created**: 2026-12-03

**Status**: Close le 2026-12-03. Accord de l'utilisateur le même jour : il valide la slice et autorise sa clôture. Cet accord ne détaille pas les cinq gestes de [quickstart.md](quickstart.md). Ils ne sont pas marqués comme faits. Le libellé de netteté est « Non évaluée ». Les mots de quantité sont « Aucun », « Peu », « Modérés », « Nombreux ». Les coupures de `chips-v1` sont des conventions descriptives. L'étude d'une IA embarquée reste reportée, non entamée. Réserves dans [verification.md](verification.md). Commit local, aucun push.

**Input**: Remplacer les chiffres techniques du premier niveau par des chips lisibles, dans le style cuivre et pêche de la maquette. Les nombres, formules, paramètres et explications restent dans « Détails du calcul ». Qualifier la netteté seulement si une méthode défendable le permet. Décrire la luminosité et la quantité de tons sombres ou clairs sans en faire un verdict. Ne pas changer les formules ni les décisions automatiques.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Lire une caractéristique, pas un chiffre (Priority: P1)

Une photo déjà lue montre quatre lignes compactes : une icône, un nom, une chip. La chip dit où en est la mesure, avec des mots. Le premier niveau ne montre ni la variance, ni la luminance entre 0 et 1, ni un pourcentage.

**Why this priority**: C'est le changement visible. Tant que le premier niveau affiche les chiffres bruts, la lecture technique reste un tableau de mesures.

**Independent Test**: Une lecture réussie produit exactement quatre chips, dans l'ordre netteté, luminosité, tons sombres, tons clairs. Aucune de ces chips n'est un nombre. Les mots sont ceux des scénarios ci-dessous, y compris sur les valeurs frontières.

**Acceptance Scenarios**:

1. **Given** une lecture réussie dont la luminance moyenne est inférieure à 0,40, **When** on regarde le premier niveau, **Then** la chip Luminosité dit « Plutôt sombre », et ni « 0, » ni « % » n'y apparaît.
2. **Given** une luminance moyenne de 0,40 ou de 0,60, **When** on regarde le premier niveau, **Then** la chip Luminosité dit « Intermédiaire ».
3. **Given** une luminance moyenne supérieure à 0,60, **When** on regarde le premier niveau, **Then** la chip Luminosité dit « Plutôt claire ».
4. **Given** une part de tons sombres ou de tons clairs égale à 0, **When** on regarde le premier niveau, **Then** la chip de cette ligne dit « Aucun ».
5. **Given** une part supérieure à 0 et inférieure à 0,05, **When** on regarde le premier niveau, **Then** la chip dit « Peu ».
6. **Given** une part de 0,05 ou de 0,20, **When** on regarde le premier niveau, **Then** la chip dit « Modérés ».
7. **Given** une part supérieure à 0,20, **When** on regarde le premier niveau, **Then** la chip dit « Nombreux ».
8. **Given** une variance du laplacien présente, y compris 0, **When** on regarde le premier niveau, **Then** la chip Netteté dit « Non évaluée ».
9. **Given** une variance absente parce que l'image analysée est trop petite, **When** on regarde le premier niveau, **Then** la chip Netteté dit « Indisponible », et les trois autres chips restent affichées si leurs nombres existent.
10. **Given** ces quatre chips, **When** on les lit sans regarder leur couleur, **Then** le mot suffit. Une même présentation cuivre sert les quatre lignes.

---

### User Story 2 - Retrouver le calcul dans le détail (Priority: P1)

La personne qui veut le nombre l'ouvre dans « Détails du calcul ». Elle y trouve les quatre valeurs, les phrases qui disent ce qu'elles ne prouvent pas, la formule, les paramètres, et la version de la règle d'affichage. Les mesures déjà enregistrées restent valides.

**Why this priority**: Retirer le chiffre du premier niveau sans le conserver rendrait la lecture invérifiable. Mélanger la règle d'affichage et la formule obligerait à jeter des mesures encore justes.

**Independent Test**: Pour une lecture réussie, le détail contient le nombre de netteté, la luminance moyenne, les deux pourcentages, la mention « Affichage chips-v1 », la formule et les paramètres déjà connus. Aucune mesure enregistrée n'est marquée périmée du seul fait de cet affichage.

**Acceptance Scenarios**:

1. **Given** une lecture réussie, **When** on ouvre « Détails du calcul », **Then** les quatre nombres y sont, avec le même genre d'écriture qu'aujourd'hui (variance compacte, luminance entre 0 et 1, parts en pourcentage).
2. **Given** une variance présente, **When** on ouvre le détail, **Then** il contient « Indice technique disponible ; qualification de netteté non disponible dans cette version », le nombre, la phrase sur le niveau des codes, et la phrase sur les seuils 29 et 225.
3. **Given** ce détail, **When** on cherche la règle d'affichage, **Then** il indique « Affichage chips-v1 », distinct de la formule et des paramètres de calcul.
4. **Given** des mesures déjà enregistrées, **When** l'affichage passe aux chips, **Then** ces mesures restent lisibles sans nouveau calcul et sans être déclarées périmées pour cette seule raison.
5. **Given** deux photos dont les conditions de calcul diffèrent déjà, **When** on les compare, **Then** l'avertissement déjà connu reste affiché. Des chips semblables ne le retirent pas.

---

### User Story 3 - Garder visibles l'erreur, la limite, le périmé et le calcul en cours (Priority: P1)

Une lecture qui n'est pas une lecture actuelle ne se déguise pas en chips. Le message d'attente, le fichier qui ne correspond plus, l'échec et les limites déjà écrites restent au premier niveau.

**Why this priority**: Une chip « Intermédiaire » sur un fichier remplacé, ou pendant le calcul, serait une information fausse.

**Independent Test**: Pour chacun de ces états, le premier niveau montre le message déjà livré et aucune chip de caractéristique. Les nombres de la photo précédente n'apparaissent pas.

**Acceptance Scenarios**:

1. **Given** un calcul en cours pour la photo affichée, **When** on regarde le panneau, **Then** « Lecture technique en cours. » est visible, et les chips d'une lecture précédente de cette photo ne le sont pas.
2. **Given** une lecture qui ne correspond plus au fichier, **When** on regarde le panneau, **Then** « Cette lecture ne correspond plus au fichier. » est visible, sans chip et sans nombre présenté comme actuel.
3. **Given** un échec ou une limite déjà livrée (format refusé, profondeur, HDR, plusieurs images, version du système, information indéterminée), **When** on regarde le panneau, **Then** le message de cette cause reste celui d'aujourd'hui, sans chip de luminosité ou de netteté.
4. **Given** une photo sans lecture, **When** on la sélectionne, **Then** « Pas de lecture pour cette photo. » s'affiche, sans chip héritée de la photo d'avant.

---

### User Story 4 - Tenir dans la colonne, sans verdict coloré (Priority: P2)

Les chips tiennent dans la colonne d'aperçu déjà utilisée, fenêtre au plus étroit. La comparaison côte à côte ne réintroduit pas le chiffre brut dans sa ligne de résumé. Aucune ligne « Doublons » n'apparaît. Le cuivre et la pêche restent les accents. Le vert et le rouge ne classent pas une caractéristique.

**Why this priority**: La maquette montre des badges verts de verdict et une ligne Doublons. Les recopier ajouterait une fonction absente et un jugement que les mesures ne portent pas. La disposition a déjà cassé une fenêtre trop étroite sur une autre slice.

**Independent Test**: À la largeur minimale déjà en usage, les quatre chips et le bouton de lecture tiennent sans élargir la fenêtre, dans le panneau, en comparaison et dans la vue agrandie. La ligne de comparaison d'une lecture réussie contient « Non évaluée » ou « Indisponible », et pas la variance. Le panneau ne contient pas le mot « Doublons ».

**Acceptance Scenarios**:

1. **Given** la fenêtre à sa taille minimale actuelle et quatre chips au libellé le plus long, **When** on affiche le panneau, **Then** la fenêtre ne s'élargit pas et les mots des chips restent lisibles.
2. **Given** une comparaison de deux photos dont l'une a une lecture réussie, **When** on lit le résumé technique de cette photo, **Then** il reprend la chip de netteté et n'affiche pas la variance.
3. **Given** le panneau complet, **When** on en parcourt les textes, **Then** il n'existe pas de ligne « Doublons », ni de note sous les vignettes, ni d'étoile de qualité.
4. **Given** une chip de caractéristique, **When** on regarde sa couleur, **Then** elle partage le traitement cuivre des autres chips. Une alerte, une lecture périmée ou un calcul en cours reste en pêche, comme aujourd'hui. Ni le vert ni le rouge ne distinguent « Plutôt sombre » de « Plutôt claire », ni « Peu » de « Nombreux ».

### Edge Cases

- Luminance 0 : « Plutôt sombre ». Luminance 1 : « Plutôt claire ». Luminance 0,40 et 0,60 : « Intermédiaire ».
- Part 0 : « Aucun ». Part juste au-dessus de 0 : « Peu ». Part 0,05 et 0,20 : « Modérés ». Part 1 : « Nombreux ».
- Tons sombres et tons clairs peuvent être tous les deux « Nombreux ». Les deux chips le disent. Aucune phrase ne résume cela en défaut d'exposition.
- Variance 0 : « Non évaluée », et le détail montre 0 avec « Indice technique disponible ; qualification de netteté non disponible dans cette version ».
- Variance absente, négative ou non finie : « Indisponible ». La phrase « Indice technique disponible » n'apparaît pas. Les trois autres chips restent si leurs nombres sont valides.
- Luminance ou part absente, non finie, ou hors de 0 à 1 : aucune chip. Le message d'échec déjà livré. Pas de mot de catégorie.
- Lecture réussie sans les trois nombres attendus : le message d'échec déjà livré, pas une chip à moitié remplie.
- Conditions de calcul différentes : l'avertissement déjà livré reste. La version d'affichage n'est pas une condition de calcul.
- Image d'analyse issue d'un HEIC ou d'un rendu HDR : les chips décrivent les nombres de cette image d'analyse. Le détail conserve les phrases déjà livrées sur ce rendu. La chip ne dit pas que la scène HDR a été mesurée.
- Sélection de plusieurs photos : les chips sont celles de la photo affichée. Le bouton de lecture continue de décrire la sélection entière.
- Calcul en cours, fichier changé, photo quittée : aucun nombre ni chip de cette demande n'est montré comme actuel sur une autre photo.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Le premier niveau d'une lecture réussie DOIT présenter quatre chips, dans l'ordre Netteté, Luminosité, Tons sombres, Tons clairs. Il NE DOIT PAS y afficher la variance, la luminance chiffrée, ni un pourcentage.
- **FR-002**: La chip Netteté DOIT dire « Non évaluée » quand la variance est présente et valide, y compris 0. Elle DOIT dire « Indisponible » quand la variance est absente, négative ou non finie. Le détail d'une variance valide DOIT contenir « Indice technique disponible ; qualification de netteté non disponible dans cette version ». Cette phrase NE DOIT PAS apparaître quand la variance n'est pas utilisable. La chip NE DOIT PAS qualifier la netteté.
- **FR-003**: La chip Luminosité DOIT dire « Plutôt sombre » sous 0,40, « Intermédiaire » de 0,40 à 0,60 inclus, et « Plutôt claire » au-dessus de 0,60. « Intermédiaire » désigne le milieu de l'échelle du nombre, pas une exposition équilibrée.
- **FR-004**: Les chips Tons sombres et Tons clairs DOIVENT utiliser la même échelle de quantité : « Aucun » à 0, « Peu » entre 0 exclus et 0,05 exclus, « Modérés » de 0,05 à 0,20 inclus, « Nombreux » au-dessus de 0,20. Ces mots NE DOIVENT PAS dire que les tons sont bouchés ou brûlés. Le pourcentage reste dans le détail.
- **FR-005**: Les quatre chips de caractéristique DOIVENT partager un seul traitement cuivre. Le sens DOIT tenir dans le libellé. Le vert et le rouge NE DOIVENT PAS classer une chip. La pêche reste la couleur déjà utilisée pour une alerte, une lecture périmée ou un texte d'état qui demande l'attention.
- **FR-006**: Une ligne visible avec les chips DOIT dire « Description des mesures, pas un verdict. »
- **FR-007**: « Détails du calcul » DOIT conserver les quatre nombres, les explications déjà livrées, la formule, les paramètres, et les limites déjà écrites pour un HEIC ou un rendu d'analyse. Il DOIT ajouter les trois limites d'interprétation (netteté, luminance, quantité de tons) et la mention « Affichage chips-v1 ».
- **FR-008**: La règle d'affichage chips-v1 DOIT rester distincte des identifiants de formule et de paramètres. L'afficher NE DOIT PAS invalider les mesures enregistrées, NE DOIT PAS relancer un calcul, et NE DOIT PAS modifier l'avertissement de conditions différentes.
- **FR-009**: Les formules, les seuils de tons 29 et 225, les identifiants de paramètres et les décisions automatiques NE DOIVENT PAS changer.
- **FR-010**: L'attente, l'absence de lecture, la lecture périmée, l'échec et les limites déjà livrées DOIVENT rester visibles et SANS chip de caractéristique.
- **FR-011**: Le résumé technique montré en comparaison DOIT reprendre la chip de netteté, pas la variance.
- **FR-012**: Le panneau NE DOIT PAS ajouter « Doublons », une note sous les vignettes, ni une étoile de qualité. La maquette montre ces éléments ; cette slice ne les réalise pas.
- **FR-013**: Les décisions, les collections, les mots-clés, les personnes, les originaux et les sidecars NE DOIVENT PAS être modifiés.
- **FR-014**: Les chips DOIVENT tenir dans la colonne d'aperçu actuelle, à la taille minimale de fenêtre déjà en usage, sans élargir cette fenêtre.
- **FR-015**: Les essais automatisés de cette slice DOIVENT utiliser des valeurs et des images synthétiques. Ils prouvent que la règle est appliquée. Ils NE DOIVENT PAS être présentés comme une preuve que les mots correspondent au jugement d'un photographe.
- **FR-016**: Aucune photothèque personnelle NE DOIT être parcourue pour choisir ou ajuster ces coupures. Un corpus réel ultérieur exige un périmètre explicite avant d'être ouvert.
- **FR-017**: Le seul lancement habituel de l'application reste `./Scripts/run-app.sh`.

### Key Entities

- **Mesure enregistrée** : variance du laplacien, luminance moyenne, part de tons sombres, part de tons clairs, formule, paramètres. Elle ne change pas. Elle n'est pas une décision.
- **Règle d'affichage** : version chips-v1. Elle transforme une mesure enregistrée en mots. Elle n'est pas une condition de calcul. Une version future remplace les mots sans rendre la mesure obsolète.
- **Chip** : nom, mot court, icône déjà utilisée. Quatre chips de caractéristique partagent le même traitement visuel.
- **État d'affichage** : chips seulement pour une lecture réussie et actuelle. Sinon, le message d'état déjà livré.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur une lecture réussie, une personne voit quatre chips et zéro chiffre brut au premier niveau. Ouvrir le détail prend un geste et montre les quatre nombres.
- **SC-002**: Les neuf valeurs frontières de luminosité et de parts (0, juste sous la coupure, la coupure, juste au-dessus, l'autre coupure, 1, et les deux coupures inclusives) produisent exactement le mot prévu. Deux lectures de la même mesure produisent les mêmes mots.
- **SC-003**: Parmi les textes du premier niveau et du détail, on ne trouve pas « excellente », « floue », « mal exposée », « sous-exposée », « surexposée », « bouché », « brûlé », « équilibrée », ni « Doublons ».
- **SC-004**: Une lecture en cours, absente, périmée ou en échec montre son message et zéro chip de caractéristique.
- **SC-005**: Après l'affichage en chips, les décisions d'une photo déjà décidée sont identiques, et les octets du fichier testé sont identiques.
- **SC-006**: À la taille minimale de fenêtre déjà en usage, la colonne d'aperçu contient les quatre chips sans augmenter la largeur minimale.
- **SC-007**: Le compte rendu d'un essai sur images synthétiques ne contient pas « pertinence photographique établie » ni « photothèque personnelle utilisée ».
- **SC-008**: Cinq contrôles manuels, listés à part des tests automatisés, suffisent à revoir le panneau. Ils ne sont pas exécutés par la préparation de ces documents.

## Assumptions

- La plus petite méthode crédible est de ne pas noter la netteté. L'indice déjà calculé dépend du sujet, du bruit, de la taille d'analyse et du rendu. Aucun second indice n'est enregistré pour le rapporter au contenu. Le libellé validé le 2026-12-03 est « Non évaluée ». Le détail dit que l'indice est disponible et que la qualification ne l'est pas dans cette version. Une qualification ultérieure serait une nouvelle formule, avec son propre identifiant, pas une coupure ajoutée à chips-v1.
- Les coupures 0,40, 0,60, 0,05 et 0,20 sont validées le 2026-12-03 comme conventions descriptives. Ce ne sont pas des seuils de qualité photographique. Le même jour, après lecture du panneau, « Une part » et « Une grande part » deviennent « Modérés » et « Nombreux ». Les bornes ne changent pas. Le pourcentage reste dans le détail. La justification est dans [research.md](research.md).
- L'étude d'une IA embarquée est reportée. Elle n'est pas commencée dans cette slice. Elle est inscrite au suivi de `specs/README.md`.
- « Luminosité » est le nom de la chip. « Luminance moyenne » reste le nom du nombre dans le détail.
- Les seuils de calcul 29 et 225 restent ceux des parts. chips-v1 ne les modifie pas et ne les présente pas comme le noir ou le blanc extrêmes.
- JPEG, PNG, HEIC déjà admis et rendu d'analyse utilisent la même règle de mots, parce qu'elle lit les quatre nombres déjà stockés. Le détail continue de dire quand ces nombres ne décrivent pas la même condition.
- Aucune expérimentation sur images n'est requise pour appliquer chips-v1. Des valeurs synthétiques suffisent à vérifier les frontières. Elles ne valident pas les mots. Un corpus réel n'est pas demandé.
- L'export explicite des décisions (instantané, puis XMP) reste à l'étape 6 de l'étude. Il n'a pas de spécification dans cette slice.
- Le seul lancement à prévoir pour l'essai manuel futur reste `./Scripts/run-app.sh`. Ces documents ne lancent pas l'application.
