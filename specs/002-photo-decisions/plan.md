# Implementation Plan: Décisions sur les photos

**Branch**: `002-photo-decisions` | **Date**: 2026-12-01 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/002-photo-decisions/spec.md`

## Summary

L'utilisateur attribue à la photo sélectionnée « Conserver », « À revoir » ou
« Rejeter », la modifie, la ramène à « Sans décision », et la retrouve après
un relancement. Les actions sont des boutons de l'aperçu et des raccourcis
`P`, `R`, `X`, `U` traités par la grille. La décision se lit dans l'aperçu et
sur une pastille de la vignette.

Approche : une migration ajoute `cull_decision` au catalogue GRDB existant.
La décision se rattache à `Photo.id`, sans toucher à la découverte. Le modèle
de l'application lit les décisions de la bibliothèque affichée par
observation, et écrit par une transaction courte. Le détail des choix est dans
[research.md](research.md).

## Technical Context

**Language/Version**: Swift 5.9, macOS 14 (inchangé)

**Primary Dependencies**: SwiftUI, AppKit, GRDB. Aucune dépendance ajoutée.

**Storage**: la table `cull_decision` du catalogue SQLite privé de la slice 001. Une préférence booléenne dans `UserDefaults` du conteneur sandbox.

**Testing**: XCTest sur dossiers et catalogues temporaires. Aucune touche système synthétique. Essai manuel par l'utilisateur dans [quickstart.md](quickstart.md).

**Target Platform**: macOS 14, application de bureau sandboxée (inchangé)

**Project Type**: desktop-app

**Performance Goals**: aucun objectif chiffré. Une décision est une transaction d'une ligne. Les performances à grande échelle restent non mesurées (limite ouverte de la slice 001, non traitée ici).

**Constraints**: lecture seule sur les dossiers de photos ; aucune écriture dans les images, sidecars ou données d'autres applications ; « Rejeter » n'agit pas sur les fichiers ; tests sur données temporaires ; pas de refonte de l'identité ni du rapprochement.

**Scale/Scope**: une personne, quelques centaines de décisions dans un essai, une fenêtre.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Avant recherche | Après conception |
|---|---|---|
| I. Trier et retrouver avant l'analyse | Passe. Trier est l'objet de la slice, sans analyse. | Passe. Aucune suggestion ni indicateur d'IA. |
| II. Application native et autonome | Passe. AppKit pour le clavier et la grille, SwiftUI pour le bloc d'aperçu. | Passe. Aucune autre application requise. |
| III. Originaux intacts | Passe. Aucune écriture hors catalogue. | Passe. « Rejeter » est une valeur, pas une action (FR-014). Test de l'empreinte du dossier. |
| IV. Catalogue propre et données non confondues | Passe. Table `cull_decision` de la famille `cull_`. Une décision manuelle n'est jamais écrasée par une découverte. | Passe. Pas de clé étrangère `CASCADE` : une découverte ne détruit pas une décision. Test « tables `cull_` inchangées par une relecture ». |
| V. Lectures externes et interface réactive | Passe. Aucune lecture externe nouvelle. | Passe. Une ligne par écriture, sans travail lourd sur l'acteur principal. |
| VI. Essais proportionnés | Passe. Tests ciblés sur transitions, persistance, indépendance, correspondance. | Passe. Aucun test ne recopie l'interface ; l'essai manuel reste séparé. |
| Hypothèses ouvertes | Passe. Facet, licences, personnes hors périmètre. | Passe. |
| Contraintes acquises | Passe. macOS 14, SQLite, sandbox, maquette 2. | Passe. Aucun écart de plateforme. |

Aucune violation. Les écarts avec l'étude et avec la slice 001 sont des reports
de slice, écrits plus bas et dans [research.md](research.md), sections 2, 4 et 9.

## Project Structure

### Documentation (this feature)

```text
specs/002-photo-decisions/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── analysis.md
├── checklists/
│   └── requirements.md
├── contracts/
│   └── decisions-photo.md
└── tasks.md
```

### Source Code (repository root)

```text
Sources/CullingCore/Decision.swift                 (nouveau : la valeur d'une décision)
Sources/CullingCore/Catalog.swift                  (migration v2, lecture, écriture, observation)
Sources/MediaHubCulling/DecisionShortcut.swift     (nouveau : touche vers action, garde)
Sources/MediaHubCulling/DecisionPanel.swift        (nouveau : bloc « Votre décision », rappel des raccourcis)
Sources/MediaHubCulling/PhotoGrid.swift            (touche de décision, pastille d'indicateur)
Sources/MediaHubCulling/PhotoPreview.swift         (intègre le bloc, retire la mention « sans décision »)
Sources/MediaHubCulling/MediaHubCullingApp.swift   (AppModel : décisions, action, option « suivante »)
Sources/MediaHubCulling/LibraryWindow.swift        (rappel des raccourcis)
Sources/MediaHubCulling/Theme.swift                (couleurs d'indicateur, si besoin)
Tests/CullingCoreTests/DecisionTests.swift         (nouveau)
Tests/CullingCoreTests/RelaunchTests.swift         (liste des tables : + cull_decision)
Tests/MediaHubCullingTests/DecisionShortcutTests.swift     (nouveau)
Tests/MediaHubCullingTests/DecisionSelectionTests.swift    (nouveau)
Tests/MediaHubCullingTests/DecisionGridTests.swift         (nouveau)
Tests/README.md                                    (liste des nouveaux tests)
```

**Structure Decision**: aucune nouvelle cible. `CullingCore` porte la donnée
(la valeur, la migration, les lectures et écritures) ; l'application porte
l'interaction. `CullingMedia` n'est pas touché : la découverte ne change pas
(FR-016).

## Stratégie de tests

Tous les tests utilisent `TemporaryLibrary` et `TestCatalog`. Ils ne lisent
aucune bibliothèque réelle et n'émettent aucune touche système : les touches
sont livrées à un premier répondeur d'une fenêtre hors écran, comme pour la
slice 001. Chaque test prouve un comportement attendu ou un risque.

| Besoin | Fichier | Ce que le test prouve |
|---|---|---|
| Transitions entre états | `DecisionTests` | chacune des 16 combinaisons action et état du tableau de `data-model.md` (12 changements, 4 inchangés) aboutit à l'état annoncé ; réappliquer la même décision ne la retire pas et ne change pas `Decision.updatedAt` ; « Sans décision » supprime la ligne ; jamais deux lignes pour une photo ; valeur hors énumération refusée |
| Persistance | `DecisionTests`, `RelaunchTests` | fermeture et réouverture du catalogue retrouvent les décisions sur les mêmes photos ; une photo ramenée à « Sans décision » le reste ; les tables du catalogue sont `src_root`, `src_asset`, `cull_decision` |
| Décisions préservées par la relecture | `DecisionTests` | `upsertPhotos` (même chemin, taille et date changées) garde l'identifiant et la décision ; `removePhotos` d'une autre photo ne change aucune ligne de `cull_decision` ; ajouter deux fois le même dossier conserve les décisions |
| Indépendance des photos | `DecisionTests` | décider d'une photo ne change aucune des 29 autres ; même nom de fichier dans deux sous-dossiers et dans deux bibliothèques : décisions séparées ; un identifiant supprimé n'est jamais réattribué, donc une décision orpheline ne s'attache à aucune autre photo ; une écriture pour une photo inexistante n'écrit rien |
| Aucune écriture dans les photos | `DecisionTests` | empreinte nom, taille, date du dossier de photos identique après une série de décisions, aucun fichier nouveau |
| Garde des raccourcis | `DecisionShortcutTests` | `P`, `R`, `X`, `U`, en majuscule ou minuscule, donnent l'action attendue ; rien avec ⌘, ⌃, ⌥, répétition, sans sélection, avec une feuille attachée, hors fenêtre principale active ; avec un champ de saisie de substitution comme premier répondeur, une frappe saisit le texte et ne change aucune décision |
| Correspondance sélection, aperçu, décision | `DecisionSelectionTests` | sur le modèle réel : « Sans décision » est distinct de « À revoir » ; après vingt sélections aux flèches avec décisions intercalées, la décision lue pour la photo sélectionnée est celle de cette photo ; après chaque action de décision (bouton ou touche), le jeton de focus de la grille change ; deux décisions enchaînées avec une flèche entre elles s'appliquent chacune à la bonne photo ; changer de bibliothèque n'expose que les décisions de sa grille ; relancement du modèle sur le même catalogue retrouve les décisions |
| Indicateur de la grille | `DecisionGridTests` | une cellule affichée porte l'indicateur de la décision de sa photo ; « Sans décision » n'en porte aucun ; changer une décision ne recharge pas les autres cellules |
| Passage à la suivante | `DecisionSelectionTests` | désactivé par défaut ; activé, avance une fois après chaque décision, jamais après « Sans décision », reste sur la dernière photo ; la préférence est lue dans une suite `UserDefaults` temporaire |

Non couvert par ces tests, donc à voir à la main par l'utilisateur (voir
[quickstart.md](quickstart.md)) : les vrais événements clavier, le rendu des
pastilles et du bloc, le panneau système ouvert, le focus après un clic réel,
le relancement complet de l'application. L'application en arrière-plan n'est
couverte que par la garde « fenêtre principale active » du test isolé ; elle
n'a pas d'essai manuel, pour ne pas frapper de touches vers une autre
application. Les limites non vérifiées de la slice
001 (performances, volumes externes, vraies photos HEIC et WebP, EXIF,
orientation) restent ouvertes.

## Complexity Tracking

Aucune violation de la constitution à justifier.

## Écarts signalés

- **Slice 001, FR-005 et contrat de fenêtre** : ils interdisaient toute décision dans l'aperçu et toute commande de décision. Ils décrivaient la slice 001 ; cette slice les remplace pour les décisions seulement. La spécification et le contrat de la slice 001 ne sont pas réécrits (ils sont livrés et clôturés).
- **Slice 001, `research.md` section 7** : elle prévoyait que la slice des décisions resserre le retrait des photos disparues. Cette slice ne le fait pas ; voir [research.md](research.md), section 4. Résolution proposée : décider du resserrement avec la slice de rapprochement. En attendant, une photo décidée dont le fichier disparaît d'un dossier lisible quitte la grille, et sa décision reste inerte dans le catalogue.
- **Étude (`docs/02-architecture.md`, section 6)** : `cull_decision` sans `stars` ; ajout de `lib_id` et `rel_path`. Résolution proposée : ajouter `stars` par migration avec la slice des étoiles. Les deux colonnes d'instantané sont un ajout de cette slice, à valider à la revue.
- **Maquette** : « Garder » devient « Conserver » (vocabulaire de l'utilisateur), la corbeille de « Rejeter » devient une croix, les filtres, compteurs et étoiles de la maquette ne sont pas créés.
- **Étude** : l'étude (`docs/02-architecture.md`, section 5) place « Votre décision » en tête de l'inspecteur, au-dessus des blocs « Dans le fichier », « digiKam » et « Assistant IA » qui n'existent pas encore. Ce bloc est ajouté sous l'aperçu et le nom ; son rang changera quand les autres blocs existeront.
- **Fin d'implémentation (2026-12-01)** : trois points avaient été signalés (alerte d'erreur modale, avance sur décision identique, défilement aux flèches). Résolus le même jour à la demande de l'utilisateur : bannière non modale ; avance sur décision identique validée et documentée ; défilement corrigé aux flèches et à l'avance. Voir [verification.md](verification.md), section 7. L'identité durable reste ouverte (`specs/README.md`).
