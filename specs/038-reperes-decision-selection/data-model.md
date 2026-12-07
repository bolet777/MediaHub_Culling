# Data model : Repères de décision et sélection

Présentation seulement. Aucune table, aucune colonne, aucune migration. `PhotoDecision` (`keep`, `maybe`, `reject`, ou l’absence) reste la seule donnée. Les champs ci-dessous sont des valeurs d’affichage dérivées.

## DecisionMark

Repère dessiné à droite des étoiles. Une instance par cellule visible.

| Champ | Contrainte |
|---|---|
| `decision` | `keep`, `maybe`, `reject`, ou `none`. `none` est l’absence de décision, pas une valeur enregistrée. |
| `symbol` | `checkmark` si `keep`, `clock` si `maybe`, `xmark` si `reject`, absent si `none`. Jamais `trash`. |
| `glyph` | `#8FAE93` si `keep`, `#C8825F` si `maybe`, `#E09A88` si `reject`, absent si `none`. |
| `disc` | `#4A4E45` si `keep`, `#513C33` si `maybe`, `#4A342F` si `reject`, absent si `none`. |
| `hidden` | vrai si et seulement si `decision` est `none`. |

`symbol`, `glyph` et `disc` changent ensemble. Une sélection ne modifie aucun de ces champs.

Le contraste du glyphe `reject` sur son disque est supérieur à celui de `keep` et à celui de `maybe`. La croix n’est ni blanche, ni le cuivre `#C8825F`. L’ancienne paire `#C98478` / `#5A423D` est remplacée pour cette raison.

## PhotoVeil

Assombrissement de la couche image de `TileView`.

| Champ | Contrainte |
|---|---|
| `opacity` | `0.50` si `decision` est `reject`, la photo est présente, et une image de vignette est affichée. Sinon `1`. Une seule valeur pour toute l’application. La plage initiale `0.75` à `0.85` est close : `0.50` la dépasse et ce tableau la consigne. |
| `target` | la couche image seulement. Le nom, les étoiles, `DecisionMark`, le cadre, la coche secondaire et les badges d’état restent à opacité `1`. |

`opacity` ne s’applique pas à une photo indisponible ou illisible, ni tant que l’image n’est pas affichée. Il ne s’applique pas à l’aperçu détaillé, à la vue agrandie, ni à la comparaison. Il n’est pas écrit dans le `CGImage` ni dans le cache.

## RejectCross

Grand X centré sur `TileView`, grille et liste. Présentation seulement.

| Champ | Contrainte |
|---|---|
| `visible` | vrai si et seulement si la décision affichée est `reject`. |
| `body` | `#5C4034` à l’opacité `0.50`, la même au milieu d’un bras et au croisement. `0.13` disparaissait sur une photo claire déjà voilée. |
| `rim` | le bord intérieur va vers `#2A1C16`, le liseré vers `#E4D0C0`, sans changer cette opacité. |
| `stroke` | `max(4 pt, 26 % du petit côté)`. Diagonales du rectangle réel, bouts arrondis, découpe au rayon 10 pt. |
| `hit` | aucune vue. Le clic, le glisser-déposer et l’annonce ne passent pas par ce X. |

`visible` ne suit pas `PhotoVeil` : il apparaît même sans image chargée, et disparaît dès que la décision n’est plus `reject`. Il n’est pas écrit dans le `CGImage` ni dans le cache. L’aperçu détaillé, la vue agrandie et la comparaison ne le lisent pas. Le cadre de sélection est composé au-dessus.

## SelectionChrome

Cadre de l’image. Indépendant de `DecisionMark.decision`, de `PhotoVeil.opacity` et de `RejectCross.visible`. Composé au-dessus du grand X.

| Champ | Contrainte |
|---|---|
| `role` | `none`, `primary`, ou `secondary`. `secondary` seulement si la photo est sélectionnée, dans un groupe d’au moins deux, et n’est pas la principale. |
| `borderWidth` | `0` si `role` est `none` ; `3` si `role` est `primary` ; `1` si `role` est `secondary`. Une seule photo sélectionnée est `primary`. |
| `borderColor` | `#C8825F` lorsque `borderWidth` est supérieur à `0`. Jamais une couleur de `DecisionMark.glyph`. |
| `secondaryMark` | coche pêche `checkmark.circle.fill` visible seulement si `role` est `secondary`. Elle n’utilise pas `DecisionMark.glyph` ni `DecisionMark.disc`. |

Le focus clavier n’est pas un champ de ce chrome : il reste le premier répondeur de la collection.

## InspectorCommand

Bouton Conserver, À revoir ou Rejeter.

| Champ | Contrainte |
|---|---|
| `action` | `keep`, `maybe`, ou `reject`. « Sans décision » reste le lien texte actuel, sans disque. |
| `iconColor` | `#C8825F` pour les trois actions. |
| `state` | `idle`, `hover`, `active`, ou `disabled`. Deux états ne partagent pas le même couple fond / contour / soulignement / opacité du bouton. |

La ligne d’état n’est pas une `InspectorCommand`. Son symbole et sa teinte sont ceux de `DecisionMark` pour la même décision. Sans décision, elle n’a pas de `disc`.

## AccessibleFacts

Deux faits, jamais déduits l’un de l’autre.

| Champ | Contrainte |
|---|---|
| `decisionText` | « Décision : Conservée », « Décision : À revoir », « Décision : Rejetée », ou « Décision : Sans décision ». |
| `selectionText` | « Sélection : non sélectionnée », « Sélection : sélectionnée », ou « Sélection : sélectionnée, photo principale ». |

## Transitions

- `reject` → `keep` ou `maybe` ou `none` : `PhotoVeil.opacity` passe à `1` et `RejectCross.visible` passe à faux, sans changer l’image affichée. `DecisionMark` suit la nouvelle décision.
- `none` → `reject` : le disque apparaît, `RejectCross.visible` passe à vrai, et, si l’image est là, `opacity` passe à `0.50`.
- Réutilisation de cellule : `opacity` à `1`, `RejectCross.visible` faux, `DecisionMark.hidden` vrai, `borderWidth` à `0`, avant d’appliquer la photo entrante.
- Changer la sélection ne change pas `DecisionMark`, `PhotoVeil` ni `RejectCross`.

## Relations

`DecisionMark.decision` est lu depuis la décision déjà affichée. `SelectionChrome.role` est lu depuis la sélection déjà calculée (`SelectionRole`). Rien n’est écrit en retour.
