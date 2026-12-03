# Plan — 019 lecture des étoiles et filtre

Date : 2026-12-03. Lecture et filtre clos sur les tests automatisés. Les cinq contrôles manuels ne sont pas faits. Écriture non exécutée. La constitution et la sandbox restent inchangées.

## Résumé

La slice livrée lit `xmp:Rating`, contrôle Microsoft et ACDSee, calcule la note affichée à partir de l'intention Culling, et filtre « Sans note », « Au moins n étoiles » et « À vérifier ». Une absence ancienne de `cull_rating` n'est pas un effacement. « Reprendre la note du fichier » retire l'intention sans écrire. L'écriture reste hors de cette livraison.

## Contexte technique

Application macOS sandboxée, SwiftUI et AppKit, catalogue GRDB privé. Lecture ImageIO déjà utilisée pour les mots-clés. Note Culling dans `cull_rating` depuis la slice 018. Vues exclusives via `ViewScope`. Indicateurs invalidés par la taille et la date. Entitlements : lecture seule des dossiers choisis.

## Constitution

| Principe | Lecture et filtre | Écriture préparée |
|---|---|---|
| I Slices étroites | une vue et une règle de note | hors de cette livraison |
| II Spécification avant code | ce dossier | ce dossier, phase bloquée |
| III Originaux intacts | aucune écriture | amendement proposé dans `research.md`, non appliqué |
| IV Données non confondues | intention, externe, décision, indicateur | succès seulement après relecture |
| V Lecture seule externe | respecté | sidecar seulement sur geste futur, phrase proposée au principe V |
| VI Essais temporaires | fichiers synthétiques | copies temporaires, après accord, jamais le dossier recopié |

La constitution et `Config/MediaHubCulling.entitlements` ne sont pas modifiés.

## Structure

Livraison de lecture, après accord sur les cinq décisions de `research.md` :

- `Sources/CullingMedia/` : extraction de `xmp:Rating` et des deux contrôles, à côté du lecteur de métadonnées, sans écrire.
- `Sources/CullingCore/` : table d'effacement, enregistrée après les migrations existantes. Ne pas prétendre que l'identifiant lexicographiquement « dernier » change : `v10-cull-rating` est déjà après `v9` dans le code et `v9` reste le dernier au tri alphabétique.
- `Sources/MediaHubCulling/` : un cas de `ViewScope`, une section et une barre sur le modèle du filtre par mot-clé.
- Le rapprochement existant apprend l'effacement comme donnée de la personne. Il ne apprend pas à écrire un fichier.

Phase d'écriture, non planifiée pour exécution :

- pas d'entitlement dans cette intervention ;
- pas de promesse JPEG tant qu'une copie temporaire réelle n'a pas gardé ses autres métadonnées ;
- PNG, HEIC et DNG : pas d'écriture intégrée sur la foi de l'essai synthétique ;
- sidecar `nom.ext.xmp` seulement si le geste existe et si un sidecar déjà présent peut être amendé sans perdre le reste, sinon refus ;
- sauvegarde par copie temporaire, refus si la taille, la date ou la note ont changé depuis l'affichage, relecture avant de parler de succès, conservation des pixels, des autres champs, des noms, des mots-clés et des images auxiliaires ;
- aucun accès en écriture au catalogue digiKam.

## Découpage

1. **Inspection** — faite, consignée dans `research.md`.
2. **Lecture et filtre** — tâches T001 à T024. C'est l'implémentation future de la 019.
3. **Écriture** — tâches W01 à W08, hors implémentation. Elles attendent un accord séparé, l'amendement, et le changement de sandbox.

## Complexité

L'effacement explicite ajoute une table. Sans elle, une étoile de fichier reviendrait dès que la ligne `cull_rating` disparaît. C'est le risque que la demande interdit.

Le filtre ne combine pas les vues. Ajouter une intersection demanderait un autre modèle que `ViewScope`.

## Commande

`./Scripts/run-app.sh` reste la seule commande d'ouverture. Les essais automatisés futurs utilisent le filtre de test déjà en place, sur des catalogues temporaires.
