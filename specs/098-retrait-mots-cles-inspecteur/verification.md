# Vérification — 098 Pastilles retirables et menu d'ajout des mots-clés

## Tests automatisés (2026-12-20)

| Fichier | Ce qui est couvert |
|---|---|
| `Tests/CullingCoreTests/KeywordRemovalCatalogTests.swift` | retrait limité aux associations Culling ; photo dont le fichier porte le mot-clé gardée ; mot-clé gardé dans la bibliothèque (`assignableKeywords`, compte nul) et orthographe reprise à la recréation ; bibliothèque étrangère refusée ; restauration identique ligne pour ligne, sans doublon ; `inserted` = photos nouvelles seulement ; migration v27 remplie depuis `cull_keyword` ; règle `removableCounts` |
| `Tests/MediaHubCullingTests/KeywordEditModelTests.swift` | croix en sélection multiple (partielle, une photo concernée) ; ajout sur une sélection partielle sans doublon, menu ouvert, recherche gardée ; annuler / rétablir un ajout (seulement ce qu'il a ajouté, plusieurs niveaux, noms d'action) ; annuler / rétablir un retrait (date d'ajout identique) ; ⌘Z suit le dernier type de geste (mots-clés ou décision groupée) ; remise à zéro |
| `KeywordPickerListTests` (même fichier) | nom et chemin parent, marques « + » / partiel / coche, « Créer » seulement sans résultat, ↑ ↓ sans boucle, Entrée ignore une coche |
| `Tests/MediaHubCullingTests/KeywordChipInteractionTests.swift` | inspecteur hors écran : recherche présente et focalisée à l'ouverture, paragraphe retiré, création par clic, coche mise à jour, croix active, clic sur la croix (pastille retirée, menu ouvert, recherche gardée, ligne revenue à « + »), dossier de photos inchangé, ⌘Z remet la pastille |
| `RelaunchTests.testOnlyTheSlicesTablesExist` | nouvelle table `cull_keyword_known` |
| `LocalizationCatalogTests`, `LocalizationLiteralCeilingTests` | clés fr + en, pluriels, clés orphelines retirées (`ajoutEstEnregistreDansCullingN`, `touteSelection`, `partie`), nouveaux fichiers sans littéral |

Tests de schéma mis à jour pour `cull_keyword_known` et la migration v27 : `CollectionCatalogTests`, `KeywordCatalogTests`, `ManualCollectionCatalogTests`, `PeriodIndexTests`, `RelocationCatalogTests`.

Profil `ui` (2026-12-20) : 2 836 cas réussis, 67 ignorés, 0 échec. Le premier passage du profil `integration` avait 6 échecs : les listes de tables et le nombre de migrations ci-dessus, plus un changement publié de trop au changement de bibliothèque (`KeywordEditModel.reset`), corrigé. Les suites concernées repassent.

## Essai manuel

Fait par l'auteur le 2026-12-20 : tout est conforme.

Sur une copie de bibliothèque, application isolée (`./Scripts/run-app.sh --isolated`).

1. Une photo, section « Mots-clés » ouverte, « + » : la recherche a le focus (contour terracotta), pas de paragraphe.
2. Taper, ↑ ↓, Entrée : le mot-clé s'ajoute, la coche apparaît, le menu reste ouvert avec la recherche.
3. Survol de la croix d'une pastille : cercle terracotta. Clic : la pastille disparaît ; le mot-clé reste proposé avec « + ».
4. ⌘Z puis ⇧⌘Z, la grille ayant le clavier, puis la recherche ayant le clavier : la pastille revient puis repart ; le menu Édition affiche « Annuler Retrait du mot-clé « … » ».
5. Sélection de trois photos dont une seule porte le mot-clé : pastille partielle, ligne à tiret ; clic sur la ligne : les deux autres le reçoivent, la coche apparaît.
6. Mot-clé lu dans le fichier d'une image : croix grisée, infobulle explicative ; aucun fichier modifié.
7. Échap : le menu se ferme, la grille reprend le clavier.
8. Rendu en anglais (`CULLING_FORCE_LANGUAGE=en`).
