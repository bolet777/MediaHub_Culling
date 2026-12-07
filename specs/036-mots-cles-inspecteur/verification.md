# Vérification — Mots-clés depuis l’inspecteur (slice 036)

Date : 2026-12-07. État : **close, avec réserves**. Aucun commit, aucun push, aucune installation dans `/Applications`. `Scripts/run-app.sh`, `Scripts/install-app.sh` et `Sources/MediaHubCulling/Theme.swift` n’ont pas été modifiés. Aucune photothèque, photo, cache ou configuration personnelle.

`checklists/mots-cles.md` juge la qualité des exigences. Une case cochée là n’est pas une preuve d’exécution. Les preuves sont ici.

## Historique des passes

1. Passe complète **avant** le contour des pastilles fermées : **1 725 tests, 0 échec** (`MediaHubCullingTests` 752 dont 10 ignorés, `CullingMediaTests` 579 dont 46 ignorés, `CullingCoreTests` 394).
2. Après ce contour : `swift build`, puis `InspectorLayoutTests`, 4 tests, 0 échec.
3. Passe complète du 2026-12-07, 09:01 à 09:06 : **1 737 tests exécutés, 0 échec** : `MediaHubCullingTests` 758 dont 10 ignorés, `CullingMediaTests` 585 dont 46 ignorés, `CullingCoreTests` 394. `KeywordFileWriteTests` : 12 tests. `KeywordWriteActivationTests` : 6 tests.
4. Clôture du 2026-12-07, 10:03 : **pas de passe complète relancée** (ajout d’un seul test). `swift build` : succès. Tests ciblés slice 036, tous verts :
   - `KeywordAssociationRulesTests` : 3
   - `KeywordAssociationCatalogTests` : 1
   - `KeywordAssociationModelTests` : 1 *(nouveau)*
   - `KeywordWriteGrantTests` : 1
   - `KeywordWriteReconcileTests` : 2
   - `KeywordWriteActivationTests` : 6
   - `KeywordFileWriteTests` : 12
   - `MediaHubCullingTests.InspectorLayoutTests` : 4

Si une passe complète est relancée après ce jour, le décompte attendu est **1 738 tests exécutés** (dont 56 ignorés par conception si inchangés), sauf évolution ailleurs dans le dépôt.

## Fonctions livrées et vérifiées (automatisé)

- Association locale, création, filtre et comptes (`KeywordAssociationRulesTests`, `KeywordAssociationCatalogTests`, branchement T006).
- Inspecteur : pastilles, « +N », pas de fausse vacuité, libellé « Ajouter un mot-clé », zones ≥ 28 × 28 pt (`InspectorLayoutTests`).
- Sélecteur et ajout branchés (`MediaHubCullingApp`, `KeywordAssociationPicker`, `KeywordPanel`) ; accords et écriture fichier (`KeywordWriteGrantTests`, `KeywordWriteActivationTests`, `KeywordFileWriteTests`, `KeywordWriteReconcileTests`).
- **T029** : cible mixte JPEG + GIF refusé, photo hors sélection inchangée, bilan `1 écrits, 0 en attente, 1 en échec`, filtre et collection intelligente incluant la photo refusée, relancement du modèle (`KeywordAssociationModelTests.testMixedTargetSummaryKeepsAssociationsAndFindsRefusedPhoto`).

## Périmètre réellement pris en charge (écriture fichier)

Nom plat dans `dc:subject`, et chemin de plusieurs composants seulement si `lr:hierarchicalSubject`, `digiKam:TagsList` ou `MicrosoftPhoto:LastKeywordXMP` existe déjà :

| Support | Preuve |
| --- | --- |
| JPEG, PNG, TIFF, HEIC ImageIO | Ajout relu par l’application et par ExifTool 13.36 (`/opt/homebrew/bin/exiftool`). Pas de sidecar créé. Un sidecar déjà présent reste octet pour octet. |
| Chemin hiérarchique déjà présent | ExifTool voit le chemin ajouté. `dc:subject` ne reçoit pas ce chemin. |
| Nom saisi `Lieux/Pont`, `Lieux\|Pont`, `Lieux › Pont` | Un seul `dc:subject`. Le champ hiérarchique déjà présent ne gagne pas ce nom. |
| JPEG | Le scan compressé, après l’en-tête SOS, est identique. `xmp:Rating`, `digiKam:PickLabel` et `xmp:Label` restent. |
| PNG | Charges IDAT et images auxiliaires identiques. |
| TIFF | Balises autres que l’XMP identiques. ImageIO peut déjà avoir mis `Architecture` dans IPTC `Keywords` : ExifTool montre que cette liste n’est pas augmentée. |
| HEIC ImageIO, avec carte de gain | Pixels et octets de carte identiques. ExifTool lit `Subject` et ne voit pas `Reportage` dans IPTC `Keywords`. |
| HEIC fabriqué, XMP auxiliaire distinct | `prepare` n’écrit que l’XMP principal. `ecrire` échoue à la relecture et remet l’original à l’octet près. Ce n’est pas une écriture réussie. |

Quelques octets nommés `.gif`, `.dng`, `.webp` et `.cr2` restent inchangés, raison « format refusé ». Ce n’est pas l’analyse d’un vrai fichier de ces formats. BigTIFF n’a pas de fixture. Un JPEG sans champ hiérarchique ne reçoit pas un chemin : raison « la hiérarchie n'est pas écrite ». Rien n’est aplati.

Une relecture qui ne confirme pas les mots-clés attendus remet l’original si le fichier est encore celui qui vient d’être écrit. Si le fichier a changé entre-temps, la restauration ne l’écrase pas. L’association reste, avec l’état `failed`, pas `verified`.

## Accords et écriture (modèle)

`KeywordWriteActivationTests`, catalogue et JPEG temporaires, sans fenêtre réelle :

- Notes et décisions activées, mots-clés non activés : aucun mot-clé n’est écrit.
- « Pas maintenant » garde les associations, ne change pas les deux autres accords, et ne redemande pas.
- L’activation écrit aussi un ajout déjà enregistré et encore local.
- Désactiver bloque un ajout qui n’a pas encore commencé. Le mot-clé déjà écrit reste.
- Redémarrer conserve l’accord et une association en échec. Le fichier restauré reste l’original.
- Annuler le choix de dossier ne met pas l’accord, ne réouvre pas le panneau, et n’écrit pas.

La modale système et le panneau de dossier réel n’ont pas été montrés. Le rappel injecté dans les tests est le même que celui de la modale.

## Tâches — preuves et cases

| Tâche | Couvert | Preuve | Case |
| --- | --- | --- | --- |
| T001 | remplacée par T022, non exécutée telle quelle | La ligne 036 de `specs/README.md` annonce l’implémentation depuis T022 | ouverte |
| T002–T007, T009, T010 | oui | `KeywordAssociationRulesTests`, `KeywordAssociationCatalogTests`, `InspectorLayoutTests` (affichage inspecteur), `KeywordPanelTests` (états de lecture slice 003, toujours valides) | cochée |
| T008 | partiel | **Fait** : pas de « Aucun mot-clé » à tort fermé, attente distincte (`KeywordPanelTests`), « +N » sans filtre / pastille filtre (`InspectorLayoutTests.testActionsDoNotToggleAndInventedAddsStayAbsent`), compteurs honnêtes (`InspectorLayoutTests.testClosedRowsDoNotClaimFalseEmptinessAndCountsStayHonest`), couverture commune/partielle (`KeywordAssociationRulesTests.testPresenceAndLecture`). **Manque** : fichier `KeywordAssociationLayoutTests.swift`, contour et libellé accessible explicites du partiel, photo principale seule pour personnes et détails techniques dans un test dédié mots-clés | ouverte |
| T011 | partiel | **Fait** : ajout avec accords (`KeywordWriteActivationTests`). **Manque** : cible figée au changement de sélection, ajout multiple sans doublon, autre bibliothèque absente du sélecteur, message d’échec sans succès — aucun test modèle nommé hors activation/écriture | ouverte |
| T012 | partiel | **Fait** : libellé « Ajouter un mot-clé », « +N » n’ouvre pas le sélecteur dans le test d’actions (`InspectorLayoutTests`), zones 28 × 28 pt (`testNarrowPanelKeepsControlsInsideAndFocusIsVisible`). **Manque** : « + » ne change pas le dépliage (test dédié), ajustements `InspectorLayoutTests` explicitement listés pour US2 | ouverte |
| T013, T014, T016, T018 | oui | Code livré ; T014 partiellement éprouvé par `InspectorLayoutTests` (libellé « + ») | cochée |
| T015 | oui | `KeywordAssociationCatalogTests` + `KeywordAssociationRulesTests` (voir `tasks.md`) | cochée |
| T017 | partiel | **Fait** : réouverture catalogue et filtre SQL (`KeywordAssociationCatalogTests`), filtre de grille et collection intelligente après refus local (`KeywordAssociationModelTests`), relecture qui garde l’ajout et retire le seulement lu (`KeywordAssociationCatalogTests`). **Manque** : test modèle « deux bibliothèques, même libellé, pas de mélange » dédié à l’association inspecteur | ouverte |
| T019 | partiel | **Fait** : colonne 340 pt, largeur minimale, troncature long, zones 28 pt (`InspectorLayoutTests.testNarrowPanelKeepsControlsInsideAndFocusIsVisible`). **Manque** : ordre de focus Tab, Échap du sélecteur, frappe isolée dans la recherche | ouverte |
| T020 | partiel | Échap branché en production. **Manque** : retour du focus au « + » non mesuré | ouverte |
| T021–T023, T025–T028, T030–T032 | oui | Index, passes antérieures, accord, rapprochement, écriture, suivi | cochée |
| T029 | oui | `KeywordAssociationModelTests` + scénarios déjà dans `KeywordWriteActivationTests` | cochée |
| T024 | non | Mutation sur copie jetable non lancée | ouverte |

## Essais réellement non exécutés

- Parcours de `quickstart.md` dans une fenêtre réelle, VoiceOver, `Scripts/run-app.sh`.
- JPEG à paquet XMP étendu ou index MPF : la porte de structure est celle des notes, sans fixture de mots-clés.
- HEIC réels et famille « XMP sans marge » comme écriture réussie.
- Mutation T024.
- Retour du focus au « + » après Échap (T020).
- Contrôles graphiques ou matériels absents des suites hors écran (rendu des pastilles partielles, menus système d’écriture).

## Réserves de clôture (non levées)

- Validation manuelle et quickstart non réalisés.
- Formats refusés par octets nommés, pas par corpus réel (GIF, DNG, WebP, CR2).
- BigTIFF, JPEG XMP étendu dédié aux mots-clés, HEIC HDR et compatibilité digiKam non éprouvés.
- Tests de disposition et de clavier US1/US2/US5 incomplets (fichiers prévus non créés ou critères restants listés ci-dessus).
- Mutation T024 non lancée.