# Vérification : Indicateurs techniques

**Date** : 2026-12-03. **Statut** : **close le 2026-12-03**. Tests automatisés au § 2, mesures au § 3. **Validation manuelle de l'utilisateur le 2026-12-03** au § 4, à distinguer des tests et des mesures : elle ne les remplace pas et ne compte pas dans leurs totaux. Commit local dédié, aucun push.

Les indicateurs sont des **calculs Swift natifs** dans le processus de l'application. Ils n'exécutent pas Facet et ne sont pas une analyse IA. `formula_id` `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`. `parameter_id` `srgb8-white-matte-exif-long-edge-1600-area` pour les pixels en mémoire et les fichiers non réduits ; `srgb8-white-matte-exif-long-edge-1600-imageio` quand ImageIO a réduit le fichier. Pas de note sur 10. Les décisions manuelles restent indépendantes.

## 1. Ce qui a changé dans la production

| Fichier | Changement |
|---|---|
| `Sources/CullingMedia/TechnicalIndicators.swift` | variance du laplacien intérieur et proportions de tons ; lecture JPEG/PNG par vignette ImageIO, plafond de la vue agrandie |
| `Sources/CullingMedia/TechnicalJob.swift` | demande de 1 à 12, annulation, fichier changé, textes du panneau |
| `Sources/CullingCore/CatalogTechnical.swift`, `Catalog.swift` | migration `v8-technical`, table `ai_technical`, sans clé vers les décisions ni les appartenances |
| `Sources/MediaHubCulling/TechnicalReadingSession.swift`, `PhotoPreview.swift`, `PhotoComparison.swift` | demande, progression, panneau « Indicateurs techniques », une ligne dans la comparaison |
| `Sources/MediaHubCulling/TechnicalExperimentLaunch.swift` | essai sandboxé qui quitte avant l'interface |

Prise en charge de la lecture **limitée à JPEG et PNG**. TIFF, HEIC, HEIF, RAW et les autres types ImageIO renvoient une erreur sans nombre. Aucun droit de sandbox modifié. Aucune dépendance ajoutée.

## 2. Tests automatisés

**Passe complète** (`swift test`, 2026-12-02, compilation de débogage), **avant** le panneau compact du lendemain : **1 242 tests** (`MediaHubCullingTests` 543, `CullingMediaTests` 395, `CullingCoreTests` 304), **37 ignorés par conception**, **0 échec**.

**Panneau compact du 2026-12-03** : tests ciblés seulement, 0 échec — `TechnicalJobTests` (6), `TechnicalReadingAppTests` (1), `TechnicalReadingLayoutTests` (1). La passe complète n'a pas été relancée après ce panneau. La clôture documentaire ne relance rien.

Les deux mutations nommées plus tôt n'ont pas été rejouées. `TechnicalCatalogTests` vérifie qu'une lecture laisse la décision identique. T006 à T018 (voie Python) ne sont pas faits et ne doivent pas être lancés.

## 3. Mesures, séparées des tests et de la validation manuelle

Consignées dans [native-experiment-report.md](native-experiment-report.md). Images synthétiques, compilation de débogage. Décodage réduit et calcul séparés sur JPEG et PNG de 24 et 48 Mpx. La copie sandboxée a lu un JPEG déjà autorisé par le panneau, droits inchangés. Ces chiffres ne sont pas une validation manuelle.

## 4. Validation manuelle

**Réalisée par l'utilisateur le 2026-12-03 et rapportée comme réussie.** Elle est séparée des tests du § 2 et des mesures du § 3. Deux constats, tels qu'il les a énoncés :

- le panneau simplifié lui convient ;
- les cinq contrôles manuels de `quickstart.md`, § 1, passent.

Les cinq contrôles, tels que la procédure les décrit : lire trois photos (lignes compactes, détails fermés) ; une décision Conserver qui reste ; les refus sans sélection et au-delà de douze, le TIFF et le fichier illisible ; une autre bibliothèque ; la comparaison et une collection manuelle.

**L'invalidation après remplacement d'un fichier n'est pas présentée comme testée manuellement.** Elle reste couverte par les tests automatisés (`TechnicalReadingAppTests`, `TechnicalJobTests`). Rien d'autre n'est ajouté : aucune durée, aucun compteur, aucune capture.

## 5. Réserves conservées

- lecture **JPEG et PNG seulement** ;
- RAW, HEIC, une vraie photothèque, VoiceOver et la couleur à l'écran non vérifiés par cette démonstration ;
- mesures de 24 et 48 Mpx sur images synthétiques, une machine, compilation de débogage ;
- un fichier réduit par ImageIO n'a pas les mêmes nombres que la réduction de surface (`parameter_id` distinct) ;
- pas de campagne de mutations ;
- l'invalidation après remplacement d'un fichier n'a pas été essayée à la main ;
- aucune validation sur une photothèque réelle.
