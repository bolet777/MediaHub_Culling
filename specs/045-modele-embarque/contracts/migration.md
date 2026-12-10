# Contrat : migration vers modèle embarqué

## Objectif

Un utilisateur ayant déjà importé un paquet et calculé des vecteurs **v2** ne perd ni vecteurs ni couverture lorsque la mise à jour 045 installe un `.app` avec modèle embarqué **de même empreinte manifeste**.

## Identité du paquet

`packageID` = SHA-256 des octets de `msiglip-text-fp16-bundle-manifest.json` (comme 042).

| `importedPackageID` vs `embeddedPackageID` | Vecteurs v2 | Source active par défaut (sans remplacement explicite) |
|---|---|---|
| Égaux | Servis ; compteurs inchangés | Embarqué ; copie Application Support **optionnellement** supprimable (polish) |
| Différents, même `pairedImageVectorSpaceID` | Servis si espace identique | Embarqué ; import laissé en place jusqu'à retrait utilisateur |
| Import couplage v1 | Non servis (043) | Embarqué si v2 valide ; message `reimportRequired` jusqu'à paquet v2 |

## Interdits

- Pas de réindexation automatique déclenchée **uniquement** par le passage à l'embarqué.
- Pas d'effacement de `ai_` ou de vecteurs v2 lors du rétablissement embarqué.
- Pas de mélange d'encodage (image embarquée + texte importé).

## Vérification

Tests : `SemanticIndexServeV2Tests` + scénario migration [tasks.md](../tasks.md) T0xx.