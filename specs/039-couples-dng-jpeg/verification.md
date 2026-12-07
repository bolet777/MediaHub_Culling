# Vérification : Couples DNG+JPEG

Date : 2026-12-07. Implémentation des tâches T001–T023. Aucun commit, aucun push, aucune installation dans `/Applications`. `Scripts/`, photos, catalogues et configurations personnels inchangés.

## Analyse SpecKit

Lecture de `checklists/regroupement.md` : 26 points, tous ouverts. Cette liste juge la qualité des exigences ; elle n’a pas été cochée. La demande a ensuite ordonné l’implémentation des 23 tâches.

| Constat | Suite |
|---|---|
| Transitions de sélection au regroupement, à la séparation et au filtre qui ne garde qu’un membre | précisées avant le code dans `spec.md` (clarification, FR-008, histoire 4 scénario 8), `data-model.md`, `contracts/publication.md` et T016 |
| `Photo.state` pour un DNG illisible | cité par T008 : l’état reste `unreadable` |
| Constitution (pas d’écriture DNG, pas de sidecar, pas de copie des valeurs) | respectée |
| Couverture FR-001–FR-017 et SC-001–SC-009 | portée par T001–T023 |

## Règles automatisées

Exécution du 2026-12-07, après les correctifs de disposition et de focus décrits plus bas :

| Commande | Résultat |
|---|---|
| `swift test` | **1 818 tests**, 58 ignorés, **0 échec** |
| `MediaHubCullingTests` | 804 tests, 12 ignorés, 0 échec |
| `CullingMediaTests` | 596 tests, 46 ignorés, 0 échec |
| `CullingCoreTests` | 418 tests, 0 échec |
| `swift build` | réussi |

Les fixtures sont des fichiers temporaires ou des JPEG synthétiques. `DiscoveryTests` conserve un `.dng` illisible. `CaptureMetadataTests` lit `DateTimeOriginal` sur un JPEG annoté ; le commentaire du test rappelle qu’un fichier d’octets nommé `.dng` ne prouve pas le décodage d’un DNG d’appareil.

Règles couvertes par ces suites : candidat non ambigu, dates sans fuseau inventé, information non comparable traitée à part, regroupement seulement après une découverte complète, cible figée sans doublon, écriture DNG refusée, bilan par membre, sidecars existants inchangés (`nom.xmp` reste au JPEG du couple, `nom.ext.xmp` inchangé, trois photos de même nom restent ambiguës).

La pastille de format DNG ajoutait une rangée au calcul de hauteur minimale de la fenêtre, parce qu’une largeur non proposée empilait chaque contrôle. `FlowLayout` mesure alors le plus grand élément seulement. À la largeur réelle de la fenêtre, les pastilles continuent de passer à la ligne. Les budgets mémoire, la virtualisation, les résultats périmés et les refus d’écriture déjà en place restent ceux des suites existantes, qui passent.

Deux tests de voile attendaient la colonne d’aperçu sans photo sélectionnée. Depuis la tranche 035 cette colonne n’existe qu’avec une sélection : ces tests sélectionnent maintenant une photo. Le test ⌘A du champ de recherche vise le champ éditable. Le menu compact de note ne présente plus le vrai panneau d’autorisation d’écriture.

## Migration

`CapturePairCatalogTests` reconstruit le schéma antérieur à `v19-dng-couple`, puis rouvre le catalogue.

Conservés : identifiants de `src_asset`, décisions, notes (`stars`), mots-clés, membres de collection, `sqlite_sequence` (un identifiant déjà supprimé n’est pas réattribué), dernière migration `v9-src-root-hidden`. `PRAGMA foreign_key_check` est vide. La suppression d’un membre met son lien à nul et laisse l’autre photo, sa décision et la ligne de couple. `separated` reste à 1 et les notes distinctes ne sont pas copiées.

## Consultation de vrais DNG

Recherche dans le dépôt, hors `.build` et `.git` : aucun fichier `.dng`.

L’essai en lecture seule sur une copie autorisée d’un DNG d’appareil n’a pas été fait. Les tests synthétiques ne le remplacent pas. Cette réserve ne bloque pas la tranche.

## Parcours de fenêtre

| Essai | Statut |
|---|---|
| [quickstart.md](quickstart.md) Préparer et Parcours (8 étapes), via `./Scripts/run-app.sh` | **non réalisé** |
| [quickstart.md](quickstart.md) Vrais DNG | **non réalisé** |
| VoiceOver au-delà des libellés prévus | **non réalisé** |
| Photothèque personnelle | **non utilisée** |

Les tests de fenêtre automatisés couvrent la publication, la consultation, la cible, le bilan d’écriture et le cycle de vie sur des dossiers temporaires. Ils ne sont pas le parcours quickstart.
