# Contrat : règle d'une collection intelligente (version 1)

Format enregistré dans `cull_collection.rule_json` et son évaluation. Voir `data-model.md`
pour la table et `research.md`, section 3, pour les choix.

## 1. Forme

```json
{"match":"all","rules":[{"descendants":true,"field":"file.tag","op":"is","value":["Lieux","Architecture"]}],"version":1}
```

*(Forme canonique livrée : clés triées par ordre alphabétique, sans espace ; relecture T029.)*

`cull_collection.rule_version` = 1. `value` : composants du chemin du mot-clé, tels qu'affichés
(orthographe la plus fréquente de la bibliothèque au moment de la création).

## 2. Reconnaissance

Une règle est **reconnue** si, et seulement si, toutes ces conditions sont réunies :

- `rule_version` = 1 et `version` = 1 ;
- `match` = `"all"` ;
- `rules` contient **exactement une** entrée ;
- `field` = `"file.tag"`, `op` = `"is"`, `descendants` = `true` ;
- `value` est une liste non vide de chaînes non vides.

Sinon elle est **non reconnue**. Une règle non reconnue :
- reste dans le catalogue, octet pour octet ;
- n'est jamais évaluée (pas de nombre, pas de photos) ;
- est affichée « Règle non reconnue » ;
- peut être renommée (seul `name` et `name_key` changent) et supprimée ;
- ne produit aucune erreur ni message d'erreur.

## 3. Évaluation

Pour une règle reconnue de la bibliothèque `L` : `pathKey = KeywordNormalization.key(of: value)` ;
les photos sont celles de `fetchPhotoIDs(libraryId: L, pathKey: pathKey)` (le mot-clé et ses
descendants, sources image et sidecar réunies, photos non lues exclues, comme pour le filtre) ;
le nombre est le `COUNT` de ce résultat.

L'origine est **toujours** `file.tag` : une règle d'une autre origine (`ai.tag`, `digikam.tag`,
`cull.tag`) est non reconnue.

## 4. Écriture

Créée **seulement** depuis un filtre par mot-clé actif ; `value` = composants du filtre.
L'encodage est canonique (clés triées, sans espaces) : deux collections de même règle ont le
même `rule_json`. Aucune autre porte de création.

## 5. Évolution

Une version future (règles combinées, autres champs) ajoute une version de règle et une
migration ; cette version-ci refuse proprement tout ce qu'elle ne connaît pas, sans le perdre.
