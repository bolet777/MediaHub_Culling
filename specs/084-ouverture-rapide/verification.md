# Vérification, slice 084

## M-Avant (2026-12-17, avant tout code)

Test opt-in `Tests/CullingMediaTests/OpeningDiscoveryMeasureTests.swift`, copie fraîche du catalogue (`sqlite3 .backup`, source en lecture seule), aucune écriture de fichier en attente. Le passage de bout en bout tourne en premier (cache ImageIO froid) ; les étapes 1 à 5 ensuite (cache chaud), d'où l'écart entre l'étape 0 et la somme.
### Librairie_Amateur

12374 photos connues ; 12374 fichiers pris en charge trouvés ; 0 illisibles ; **12374 inchangés** (extension, taille, date, état) ; découverte de bout en bout : 12374 trouvées, 0 retirées, 29 rappels de progression.

| Étape | Durée |
|---|---:|
| **0. De bout en bout** (`LibraryDiscovery.runReporting`, comme l'application) | **21.42 s** |
| 1. Parcours du dossier + `lstat` | 0.15 s |
| 2. Ouverture ImageIO de chaque image | 8.45 s |
| 3. Écriture `src_asset` + observations, 29 transactions | 0.81 s |
| 4. Rapprochement (`reconcileAfterCompleteDiscovery`) | 0.02 s |
| 5. Couples JPEG + DNG, 4716 fichiers ouverts | 5.93 s |
| Somme des étapes 1 à 5 | 15.36 s |
| 6. Après : choix des photos à relire (0 à relire) | 0.10 s |
| Réveil de l'observation des photos : une relecture de la bibliothèque | 0.04 s |
| Estimation : 29 réveils × une relecture (thread de lecture, puis grille sur le principal) | 1.29 s |

### Librairie

81102 photos connues ; 81102 fichiers pris en charge trouvés ; 0 illisibles ; **81102 inchangés** (extension, taille, date, état) ; découverte de bout en bout : 81102 trouvées, 0 retirées, 166 rappels de progression.

| Étape | Durée |
|---|---:|
| **0. De bout en bout** (`LibraryDiscovery.runReporting`, comme l'application) | **112.47 s** |
| 1. Parcours du dossier + `lstat` | 1.00 s |
| 2. Ouverture ImageIO de chaque image | 51.09 s |
| 3. Écriture `src_asset` + observations, 166 transactions | 5.30 s |
| 4. Rapprochement (`reconcileAfterCompleteDiscovery`) | 0.10 s |
| 5. Couples JPEG + DNG, 0 fichiers ouverts | 1.05 s |
| Somme des étapes 1 à 5 | 58.54 s |
| 6. Après : choix des photos à relire (0 à relire) | 0.65 s |
| Réveil de l'observation des photos : une relecture de la bibliothèque | 0.29 s |
| Estimation : 166 réveils × une relecture (thread de lecture, puis grille sur le principal) | 47.81 s |

## M-Après (2026-12-17, après la slice, disque hors cache)

Même test, nouvelle copie fraîche du catalogue (`catalog-b`), aucune écriture de fichier en attente. `sudo purge` lancé par l'auteur juste avant ; le passage de bout en bout de chaque bibliothèque tourne avant que ses images soient lues par les étapes de décomposition (cache froid : l'étape 2, qui reproduit l'ancien chemin, prend 85 s pour Librairie contre 51 s cache chaud en M-Avant). Les étapes 1 à 5 reproduisent **l'ancien** chemin (tout rouvrir, tout réécrire) : elles servent de référence à froid, pas de mesure du nouveau code.

| Bibliothèque | Avant (M-Avant, de bout en bout) | **Après (de bout en bout, disque hors cache)** | Cible SC-001 |
|---|---:|---:|---:|
| Librairie_Amateur (12 374) | 21,42 s | **0,29 s** | < 1 s |
| Librairie (81 102) | 112,47 s | **1,80 s** | < 2 s |

Bibliothèques inchangées : aucune image rouverte, aucune ligne écrite, couples non recalculés. Rappels de progression : 25 et 163 (bornés, un tous les 500 photos au plus).
### Décomposition, Librairie_Amateur

12374 photos connues ; 12374 fichiers pris en charge trouvés ; 0 illisibles ; **12374 inchangés** (extension, taille, date, état) ; découverte de bout en bout : 12374 trouvées, 0 retirées, 25 rappels de progression.

| Étape | Durée |
|---|---:|
| **0. De bout en bout** (`LibraryDiscovery.runReporting`, comme l'application) | **0.29 s** |
| 1. Parcours du dossier + `lstat` | 0.15 s |
| 2. Ouverture ImageIO de chaque image | 14.59 s |
| 3. Écriture `src_asset` + observations, 29 transactions | 0.80 s |
| 4. Rapprochement (`reconcileAfterCompleteDiscovery`) | 0.01 s |
| 5. Couples JPEG + DNG, 4716 fichiers ouverts | 4.58 s |
| Somme des étapes 1 à 5 | 20.13 s |
| 6. Après : choix des photos à relire (0 à relire) | 0.10 s |
| Réveil de l'observation des photos : une relecture de la bibliothèque | 0.04 s |
| Estimation : 29 réveils × une relecture (thread de lecture, puis grille sur le principal) | 1.28 s |

### Décomposition, Librairie

81102 photos connues ; 81102 fichiers pris en charge trouvés ; 0 illisibles ; **81102 inchangés** (extension, taille, date, état) ; découverte de bout en bout : 81102 trouvées, 0 retirées, 163 rappels de progression.

| Étape | Durée |
|---|---:|
| **0. De bout en bout** (`LibraryDiscovery.runReporting`, comme l'application) | **1.80 s** |
| 1. Parcours du dossier + `lstat` | 0.96 s |
| 2. Ouverture ImageIO de chaque image | 85.16 s |
| 3. Écriture `src_asset` + observations, 166 transactions | 5.12 s |
| 4. Rapprochement (`reconcileAfterCompleteDiscovery`) | 0.09 s |
| 5. Couples JPEG + DNG, 0 fichiers ouverts | 1.06 s |
| Somme des étapes 1 à 5 | 92.40 s |
| 6. Après : choix des photos à relire (0 à relire) | 0.64 s |
| Réveil de l'observation des photos : une relecture de la bibliothèque | 0.29 s |
| Estimation : 166 réveils × une relecture (thread de lecture, puis grille sur le principal) | 47.89 s |

## Tests (2026-12-17)

Passe complète `./Scripts/test.sh full` : **2 539 réussis, 86 sautés, 0 échec** (`PROFILE full: OK`).

Nouveaux tests : `OpeningDiscoveryTests` (10), `RestoredLibraryRevalidationTests` (2), `FullRereadTests` (1), `CapturePairRefreshTests.testStableMembersKeepTheStoredVerdictWithoutOpeningFiles`, `KeywordRefreshModelTests.testOpeningReadsOnlyChangesAndRefreshRereadsEveryPhoto` ; mesure opt-in `OpeningDiscoveryMeasureTests`.

Tests dont le verdict change avec la slice (voulu, Q4 : « Actualiser » relit toutes les photos) :
- `KeywordRefreshModelTests.testTheReportSaysWhatWasReadAndWhatCouldNotBe` : bilan 7 puis 2 photos relues → 29 et 29.
- `PeopleModelTests.testRefresh…RereadsEveryPhoto` (renommé) : bilan 2 → toutes les photos.

Défaut trouvé par la passe complète et corrigé (FR-007 bis) : `ReconciliationTests.testRestoredFolderGoesOnlineAndPhotosAreRevalidated` ; une bibliothèque revenue en ligne voyait une image illisible « present » sans réouverture.

## Mutations (SC-002)

Chaque mutation appliquée seule, build, tests de la découverte, des couples, de la relecture et du modèle d'actualisation, puis sources restaurées et vérifiées (`shasum -c`).

| Mutation | Issue |
|---|---|
| M1 date ignorée dans « inchangé » | détectée (1) |
| M2 taille ignorée | détectée (1) ; survivante au premier passage, test `testASizeChangeAloneReopensTheFile` ajouté |
| M3 ⌘R ne rouvre pas les fichiers | détectée (2) ; au premier passage, la condition mutée était redondante (doublon retiré, mutation portée sur `revalidate`) |
| M4 observation des photos inchangées sautée | détectée (2) |
| M5 verdict des couples gardé sans membres stables | détectée (2) |
| M6 marqueur des couples non posé | détectée (1) |
| M7 `rereadAll` ignoré | détectée (3) |
| M8 retour en ligne non revalidé | détectée (2) |
| M9 recalcul des couples toujours sauté | détectée (plantage `Index out of range` de `DNGDiscoveryTests`) ; le script comptait d'abord un plantage comme « aucun échec », corrigé |

## Validation manuelle (SC-004)

Faite par l'auteur le 2026-12-17, **conforme sur les 3 points** : changement de bibliothèque quasi immédiat avec décisions, notes, collections et filtre de date identiques ; photo copiée dans Librairie_Amateur visible à la réouverture ; mot-clé changé par `exiftool -P` non relu à l'ouverture puis relu par ⌘R.
