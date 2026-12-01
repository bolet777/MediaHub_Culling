# Analyse de cohérence : 003-photo-keywords

Analyse en lecture seule de `spec.md`, `plan.md`, `tasks.md`, `data-model.md`,
`research.md`, `contracts/lecture-mots-cles.md`, `contracts/filtre-mots-cles.md`
et `quickstart.md`, contre la constitution 2.0.0 et contre le code actuel
(`Catalog.swift`, `Discovery.swift`, `Photo.swift`, `MediaHubCullingApp.swift`).
Date : 2026-12-01. Écrite avant tout code de la slice. Les tâches sont toutes
décochées : cette analyse juge la **préparation**, pas une implémentation.

Une première passe a relevé huit défauts de rédaction, corrigés avant ce
rapport : le nombre de photos de référence ne concordait pas entre la spec,
le contrat et le quickstart (21 contre 27 comptées dans la matrice : la matrice
fait foi, les trois documents sont alignés) ; le filtre de la liste par saisie
(FR-016) n'avait aucun test ; l'échec d'écriture du catalogue (FR-030) n'avait
qu'une tâche d'implémentation, sans test préalable ; la lecture pendant l'usage
du clavier (SC-007) n'avait aucun test ; l'empreinte du dossier après filtre et
actualisation (SC-006) ne couvrait que la lecture ; le script de fixtures
(T042) pouvait écrire dans un dossier existant ; le critère d'égalité
d'orthographe de FR-013 (« ordre alphabétique ») ne disait pas comment départager
« Architecture » et « architecture » ; et la barre de filtres sans filtre actif
n'était pas décrite. Les constats ci-dessous portent sur l'état final.

## Constats

| ID | Catégorie | Gravité | Lieu | Constat | Recommandation |
|---|---|---|---|---|---|
| A1 | Identité | **MOYENNE** (non bloquante, **à garder sous les yeux**) | `spec.md` FR-026 ; `research.md` §3 ; `tasks.md` T034, T040 | Une modification de métadonnées ne change pas l'identité (chemin inchangé, `upsertPhotos` par chemin, id conservé). Mais un outil externe qui supprime puis réécrit un fichier, pendant qu'une découverte complète énumère le dossier, fait **disparaître** la photo : nouvelle photo, décision orpheline. Le danger existait (slice 002) ; l'usage de cette slice (modifier des mots-clés ailleurs, actualiser) le rend plus probable. Atomicité du remplacement par digiKam et ExifTool : **non vérifiée**. | Ne rien promettre de plus (fait : FR-026, quickstart §7). T034 le teste comme limite. Décider **plus tard, séparément**, du chantier « resserrer le retrait des photos disparues » (`specs/README.md`) avant de trier beaucoup de photos réelles. Aucun ajustement de code d'identité dans cette slice. |
| A2 | Dépendance sur une vérification | **MOYENNE** | `research.md` §1 ; `tasks.md` T002, T015 | Le comportement d'ImageIO quand XMP et IPTC **diffèrent** dans une même image n'est pas vérifié (la sonde du 2026-12-01 ne pouvait pas fabriquer le cas : ImageIO recopie `dc:subject` en IPTC à l'écriture). La règle « IPTC en repli seulement » repose sur `iio:hasXMP`, observé dans deux cas. | T002 bloque T015 (écrit dans `tasks.md`). Si ImageIO fusionne les deux, adapter le contrat (section 4) **avant** de coder, pas après. |
| A3 | Dépendance sur l'environnement | **MOYENNE** | `plan.md` Constitution Check ; `tasks.md` T047 | La lecture d'un sidecar dans un dossier choisi par le panneau système n'est vérifiable que dans l'application sandboxée : les tests ne sont pas sandboxés. Le signet donne l'accès au dossier et à ses descendants, ce qui devrait suffire ; non démontré. | Essai F10 du quickstart (§2), fait par l'utilisateur sur la copie isolée. Un échec ici serait signalé comme défaut, pas masqué. |
| A4 | Hypothèse sur les données réelles | BASSE | `spec.md` Assumptions | Par défaut, digiKam n'écrit pas les mots-clés dans les fichiers (`docs/01-etude-existant.md`, section 4). Des photos réelles peuvent n'avoir aucun mot-clé lisible ; cette slice, qui s'essaie sur fixtures, ne le dit pas. | Aucune action. Vérifier sur copies plus tard (`docs/03-plan.md`, section 5). Ne pas déduire de l'essai sur fixtures que « ça marche sur ma bibliothèque ». |
| A5 | Écart avec l'étude | BASSE | `plan.md` Écarts ; `research.md` §5 | Quatre écarts assumés : source en entier plutôt que champ par champ, non réglable ; absorption d'un mot-clé plat par la seule dernière composante ; `src_meta` réduite ; `written_by` absent. | Résolutions proposées écrites. À reconfirmer sur des fichiers réellement écrits par digiKam. |
| A6 | Couverture | BASSE | `spec.md` FR-007 ; `tasks.md` T024, T022 | « La grille apparaît avant la lecture » n'est pas éprouvable sur le vrai chronométrage hors écran ; le test utilise un indexeur suspendu et vérifie l'ordre des étapes. Le ressenti reste un essai de l'utilisateur. | Quickstart §1, étape 2. |
| A7 | Couverture | BASSE | `spec.md` FR-015 ; `contracts/filtre-mots-cles.md` §8 | Libellés d'accessibilité, annonce du changement de filtre et rendu réel de la liste ne se vérifient pas hors écran (même limite que la bannière d'erreur de la slice 002). | Limite ouverte déjà suivie ; non traitée ici. Pas d'essai VoiceOver déclaré. |
| A8 | Couverture | BASSE | `plan.md` F22 | Le comportement d'un XMP abîmé dans une image lisible est une **caractérisation**, pas une garantie : ImageIO peut le masquer (`research.md` §1). | Le test enregistre ce qui est rendu, sans l'ériger en règle. |
| A9 | Changement transversal | BASSE | `tasks.md` T018, T027, T036 | Trois changements touchent `AppModel` (phase de lecture, avance dans la grille affichée, actualisation sans réinitialisation). Les tests de la slice 002 dépendent de `select(libraryID:restart:)` et de `selectPhoto(after:)`. | Points d'arrêt T022, T033, T041 relancent `DecisionSelectionTests`, `DecisionGridTests`, `GridKeyboardTests`, `GridScrollTests`. |
| A10 | Périmètre | BASSE | `spec.md` Hors périmètre | Aucune collection, aucun filtre « sans mot-clé », aucune recherche libre : l'usage « retrouver Architecture » passe par la liste. Ce n'est pas un défaut. | Aucune. La création d'une collection intelligente viendra dans une slice suivante. |
| A11 | Vocabulaire | BASSE | `spec.md` ; `contracts/` | « Mot-clé » (utilisateur, étude) contre « tag » (études, tables `src_tag`). Les tables gardent les noms de l'étude ; l'interface dit « mot-clé ». | Documenté, pas une dérive. |
| A12 | Terminologie de limite | BASSE | `spec.md` Assumptions | La détection d'un changement repose sur taille et date ; une modification qui conserve les deux n'est pas vue. | Limite acceptée et écrite (`research.md` §4). |

Aucun constat critique ni élevé. **Aucune décision réellement bloquante** : A1,
A2 et A3 sont des risques suivis par des tâches ou par un essai précis, pas des
questions auxquelles il faudrait répondre pour commencer.

## Couverture des exigences

| Exigence | Tâches | Remarque |
|---|---|---|
| FR-001 formats | T003, T011, T015 | GIF et WebP : sidecar seulement (T011, F21) |
| FR-002 champs | T011, T015 | règle IPTC après T002 |
| FR-003 rattachement des sidecars | T012, T016 | |
| FR-004 sidecar bien formé | T011, T015 | F15 |
| FR-005 provenance | T005, T006, T008 | |
| FR-006 aucune écriture | T013, T021, T034 | empreinte du dossier |
| FR-007 hors thread, progression, annulation | T013, T017, T018, T024 | indexeur suspendu |
| FR-008 un fichier n'arrête pas les autres | T013 | |
| FR-009 états de lecture | T006, T014, T020 | |
| FR-010 à FR-013 consolidation | T004, T006, T011 | |
| FR-014 source effective | T006, T011, T014 | F11, F12 |
| FR-015 bloc | T014, T020, T032 | |
| FR-016 liste et saisie | T009, T023, T030 | |
| FR-017 filtre unique | T023, T026 | |
| FR-018 barre | T023, T029 | |
| FR-019 portée du filtre | T023, T026 | |
| FR-020 sélection et clavier | T023, T024, T031 | |
| FR-021 avance dans la grille affichée | T024, T027, T028 | |
| FR-022 filtre sans résultat | T023, T035, T038 | |
| FR-023 actualiser, ne pas relire | T013, T036, T037 | |
| FR-024 sélection et filtre conservés | T035, T036 | |
| FR-025 décisions intactes | T005, T013, T034 | |
| FR-026 identité | T034, T040 | limite testée, pas promesse |
| FR-027 mots-clés suivent la photo | T005 | |
| FR-028 aucun fichier écrit | T013, T021, T034, T042 | T042 refuse un dossier existant |
| FR-029 recalculable | T005, T034 | |
| FR-030 échec d'écriture | T035, T039, T018 | test avant implémentation |
| SC-001 | T023, T029 | 8 photos sur 29 |
| SC-002 | T011, T014 | matrice F01 à F22 |
| SC-003 | T011, T014 | |
| SC-004 | T013 | |
| SC-005 | T034 | |
| SC-006 | T013, T034, T035 | |
| SC-007 | T022, T024 | |
| SC-008 | T024 | |
| SC-009 | T034 | |
| SC-010 | T005 | liste des tables de `RelaunchTests` |

**Tâches sans exigence directe** : T001, T002, T003 (préparation), T010, T022, T033, T041 (points d'arrêt), T042 à T049 (clôture). Ce sont des tâches de préparation ou de clôture.

## Alignement avec la constitution 2.0.0

| Principe | Lecture |
|---|---|
| I. Trier et retrouver | Passe. « Retrouver » par mot-clé de fichier, essayable sans IA. |
| II. Native et autonome | Passe. ImageIO, Foundation, GRDB ; pas d'exiftool. |
| III. Originaux intacts | Passe. Lecture seule, contrat, test d'empreinte (SC-006). T042 écrit seulement dans un dossier temporaire neuf. |
| IV. Catalogue propre | Passe. Tables `src_` recalculables, provenance par valeur, `cull_` intactes, origines futures non créées. Quatre tables : voir `plan.md`, Complexity Tracking. |
| V. Lectures externes et interface réactive | Passe. Phase hors acteur principal, progression, annulation. |
| VI. Essais proportionnés | Passe. Fixtures générées ; essai manuel séparé ; caractérisation distinguée de la garantie. |

## Métriques

- Exigences fonctionnelles : 30 ; critères de réussite : 10 ; user stories : 3 ; tâches : 49 (toutes ouvertes).
- Couverture des exigences par au moins une tâche : 40 sur 40 (100 %).
- Marqueurs de clarification restants : 0. Doublons : 0. Contradictions : 0 (après la première passe).
- Décisions bloquantes : 0.

## Ce qui reste à faire avant le premier code

1. Relire `spec.md`, `plan.md`, `research.md`, les deux contrats et `tasks.md`.
2. T001 (base de 143 tests), puis T002 (levée de l'hypothèse XMP et IPTC), avant T015.
3. Aucune décision à fournir pour commencer. L'utilisateur peut cependant vouloir trancher plus tôt le chantier d'identité (A1), qui ne fait pas partie de cette slice.
