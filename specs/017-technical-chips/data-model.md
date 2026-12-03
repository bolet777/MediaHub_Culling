# Modèle : mesure enregistrée et règle d'affichage

**Date** : 2026-12-03. La mesure est celle déjà stockée. La règle n'est pas stockée.

## Mesure enregistrée

`StoredMeasure` est la ligne `ai_technical` déjà livrée. Cette slice ne la réécrit pas, n'ajoute pas de colonne et ne change pas ses contraintes.

| Champ | Contrainte inchangée |
|---|---|
| `StoredMeasure.laplacianVariance` | absente, ou nombre supérieur ou égal à 0 |
| `StoredMeasure.meanLuminance` | de 0 à 1 inclus quand la ligne est réussie |
| `StoredMeasure.shadowProportion` | de 0 à 1 inclus quand la ligne est réussie |
| `StoredMeasure.highlightProportion` | de 0 à 1 inclus quand la ligne est réussie |
| `StoredMeasure.formulaID` | l'identifiant de formule déjà enregistré |
| `StoredMeasure.parameterID` | l'identifiant de paramètres déjà enregistré |

Une ligne réussie sans les trois nombres de tons et de luminance reste un échec d'affichage, comme aujourd'hui. Une variance absente sur une ligne autrement réussie reste licite.

`StoredMeasure.formulaID` et `StoredMeasure.parameterID` continuent seuls de décider si deux lectures sont de conditions différentes. La règle d'affichage n'entre pas dans cette comparaison.

## Règle d'affichage

`PresentationRule.version` vaut exactement `chips-v1`.

Elle n'est pas une colonne. L'appliquer ne modifie pas `computed_at`, ne relance pas une lecture, et ne rend pas une ligne périmée.

Une version ultérieure remplace `PresentationRule.version`. Elle ne réécrit pas `StoredMeasure`.

## Chips

Les mots sont exacts, avec leurs accents et leurs espaces.

### Netteté

`SharpnessChip.badge`, à partir de `StoredMeasure.laplacianVariance` :

| Variance | `SharpnessChip.badge` |
|---|---|
| absente, négative ou non finie | Indisponible |
| présente, finie, supérieure ou égale à 0, y compris 0 | Non évaluée |

Aucun autre badge. Pas de coupure numérique. Une variance utilisable ajoute dans le détail la phrase exacte « Indice technique disponible ; qualification de netteté non disponible dans cette version ». Une variance non utilisable n'ajoute pas cette phrase.

`LuminanceChip.badge` et `ToneQuantity.badge` sont absents si le nombre est absent, non fini, ou hors de 0 à 1. L'écran ne montre alors aucune chip de caractéristique.

### Luminosité

`LuminanceChip.lowerCut` vaut le littéral 0,40. `LuminanceChip.upperCut` vaut le littéral 0,60. Les deux sont inclus dans la bande centrale. La comparaison utilise ces littéraux, pas une chaîne déjà arrondie pour l'écran.

`LuminanceChip.badge`, à partir de `StoredMeasure.meanLuminance` :

| Moyenne | `LuminanceChip.badge` |
|---|---|
| strictement inférieure à `LuminanceChip.lowerCut` | Plutôt sombre |
| de `LuminanceChip.lowerCut` à `LuminanceChip.upperCut` inclus | Intermédiaire |
| strictement supérieure à `LuminanceChip.upperCut` | Plutôt claire |

Le nom affiché de la chip est « Luminosité ». Le détail continue de dire « Luminance moyenne ».

### Quantité de tons

`ToneQuantity.fewCut` vaut le littéral 0,05. `ToneQuantity.largeCut` vaut le littéral 0,20. La même règle s'applique à `StoredMeasure.shadowProportion` et à `StoredMeasure.highlightProportion`.

`ToneQuantity.badge` :

| Part | `ToneQuantity.badge` |
|---|---|
| égale à 0 | Aucun |
| supérieure à 0 et strictement inférieure à `ToneQuantity.fewCut` | Peu |
| de `ToneQuantity.fewCut` à `ToneQuantity.largeCut` inclus | Modérés |
| strictement supérieure à `ToneQuantity.largeCut` | Nombreux |

Les seuils de code 29 et 225 ne sont pas des champs de cette règle. Ils restent ceux du calcul.

## États d'écran

| État | Lignes | Chips |
|---|---|---|
| pas de ligne | « Pas de lecture pour cette photo. » | aucune |
| calcul en cours pour cette photo | « Lecture technique en cours. » | aucune, même si une ligne existe |
| fichier ou paramètres qui ne correspondent plus | « Cette lecture ne correspond plus au fichier. » | aucune |
| échec ou limite | le message déjà livré pour ce code | aucune |
| réussie et actuelle | quatre chips, puis « Description des mesures, pas un verdict. » | celles de la règle |

Le passage d'un état à l'autre ne change pas la ligne stockée. Il change seulement ce que l'écran montre.

## Détail

Pour une lecture réussie et actuelle, le détail ajoute, sans retirer les phrases déjà livrées :

- « La variance du laplacien suit les contours et le contenu. Le bruit, le redimensionnement et le rendu la changent aussi. Ce n'est pas une qualification. » ;
- la variance sous sa forme compacte actuelle, ou « indisponible » ;
- « La luminance moyenne décrit le niveau des codes. » ;
- la luminance moyenne sous sa forme actuelle, avec la légende déjà livrée (« Ce n'est pas une preuve de bonne exposition. ») ;
- « La part compte les pixels de cette zone de codes. Les seuils 29 et 225 ne sont pas les extrêmes 0 et 255. » ;
- les deux parts en pourcentage, forme actuelle ;
- « Affichage chips-v1. »

L'ordre lisible est dans [contracts/chips.md](contracts/chips.md).
