# Research: Collections intelligentes par mot-clé

Décisions prises pour que la slice avance sans question bloquante. Chacune peut
être renversée à la revue des documents. Les points marqués **à vérifier** se
tranchent par un essai au tout début du code (tâches T002 et T003).

## 1. Une slice ou deux ?

**Décision** : deux slices successives. **004** (celle-ci) : collections
**intelligentes** par mot-clé, avec « Architecture ». **005** (à écrire) :
collections **manuelles** (créer, renommer, ajouter, retirer des photos).

**Raisons** :
- La collection intelligente donne **tout de suite** l'objectif nommé
  (« Architecture » en un clic) en réutilisant le filtre de la slice 003 ; elle ne
  stocke **aucune photo**, donc aucun problème d'identité.
- Les collections manuelles ajoutent ce que les intelligentes n'ont pas :
  une table d'appartenance (`cull_member`), des gestes d'ajout et de retrait
  (menu contextuel, éventuellement sélection multiple, que la grille n'a pas),
  l'affichage d'une collection avec retrait, et surtout la question de **l'identité** :
  l'identité d'une photo reste son chemin (slices 001 à 003), donc un membre dont la photo
  disparaît puis revient est perdu. Cette question mérite sa propre slice.
- Ce que 004 pose et 005 réutilise : la table `cull_collection` (avec `kind`), la section
  de barre latérale, le renommage, la suppression, la persistance, la règle d'unicité des noms.
- Le coût d'attendre est faible : 004 est utile seule.

**Alternatives** : une seule slice (≈ deux fois la taille de la 003, deux risques
indépendants dans la même validation manuelle) ; manuelles d'abord (ne livre pas
« Architecture », demande des gestes nouveaux avant tout résultat).

**Conséquence sur l'ordre** (`specs/README.md`) : 4 collections intelligentes, 5 collections
manuelles, 6 personnes, 7 intégrations et Facet.

## 2. Où vit la donnée : `cull_` ou `src_` ?

**Décision** : table `cull_collection`, famille `cull_` (propre à Culling, saisie
par l'utilisateur, jamais écrite par une lecture, un import ou une analyse ;
`docs/02-architecture.md`, section 6). Elle n'est **pas** recalculable : c'est un
choix de l'utilisateur, à ne jamais effacer avec l'index des mots-clés.
Une seule table (constitution IV : seulement ce que la slice utilise). Pas de
`cull_member` : une collection intelligente ne contient aucune photo.

## 3. Forme de la règle

**Décision** : la règle est enregistrée sous la forme de l'architecture
(`docs/02-architecture.md`, « Collections et règles »), réduite à son cas unique :

```json
{"match":"all","rules":[{"descendants":true,"field":"file.tag","op":"is","value":["Lieux","Architecture"]}],"version":1}
```

L'application n'évalue **que** cette forme : une seule règle, `file.tag`, `is`,
`descendants: true`, valeur = composants du chemin. Tout le reste (autre version,
autre champ, plusieurs règles) donne « Règle non reconnue » : conservée, signalée,
jamais évaluée (`docs/03-plan.md`, section 4 : « règle de version inconnue : refus propre,
collection conservée »). Aucun constructeur n'est écrit : la seule porte de création est le filtre.

On enregistre les **composants** (l'orthographe affichée), pas la clé normalisée : la
clé se recalcule par `KeywordNormalization.key(of:)`, donc un changement futur de
normalisation ne casse pas les collections. La règle porte sur l'origine nommée
`file.tag` : jamais une photo que seule l'IA aurait étiquetée (architecture, section 6).

**Alternatives** : enregistrer la clé (casse si la normalisation change) ; un objet
plat sans arbre (obligerait à migrer au premier ajout de règle).

## 4. Portée par bibliothèque, sans clé étrangère

**Décision** : colonne `library_id` (= `src_root.id`), **sans** clé étrangère, comme
`cull_decision.asset_id` (slice 002). Une bibliothèque ne peut pas être retirée aujourd'hui ;
le sort des collections à ce retrait (supprimées, orphelines) sera décidé avec cette
fonction, et jamais par une cascade silencieuse. L'architecture prévoit une portée plus large
(`scope`) : les collections entre bibliothèques sont hors périmètre ; élargir plus tard
est une migration de cette table.

## 5. Le compteur et le contenu : une seule source de vérité

**Décision** : le contenu d'une collection est le résultat de la requête du filtre
(`fetchPhotoIDs(libraryId:pathKey:)`) ; son nombre est le `COUNT` de **cette même
requête**, pas une seconde implémentation. Les nombres de la barre latérale viennent d'une
observation (`ValueObservation`) du catalogue, publiée seulement quand elle change
(`removeDuplicates`), comme les autres observations de la slice 003.

**Risque** : l'écriture de chaque photo pendant la lecture invalide l'observation, qui
refait un `COUNT` indexé par collection. C'est peu pour quelques collections ; **non mesuré**
sur une grande bibliothèque. Garde-fou : une seule observation pour toute la section
(pas une par ligne). Si une mesure future le justifie, regrouper les publications.
Pendant la découverte ou la lecture, les nombres sont signalés provisoires (comme
« résultat partiel » du filtre).

**Résultat (T003, vérifié par un test automatisé)** : `testTheObservationPublishesOnlyWhenTheListOrACountChangesEvenWhileTheReaderWritesPhotos`
(`CollectionCatalogTests`) : la liste et les nombres ne sont republiés que si la liste ou un
nombre change, y compris pendant que l'indexeur de la slice 003 écrit des photos (les
écritures qui ne changent aucun nombre ne republient rien). Limite : une seule observation par
bibliothèque affichée ; GRDB n'y voit pas les écritures d'une **autre connexion** SQLite (les tests
qui écrivent en direct dans le fichier relancent donc l'observation par
`select(libraryID:restart:)`). Aucune mesure sur une grande bibliothèque.

## 6. Barre latérale

**Décision** : section « COLLECTIONS INTELLIGENTES » **sous** la liste des bibliothèques,
pour la bibliothèque affichée seulement (une collection appartient à une bibliothèque).
Une section de plus, sur le modèle de `docs/02-architecture.md`, « Barre latérale de
référence », où les collections manuelles auront leur section « COLLECTIONS » (slice 005).
Chaque ligne : nom, règle en clair, nombre.

**Contrainte de disposition** : aucun `.fixedSize(horizontal: false, vertical: true)` sur
un texte de largeur flexible (régression de la slice 003). Les noms et règles longs sont
tronqués sur une ligne (`lineLimit(1)`, `truncationMode(.tail)`) et complets dans le libellé
d'accessibilité et l'infobulle. Test de disposition obligatoire.

## 7. Comment on crée : seule porte, le filtre

**Décision** : bouton « Enregistrer comme collection… » dans la barre de filtre, offert quand
un filtre est actif et que la vue n'est pas déjà une collection. C'est le geste de
l'architecture (« Depuis un mot-clé, une action crée la collection intelligente
correspondante »). Une **feuille** (`.sheet`) demande le nom, pré-rempli.

**À vérifier (T002)** : une `alert` SwiftUI avec champ de texte n'est pas fiable sur macOS 14 ;
la feuille est retenue. Vérifier au premier code que le clavier de la grille n'est pas
volé par la feuille (garde de la slice 002 pour les feuilles) et qu'elle ne change pas la taille
minimale de la fenêtre.

**Résultat (T002, vérifié hors écran, aucune touche système)** : retenu tel quel, `.sheet` et
`.confirmationDialog` attachés à la `NavigationSplitView` (`CollectionDialogs`). Constaté par
`CollectionLayoutTests` sur la vraie `LibraryWindow` dans une fenêtre hors écran : la feuille est
attachée à la fenêtre, son champ reçoit le focus, la saisie y arrive sans déclencher de raccourci
de tri, le clavier de la grille n'est pas volé (`requestGridFocus` est suspendu tant que la feuille
ou la confirmation est ouverte, puis rendu à l'annulation), la taille minimale (640) et les trois
colonnes ne changent pas à l'ouverture. **Non constaté** : le rendu réel de la feuille, du menu
contextuel (vrai clic droit) et de la confirmation : à voir dans l'essai de `quickstart.md`.

**Alternatives** : action dans la liste des mots-clés (deuxième porte, plus de surface) ;
commande de menu (non découvrable) ; création automatique au choix d'un mot-clé (crée des
collections non voulues).

## 8. Collection et filtre : un seul état, deux étiquettes

**Décision** : choisir une collection **applique le filtre de sa règle** (même code, même
observation, mêmes limites) et mémorise `activeCollectionID` pour l'étiquette de la barre
(« Collection : … ») et la sélection de la barre latérale. Toute autre façon de changer ou de retirer le
filtre efface `activeCollectionID`. Une collection n'est **jamais** modifiée par un
changement de filtre. Cliquer la bibliothèque déjà affichée est aujourd'hui sans effet
(`select(libraryID:)` rend la main si la bibliothèque est déjà sélectionnée) : un chemin
dédié « quitter la collection » est nécessaire.

## 9. Noms

**Décision** : 1 à 80 caractères après retrait des espaces de bord, forme NFC, clé d'unicité
= NFC en minuscules (accents conservés), unique par bibliothèque (index unique en base,
donc vrai même en cas de course). Renommer en changeant seulement la casse de son propre nom
est permis. Le nom proposé est le dernier composant du chemin ; s'il est pris, la feuille
s'ouvre avec ce nom et refuse à la confirmation (pas de suffixe automatique caché).

## 10. Supprimer : confirmation, pas d'annulation

**Décision** : confirmation (`confirmationDialog`) qui dit ce qui n'est pas touché ; pas
d'annulation après coup (une collection intelligente se recrée en quelques gestes). Pour les
collections manuelles (005), où des choix de l'utilisateur sont en jeu, la question sera
rouverte.

## 11. Données de démonstration

**Décision** : réutiliser les fixtures de la slice 003 (29 photos, « Lieux › Architecture » = 8)
et `KeywordFixtures.mutateForRefresh` (8 → 7). Un **petit script** `Scripts/demo-library.sh`
(T022) enchaîne en une commande la préparation qui demandait une variable d'environnement
et un `swift test --filter` : il crée le dossier de démonstration (par défaut `/tmp/culling-demo-collections`, accepté sous `/tmp`
ou `$TMPDIR` seulement ; refus d'un dossier non vide ou d'un lien symbolique), y exporte les
fixtures, affiche le chemin ; avec `--refresh [dossier]`, applique la modification d'« un autre
outil » (livré ainsi ; le projet initial disait `mktemp -d` et `--mutate`). Il ne touche aucun autre dossier, aucune bibliothèque réelle, aucune
application installée. Ce n'est pas un second générateur : il appelle les tests d'export
existants (leçon de T042 de la slice 003).

## 12. Ce que cette slice ne traite pas, et pourquoi

- Collections manuelles : slice 005 (section 1).
- Modification de la règle : supprimer et recréer suffit pour une règle à un seul champ.
- Retrait d'une bibliothèque : fonction inexistante (section 4).
- Performances : non mesurées (section 5).
- Identité durable des photos : chantier ouvert (`specs/README.md`, « Suivi des chantiers »).
  Cette slice ne la touche pas : une collection intelligente ne référence aucune photo.
