# Vérification : coût d'une réévaluation de la fenêtre en « Contenu » (101)

État au 2026-12-21 : **en attente de la validation de l'auteur**. Aucun commit.

## 1. Tests automatisés

- `swift build` et build Release des tests : réussis.
- Nouveaux : `L10nBundleCacheTests` (2 tests) : un changement de langue (`AppLanguage.apply`) est suivi au texte suivant, aller et retour ; un bundle de base sans `.lproj` donne le repli, et le retour au bundle d'origine est suivi. Aucune durée assertée.
- Contrôle par mutation : si la garde ne compare plus la langue ni le bundle de base, les 2 tests échouent ; code restauré ensuite.
- Suites ciblées vertes : barre d'outils (`LibraryToolbarChromeTests`, `LibraryToolbarCharacterizationTests`, `ToolbarBridgingChromeTests`), localisation (`LocalizationCatalogTests`, `AppLanguageInfrastructureTests`), ligne d'état et en-tête (`ContentSearchStatusLine*`, `HeaderCompactLayoutTests`), ancrage (`GridAnchor*`), accessibilité.
- `./Scripts/test.sh full` : 2 851 cas réussis, 91 sautés, **1 échec** : `LocalizationLiteralCeilingTests.testVisibleLiteralCountsRespectCeilings`.

## 2. Échec du test de localisation

Le test exige une entrée dans `Tests/Support/localization-literal-ceiling.json` pour chaque fichier source, même sans littéral.

- **Préexistant**, déjà constaté sur `3aa0e20` (099, [verification.md](../099-banc-fluidite-galerie/verification.md)) : `DecisionSegmentedControl.swift` et `ToolbarSegmentedControl.swift`, sans entrée. Non corrigé ici ; aucun plafond modifié.
- **Ajouté par les slices 099 et 100**, constaté pendant celle-ci : `Sources/CullingMedia/GalleryTrace.swift` (099) et `Sources/MediaHubCulling/SemanticProgressThrottle.swift` (100) étaient eux aussi sans entrée. Les vérifications de la 099 et de la 100 l'ont présenté à tort comme le seul échec préexistant ; le message comptait en fait quatre fichiers. Corrigé dans cette slice : entrée à **0** pour ces deux fichiers (ils n'ont aucun littéral). Ce n'est pas une hausse de plafond : 0 est la valeur imposée à tout fichier.

## 3. Comportement préservé

- Changement de langue à chaud et repli du bundle : tests du §1.
- États de recherche, accessibilité, focus, disposition de la barre d'outils : aucun fichier de vue modifié dans la version retenue (seul `L10n.swift` change) ; suites du §1 vertes.
- Changements essayés puis retirés (ligne d'état mémorisée, deux gardes du relais de la barre) : aucun reste dans le code ([measures.md](measures.md), §2).

## 4. Mesures

[measures.md](measures.md) : profil de la base, attribution de chaque changement seul (deux séries), avant/après à la cadence de production sur 10 000, 100 000 et 500 000 entrées, éléments renvoyés à G7b.

## 5. Non fait

- Essai manuel sur la vraie bibliothèque, analyse réelle : préparé ([essai-manuel.md](essai-manuel.md)), à faire par l'auteur. Il couvre aussi l'essai manquant de la 100.
- Mesure sur la bibliothèque réelle.
