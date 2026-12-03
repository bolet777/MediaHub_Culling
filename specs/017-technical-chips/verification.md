# Vérification : indicateurs techniques en chips lisibles

**Date** : 2026-12-03. **Statut** : **close le 2026-12-03**. Tests automatisés au § 3. **Accord de l'utilisateur le 2026-12-03** au § 5. Cet accord valide la slice et autorise la clôture. Il ne détaille pas les cinq gestes de [quickstart.md](quickstart.md). Ils ne sont pas marqués comme faits. Commit local dédié, aucun push. Aucune slice suivante n'est ouverte.

## 1. Ce qui a changé

| Fichier | Changement |
|---|---|
| `Sources/CullingMedia/TechnicalChipRules.swift` | mots et coupures de `chips-v1`, sans décodage ni écriture |
| `Sources/CullingMedia/TechnicalJob.swift` | quatre chips au premier niveau, nombres et limites dans le détail, résumé « Netteté : … » |
| `Sources/MediaHubCulling/PhotoPreview.swift` | capsule cuivre, phrase « Description des mesures, pas un verdict. » |
| `Tests/CullingMediaTests/TechnicalChipRulesTests.swift` | frontières sur des nombres synthétiques |
| `Tests/CullingMediaTests/TechnicalJobTests.swift` | badges, détail, valeur absente ou invalide |
| `Tests/MediaHubCullingTests/TechnicalReadingLayoutTests.swift` | libellés longs, comparaison, vue agrandie |

Pas de migration. Pas de formule nouvelle. `chips-v1` n'est ni un `formula_id` ni un `parameter_id`. Aucun droit de sandbox modifié. Aucune photo personnelle, aucun sidecar, aucun accès à Facet, rien installé dans `/Applications`.

## 2. Comportement livré

Une lecture réussie et actuelle montre quatre chips : Netteté, Luminosité, Tons sombres, Tons clairs. Netteté dit « Non évaluée » quand la variance est utilisable, y compris à 0, et « Indisponible » sinon. Le détail d'une variance utilisable contient « Indice technique disponible ; qualification de netteté non disponible dans cette version ».

Luminosité : « Plutôt sombre » sous 0,40, « Intermédiaire » de 0,40 à 0,60 inclus, « Plutôt claire » au-dessus. Tons sombres et tons clairs : « Aucun » à 0, « Peu » sous 5 %, « Modérés » de 5 % à 20 % inclus, « Nombreux » au-dessus. Ces mots décrivent les nombres déjà enregistrés. Le pourcentage, la luminance, la variance, la formule et les paramètres restent dans « Détails du calcul », avec « Affichage chips-v1. ».

Une luminance ou une part absente, non finie ou hors de 0 à 1 ne reçoit pas de chip de caractéristique. L'attente, l'absence, le résultat périmé, l'échec et les limites gardent leurs messages. L'avertissement « Conditions de calcul différentes : ces indicateurs ne se comparent pas. » n'est pas modifié. Le résumé de comparaison reprend la chip de netteté, pas la variance.

## 3. Tests automatisés

Pendant le développement, filtre `TechnicalChipRulesTests|TechnicalJobTests|TechnicalReadingLayoutTests`.

**Passe complète** (`swift test`, 2026-12-03, avant le remplacement de « Une part » et « Une grande part ») : **1 302 tests** (`MediaHubCullingTests` 554, `CullingMediaTests` 444, `CullingCoreTests` 304), **41 ignorés par conception**, **0 échec**. La slice en ajoute 6, tous exécutés : 4 frontières, 1 lecture invalide, 1 disposition. Pas de campagne de mutations. Aucune photothèque réelle.

Après ce remplacement, le même filtre : **13 tests, 0 échec**. La clôture ne change que des textes. La passe complète n'est pas relancée.

`./Scripts/run-app.sh --build` a d'abord compilé sans remplacer le bundle, parce que l'application tournait. Elle n'a pas été quittée. Un second `--build`, après le changement de mots, a remplacé `.build/app/MediaHubCulling.app` et ne l'a pas lancée.

## 4. Ce que ces tests couvrent

| Contrôle | Constat automatisé |
|---|---|
| Frontières | luminance 0, 0,39, 0,40, 0,50, 0,60, 0,61, 1 ; parts 0, 0,04, 0,05, 0,20, 0,21, 1 |
| Netteté | variance absente, négative, non finie : « Indisponible ». Variance 0 ou positive : « Non évaluée » et la phrase du détail |
| Valeur inutilisable | luminance ou part hors de 0 à 1, ou non finie : pas de chip de caractéristique |
| Détail | quatre nombres, limites, formule, paramètres, « Affichage chips-v1. » |
| Disposition | « Plutôt sombre », « Modérés », « Nombreux », « Non évaluée » dans les 280 pt utiles ; comparaison et vue agrandie ; largeur au plus 1 200 |
| États | attente, fichier différent, paramètres refusés, échec et limites : lignes vides |

## 5. Accord de clôture

**Donné par l'utilisateur le 2026-12-03.** Il valide la slice 017 et autorise sa clôture. Cet accord ne liste pas de contrôle manuel. Les cinq gestes de [quickstart.md](quickstart.md) ne sont pas marqués comme faits.

## 6. Limites

Les mots et les coupures 0,40, 0,60, 0,05 et 0,20 sont des conventions descriptives. Les tests synthétiques vérifient qu'elles sont appliquées. Ils ne disent pas qu'un mot est juste en photographie.

La netteté n'est pas qualifiée. La variance dépend du sujet, du bruit, de la taille d'analyse et du rendu. La luminance moyenne ne prouve pas une exposition équilibrée. Les codes 29 et 225 ne sont pas les extrêmes 0 et 255. Tons sombres et tons clairs peuvent être « Nombreux » ensemble. Ce couple n'est pas un défaut.

L'étude d'une IA embarquée reste reportée, non entamée. L'export des décisions reste à l'étape 6, sans spécification.

L'accord ne décrit pas une photo, une variante HEIC, un HDR, ni un fichier remplacé sans changement de sélection. Il ne couvre pas VoiceOver.
