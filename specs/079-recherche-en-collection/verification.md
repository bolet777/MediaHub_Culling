# Vérification : 079 Enregistrer une recherche par contenu comme collection

**Date** : 2026-12-16. **Statut** : implémentée, tests automatisés verts, **validée à la main par l'auteur le 2026-12-16** (voir ci-dessous).

## Tests automatisés

- Caractérisation, écrite et verte **avant** tout changement de `Sources/` : `ContentSearchToCollectionCharacterizationTests` (CT-1, CT-2, CT-3, CT-4, CT-4b). Stables sur trois exécutions de suite.
- CT-4b a montré que l'hypothèse « la grille ne montre que des photos classées » est fausse quand rien n'est analysé : la grille garde alors toutes les photos non classées. D'où la garde FR-014, ajoutée à la spec et validée par l'auteur avant l'implémentation.
- Slice : `ContentSearchToCollectionTests` (10 tests : US1 à US4, garde, règle de disponibilité, nom proposé, photo non analysée), `ContentSearchToCollectionCoupleTests` (couple DNG + JPEG), `ContentSearchCollectionCatalogTests` (6 tests : création remplie en une transaction, photo introuvable, autre bibliothèque, nom pris, `source_query` et renommage, migration v23).
- Passe complète `./Scripts/test.sh full` : 2 439 réussis, 82 sautés, 0 échec (seconde exécution, 103 s).
- Première passe complète : 5 échecs, traités ainsi :
  - deux tests figeaient le nombre de migrations (22) : passés à 23, avec la mention de la slice 079 ;
  - plafond des littéraux : les deux nouveaux fichiers sont ajoutés à `localization-literal-ceiling.json` avec 0 littéral ;
  - `testV057_StatusActionsSwitchToCompactWhenActionsGrow` : le nouveau bouton élargit la rangée d'actions. La largeur de départ passe de 360 à 520 points, seule largeur essayée (440, 520, 600) qui garde le passage de l'affichage normal au compact ;
  - `NotesWriteActivationTests.testTheStatusLineDoesNotMoveDuringTheWrite` : échec sous la charge de la passe complète seulement. Le test passe 5 fois sur 5 seul et passe dans la seconde passe complète. Le code d'écriture des notes n'est pas touché. Instabilité probablement antérieure à la slice, **non prouvée**.

## Mutations (SC-002)

Toutes détectées par les tests de la slice, sources restaurées après chaque essai :

| Mutation | Échecs |
|---|---|
| « Tous » = toute la bibliothèque | 3 |
| « Tous » sans expansion des couples | 2 |
| Validation avec la sélection courante au lieu de la cible figée | 2 |
| Bandeau ignoré | 3 |
| Garde FR-014 retirée (`return true`) | 1 |

Limite : la bibliothèque de test compte moins de 200 photos. « Entrées éligibles » et « fenêtre affichée » s'y confondent : la coupe de la fenêtre est couverte par CT-1 (préfixe classé), pas par un enregistrement à plus de 200 photos.

## Validation manuelle (SC-005), par l'auteur, 2026-12-16

Bibliothèque réelle de plus de 80 000 images.

- Enregistrement de tous les résultats affichés : réussi.
- Enregistrement de la sélection : réussi.
- Collection toujours présente après relance de l'application : réussi.
- Lenteur de la sélection, des vignettes et de la recherche en version debug ; nettement plus rapide en version release. Non mesuré ; attribué au build debug, pas à la slice.
- Bandeau « rien ne ressort » **non observé** : « girafe rose » et « zxqv » renvoient des images. La recherche classe toujours toute la bibliothèque ; le bandeau n'apparaît que si le meilleur score passe sous le seuil (0,085), ce qui n'est pas arrivé. Le blocage tant que le bandeau masque les résultats n'est donc couvert que par les tests automatisés. Le réglage du seuil relève de la politique existante, hors de cette slice.
- L'inspecteur qui s'affiche avec une sélection malgré « Ne pas cacher l'inspecteur » décoché est le comportement voulu par le commit `7085d5b`, hors de cette slice.

## Non vérifié

- Rendu de la feuille (boutons radio maison), VoiceOver.
- Le menu contextuel de la grille n'a pas changé (il ne propose que « Photos similaires ») ; aucun test dédié (T-Emplacement).
- Enregistrement au-delà de 200 résultats affichés (« 200 de plus »).

## Test instable corrigé (2026-12-16)

`ContentSearchToCollectionTests.testWeakBannerBlocksOnlyWhileItHidesTheResults` échouait de temps en temps (vu pendant la passe `integration` de la slice 080).

- **Cause** : ce n'était pas la charge. Les vecteurs d'image de test (`DeterministicSemanticImageEncoder`) dépendent de la date de modification des fichiers de fixture, réécrits à chaque lancement. Les scores changent donc d'un lancement à l'autre, et le meilleur score dépasse parfois le seuil « faible » (0,085) : verdict « net », pas de bandeau. Diagnostic : l'état de la recherche au moment de l'échec montrait une couverture complète (8 photos analysées sur 8) et `matchStrength = clear`. Reproduit 4 fois sur 70, en lançant le test seul avec le processeur saturé.
- **Correction** (tests seulement, aucun fichier de `Sources/`) : `ContentSearchTestSupport.attachDeterministicContentSearch` accepte un `fixedScore` optionnel. Le vrai classement (ordre, couverture) est gardé, seuls les scores sont remplacés. Les recherches de `ContentSearchToCollectionTests` l'utilisent avec la moitié du seuil de production. Le verdict « faible » que ce fichier supposait déjà devient certain. Aucune pause ajoutée. Les autres appels de l'outil sont inchangés.
- **Vérification** : 60 lancements de suite avec le processeur saturé, 0 échec. Passe complète : **2 471 réussis, 83 sautés, 0 échec**, `PROFILE full: OK`.

## Encodeur de test déterministe (2026-12-16)

Suite de la correction ci-dessus, décidée par l'auteur : la cause est retirée à la source, pour tous les tests.

- **Changement** (tests seulement) : la graine de `DeterministicSemanticImageEncoder` (`Tests/Support/`) ne contient plus la date de modification du fichier. Elle reste faite du libellé, de l'espace de vecteurs, de l'identifiant de la photo, de la bibliothèque, du chemin et de la taille. Les vecteurs, donc les scores et le verdict « faible » ou « net », sont les mêmes à chaque lancement. Rien ne change dans `Sources/`.
- **Tests qui dépendaient d'un vecteur changé après réécriture au même chemin** : aucun. La seule comparaison de vecteurs différents (`SemanticIndexingTests.testPathChangeThenReindexServesVectorForNewBinding`) change de chemin et d'encodeur. Les tests d'invalidation (`SemanticInvalidationTests`) vérifient l'état périmé ou valide, pas la valeur du vecteur.
- **Score fixe de `ContentSearchToCollectionTests`** : gardé. Le test veut un verdict « faible » ; sans score fixe, le verdict serait stable mais dépendrait du hachage.
- **Vérification** : passe complète **2 471 réussis, 83 sautés, 0 échec**, `PROFILE full: OK` ; puis 10 passes `integration` de suite, chacune **2 219 réussis, 56 sautés, 0 échec**. Aucun test n'est devenu rouge de façon systématique. Limite : 10 passes détectent mal un défaut rare (environ une chance sur deux de manquer un défaut à 7 %) ; elles confirment surtout qu'aucun autre hasard fréquent ne reste.
