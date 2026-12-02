# Contrat : appartenance, identité et disparitions

Comportement **observable** des appartenances (membres) face à l'identité actuelle des photos
(chemin ; identifiant interne jamais réattribué). Les décisions de conception sont dans `research.md`,
section 2 ; la table est dans `data-model.md`. Ce contrat sert de spécification aux tests de catalogue.

## 1. Principes

1. Une appartenance désigne une photo par `src_asset.id`, **jamais par son chemin**.
2. Un identifiant supprimé n'est **jamais réutilisé** pour une nouvelle photo (`AUTOINCREMENT`, prouvé par
   test). Une appartenance dont la photo n'existe plus ne s'attache donc à **aucune photo créée plus
   tard**. Cela ne couvre pas un fichier **remplacé sur place** (même chemin, sans découverte entre les
   deux) : il garde sa ligne, donc son identifiant et ses appartenances (I2, I7, I8, limite déclarée). Aucun
   rapprochement automatique n'est fait.
3. Rien n'est supprimé automatiquement : un membre dont la photo a disparu est **conservé, signalé,
   oubliable** par l'utilisateur.
4. L'application **ne résout pas** les déplacements et les renommages et **ne le prétend pas**.
5. Les appartenances ne sont écrites que par les commandes de l'utilisateur (ajouter, retirer, créer,
   supprimer une collection, oublier) ; **jamais** par une découverte, une lecture ou une actualisation.

## 2. Table des cas d'identité

| # | Événement sur le disque | Après la découverte complète suivante | Appartenance | Signalement |
|---|---|---|---|---|
| I1 | Photo inchangée | même `asset_id` | membre, comptée, affichée | aucun |
| I2 | Photo **réécrite en place** (même chemin, taille ou date différentes) | même `asset_id` (`upsertPhotos`) | **reste membre** | aucun ; limite déclarée (I7) |
| I3 | Photo **supprimée** | ligne `src_asset` supprimée (`removePhotos`) | membre **introuvable**, non compté, non affiché, conservé | marqueur, message avec l'ancien chemin |
| I4 | Photo supprimée, **puis fichier recréé au même chemin**, avec une découverte complète entre les deux | **nouvel** `asset_id` | le nouveau fichier n'est **dans aucune collection** ; l'ancien membre reste introuvable | idem I3 |
| I5 | Photo **renommée ou déplacée** (dans la bibliothèque) | ancienne ligne supprimée **et** nouvelle ligne créée | ancien membre introuvable ; nouvelle photo **hors collection** | message : aucun rapprochement ; ajouter le nouveau fichier à la main |
| I6 | **Dossier** de la bibliothèque introuvable ou inaccessible | photos `unavailable`, lignes **conservées** | membres conservés, comptés, affichés indisponibles ; **aucun introuvable** | photos indisponibles (slice 001) |
| I7 | Fichier **remplacé par une autre photo** au même chemin, sans découverte entre les deux | même ligne mise à jour (même `asset_id`) | **reste membre** : l'application ne peut pas le distinguer d'une réécriture | **limite d'identité déclarée** (comme les décisions) |
| I8 | Fichier supprimé puis recréé **sans** découverte entre les deux | même ligne | reste membre (indiscernable de I2) | idem I7 |
| I9 | **Découverte interrompue** ou incomplète | `removePhotos` non appelée (garde de la slice 001) | aucun membre ne devient introuvable | — |
| I10 | Photo supprimée **pendant** que la collection est affichée | la grille se met à jour par l'observation | photo quitte la grille ; sélection et aperçu vidés si c'était la sélection, sans autre choix | marqueur, message |

Rien dans cette table n'est une résolution d'identité : I4, I5, I7 et I8 sont des **limites** déclarées
dans `verification.md` à la clôture.

## 3. Membres enregistrés et photos disponibles

- Les **membres enregistrés** d'une collection : lignes de `cull_member`.
- Les **membres présents** : ceux dont `asset_id` existe dans `src_asset` de la bibliothèque. Ce sont
  eux que la grille montre et que le nombre compte (`membres présents == photos affichées`).
- Les **membres introuvables** : `enregistrés − présents`. Le nombre et la liste des anciens chemins
  (`rel_path` copié) sont lus ensemble avec le nombre de la collection, dans **une** observation.
- Une photo **présente mais indisponible** (dossier introuvable, I6) est un membre **présent** : comptée,
  affichée indisponible.

## 4. Signalement des introuvables

- **Ligne de la barre latérale** : marqueur à côté du nombre (voir `collections-manuelles.md`, section 1).
- **Collection affichée** : une ligne de message sous la barre, tant que n > 0 :
  - une photo : « 1 photo de cette collection n'est plus dans la bibliothèque (supprimée, déplacée ou
    renommée). Ancien chemin : Lieux/IMG_0042.jpg. L'application ne rapproche pas les fichiers déplacés
    ou renommés : ajoutez le nouveau fichier à la main. » ;
  - plusieurs : « 3 photos … Ancien chemin du premier : … et 2 autres. … » ;
  - bouton « Oublier » (libellé d'accessibilité « Oublier les photos introuvables de la collection »).
- Texte tronqué sur une ligne ou deux **sans** `.fixedSize(horizontal: false, vertical: true)` ; ne change
  ni la taille minimale ni les colonnes.
- **Oublier** : confirmation « Oublier 3 photos introuvables ? », message « Seules ces appartenances
  sont supprimées. Aucune photo présente, aucune décision, aucun fichier n'est touché. », boutons
  « Oublier » (destructif) et « Annuler ». Confirmé : seules les appartenances introuvables de **cette**
  collection disparaissent ; le message et le marqueur s'en vont ; annuler ne change rien.
- Un membre introuvable est **durable** : relancer l'application ne le fait pas disparaître et ne relit
  aucun fichier.

## 5. Sémantique de l'API du catalogue (testée, sans interface)

| Opération | Effet | Erreurs |
|---|---|---|
| `createManualCollection(libraryID:name:addingPhotoID:)` | crée la collection `manual` ; si `addingPhotoID` est donné, ajoute la photo **dans la même transaction** (tout ou rien) | nom invalide ou pris ; photo introuvable ou d'une autre bibliothèque (rien n'est créé) |
| `addPhoto(_:toCollection:)` | `INSERT OR IGNORE` ; renvoie `added` ou `alreadyMember` ; copie `rel_path` et `added_at` à l'ajout, jamais modifiés ensuite | collection introuvable ; collection intelligente ; photo introuvable ; autre bibliothèque |
| `removePhoto(_:fromCollection:)` | supprime l'appartenance ; renvoie `removed` ou `notAMember` ; **aucune** autre écriture | collection introuvable |
| `forgetMissingMembers(inCollection:)` | supprime les membres introuvables **de cette collection** ; renvoie le nombre | collection introuvable |
| `deleteCollection(id:)` (004) | supprime la collection ; la cascade supprime **ses** appartenances | introuvable |
| `renameCollection(id:to:)` (004) | ne change que le nom | nom invalide ou pris ; introuvable |
| `photoIDs(inCollection:)` | ids présents, ordre de la bibliothèque | collection introuvable |
| `missingMembers(inCollection:)` | `rel_path` copiés des introuvables, triés | — |
| `manualCollectionSummaries(inLibrary:)` | collections `manual`, nombre présent, nombre introuvable | — |
| `observeManualCollections(inLibrary:onChange:)` | liste, nombres, introuvables en **une** observation, `removeDuplicates` | — |
| `observeMemberPhotoIDs(inCollection:onChange:)` | ids présents de la collection affichée | — |
| `observeCollectionIDs(containingPhoto:inLibrary:onChange:)` | collections `manual` qui contiennent la photo | — |

Garanties communes : une transaction par opération ; **aucune** écriture dans `cull_decision`, `src_*`
ni une autre collection ; `INSERT OR IGNORE` ne provoque ni erreur ni mise à jour de la date ; l'ordre
des photos est celui de la bibliothèque (`rel_path`, casse ignorée), le même que la grille.
