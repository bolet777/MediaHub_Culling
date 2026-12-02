# Analyse de cohérence : 005-manual-collections

Relecture **croisée de la spec, du plan, de la recherche, des contrats, du modèle de données, des
tâches et du quickstart**, faite le 2026-12-01 par l'agent, sur les documents et sur le code existant
(lu, non modifié). Aucun code de la slice n'existe. Ce n'est pas une validation de l'utilisateur.

## Couverture des exigences

| Exigence | Tâches | Tests / preuve |
|---|---|---|
| FR-001 section « COLLECTIONS », lignes, aide, accessibilité | T014, T019 | T010, T012 ; rendu : essai de l'utilisateur |
| FR-002 « + » : collection vide par la feuille, non affichée d'office | T013, T017 | T010 |
| FR-003 noms, unicité entre manuelles et intelligentes, message non modal | T006, T007, T017 | T005, T010 |
| FR-004 bloc « Collections » et menu d'ajout | T015, T016 | T002, T010, T012 ; rendu : essai de l'utilisateur |
| FR-005 une photo à la fois, pas de doublon | T007, T013 | T005, T010 |
| FR-006 créer et ajouter en une transaction | T007, T013 | T005, T010 |
| FR-007 plusieurs collections | T007 | T005, T020 |
| FR-008 une bibliothèque | T007, T013 | T005, T010 |
| FR-009 afficher exactement les membres présents | T007, T013, T018 | T010, T011 |
| FR-010 vue exclusive | T013, T019 | T004, T010 |
| FR-011 nombre exact, même ensemble que la grille | T007, T008 | T005, T011 |
| FR-012 persistance sans relecture | T007, T013 | T010 |
| FR-013 retrait sans effet sur fichier ni décision ; aucune touche | T021, T022 | T020 (octets) |
| FR-014 sélection après retrait | T021 | T020, T011 |
| FR-015 renommer, supprimer (cascade, confirmation) | T025 | T005, T024 (octets) |
| FR-016 aucune écriture hors catalogue ni dans `cull_decision` / `src_` | toutes | T005, T010, T024 (octets, empreinte du dossier) |
| FR-017 appartenance par identifiant, jamais par chemin | T007 | T005 (I4), T034 (mutation) |
| FR-018 introuvables conservés, signalés | T007, T029 | T005, T028 |
| FR-019 oublier | T007, T029 | T005, T028 |
| FR-020 réécrit en place reste membre ; limite déclarée | T007 | T005, T028 ; déclaration : T036 |
| FR-021 dossier inaccessible : aucun introuvable | T007 | T005, T028 |
| FR-022 échec du catalogue non modal, rien à moitié | T013, T021, T025 | T010, T020, T024 |
| FR-023 clavier et VoiceOver | T015, T019, T022, T029 | T002, T010, T011 ; VoiceOver non testable hors écran |
| FR-024 disposition inchangée | T014, T015, T029 | T012, T031 |
| FR-025 une seule table | T007 | T005, `RelaunchTests` |
| SC-001 4 gestes puis 3 | T013 à T016, T019 | T010 ; gestes comptés à l'essai (T037) |
| SC-002 pas de doublon | T007 | T005 |
| SC-003 relancement, 0 relecture | T007, T013 | T010 |
| SC-004 octets identiques | T007, T021, T025 | T005, T020, T024, T028 |
| SC-005 grille = nombre de la ligne = nombre de la barre | T007, T013 | T011 |
| SC-006 supprimé / recréé / renommé / réécrit | T007 | T005, T028 |
| SC-007 séparation des bibliothèques | T007, T013 | T005, T010 |
| SC-008 une seule table, migrations intactes | T007, T009 | T005, T009 (`git diff`) |
| SC-009 disposition | T014, T015, T029 | T012, T031 |
| SC-010 moins de 10 gestes, une commande | T030 | essai du script (T030), T037 |

Aucune exigence sans tâche. Aucune tâche de code sans exigence ou risque : T001, T009, T019 (arrêt),
T023, T026, T032 sont des points d'arrêt ; T002 à T004 lèvent des hypothèses ; T033 à T038 sont la clôture.

## Constitution

| Principe | Verdict |
|---|---|
| I | Passe : ranger et retrouver à la main ; aucune IA. |
| II | Passe : aucune dépendance ni intégration. |
| III | Passe : liste d'identifiants dans le catalogue, aucune copie, aucune écriture de fichier, aucune suppression de photo (tests d'empreinte et d'octets). |
| IV | Passe : table `cull_`, séparée des `src_` ; une seule table ; pas de `position` ; `rel_path` copié justifié (plan, « Complexity Tracking »). |
| V | Passe : rien d'externe ; observations hors du thread principal ; aucun nombre n'attend une lecture de fichier. |
| VI | Passe : tests temporaires ; checklist manuelle courte distinguée des tests ; contrôle par mutation prévu (T034). |

Règle de commit : T038, après validation de l'utilisateur ; pas de push.

## Identité : verdict

L'identité actuelle (chemin ; `src_asset.id` jamais réutilisé après suppression ; `removePhotos` seulement après une
découverte complète) suffit à un comportement **sûr** (`research.md`, section 2) : l'appartenance suit le
modèle de `cull_decision`. **Aucune refonte n'est nécessaire**, **aucun blocage** n'est à signaler. Ce
qui n'est **pas** résolu, et ne l'est pas présenté : déplacements et renommages (I5), fichier recréé
au même chemin après une découverte (I4 : nouvelle photo hors collection, ancien membre
introuvable), fichier remplacé par une autre photo sans découverte entre les deux (I7, I8 : reste
membre). Ces trois limites sont déclarées dans les contrats, testées comme des **faits** (non comme des
fonctions) et seront reprises dans `verification.md` (T036). Elles se résoudront avec le chantier
« Identité durable » de `specs/README.md`, avec la même limite pour les décisions.

## Écarts et ambiguïtés relevés

| # | Constat | Traitement |
|---|---|---|
| 1 | `clearKeywordFilter()` fait `activeCollectionID = nil` puis **rend la main** sans recalculer quand `keywordFilter == nil` : avec une collection manuelle active (aucun filtre), « Quitter la collection » ne rendrait pas la bibliothèque. | Piège consigné (`research.md`, section 5, plan) ; test de caractérisation T004 ; refactor `leaveActiveScope()` (T013) ; test T010 « quitter une manuelle ». |
| 2 | `activeCollection` (004) cherche dans `collections` (intelligentes) : une collection manuelle active serait introuvable (barre vide). | Recherche par identifiant dans les deux listes (plan, « Modèle ») ; la barre dérive du type ; testé en T010 et T011. |
| 3 | Une ligne `manual` relue par `collection(from:)` a la règle `.unrecognized` (pas de `rule_json`). Si une lecture oubliait le filtre `kind`, elle apparaîtrait comme « Règle non reconnue » dans les collections intelligentes. | `fetchCollections` filtre déjà `smart` ; test V9 (T005) ; `kind`, jamais la règle, distingue (`data-model.md`). |
| 4 | Deux règles de sélection voisines : « vidée » (003, photo qui sort sans geste) et « voisine » (retrait voulu). | Distinguées par le contrat, section 5 de `collections-manuelles.md`, et testées toutes deux (T020). Décision renversable à la revue. |
| 5 | `renameCollection` et `deleteCollection` (004) ne filtrent pas le type : elles servent déjà aux manuelles. | Pas de modification ; test T005 qui fige ce comportement ; cascade vérifiée (T003). |
| 6 | La section de la barre latérale de la 004 affiche un nombre **provisoire** pendant une lecture ; celui des manuelles est **exact** (il ne dépend d'aucune lecture). | Deux logiques de libellé distinctes (`ManualCollectionText`) ; testé en T010. |
| 7 | Le script de la 004 dit « ne supprime jamais rien » ; `--vanish` supprime et renomme trois fixtures nommées. | Écart documenté dans le plan et à écrire dans l'en-tête du script (T030) ; garde-fous identiques à `--refresh` ; `--vanish` n'existe pas encore. |
| 8 | Un `Menu` SwiftUI dans le panneau de droite pourrait voler le clavier de la grille ou changer la taille minimale (comportement non vérifié). | T002 avant l'interface ; alternative documentée (feuille de choix). |
| 9 | L'étude (`docs/02-architecture.md`) prévoit `position`, des collections sur plusieurs bibliothèques et des membres qui survivent à un déplacement. | Trois écarts assumés et listés (`research.md`, section 10) ; rien n'est présenté comme résolu. |
| 10 | La feuille de la 004 propose le dernier composant du mot-clé comme nom ; elle ne propose rien pour une manuelle. | Mode distinct de la feuille (T017) ; testé en T010. |
| 11 | Le bouton « + » et le menu d'ajout créent la collection **sans** l'afficher : un utilisateur peut croire qu'il ne s'est rien passé. | La ligne apparaît avec son nombre ; le bloc de la photo montre la collection ; point à confirmer à l'essai (T037). |
| 12 | Une photo d'un dossier inaccessible peut être ajoutée et retirée (catalogue seul) : cohérent avec les décisions (slice 002). | Noté dans la spec ; testé (T028). |
| 13 | SC-010 (« moins de 10 gestes ») compte les 9 gestes du quickstart, dont 3 facultatifs. | Gestes essentiels : 7 ; facultatifs : 2 ; le geste 9 dépend de `--vanish`. |

## Décisions prises à la place de l'utilisateur (non bloquantes, renversables à la revue)

1. Une photo à la fois ; ni sélection multiple ni glisser-déposer (la grille n'a pas de sélection multiple).
2. Porte d'ajout : bloc « Collections » du panneau de droite ; pas de menu contextuel de la grille, pas de raccourci clavier.
3. Retrait de la photo courante d'une collection affichée : la sélection passe à la **voisine** (suivante, sinon précédente, sinon aucune) ; une sortie sans geste vide la sélection (règle de la 003).
4. Membres introuvables : **conservés, signalés, oubliables à la main** ; jamais supprimés d'office.
5. Appartenance par identifiant interne sans clé étrangère (comme `cull_decision`) ; `rel_path` copié pour nommer un introuvable ; pas de `position`.
6. Noms uniques par bibliothèque entre manuelles **et** intelligentes ; mêmes règles et même feuille que la 004.
7. Une collection créée n'est pas affichée d'office.
8. Retrait sans confirmation (réversible) ; suppression d'une collection et oubli d'introuvables avec confirmation.
9. Une seule variable `activeCollectionID` pour les deux types ; portée de grille `memberPhotoIDs`.
10. Option `--vanish` du script de démonstration pour essayer la story 4.
11. Pas de rapprochement des déplacements et renommages ; aucune refonte d'identité.

## Blocages

**Aucun.** Aucune décision n'est requise de l'utilisateur avant le premier code ; sa revue des onze choix
ci-dessus peut les renverser. Si une revue du code révélait qu'une identité plus forte est
indispensable à un comportement sûr, ce serait à signaler **avant** toute implémentation : rien ne l'indique.

## Ce qui reste à faire avant le premier code

- La revue de l'utilisateur de ces documents.
- Puis T001 à T004 (base, `Menu`, cascade et observation, piège de la portée).
