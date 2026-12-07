# Research : Repères de décision et sélection

**Date** : 2026-12-07. Décisions de présentation. Pas d’implémentation.

## 1. Où en est le code

**Decision** : s’appuyer sur les cellules existantes, sans nouvelle grille.

**Constat** :

- `DecisionMarkView` (`Sources/MediaHubCulling/PhotoGrid.swift`) dessine un disque de 16 pt dans un carré de 18 pt (`GridMetrics.noteBandHeight`), à droite de la bande d’étoiles, sous le nom. `PhotoListItem` utilise la même vue, à droite de la ligne.
- Le disque est plein et saturé, symbole blanc : conserver `#30B25C`, à revoir `#D98E1F`, rejeter `#DC4B4B` (`Theme.nsDecisionDisc`). Les teintes pâles `#8FD3A4`, `#F2C46D`, `#EE8F8F` (`Theme.nsDecisionTint`) servent à la ligne d’état et aux boutons.
- `TileView` pose le cadre de sélection en pêche `#F6AE8F`, épaisseur 3 pt pour la photo principale (ou l’unique photo sélectionnée) et 1 pt pour les autres d’un groupe, plus une coche pêche `checkmark.circle.fill` sur l’image pour ces autres. Le focus clavier est le premier répondeur de la collection : il n’y a pas d’anneau par cellule.
- Une photo indisponible met toute la cellule à `alphaValue` 0,55. Ce n’est pas un rejet.
- L’aperçu (`PhotoPreview`), la vue agrandie (`PhotoViewer.decisionChip`) et la comparaison affichent la décision en texte secondaire, sans disque sur l’image.
- `testRejectStaysACrossAndTheStarsAreNotAScore` exige que la teinte conserver ait plus de vert que de rouge et de bleu, que la teinte à revoir ait plus de rouge et de vert que de bleu, et que la teinte rejeter ait plus de rouge que de vert et de bleu.

**Rationale** : la géométrie et les symboles (`checkmark`, `clock`, `xmark`) sont déjà ceux de la demande. Le travail est la teinte, le voile et la couleur du cadre.

**Alternatives considered** : redessiner les cellules en SwiftUI (écart avec le principe II pour la grille) ; ajouter un badge sur la photo (refusé par la spécification).

## 2. Palette retenue

**Decision** : glyphes bronze discrets. Conserver et à revoir posent le glyphe à faible opacité sur la carte `#2F2826`. Le disque rejeter est tenu plus sombre, pour le contraste de la croix. Espace sRGB.

| Décision | Glyphe | Fond du disque | Mélange |
|---|---|---|---|
| Conserver | `#8FAE93` | `#4A4E45` | 28 % de `#8FAE93` sur `#2F2826` |
| À revoir | `#C8825F` (`Theme.copper`) | `#513C33` | 22 % de `#C8825F` sur `#2F2826` |
| Rejeter | `#E09A88` | `#4A342F` | disque tenu plus sombre que le mélange à 28 %, pour dépasser le contraste de la coche et de l’horloge |

Le glyphe est dessiné dans sa teinte, plus en blanc. Le disque reste rond, 16 pt, poids du symbole inchangé (9 pt, heavy).

Ces trois glyphes satisfont les inégalités du test existant : `#8FAE93` est plus vert que rouge et que bleu ; `#C8825F` a plus de rouge et de vert que de bleu ; `#E09A88` a plus de rouge que de vert et que de bleu.

**Révision du 2026-12-07** : la première croix était `#C98478` sur `#5A423D` (contraste d’environ 3,1:1, le plus faible des trois). Elle passe à `#E09A88` sur `#4A342F` (environ 5:1). Reprendre le mélange à 28 % sur le glyphe éclairci aurait relevé le disque et annulé le gain. Conserver et à revoir gardent leur mélange. Le symbole reste 9 pt, heavy, terracotta, pas blanc.

Le même jour, un grand X est ajouté au centre de la vignette rejetée : d’abord un trait `#E09A88` à `0.64` avec un halo, puis, toujours le 2026-12-07, la variante « Bronze incrusté » de `Maquette/bronzeincruste.png`. Le double trait assombrissait le croisement et avait l’air posé. La silhouette unique est un bronze `#5C4034` à `0.50` (`0.13` disparaissait sur une photo claire voilée), avec un bord intérieur plus sombre et un liseré plus clair, sans deuxième opacité. Ce n’est pas une vue, pas un filtre sur la photo, et ce n’est pas écrit dans l’image.

**Rationale** : la planche montre des pastilles mates, pas des feux. Le cuivre déjà ratifié (`#C8825F`) est le bronze neutre d’« à revoir ». Les deux autres sont des écarts légers, encore lisibles par la forme.

**Alternatives considered** : garder les disques saturés (hors demande) ; un seul cuivre pour les trois glyphes (la forme suffirait, mais la planche et FR-002 demandent les trois teintes discrètes) ; du vert `#30B25C` et du rouge `#DC4B4B` (saturés, hors harmonie).

## 3. Voile de rejet

**Decision** : `imageLayer.opacity = 0.50` lorsque la photo est présente, rejetée, et qu’une image est affichée. Sinon `1`. Le nom, la bande, l’icône, le cadre, la coche de sélection secondaire et les badges d’erreur restent à opacité 1. Aucune réécriture du `CGImage`.

0,50 est l’opacité de la couche image vers le fond de tuile `#2F2826`, déjà sombre. Ce n’est pas un voile noir supplémentaire, et ce n’est pas l’alpha 0,55 de toute la cellule, réservé à l’indisponible.

Une photo indisponible ou illisible ne reçoit pas ce voile en plus. Tant que l’image n’est pas là, l’opacité de la couche image reste 1.

La première décision fixait 0,80, ajustable de 0,75 à 0,85. Cette plage est close le 2026-12-07 : 0,50 est demandé hors intervalle et écrit dans le contrat, pas appliqué en silence. Une autre valeur exige une nouvelle révision du contrat.

**Rationale** : la demande d’origine fixe « environ 20 % », « partie photo seulement », « pas les caches », « pas l’impression d’une cellule désactivée ». La révision garde les trois dernières contraintes et remplace le taux par 0,50.

**Alternatives considered** : assombrir toute la cellule (confond avec l’indisponible et grise le nom) ; multiplier les pixels et les mettre en cache (interdit) ; voile noir à 0,20 (trop fort sur une photo sombre).

## 4. Cadre de sélection

**Decision** : `borderColor` devient `Theme.nsCopper` (`#C8825F`). Les épaisseurs restent 0, 3 et 1. La coche secondaire reste `checkmark.circle.fill` teintée pêche, hors du voile, pour ne pas devenir la coche « conserver » (`#8FAE93` dans un disque `#4A4E45`). Aucune bordure verte ou rouge. Pas d’anneau de focus ajouté. En liste, pas de fond de ligne coloré par la décision : le cadre sur la vignette de 32 pt est la sélection de la ligne.

**Rationale** : FR-009 à FR-011 et la légende de la planche (annotation, pas un libellé) séparent le cuivre de la décision. Le code sépare déjà principale et secondaire par l’épaisseur et la coche ; on garde cette distinction.

**Alternatives considered** : laisser le cadre pêche (la demande dit cuivre) ; peindre la ligne de liste en `Theme.selectedRow` (nouveau comportement, non demandé) ; teinter le cadre selon la décision (interdit).

## 5. Inspecteur

**Decision** : `DecisionChoiceCard` utilise `Theme.copper` pour les trois icônes, plus la marque, le contour, le fond actif (`copper` à 0,26, ou 0,40 si le contraste est augmenté) et l’opacité 0,5 si la commande est inactive. Le survol reste le léger remplissage blanc déjà là. `DecisionChoiceStyle` ne change pas de règles. La ligne d’état de `DecisionPanel` utilise le glyphe de la section 2, ou `Theme.textTertiary` sans décision. Le visualiseur et la comparaison gardent leur ligne en `Theme.textSecondary`, sans voile et sans disque.

**Rationale** : la demande met les commandes au bronze du thème et demande des états encore distincts. La ligne d’état est un rappel du repère, pas une commande. Étendre les disques au visualiseur sortirait du « reste fidèle ».

**Alternatives considered** : teinter les boutons en sauge et en terracotta (ce seraient encore des feux, contrairement à la demande sur les commandes) ; tout mettre en cuivre y compris la ligne d’état (la grille et l’état divergeraient).

## 6. Annonces et réutilisation

**Decision** : les libellés de décision restent « Décision : Conservée », « Décision : À revoir », « Décision : Rejetée ». Sans décision, la grille et la liste disent « Décision : Sans décision ». La sélection est une seconde proposition : « Sélection : non sélectionnée », « Sélection : sélectionnée », ou « Sélection : sélectionnée, photo principale ». `prepareForReuse` remet l’opacité image à 1, l’icône à vide et le cadre à 0 avant la photo suivante.

**Rationale** : les tests de la slice 002 assertent déjà les trois libellés décidés. FR-014 ajoute le cas sans décision et la sélection, sans les fusionner.

**Alternatives considered** : un seul libellé « rejetée et sélectionnée » sans les deux préfixes (les deux faits ne seraient plus séparés).

## 7. Essais

**Decision** : tests XCTest sur fenêtres hors écran et style pur. Captures opt-in `CULLING_DECISION_MARK_SNAPSHOT`, sur le modèle de `CULLING_INSPECTOR_SNAPSHOT`. Elles ne valident pas la lisibilité. L’essai manuel est [quickstart.md](quickstart.md). Pas de campagne de mutations.

**Rationale** : constitution VI, et FR-018.

**Alternatives considered** : comparer les PNG à la planche pixel à pixel (la planche contient des annotations et n’est pas l’application).
