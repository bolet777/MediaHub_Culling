# Vérification : notation par étoiles

**Date** : 2026-12-03. **Statut** : **close le 2026-12-03**. Les tests automatisés sont au § 3. La validation manuelle est au § 4, distincte de ces tests. Aucun push. Aucune bibliothèque réelle. Aucune image, aucun sidecar et aucun droit de sandbox modifié. La commande d'ouverture reste `./Scripts/run-app.sh`.

## 1. Ce qui est livré

Une photo reçoit une note de 1 à 5, ou « Sans note » (aucune ligne). La rangée est sous les trois boutons de décision et au-dessus de « Sans décision ». Les raccourcis sont les caractères produits `1` à `5` et `0`, sous la garde déjà utilisée pour P, R, X et U. Maj est permise, afin qu'un clavier français puisse produire un chiffre. Une note ne fait pas avancer. La vue agrandie note la photo affichée. La comparaison note le volet actif. Un groupe montre le mélange, s'aligne en une transaction, et s'annule une fois. Une modification de note ou de décision ensuite retire cette annulation sans rien réécrire.

La note est protégée comme une décision lors d'un rapprochement :

- un renommage ou un déplacement déjà reconnu garde le même identifiant, donc la même ligne ;
- deux notes différentes se choisissent avant un rattachement manuel, sans écrasement silencieux ;
- Défaire restitue la note mise de côté ;
- Défaire refuse si une modification ultérieure rendrait cette restitution conflictuelle.

Pas de filtre, pas d'étoiles sous les vignettes, pas de lecture ni d'écriture de `xmp:Rating`. Pas de `lib_id` ni de `rel_path` sur la note. La version des preuves de rapprochement reste 1.

## 2. Démonstration

`Scripts/demo-library.sh --stars` prépare `/tmp/culling-demo-stars` : `note-01.jpg` … `note-06.jpg`. `note-06.jpg` porte une étoile dans le fichier. Aucune note n'est préécrite dans un catalogue. Le script ne contient pas `rm -rf`.

## 3. Tests automatisés

Filtres ciblés pendant le développement, puis une passe complète.

**Passe complète** (`swift test`, 2026-12-03) : **1 361 tests** (`MediaHubCullingTests` 584, dont 8 ignorés ; `CullingMediaTests` 452, dont 34 ignorés ; `CullingCoreTests` 325, dont 0 ignoré), **42 ignorés par conception**, **0 échec**.

`swift build`, ensuite, réussit. L'application n'a pas été lancée à la place des tests.

### Mutations

Deux mutations, chacune sur une copie sous `/tmp`, jamais sur le checkout. Somme SHA-256 de `Sources`, `Tests`, `Scripts`, `specs` et `Package.swift`, relevée avant et après les mutations, avant d'écrire ce fichier : `6578d97bb72c9adb5ab1b20aff8592e99808cc024f95ca1d2ff91242987fa354` (445 fichiers), identique. Les copies ont été supprimées. Ce fichier, et les cases de `tasks.md`, sont postérieurs à cette somme.

| Code | Modification sur la copie | Test | Résultat |
|---|---|---|---|
| N01 | une écriture de groupe par photo, sans transaction commune | `testAGroupIsOneTransactionAndAFailureWritesNothing` | **échec détecté** : les deux premières photos passent à 5, les autres restent à 1 |
| N02 | `setRating` réécrit aussi `cull_decision.flag` | `testARatingDoesNotTouchADecisionAndADecisionDoesNotTouchARating` | **échec détecté** : `reject` devient `keep` |

## 4. Validation manuelle

**Donnée par l'utilisateur le 2026-12-03.** Elle est distincte des tests du § 3. Les cinq contrôles de [quickstart.md](quickstart.md) passent :

1. Une photo : troisième étoile, `5`, `0`, `4` sans avance, puis `P`.
2. Fichier intact : `note-06.jpg` s'ouvre « Sans note », les notes posées sont encore là après relance, les six fichiers aussi.
3. Vue agrandie et comparaison : la note suit la photo affichée ou le volet actif, sans avance.
4. Groupe mixte, alignement, Annuler, puis une note seule qui laisse cette photo à 5.
5. Chiffres saisis dans la recherche, puis notation au clavier. Sur un clavier français, la rangée du haut sans Maj ne note pas.

Aucun autre scénario n'est ajouté. La variante ambiguë d'annulation après modification ultérieure n'a pas été validée manuellement. Le rapprochement des notes n'est pas un de ces cinq contrôles : il est couvert par `RatingRelocationTests`.

## 5. Checklist

`checklists/requirements.md` : 16 critères, 16 cochés, 0 non coché. **PASS**. Le fichier n'a pas été modifié. Pas de `.specify/extensions.yml` : aucun hook après implémentation.
