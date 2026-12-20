# Feature Specification: Dates reconnues dans la recherche par contenu

**Feature Branch**: `097-dates-dans-la-recherche` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-19

**Status**: Spec validée par l'auteur le 2026-12-19 (Q1 à Q4 : propositions retenues). Implémentée le 2026-12-19 ; validée manuellement par l'auteur le 2026-12-20 (SC-005). [Vérification](verification.md).

**Input**: demande de l'auteur du 2026-12-19. Dans une recherche par contenu, la partie date (« anniversaire entre 2022 et 2025 », « plage avant 2022 », « anniversaire -2022 ») est reconnue, retirée du texte envoyé au modèle, et devient le filtre de date de la [081](../081-filtre-date/spec.md), affiché comme une pastille normale et retirable. Le reste part en recherche par contenu. Français et anglais.

**Décisions de l'auteur** (2026-12-19) :

- **Q1** : `-2022` = jusqu'à 2022 inclus.
- **Q2** : une requête faite seulement d'une date pose la date et retire la recherche par contenu active.
- **Q3** : retirer la pastille de date laisse la recherche réduite telle quelle.
- **Q4** : nouveaux titres, aussi pour les dates choisies dans le panneau ; les tests de pastille qui attendent l'ancien format sont mis à jour et listés dans `verification.md`.
- **Exemption de localisation** : accordée, seulement pour `ContentQueryDate.swift`, avec la raison écrite. Non utilisée : voir FR-011.

## Constat avant (2026-12-19, lu dans le code)

- **Entrée.** `AppModel.submitFilterSearchField()` → `submitContentSearchFromField()` (`AppModel.swift`, privé) : le texte du champ, coupé des espaces, part tel quel dans `validateContentSearch(description:)`, puis `ContentSearchController.validate`, qui le range dans `activeQueryText` et le passe au découpeur (`ContentQueryTokenizing`). Le champ garde le texte saisi (`filterBar.setDraftText(trimmed)`).
- **Filtre de date.** `FilterCriteria.captureDays: CaptureDayRange?`, posé par `AppModel.setCaptureDayFilter(_:)`. Un seul intervalle, bornes incluses, `from <= to` par construction. `CaptureDay.years = 1800 ... 2200`. La 083 fait admettre un mois de dossier quand l'intervalle le couvre en entier (`CaptureDayRange.admits`).
- **Combinaison.** La recherche par contenu classe la vue filtrée (`LibraryProjection.base` puis `syncContentSearchRanking`) : un filtre de date posé restreint déjà le classement. Changer le filtre reclasse les mêmes entrées.
- **Pastilles.** Ordre fixe : … `.captureDays`, `.nearby`, `.content`, `.similarPhoto`. Chaque pastille se retire seule (`removeFilterChip`). « Tout effacer » retire les deux.
- **Titre de la pastille de date.** `FilterDateText.title` : un jour, ou un intervalle en forme courte du système (« 1 janv. – 31 déc. 2024 » pour une année entière).
- **Taille.** `AppModel.swift` : 3 978 lignes (plafond dépassé). `FilterDateSection.swift` : 202 lignes. Le cliquet de la slice 052 (`LocalizationLiteralCeilingTests`) refuse tout littéral français dans `Sources/` hors exemption nommée.

## Principe

Une **petite grammaire fermée**, en années seulement. Ce qu'elle ne reconnaît pas reste du texte, envoyé au modèle comme aujourd'hui. Une erreur de reconnaissance se voit (la pastille de date apparaît) et se corrige (croix de la pastille, ou guillemets).

Ce qui ne change pas :

- le filtre de date de la 081, sa règle v3, son panneau, son observation des jours ;
- le classement par contenu, le modèle, le découpeur ;
- le mode Nom du champ, la recherche par photo similaire ;
- aucune écriture dans un fichier image ni dans `src_*`, `dk_*`, `ai_*`.

## Grammaire (liste exhaustive)

Notation : **A** est une année, exactement 4 chiffres ASCII, ni précédés ni suivis d'une lettre ou d'un chiffre. Intervalles en jours, bornes incluses : `année A` = du 1er janvier au 31 décembre de A. `MIN` = 1800-01-01, `MAX` = 2200-12-31 (bornes de `CaptureDay`).

Lecture : casse et accents ignorés (`Après` = `apres`), apostrophes `'` et `’`, tirets `-`, `–`, `—`. Les mots se reconnaissent en français et en anglais quelle que soit la langue de l'app.

### Formes explicites

| # | Français | Anglais | Intervalle |
|---|---|---|---|
| E1 | `entre A1 et A2` | `between A1 and A2` | 1er janv. A1 → 31 déc. A2 (bornes inversées : échangées, règle Q3 de la 081) |
| E2 | `de A1 à A2`, `de A1 a A2` | `from A1 to A2` | idem E1 |
| E3 | `A1-A2` (espaces permis autour du tiret) | idem | idem E1 |
| E4 | `en A` | `in A` | année A |
| E5 | `avant A` | `before A` | `MIN` → 31 déc. A−1 (**strict**) |
| E6 | `après A`, `apres A` | `after A` | 1er janv. A+1 → `MAX` (**strict**) |
| E7 | `depuis A`, `A-` | `since A`, `A-` | 1er janv. A → `MAX` (inclus) |
| E8 | `jusqu'à A`, `jusqu'en A`, `-A` | `until A`, `-A` | `MIN` → 31 déc. A (inclus) — voir **Q1** |

`-A` ne se reconnaît qu'en début de texte ou après une espace ; `A-` qu'en fin de texte ou avant une espace. Années permises dans une forme explicite : celles qui donnent des jours valides (E5 : A ≥ 1801 ; E6 : A ≤ 2199 ; sinon 1800 … 2200). Une année future est permise (« après 2030 » donne une grille vide, c'est la demande).

### Forme nue

| # | Forme | Intervalle | Condition |
|---|---|---|---|
| N1 | `A` | année A | 1900 ≤ A ≤ année en cours |
| N2 | `de A`, `d'A` | `of A` | année A, le mot de liaison est retiré avec l'année | même condition |

### Règles de choix

- **R1 Une seule date.** Le filtre de la 081 n'a qu'un intervalle. Une seule expression est reconnue par requête.
- **R2 Priorité à l'explicite.** S'il y a **exactement une** forme explicite, elle est reconnue ; les années nues restent du texte (« Peugeot 2008 en 2024 » → date 2024, texte « Peugeot 2008 »).
- **R3 Sinon, une seule année nue.** Sans forme explicite, **exactement une** année nue admissible est reconnue.
- **R4 Sinon, rien.** Deux formes explicites ou plus, ou deux années nues ou plus sans forme explicite : rien n'est reconnu, tout le texte part au modèle, aucune pastille de date. Pas de devinette.
- **R5 Guillemets.** Rien n'est lu entre `"…"`, `«…»` ou `“…”`. Les guillemets sont retirés du texte envoyé au modèle, leur contenu reste. Un guillemet non fermé court jusqu'à la fin du texte.
- **R6 Reste.** L'expression reconnue est retirée ; les espaces sont regroupées ; la ponctuation laissée en tête ou en fin (`,` `;` `:` `.` tirets) est retirée.
- **R7 Plus long d'abord.** `de 2022 à 2025` est E2, jamais N2 + N1 ; `entre 2022 et 2025` jamais deux N1.

### Exemples de référence (deviennent les cas de T-Gram)

Année en cours injectée : 2026.

| Saisie | Texte envoyé | Date |
|---|---|---|
| `anniversaire entre 2022 et 2025` | `anniversaire` | 2022-01-01 → 2025-12-31 |
| `anniversaire en 2024` | `anniversaire` | 2024 |
| `anniversaire 2024` | `anniversaire` | 2024 |
| `plage avant 2022` | `plage` | MIN → 2021-12-31 |
| `plage après 2022` | `plage` | 2023-01-01 → MAX |
| `anniversaire -2022` | `anniversaire` | MIN → 2022-12-31 (Q1) |
| `birthday between 2022 and 2025` | `birthday` | 2022 → 2025 |
| `beach before 2022` | `beach` | MIN → 2021-12-31 |
| `photos de plage de 2019` | `photos de plage` | 2019 |
| `plage 2022-2025` | `plage` | 2022 → 2025 |
| `entre 2025 et 2022 mer` | `mer` | 2022 → 2025 |
| `affiche 1984` | `affiche` | 1984 (erreur possible, corrigée par la croix ou les guillemets) |
| `affiche "1984"` | `affiche 1984` | aucune |
| `Peugeot 2008 en 2024` | `Peugeot 2008` | 2024 |
| `plage 2022 2024` | `plage 2022 2024` | aucune (R4) |
| `plage 2030` | `plage 2030` | aucune (future, forme nue) |
| `bateau 1850` | `bateau 1850` | aucune (< 1900, forme nue) |
| `plage avant 1850` | `plage` | MIN → 1849-12-31 |
| `route 66`, `20245`, `A2024`, `2024b` | inchangé | aucune |
| `2024` | (vide) | 2024 — voir **Q2** |

## Cas ambigus et décisions proposées

- **Année du sujet** (« affiche 1984 », « Peugeot 2008 », « Mai 68 » n'est pas concerné : 2 chiffres). Aucune règle lexicale ne sépare « anniversaire 2024 » de « Peugeot 2008 ». Règle proposée : forme nue seulement entre 1900 et l'année en cours (écarte « bateau 1850 », « 2CV 3000 », les années futures) ; la pastille de date montre ce qui a été pris ; les guillemets forcent le texte. Le champ garde le texte saisi : la personne ajoute les guillemets et revalide.
- **`-2022`** (**Q1**). Trois lectures possibles. Proposition : « jusqu'à 2022 inclus » (E8). Raisons : « tout sauf 2022 » demande un critère d'exclusion que `CaptureDayRange` ne sait pas porter (nouveau critère, nouvelle version de règle de collection : hors de cette slice) ; « avant 2022 » strict casserait la symétrie avec `2022-2025`, inclus aux deux bouts. `-2022` se lit comme `…–2022`, et `2022-` comme `2022–…`.
- **« avant » et « après » stricts**, « depuis » et « jusqu'à » inclusifs : sens usuel des mots.
- **Bornes ouvertes.** « avant 2022 » est rangé `1800-01-01 → 2021-12-31`. Sans changement, la pastille dirait « 1 janv. 1800 – 31 déc. 2021 ». Proposition (**Q4**) : `FilterDateText.title` lit les intervalles alignés sur des années entières, quelle que soit leur origine (requête ou panneau) : « 2024 », « 2022 – 2025 », « jusqu'en 2021 », « depuis 2023 » ; une borne ouverte non alignée : « jusqu'au 9 août 2024 », « depuis le 28 juil. 2024 ». Le panneau montre les bornes rangées telles quelles (« Du 01/01/1800 ») : la règle « une seule borne = ce jour » de la 081 ne change pas.
- **Requête faite seulement d'une date** (« 2024 ») (**Q2**). Proposition : la date est posée ; pas de recherche par contenu ; une recherche par contenu active est retirée (la nouvelle requête remplace l'ancienne, elle n'a pas de partie contenu).
- **Date déjà posée** (panneau ou requête précédente) : la date de la requête la remplace (dernier geste). Une requête sans date ne touche pas à la date posée (CT-4).
- **Retirer la pastille de date** (**Q3**). Proposition : comme aujourd'hui, la date part seule, la recherche par contenu reste avec son texte réduit (« affiche »). L'année n'est pas remise dans le texte : pour la remettre, guillemets puis Entrée. Alternative écartée : relancer la recherche avec l'année ; elle lie deux pastilles indépendantes depuis la 081.
- **Texte du champ après Entrée** : le texte saisi, entier (« anniversaire 2024 »). La pastille « contenu » montre le texte envoyé (« anniversaire »), la pastille de date la date.
- **Nom proposé par « Enregistrer comme collection… »** (079) : vient de `activeQueryText`, donc le texte envoyé (« anniversaire »). Inchangé dans cette slice.
- **Actualiser, Réessayer, « 200 de plus »** : relancent `activeQueryText`, sans relire la date (la date est déjà un filtre).
- **Mois** (« juillet 2024 ») : hors de cette slice. « anniversaire juillet 2024 » donne date 2024 et texte « anniversaire juillet » : le mois part au modèle. Limite connue, consignée.
- **Photos sans date** : exclues dès qu'une date est posée, et comptées (081, US3). Le message existant s'affiche aussi quand la date vient de la requête.
- **Dossiers `AAAA/MM`** (083) : une année entière couvre ses mois de dossier en entier ; les photos datées par dossier sont admises.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une date dans la requête devient le filtre de date (Priority: P1)

L'auteur tape « anniversaire en 2024 » en mode Contenu et appuie sur Entrée. La pastille « 2024 » apparaît, puis la pastille de contenu « anniversaire ». La grille montre les photos de 2024 classées par proximité avec « anniversaire ».

**Acceptance Scenarios**:

1. **Given** les formes E1 à E8 et N1, N2, en français et en anglais, **When** elles sont validées, **Then** `filters.captureDays` est l'intervalle de la grammaire, et `activeQueryText` est le reste.
2. **Given** une date est posée par la requête, **Then** les pastilles sont `[.captureDays, .content]` (ordre fixe de la barre) et la grille ne montre que des photos de l'intervalle, classées.
3. **Given** une date était posée par le panneau, **When** une requête avec date est validée, **Then** la date de la requête la remplace.
4. **Given** la requête n'a pas de date, **Then** tout se passe comme aujourd'hui : texte envoyé identique, date posée inchangée.

### User Story 2 - Corriger une erreur (Priority: P1)

**Acceptance Scenarios**:

1. **Given** « affiche 1984 » a posé la date 1984, **When** l'auteur clique la croix de la pastille de date, **Then** la date part, la recherche « affiche » reste (Q3).
2. **Given** l'auteur tape `affiche "1984"`, **Then** aucune date n'est posée et le texte envoyé est « affiche 1984 ».
3. **Given** une requête ambiguë (R4), **Then** aucune date n'est posée et le texte part entier.

### User Story 3 - Requête faite d'une date seule (Priority: P2)

1. **Given** « 2024 » en mode Contenu, **When** Entrée, **Then** la date 2024 est posée, aucune recherche par contenu n'est lancée, une recherche active est retirée (Q2).

### User Story 4 - Ce qui ne bouge pas (Priority: P1)

1. **Given** le mode Nom, **When** « 2024 » est tapé, **Then** c'est un critère de nom, comme aujourd'hui (CT-6).
2. **Given** la recherche par photo similaire, **Then** aucune lecture de date.

## Requirements *(mandatory)*

### Fonctionnel

- **FR-001** : la grammaire ci-dessus, et elle seule. Tout ce qu'elle ne nomme pas reste du texte.
- **FR-002** : à la validation d'une recherche par contenu depuis le champ, la requête est lue ; si une date est reconnue, elle est posée par le chemin de `setCaptureDayFilter` (pastille, observation des jours, comptage des photos sans date, règle v3 à l'enregistrement : rien de neuf), **avant** la validation du reste, pour que le premier classement porte déjà sur la vue datée.
- **FR-003** : le reste, non vide, part dans `validateContentSearch(description:)`. Vide : Q2.
- **FR-004** : l'année en cours vient de `CaptureDayCalendar.today()` au moment de la validation (jamais du fuseau de l'ordinateur pour le jour ; seule l'année compte).
- **FR-005** : titres de pastille selon Q4, en fr et en en, via `L10n` ; aucune date écrite en dur.
- **FR-006** : aucune lecture de date en mode Nom, ni pour la photo similaire, ni pour Actualiser / Réessayer / « 200 de plus ».

### Architecture

- **FR-010** : **lecture de la requête** : type pur `ContentQueryDate` dans un nouveau fichier `Sources/CullingCore/ContentQueryDate.swift` (cible du domaine : il produit un `CaptureDayRange`, aucun texte affiché). Entrée : texte, année en cours ; sortie : texte restant, intervalle optionnel, forme reconnue (`enum`, pour les tests et la trace). Ni base, ni fichier, ni `Calendar`, ni fuseau. Visé : moins de 250 lignes.
- **FR-011** : le vocabulaire (« entre », « après », « jusqu'à »…) est du vocabulaire de **saisie**, jamais affiché. **Constat à l'implémentation** : il est rangé sous sa forme lue (minuscules, sans accents : `apres`, `jusqu'a`), et le cliquet de la slice 052 n'y relève aucun littéral. L'exemption accordée n'est donc pas ajoutée : elle ne servirait qu'à cacher un vrai libellé futur dans ce fichier. Le fichier entre au plafond 0, comme les autres. Aucun autre fichier ne reçoit de littéral.
- **FR-012** : **branchement** : nouveau fichier `Sources/MediaHubCulling/AppModel+ContentQueryDate.swift` (visé : moins de 80 lignes) qui porte la validation depuis le champ (lecture, pose de la date, validation du reste, Q2). Dans `AppModel.swift`, le corps de `submitContentSearchFromField()` est remplacé par l'appel : **le fichier ne grandit pas** (mesure avant et après dans `verification.md`). Aucune responsabilité nouvelle dans `AppModel`.
- **FR-013** : titres de pastille (Q4) dans `FilterDateSection.swift` (`FilterDateText.title`), qui reste sous 300 lignes. Textes nouveaux dans `Localizable.xcstrings`, fr et en.
- **FR-014** : `ContentSearchController`, `LibraryProjection`, `FilterCriteria`, `CollectionRule` : inchangés.

## Tests

### Caractérisation d'abord (sur le code actuel, avant toute modification de `Sources/`)

`Tests/MediaHubCullingTests/ContentQueryDateCharacterizationTests.swift` et `Tests/CullingCoreTests/ContentQueryDateRangeCharacterizationTests.swift`. Ils fixent ce qui doit **rester vrai** après la slice.

- **CT-1 Requête sans date** : « chien sur la plage » → `activeQueryText` identique au texte coupé, aucune date, pastilles `[.content]`, le champ garde le texte.
- **CT-2 Date posée puis contenu** : avec une date posée, la recherche classe seulement les photos de l'intervalle ; pastilles `[.captureDays, .content]`.
- **CT-3 Retrait indépendant** : la croix de contenu laisse la date ; la croix de date laisse la recherche (même texte), et la grille revient à toute la vue.
- **CT-4 Nouvelle requête sans date** : la date posée reste.
- **CT-5 Tout effacer** : retire date et contenu.
- **CT-6 Mode Nom** : « 2024 » est un critère de nom, ni date ni contenu.
- **CT-7 Réessayer** : relance `activeQueryText` tel quel, la date posée ne change pas.
- **CT-8 Bornes ouvertes représentables** (cœur) : `1800-01-01` et `2200-12-31` sont des `CaptureDay` valides, `1799-12-31` et `2201-01-01` non ; un intervalle d'année entière contient le 1er janvier et le 31 décembre, couvre les mois de dossier de janvier et de décembre, et pas ceux de l'année d'avant ou d'après.

### Tests de la slice

- **T-Gram** (`CullingCoreTests`, profil `core`) : chaque ligne du tableau des formes, en français et en anglais ; casse, accents, apostrophes, trois tirets ; bornes échangées ; limites d'années explicites (`avant 1801` oui, `avant 1800` non, `après 2199` oui, `après 2200` non) ; limites de la forme nue avec année injectée (1899 non, 1900 oui, année en cours oui, suivante non) ; R2, R3, R4 ; R5 (trois guillemets, non fermé) ; R6 ; R7 ; chiffres collés ; texte sans date rendu **identique**. Tout le tableau « Exemples de référence ».
- **T-Model** (`ContentQueryDateModelTests`) : US1 à US4 sur `SelectionTestHost` avec jours posés (`writeKeywordRead`) et classement déterministe (`ContentSearchTestSupport`) ; la date est posée avant la première publication du classement (FR-002).
- **T-Title** : titres Q4 en fr et en en ; un intervalle du panneau non aligné garde le titre de la 081 (tests 081 verts).
- **T-L10n** : clés nouvelles présentes en fr et en ; cliquet 052 vert avec la seule exemption FR-011.
- **T-Non-régression** : tests 046, 079, 081, 083, 094 et les CT ci-dessus, inchangés et verts.

## Success Criteria *(mandatory)*

- **SC-001** : CT-1 à CT-8 écrits et verts sur le code actuel, avant le premier changement de `Sources/`.
- **SC-002** : mutations détectées : « avant » inclusif (T-Gram) ; forme nue acceptée pour une année future (T-Gram) ; deuxième forme explicite prise au lieu de R4 (T-Gram) ; guillemets ignorés (T-Gram) ; année laissée dans le texte envoyé (T-Model) ; date posée après la validation du contenu (T-Model, FR-002). **Constat** : cette dernière mutation est **équivalente** et ne peut pas être détectée. Le classement lit la vue dans une tâche asynchrone (`AppModel.rankContentSearch`), après la préparation et l'encodage du texte, donc après le tour où les deux appels sont faits, quel que soit leur ordre. La propriété visée (le premier classement publié porte sur la vue datée) est testée par `testFR002_…`. Détail dans `verification.md`.
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : `AppModel.swift` ne grandit pas (nombre de lignes avant et après dans `verification.md`).
- **SC-005** : validation manuelle par l'auteur : « anniversaire en 2024 », « plage avant 2022 », « anniversaire -2022 », une requête anglaise, « affiche 1984 » puis correction par la croix et par les guillemets, « 2024 » seul.

## Hors périmètre

- Mois, jours, saisons (« juillet 2024 », « été 2023 », « 14/07/2024 »).
- Dates relatives (« l'an dernier », « il y a 3 ans ») : une requête ne change pas seule avec le temps.
- Exclusion d'une année (« tout sauf 2022 ») : demande un nouveau critère.
- Lieux ou autres filtres dans la requête.
- Autres langues que fr et en.

## Questions à l'auteur

- **Q1** : `-2022` = « jusqu'à 2022 inclus » (proposé), « avant 2022 » strict, ou « tout sauf 2022 » (hors slice) ?
- **Q2** : requête faite d'une date seule : poser la date et retirer la recherche par contenu active (proposé), ou la garder ?
- **Q3** : retirer la pastille de date laisse la recherche réduite telle quelle (proposé), ou la relance avec l'année ?
- **Q4** : nouveaux titres de pastille pour les années entières et les bornes ouvertes, aussi pour les dates venues du panneau (proposé) ?
