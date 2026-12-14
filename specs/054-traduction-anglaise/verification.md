# Vérification — slice 054

**Date** : 2026-12-14  
**Statut** : **close avec réserves** — commit local, sans push

## Catalogue

1 299 clés, 11 lots, fusion hors dépôt. Aucune valeur `fr` modifiée (comparaison JSON au commit 053 `911e4ed`). Zéro `[TEST en]` dans `Localizable.xcstrings`.

| Lot | Clés |
|---|---|
| 1 Shell et bibliothèque | 97 |
| 2 Décisions et notes | 187 |
| 3 Filtres | 72 |
| 4 Inspecteur | 26 |
| 5 Mots-clés | 96 |
| 6 Collections | 74 |
| 7 Personnes et périodes | 83 |
| 8 Rapprochements | 196 |
| 9 Recherche par contenu | 196 |
| 10 Technique et écriture | 209 |
| 11 Vue, comparaison, formats | 63 |

Les valeurs `en` identiques à `fr` sont les 40 fragments de `Tests/Support/shipped-translation-identity-allowlist.json` (aucune clé entière). Ce sont des jetons (`%#@count@`, paires `%@`, durées `h` / `min`, `%%`), des mots identiques (photo, photos, collection, collections, image, Format, structure, Inaccessible, Active, OK, million) et des noms (Culling, Sidecar, DNG + JPG, MediaHubCulling, COLLECTIONS).

Spécificateurs : même multiset par fragment (`%@`, `%d`, `%lld`, `%1$@`, `%%`). L'ordre d'apparition peut changer. Pluriels : mêmes catégories `one` / `other`. Rendu sans spécificateur visible pour 0, 1, 2, 5 et 1 000.

## Livraison

`AppLanguage.shippedLanguages = [.fr, .en]`. Résolution : en-US → en, en-GB → en, fr-CA → fr, de → fr, `["en-US","fr-FR"]` → en, `["fr-FR","en-US"]` → fr.

`CFBundleLocalizations` = fr, en. `CFBundleDevelopmentRegion` = fr. `InfoPlist.strings` fr et en embarqués par `embed-localization-bundle.sh`. Seul `CFBundleDisplayName` = MediaHub Culling. Aucune clé `UsageDescription`.

Constitution : aucun changement.

## Tests

`./Scripts/test.sh fast` : **1 397** réussis, **53** ignorés, **0** échec (après la retouche des phrases de note ; un passage antérieur, 1 396, avait déjà écarté une course hors périmètre sur `testParallelCancellationMidBatch`).

`./Scripts/test.sh full` : **2 241** réussis, **82** ignorés, **0** échec.

`./Scripts/verify-french-test-coverage.sh 911e4ed` : OK. Les fixtures `[TEST en]` retirées des assertions ne sont pas des phrases françaises ; le script les ignore. Les assertions françaises restent.

## Phrases de note assemblées (anglais)

`RatingText.groupResult`, langue forcée `en` :

- 1 photo déjà notée : `1 photo rated 3 stars. 1 already had that rating.`
- 5 photos déjà notées : `5 photos rated 3 stars. 5 already had that rating.`
- 1 photo déjà sans note : `Ratings removed for 1 photo. 1 already had no rating.`
- 5 photos déjà sans note : `Ratings removed for 5 photos. 5 already had no rating.`
- avec une photo absente : `1 photo rated 3 stars. 1 already had that rating. 1 no longer exists.`

`%lld photos rated %@` ne reçoit pas « No rating » : l'absence de note passe par `RatingText.notesCleared` (« Ratings removed for N photos. »). « No rating » reste le libellé autonome (bouton, filtre, raccourci). Au milieu d'une phrase : « 0 for no rating ».

Suffixes relus et laissés : `Files affected: %@.` après une phrase ; `Detail: %@.` après l'échec d'écriture ; `written to the file.` est la fin des légendes complètes (« 1 star written to the file. », « No rating written to the file. »), pas une seconde phrase.

## Essais manuels

2026-12-14, essais manuels de Cyril, distincts des tests automatisés : app lancée en anglais (-AppleLanguages '(en)'), parcours des écrans et des phrases longues ; raccourcis P, R, X, U ; retour au français pour vérifier que le rendu est identique à avant. Résultat : tout est bon, aucun défaut constaté.

Réserves : l'anglais a été relu par l'agent et Cyril, pas par un locuteur natif ; langues autres que fr et en non prévues ; messages des scripts shell hors périmètre.
