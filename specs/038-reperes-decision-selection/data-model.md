# Data model : Repères de décision et sélection

Présentation seulement. Aucune table, aucune colonne, aucune migration. `PhotoDecision` (`keep`, `maybe`, `reject`, ou l’absence) reste la seule donnée. Les champs ci-dessous sont des valeurs d’affichage dérivées.

## DecisionMark

Repère dessiné à droite des étoiles. Une instance par cellule visible.

| Champ | Contrainte |
|---|---|
| `decision` | `keep`, `maybe`, `reject`, ou `none`. `none` est l’absence de décision, pas une valeur enregistrée. |
| `symbol` | `checkmark` si `keep`, `clock` si `maybe`, `xmark` si `reject`, absent si `none`. Jamais `trash`. |
| `glyph` | `#8FAE93` si `keep`, `#C8825F` si `maybe`, `#C98478` si `reject`, absent si `none`. |
| `disc` | `#4A4E45` si `keep`, `#513C33` si `maybe`, `#5A423D` si `reject`, absent si `none`. |
| `hidden` | vrai si et seulement si `decision` est `none`. |

`symbol`, `glyph` et `disc` changent ensemble. Une sélection ne modifie aucun de ces champs.

## PhotoVeil

Assombrissement de la couche image de `TileView`.

| Champ | Contrainte |
|---|---|
| `opacity` | `0.80` si `decision` est `reject`, la photo est présente, et une image de vignette est affichée. Sinon `1`. Intervalle d’ajustement visuel autorisé plus tard : `0.75` à `0.85`, une seule valeur pour toute l’application. |
| `target` | la couche image seulement. Le nom, les étoiles, `DecisionMark`, le cadre, la coche secondaire et les badges d’état restent à opacité `1`. |

`opacity` ne s’applique pas à une photo indisponible ou illisible, ni tant que l’image n’est pas affichée. Il ne s’applique pas à l’aperçu détaillé, à la vue agrandie, ni à la comparaison. Il n’est pas écrit dans le `CGImage` ni dans le cache.

## SelectionChrome

Cadre de l’image. Indépendant de `DecisionMark.decision` et de `PhotoVeil.opacity`.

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

- `reject` → `keep` ou `maybe` ou `none` : `PhotoVeil.opacity` passe à `1` sans changer l’image affichée. `DecisionMark` suit la nouvelle décision.
- `none` → `reject` : le disque apparaît et, si l’image est là, `opacity` passe à `0.80`.
- Réutilisation de cellule : `opacity` à `1`, `DecisionMark.hidden` vrai, `borderWidth` à `0`, avant d’appliquer la photo entrante.
- Changer la sélection ne change pas `DecisionMark` ni `PhotoVeil`.

## Relations

`DecisionMark.decision` est lu depuis la décision déjà affichée. `SelectionChrome.role` est lu depuis la sélection déjà calculée (`SelectionRole`). Rien n’est écrit en retour.
