# Data Model : Navigation par années et mois

**Aucune table, aucune colonne, aucune migration.** Le catalogue reste à `v6`. Les migrations `v1` à `v6` ne sont **pas modifiées** (invariant testé depuis la 005 ; un test le répète pour cette slice). Tout ce qui suit est **dérivé en mémoire** de `src_asset.rel_path` et **jamais écrit**.

Entrée unique : la liste `[Photo]` de la bibliothèque affichée (`Photo.id`, `Photo.relativePath`, chemin relatif NFC sans barre initiale). Aucune autre donnée n'est lue : ni état de la photo, ni date, ni disque.

## `PeriodRules` (pure, `CullingCore/FolderPeriod.swift`)

| Élément | Définition |
|---|---|
| `yearRange` | `1 ... 9999` (une constante ; aucune borne historique) |
| `parseYear(_ segment: String) -> Int?` | exactement quatre caractères, tous ASCII `0`–`9`, valeur dans `yearRange` ; sinon `nil` |
| `parseMonth(_ segment: String) -> Int?` | exactement deux caractères, tous ASCII `0`–`9`, valeur de 1 à 12 ; sinon `nil` |
| `placement(ofRelativePath:) -> Placement` | découpe en segments par `/` ; **retire le dernier** (le fichier) ; regarde le 1er segment restant (année), puis le 2e (mois) ; voir ci-dessous |

Un segment vide (`//`) ou un chemin sans dossier donne `outside`. Les chiffres Unicode non ASCII (`٢٠٢٤`, `２０２４` pleine chasse) **ne sont pas** reconnus.

## `Placement` (énumération, valeur)

| Cas | Sens | Exemple |
|---|---|---|
| `month(year: Int, month: Int)` | année reconnue **et** dossier suivant reconnu comme mois | `2024/03/a.jpg`, `2024/03/x/y/b.jpg` |
| `yearOnly(year: Int)` | année reconnue ; photo directement dans le dossier d'année, ou dossier suivant non reconnu comme mois | `2024/a.jpg`, `2024/13/b.jpg`, `2024/Divers/c.jpg` |
| `outside` | tout le reste, dont les photos à la racine | `a.jpg`, `0000/b.jpg`, `Archive/2021/05/c.jpg` |

Exactement un cas par photo (FR-003). `Placement` est `Hashable`, `Sendable`.

## `PeriodSelection` (valeur ; ce que la vue de période porte)

| Cas | Photos montrées |
|---|---|
| `year(Int)` | celles dont le placement est `month(year, _)` ou `yearOnly(year)` |
| `month(year: Int, month: Int)` | celles dont le placement est `month(year, month)` |
| `yearWithoutMonth(Int)` | celles dont le placement est `yearOnly(year)` |
| `outside` | celles dont le placement est `outside` |

Une sélection est **comparable** (`Equatable`) : choisir la période déjà affichée est sans effet.

## `PeriodIndex` (valeur, recalculée à chaque liste de photos)

| Champ | Type | Sens |
|---|---|---|
| `placements` | `[Int64: Placement]` | par `Photo.id` ; sert au filtre de grille en O(n) |
| `years` | `[YearNode]` | triés par année **décroissante** : la plus récente d'abord (une seule fonction de tri, `PeriodIndex.yearOrder`, `research.md` section 5) |
| `outsideCount` | `Int` | photos `outside` |
| `total` | `Int` | nombre de photos indexées ; **égal** à `photos.count` |
| `hasRecognizedYear` | `Bool` | `!years.isEmpty` : sinon aucun arbre (FR-008) |

`YearNode` : `year: Int`, `months: [MonthNode]` (croissants, de 1 à 12, **seulement ceux qui ont au moins une photo**), `withoutMonthCount: Int`, `count` = somme des mois + `withoutMonthCount`. `MonthNode` : `month: Int`, `count: Int`.

**Invariants (testés, y compris sur des listes aléatoires)** :

1. `Σ MonthNode.count + YearNode.withoutMonthCount == YearNode.count` pour chaque année ;
2. `Σ YearNode.count + outsideCount == total == photos.count` ;
3. `placements.count == total` et chaque identifiant de `photos` est dans `placements` ;
4. aucune ligne à zéro : pas de `MonthNode` ni de `YearNode` sans photo ;
5. les années sont strictement décroissantes, les mois strictement croissants ;
6. reconstruire l'arbre depuis la même liste donne la même valeur (pas d'état caché) ;
7. le résultat ne dépend ni de l'ordre de la liste, ni de la casse, ni de la forme Unicode des noms de sous-dossiers.

`photos(in selection)` : le filtre de `displayedPhotos` = `photos.filter { selection.contains(placements[$0.id]) }`, **dans l'ordre de `photos`** (ordre de la bibliothèque, FR-009).

## `ViewScope` (valeur, dans `AppModel`, voir `contracts/vue-exclusive.md`)

| Cas | État que la valeur porte ou remplace |
|---|---|
| `.library` | aucun |
| `.period(PeriodSelection)` | la sélection ; **aucune observation** (dérivée de `photos`) |
| `.person(nameKey, displayName)` | existant (006) |
| `.keyword(KeywordFilter, collectionID: Int64?)` | existant (003, 004) |
| `.manualCollection(collectionID)` | existant (005) |

L'état d'**affichage** de l'arbre (années dépliées ou repliées) est **séparé** de la vue : `expandedYears: Set<Int>` et `isPeriodTreeCollapsed: Bool`, en mémoire, remis à zéro au changement de bibliothèque, **jamais enregistrés** (FR-015).

## Ce que le modèle ne contient pas

Aucune date de prise de vue ; aucun état de volume dans les nombres (section 3 de `research.md`) ; aucune géométrie ni donnée de fichier ; aucun identifiant de période persistant ; aucune relation avec `cull_decision`, `cull_collection`, `cull_member`, `src_keyword`, `src_person` (**non lues, non écrites**).
