# Research: Collections manuelles

Décisions prises pour que la slice avance sans question bloquante. Chacune peut être renversée à la
revue des documents. Les points marqués **à vérifier** se tranchent par un essai au début du code
(T002 à T004). **Aucune décision n'est bloquante** : voir la section 11.

## 1. Périmètre : ce qui est dedans, ce qui reste dehors

**Décision** : une photo à la fois. Pas de sélection multiple, pas de glisser-déposer.

**Raisons** : la grille (`PhotoGridView`, AppKit) n'a **pas** de sélection multiple : un seul
`selectedPhotoID` traverse le modèle, l'aperçu, les décisions et l'avance. La sélection multiple
toucherait la grille, le clavier, l'aperçu, les décisions et leurs tests : un chantier plus gros
que la collection elle-même. Le glisser-déposer demande en plus une cible dans la barre latérale
SwiftUI, un jeton de glissement hors `NSCollectionView`, et ne se pilote ni au clavier ni à
VoiceOver : il ne pourrait pas être le seul geste. Le menu du bloc « Collections » est la porte
unique, accessible et testable.

**Alternatives** : sélection multiple (reportée : demande sa propre slice) ; glisser-déposer
(reporté, après la sélection multiple) ; menu contextuel de la grille (la grille est AppKit ;
une deuxième porte, plus de surface, voir section 4).

## 2. Identité : rattacher les membres aux photos avec l'identité actuelle

C'est le point qui avait justifié le découpage de la 004 (`specs/004-smart-collections/research.md`,
section 1). Faits, relevés dans le code :

- Une photo est une ligne de `src_asset` (`id INTEGER PRIMARY KEY AUTOINCREMENT`, unique par
  `(root_id, rel_path)`). **Un identifiant supprimé n'est jamais réattribué.**
- `upsertPhotos` conserve l'identifiant d'une photo connue **au même chemin** (mise à jour de la taille,
  de la date, de l'état) : une photo réécrite en place **reste la même photo**.
- `removePhotos` supprime les lignes dont le chemin n'est plus vu, **seulement après une découverte
  complète** d'une bibliothèque `online`. Un nouveau fichier au même chemin reçoit **un nouvel
  identifiant**.
- Une bibliothèque `missing` ou `inaccessible` rend ses photos `unavailable` **sans les supprimer**.
- Les décisions (`cull_decision.asset_id`) ont **déjà** résolu la même question : colonne **sans clé
  étrangère** (la suppression d'une photo ne détruit ni ne bloque la décision), identifiant jamais
  réutilisé donc une décision orpheline **ne s'attache pas** à un fichier créé plus tard (limite : un
  fichier remplacé sur place garde son identifiant et ses décisions), copie de
  contexte (`lib_id`, `rel_path`) écrite à l'ajout, jamais lue pour rattacher.

**Décision** : l'appartenance suit **exactement** le modèle des décisions.

| Cas | Ce qui se passe | Pourquoi c'est sûr |
|---|---|---|
| Photo réécrite en place (même chemin, taille ou date différentes) | même `asset_id` : **reste membre** | même photo pour le catalogue ; cohérent avec les décisions et l'architecture (« version modifiée sur place : décisions et collections conservées ») |
| Fichier supprimé, puis **découverte complète** | la ligne `src_asset` disparaît ; l'appartenance **reste** : membre **introuvable**, non compté, signalé | rien n'est perdu en silence ; rien n'est rattaché à autre chose |
| Fichier supprimé **puis recréé au même chemin** (une découverte complète a vu l'absence) | **nouvel** `asset_id` : **n'est dans aucune collection** ; l'ancien membre reste introuvable | `AUTOINCREMENT` : l'ancien identifiant ne revient jamais ; l'utilisateur ré-ajoute à la main s'il le souhaite |
| Fichier supprimé puis recréé **sans** découverte entre les deux | même ligne mise à jour : **même photo**, reste membre | indiscernable d'une réécriture en place ; limite déclarée (FR-020) |
| Fichier renommé ou déplacé | disparition (introuvable) **et** nouvelle photo (hors collection) ; **aucun rapprochement** | l'application ne sait pas rapprocher (hors périmètre) ; le message le dit ; le champ `rel_path` copié donne l'ancien chemin |
| Dossier de la bibliothèque introuvable ou inaccessible | photos `unavailable`, lignes conservées : membres conservés, comptés, affichés indisponibles ; **aucun** introuvable | l'absence du dossier n'est pas la disparition d'une photo |
| Découverte interrompue ou incomplète | `removePhotos` n'est pas appelée (garde de la slice 001) : aucun membre ne devient introuvable | pas de faux introuvables |

**Distinguer membres enregistrés et photos disponibles** : oui, c'est nécessaire. `cull_member` contient
les **membres enregistrés** ; la grille et le nombre montrent les membres dont la photo est **dans
`src_asset` de la bibliothèque** (jointure). L'écart (« introuvables ») est un nombre exposé, jamais
masqué (FR-018). Rien n'est supprimé automatiquement : ce sont des choix de l'utilisateur
(constitution IV).

**Pas de refonte d'identité.** Elle n'est pas indispensable à un comportement **sûr** : la seule
conséquence est qu'un déplacement ou un renommage se voit comme « disparue + nouvelle », ce que la
slice déclare au lieu de le résoudre. La résolution (empreintes, rapprochement, file « À rapprocher »)
reste l'objet d'une slice d'identité, avec la même limite pour les décisions. **Écart avec l'étude**
(`docs/02-architecture.md`, « Collections et règles » : « ses membres survivent à un déplacement ») :
signalé, non résolu, voir section 10.

**Rejeté** : rattacher par chemin (`rel_path`) — rattacherait un nouveau fichier à l'ancienne
appartenance, c'est exactement ce que l'utilisateur interdit ; réattribuer « si un seul candidat »
(heuristique, ambiguïté, faux positifs).

## 3. Une table `cull_member`

**Décision** : migration `v5-cull-member`, **une table** `cull_member` (nom de l'étude,
`docs/02-architecture.md`, section 6), famille `cull_` (choix de l'utilisateur, non recalculable) :

- clé primaire `(collection_id, asset_id)` : **le doublon est impossible par construction** ;
- `collection_id` avec **clé étrangère** vers `cull_collection(id)` et `ON DELETE CASCADE` : supprimer une
  collection supprime **exactement** ses appartenances, dans la transaction de suppression, et rien
  d'autre ;
- `asset_id` **sans clé étrangère** (comme `cull_decision`) : supprimer une photo ne détruit pas
  l'appartenance (membre introuvable) ;
- `added_at` ; `rel_path` : copie de contexte du chemin à l'ajout, **jamais lue pour rattacher**, sert
  seulement à nommer un introuvable ;
- pas de `position` (l'étude en prévoit une) : aucune fonction ne l'utilise (constitution IV) ;
- index sur `asset_id` : le bloc « Collections » d'une photo cherche par photo.

**Clés étrangères** : `Catalog.init` active déjà `foreignKeysEnabled = true` sur le pool (lu dans le
code) ; la cascade est donc effective. Un test de caractérisation (T003) le vérifie quand même, car
tout dépend de ce réglage : s'il échouait, la suppression explicite des membres dans la même
transaction serait l'alternative, sans changer le schéma.

**Garde à l'écriture** (une seule transaction) : la collection existe et est `manual` ; la photo existe ;
`src_asset.root_id == cull_collection.library_id`. Sinon, erreur typée, rien n'est écrit. Les
collections **intelligentes** n'ont jamais de membres.

**Alternatives** : stocker les membres dans `rule_json` (casse l'unicité, la cascade, les requêtes par
photo) ; clé étrangère sur `asset_id` (la suppression d'une photo détruirait ou bloquerait le choix de
l'utilisateur, contraire à `cull_decision`).

**Résultat de T003 (2026-12-01, tests de caractérisation)** : (a) `Catalog.init` active
`foreignKeysEnabled` : supprimer une collection supprime **ses** membres et eux seuls
(`ManualCollectionCatalogTests.testForeignKeysAreEnabledSoDeletingACollectionCascadesToItsMembers`,
vérifié par mutation : sans `ON DELETE CASCADE`, le test échoue) ; (b) l'observation unique « liste,
nombres, introuvables » ne republie que quand l'un d'eux change (`removeDuplicates`), y compris pendant
qu'un lecteur écrit des photos (`testTheObservationPublishesOnlyWhenTheListACountOrTheMissingMembersChange`).

## 4. Où l'on ajoute : le bloc « Collections » du panneau de droite

**Décision** : un bloc « Collections » sous « Votre décision » et au-dessus des mots-clés, dans
`PhotoPreview`, pour la photo sélectionnée : une ligne par collection qui la contient (avec une croix
« Retirer ») et une commande « Ajouter à une collection… » (un `Menu` SwiftUI) listant les collections
manuelles, les entrées déjà cochées inactives, puis « Nouvelle collection… ».

**Raisons** : c'est le lieu de **la photo sélectionnée** (le même modèle que « Votre décision » et
« Mots-clés ») ; il se pilote au clavier et à VoiceOver ; il n'a pas besoin de toucher la grille AppKit ;
il montre à la fois **où est la photo** et **comment l'y mettre ou l'en sortir**.

**Contrainte de disposition** : aucun `.fixedSize(horizontal: false, vertical: true)` sur un texte de
largeur flexible (régression de la slice 003) ; lignes tronquées sur une ligne ; le bloc grandit avec le
nombre d'appartenances **à l'intérieur du `ScrollView` du panneau**. Test de disposition obligatoire
(photo dans 41 collections).

**À vérifier (T002)** : un `Menu` dans le panneau de droite ouvre sa liste sans voler le clavier de la
grille (comme les boutons de décision : `requestGridFocus` après l'action), et ne modifie pas la taille
minimale. Alternative documentée : un bouton qui ouvre une feuille de choix (même garde que la feuille de nom).

**Résultat de T002 (2026-12-01, essai hors écran, `ManualCollectionLayoutTests`)** : la **hiérarchie** du
`Menu` (bloc de 41 lignes aux noms de 80 caractères, une photo dans 41 collections) ne change ni la taille
minimale de la fenêtre (1020 × 640), ni la barre latérale, ni les trois colonnes ; les boutons du bloc sont
`focusable(false)` et `requestGridFocus` suit chaque commande. **Ce que l'essai ne prouve pas** : l'ouverture
réelle du menu, le choix d'une entrée avec la souris, le rendu, et le focus du clavier **après** un vrai choix
de menu ne peuvent pas être essayés hors écran sans touche ni clic système ; l'utilisateur les a essayés à
la main le 2026-12-01 (réussis : le menu ne vole pas le clavier). L'alternative (bouton ouvrant une feuille de choix) n'a **pas** été retenue ; elle reste la
solution de repli si l'essai manuel montre que le menu vole le clavier.

**Pas de raccourci clavier ajouté** : les touches de tri (`P` `R` `X` `U`) sont celles du tri ; un
raccourci d'ajout demande une décision d'ergonomie (conflits, options) qui n'est pas dans cette slice. **Pas de
touche de retrait** : surtout pas ⌫, qui évoque la suppression de fichier (FR-013).

**Alternatives** : menu contextuel de la grille (AppKit, deuxième porte) ; barre d'outils ; commande de
menu (non découvrable) ; déposer sur la barre latérale (section 1).

## 5. La vue collection : un état d'affichage exclusif

**Décision** : afficher une collection manuelle est un **état de portée** de la grille, **exclusif** avec
le filtre par mot-clé et la collection intelligente de la 004 : un seul `activeCollectionID` (les
identifiants viennent de la même table, aucune collision), un seul ensemble affiché. Choisir l'une
remplace l'autre ; quitter, retirer le filtre, cliquer la bibliothèque et changer de bibliothèque
reviennent à la bibliothèque entière.

**Réalisation** : `recomputeDisplayedPhotos` généralise `keywordFilter == nil ? photos : photos.filter { ids.contains }`
en « portée » : bibliothèque, filtre, ou collection. Les photos d'une collection viennent d'une
**observation** (comme `observePhotoIDs` du filtre : publiée seulement quand l'ensemble change), donc
la grille suit les ajouts, retraits et découvertes. **Piège relevé** (à traiter en T004 puis T013) :
`clearKeywordFilter()` rend la main tôt quand `keywordFilter == nil` ; or une collection manuelle
active n'a pas de filtre — le garde-fou doit être repris pour que « Quitter » recalcule la grille.

**Résultat de T004 (2026-12-01)** : le piège est réel. `clearKeywordFilter()` est devenu
`leaveActiveScope()` (filtre, collection intelligente et collection manuelle : une seule sortie, une seule
recomputation) et ne rend la main tôt que sans filtre **et** sans collection manuelle. Le comportement
d'origine n'est plus exécutable ; sa caractérisation est faite **par mutation** : rétablir l'ancienne garde
(`guard keywordFilter != nil`) fait échouer 7 tests de `ManualCollectionModelTests` et 1 de
`ManualCollectionGridTests` (« Quitter la collection », « Retirer le filtre » et la ligne de la bibliothèque
ne rendent plus la bibliothèque).

**Ordre** : celui de la bibliothèque (chemin, casse ignorée), comme partout : pas d'ordre manuel.

**Alternatives** : une seconde variable `activeManualCollectionID` (deux états à garder cohérents, le
risque exact de la 004 doublé) ; filtre par mot-clé **dans** une collection (combinatoire, hors périmètre).

## 6. Retirer la photo courante : sélection, aperçu, avance

**Décision** (renversable à la revue) : après « Retirer de la collection » d'une collection **affichée**,
la photo sélectionnée sort de la grille ; la sélection passe à la **photo suivante** de la grille, à
défaut la **précédente**, à défaut **aucune** ; l'aperçu suit la sélection (il suit déjà
`selectedPhoto`) ; le clavier revient à la grille. L'option « Passer à la photo suivante » ne s'applique pas :
elle règle **les décisions**, et un retrait n'est pas une décision.

**Pourquoi pas « sélection vidée »** (règle de la 003 pour une photo qui sort d'un filtre) : là, la
photo sort **sans geste** de l'utilisateur (actualisation) et choisir une autre photo pourrait la
faire décider par erreur ; ici, **c'est lui** qui retire, dans un flux de rangement : lui laisser une
voisine sélectionnée garde le clavier utile. Une photo qui sort **sans geste** (actualisation,
disparition) garde la règle de la 003 : sélection et aperçu vidés, sans en choisir une autre.

**Retrait depuis une autre vue** (bibliothèque, bloc de la photo) : la photo reste affichée et
sélectionnée.

## 7. Compteurs exacts, non provisoires

**Décision** : le nombre d'une collection manuelle est le nombre de membres dont la photo est dans
`src_asset` de la bibliothèque : **le même ensemble que la grille** (une seule requête
partagée pour le contenu, `COUNT` de cette requête pour le nombre, comme en 004). Il n'est **jamais
provisoire** : il ne dépend d'aucune lecture de fichier, seulement du catalogue. Une observation unique
publie liste, nombres et nombres d'introuvables, `removeDuplicates` (comme `observeCollections`).

Le nombre d'introuvables est `membres enregistrés − membres présents` ; la ligne porte un marqueur
(icône + libellé d'accessibilité) quand il est > 0.

## 8. Signaler les introuvables, et les oublier

**Décision** : la collection **affichée** montre, sous la barre, un message tant que des membres sont
introuvables : « n photo(s) de cette collection ne sont plus dans la bibliothèque (supprimées, déplacées
ou renommées). L'application ne rapproche pas les déplacements ni les renommages : ajoutez le nouveau
fichier à la main. Ancien chemin : … » (premier chemin, « et n autres » au-delà), et un bouton
« Oublier » avec confirmation. « Oublier » supprime **uniquement** ces appartenances. Les chemins
viennent de la copie `rel_path`.

**Pourquoi explicite** : supprimer automatiquement un introuvable perdrait en silence un choix de
l'utilisateur si le disque revient ; un introuvable ne coûte qu'une ligne de message.

## 9. Noms : une unicité commune, la feuille de la 004

**Décision** : réutiliser `CollectionName` (normalisation, clé, validation) et l'index
`UNIQUE (library_id, name_key)` : l'unicité vaut **entre les deux types**, donc une manuelle et une
intelligente ne partagent pas un nom. C'est simple (une seule règle, déjà testée), et évite deux lignes
identiques dans deux sections. La feuille `CollectionNameSheet` est réutilisée avec deux modes de
création : `smart` (004, règle rappelée) et `manual` (titre « Nouvelle collection », pas de règle, pas de
nom proposé, avec une photo à ajouter ou non). Doublon : refusé, sans suffixe, comme en 004.

Les fonctions `renameCollection(id:to:)` et `deleteCollection(id:)` de la 004 travaillent **déjà par
identifiant, sans filtrer le type** (relu dans le code) : elles servent telles quelles aux manuelles ;
un test le fige (T005). La suppression d'une manuelle cascade sur ses seules appartenances.

## 10. Écarts avec l'étude (`docs/02-architecture.md`), à signaler

| Étude | Cette slice | Résolution proposée |
|---|---|---|
| `cull_member (collection_id, asset_id, position, added_at)` | pas de `position` ; `rel_path` de contexte ajouté | `position` viendra avec un ordre manuel ; `rel_path` suit le précédent de `cull_decision` |
| collection « peut traverser plusieurs bibliothèques » | limitée à une bibliothèque | demandé ainsi ; élargir par migration (la clé `library_id` existe déjà sans clé étrangère) |
| « ses membres survivent à un déplacement ou à un disque hors ligne » | disque hors ligne : oui ; **déplacement : non** (introuvable + nouvelle photo, signalé) | slice d'identité (empreintes, rapprochement, « À rapprocher ») ; **non résolue ici et non présentée comme résolue** |
| fichier remplacé par une autre photo au même chemin : nouvelle photo | même photo (limite des slices 001 à 004) | même slice d'identité ; limite **déclarée** (FR-020) |

Ces écarts sont signalés ici, dans `plan.md` et dans `verification.md` à la clôture ; ils ne sont pas
transformés en décisions silencieuses (constitution, « Governance »).

## 11. Décisions bloquantes

**Aucune.** L'identité actuelle suffit à un comportement sûr (section 2). Les choix à valider à la revue,
non bloquants, avec leur valeur par défaut :

1. Porte d'ajout : bloc « Collections » du panneau de droite, pas de menu de la grille, pas de raccourci (section 4).
2. Retrait de la photo courante d'une collection affichée : la sélection passe à la voisine (section 6).
3. Les introuvables sont **conservés, signalés, oubliables à la main** ; jamais supprimés d'office (section 8).
4. Noms uniques entre manuelles et intelligentes (section 9).
5. Pas d'ordre manuel ; ordre de la bibliothèque (section 3).
6. Une collection créée n'est pas affichée d'office (créée depuis une photo : on reste sur la vue en cours).
7. Retrait sans confirmation (réversible) ; suppression de la collection avec confirmation.

## 12. Données de démonstration

**Décision** : réutiliser les fixtures de la slice 003 (29 photos) et le script existant
`Scripts/demo-library.sh` : **la même commande** prépare le dossier. Une option facultative
`--vanish` (T030) applique **une fois** « un autre outil » qui supprime un fichier, en renomme un et en
réécrit un en place, pour essayer la story 4 : mêmes garde-fous que `--refresh` (dossier de démonstration
intact sous `/tmp` ou `$TMPDIR`, rien d'autre n'est touché ; elle supprime et renomme **uniquement**
ces fichiers de fixtures nommés, dans ce dossier). La règle « ne supprime jamais rien » du script de la
004 devient : « ne touche, avec `--vanish`, que les trois fixtures nommées du dossier de démonstration ».

## 13. Ce que cette slice ne traite pas, et pourquoi

Sélection multiple, glisser-déposer, ordre manuel, collections imbriquées, collections sur plusieurs
bibliothèques, raccourcis d'ajout, rapprochement des déplacements et renommages (identité durable),
règles combinées, personnes, IA, export, écriture de métadonnées. Les performances sur de grandes
collections ne sont pas mesurées ; la jointure est indexée (`asset_id`, clé primaire), une seule
observation alimente la section.
