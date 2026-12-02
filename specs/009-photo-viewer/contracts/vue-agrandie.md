# Contrat : vue agrandie

**Statut** : préparé le 2026-12-02, **implémenté le même jour** (`ViewerText.swift`). Les textes sont ceux d'un futur `ViewerText` (pur, testé **comme texte**, jamais écouté avec VoiceOver). Le niveau d'image affiché dit **toujours** ce qui est montré (`research.md`, section 3).

## 1. Ouverture, fermeture, navigation

| Geste | Condition | Effet |
|---|---|---|
| **Espace** | **garde** : la grille est le premier répondeur, la fenêtre est la fenêtre principale de l'application active, aucune feuille, aucun panneau modal, une photo sélectionnée, **pas de répétition** | ouvre la vue agrandie sur la photo sélectionnée |
| **Double-clic** sur une vignette | même garde (hors premier répondeur : un clic donne le focus à la grille) | sélectionne puis ouvre |
| **Échap** ou **Espace** | vue agrandie au premier plan, même garde (« la vue qui porte le clavier ») | ferme ; **la photo vue en dernier est sélectionnée et défilée dans la zone visible** ; **le clavier est rendu à la grille** |
| **Bouton « Retour à la grille »** | — | idem ; le clavier est rendu à la grille |
| **←** / **→** | vue agrandie au premier plan | photo précédente / suivante **de la grille affichée** ; **la sélection suit** ; **s'arrête aux extrémités** ; répétition **permise** (parcours rapide) |
| **↑** / **↓** | — | **sans effet** |
| **Z** | vue agrandie, photo décodable | bascule « Ajusté » ↔ « 100 % » ; au centre |
| **Double-clic sur l'image** | idem | bascule, centré sur le point cliqué |
| **Maj + ← → ↑ ↓** | à 100 %, image plus grande que la zone | déplace de 64 points, borné aux bords |
| **Glisser**, **molette**, **trackpad** | à 100 % | déplace, borné aux bords |
| **P**, **R**, **X**, **U** | **garde de la slice 002**, étendue (« la vue qui porte le clavier ») | décision sur la **photo visée**, identifiant **capturé au geste** |

**Fermeture forcée** (aucun geste de fermeture) : changement de bibliothèque, de période, de collection, de personne ou de filtre ; sélection vidée (photo plus affichée) ; fermeture de la fenêtre. La sélection suit alors les règles **existantes** de ce changement de vue.

Les **boutons** du panneau de droite (décisions, option « Passer à la photo suivante après une décision ») restent actifs ; **ils rendent le clavier** à la vue qui l'avait.

**Transitions** : grille ↔ vue agrandie seulement (la comparaison s'y ajoutera en slice 010, `research.md`, section 10). `ViewScope` ne change **jamais**.

## 2. Avance automatique

Même règle que la slice 002 (`AppModel.decide`) : après **P**, **R** ou **X** (pas **U**), **écriture réussie**, photo **non dernière**, option active : la vue passe à la photo suivante de la grille affichée, ouverte en mode **ajusté**. Échec d'écriture, dernière photo, « Sans décision » : la vue **reste**. L'avance **ne dépend pas** de l'état du fichier (une photo illisible peut être décidée).

## 3. Textes de la barre et de l'indication

| Élément | Texte |
|---|---|
| Nom et position | « IMG_1015.jpg · 12 sur 240 » |
| Dimensions | « 6 000 × 4 000 px » (image **orientée**) |
| Provisoire | « Vignette provisoire » |
| Ajusté | « Ajusté : 38 % » + aide : « Image réduite à la taille de la fenêtre. Passez à 100 % (Z) pour examiner les détails. » |
| Image plus petite que la zone | « 100 % : 1 pixel de l'image = 1 pixel physique de l'écran. » + « L'image est plus petite que la zone : elle n'est pas agrandie. » (décodée entière, ni réduite ni agrandie : c'est bien du 100 %) ; **Z** répond « Cette photo est déjà à 100 %. » |
| Chargement | « Chargement de la pleine résolution… » (**l'image ajustée reste, non agrandie**) |
| 100 % | « 100 % : 1 pixel de l'image = 1 pixel physique de l'écran. » |
| Refus de taille | « 100 % indisponible : image trop grande (108 millions de pixels, limite 100 millions). » |
| Échec de la pleine résolution | « 100 % indisponible : la pleine résolution n'a pas pu être lue. » |
| Photo illisible | « Image illisible » + « Ce fichier a une extension prise en charge mais ImageIO n'y trouve pas d'image. Il est conservé dans la liste. » (textes existants) |
| Photo indisponible | « Photo indisponible » + « Photo indisponible : le dossier est absent. » ou « … l'accès au dossier est refusé. » (textes existants) ; vignette en cache **atténuée** si elle existe |
| Fichier disparu depuis la liste | « Ce fichier ne peut pas être affiché. Il reste dans la liste. » |
| Z sans effet | « Cette photo n'a pas de pleine résolution à afficher. » (illisible, indisponible, disparue) |
| Bouton | « Retour à la grille » ; libellé VoiceOver : « Retour à la grille, photo 12 sur 240 » |
| Aide d'échelle | « 100 % est relatif à l'affichage du système ; en mode d'échelle non natif, le panneau peut rééchantillonner. » |

**Mots jamais employés** dans l'interface : « net », « flou », « netteté vérifiée », « HD », « qualité ». La slice **permet de regarder** ; elle **ne juge pas** (FR-019).

## 4. États

| État de la photo | Image montrée | Z | Navigation | Décisions | Écriture |
|---|---|---|---|---|---|
| **Présente, lisible** | provisoire → ajustée → (à la demande) pleine résolution | oui | oui | oui | décisions seulement |
| **Illisible** (ImageIO) | espace réservé | inactif, **dit** | oui | oui | décisions seulement |
| **Indisponible** (volume absent, accès refusé) | vignette en cache **atténuée** si elle existe, sinon espace réservé ; **jamais l'original** | inactif, **dit** | oui | oui | décisions seulement |
| **Disparue depuis la liste** | espace réservé « Ce fichier ne peut pas être affiché » | inactif, **dit** | oui | oui | décisions seulement ; **le catalogue n'est pas corrigé** par la vue |
| **Trop grande** | ajustée normale | refusé, **expliqué** | oui | oui | décisions seulement |
| **Tronquée** | ce qu'ImageIO décode, ou espace réservé (**comportement observé** puis consigné) | selon le décodage | oui | oui | décisions seulement |

**Aucune fenêtre d'alerte** dans aucun cas.

## 5. Mémoire et annulation

- **Une** pleine résolution vivante ; **une** demande par voie ; une nouvelle demande **annule** l'ancienne ; un résultat **d'une autre photo ou génération est ignoré** ; la fermeture **annule** et **libère** (`data-model.md`, I1 à I4).
- Plafond par défaut : **100 millions de pixels pondérés** (16 bits = ×2) ; au-delà, **refus expliqué** (hypothèse confirmée ou changée par la mesure T004).
- **ImageIO n'est pas interruptible** : un décodage commencé et annulé finit en arrière-plan, son résultat est jeté (`research.md`, section 5).

## 6. Disposition

La fenêtre garde sa **taille minimale** avec la vue agrandie ouverte et le panneau de droite visible ; la barre fine (nom, position, niveau, bouton) tient sur une ligne et **tronque le nom au milieu** si besoin ; la photo active, l'état et le niveau sont lisibles **sans la couleur seule** (texte + symbole).
