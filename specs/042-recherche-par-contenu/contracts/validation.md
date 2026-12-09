# Contrat : validation (matrice de preuves)

Chaque ligne est une preuve **automatisée avec doubles** sauf mention. Les tâches sont dans [tasks.md](../tasks.md). Les essais avec le vrai paquet et les essais graphiques sont **distincts** et listés à part.

| ID | Garantie | Preuve | FR / US |
|---|---|---|---|
| V-01 | Moteur du tokenizer : Viterbi, inconnu, troncature à 64, remplissage par 1, texte vide, ponctuation seule | `MSigLIPTokenizerEngineTests` (petit modèle synthétique) | FR-020 |
| V-02 | Égalité exacte des identifiants avec la référence | `MSigLIPTokenizerGoldenTests` (références versionnées ; vrai `tokenizer.json` opt-in) | porte T008 |
| V-03 | Manifeste de texte : absent, illisible, version inconnue, couplage faux (espace, révision, dimension, normalisation), précision non fp16 | `SemanticTextBundleTests` | FR-010, US2 |
| V-04 | Confinement : `..`, chemin absolu, lien symbolique sortant | `SemanticTextBundleTests`, `SemanticModelStoreTests` | FR-010 |
| V-05 | Artefact altéré ou manquant refusé **avant** `MLModel` | `SemanticTextBundleTests` | FR-010 |
| V-06 | Import : réussite, refus sans effet sur l’ancien paquet, annulation, interruption (staging ignoré puis nettoyé), disque insuffisant (injecté) | `SemanticModelStoreTests` | FR-010, US2 |
| V-07 | Contrôle de fidélité : trois phrases, vecteurs attendus, échec refusé | `SemanticTextSelfCheckTests` (double) | FR-010 |
| V-08 | Aucune connexion réseau : entitlements, absence de `URLSession`/`NWConnection`/`NWPathMonitor` dans les sources ajoutées | `SemanticEntitlementTests` (existant) + `ContentSearchNoNetworkSourceTests` | FR-011 |
| V-09 | Lecture en bloc ≡ `servedEmbeddingRecord` sur jeu mixte | `SemanticSearchCorpusTests` | FR-005, US4 |
| V-10 | Jeton d’invalidation du corpus ; autre catalogue, autre espace jamais utilisés | `SemanticSearchCorpusTests` | FR-005 |
| V-11 | Plafond de 130 000 : refus sans matrice | `SemanticSearchCorpusTests` (plafond injecté) | FR-019 |
| V-12 | Balayage exact : (1) `testTopKMatchesScalarReference` — même pipeline `vImage` + `cblas_sgemv` que la prod, tolérance 5·10⁻⁴ ; (2) `testTopKRankOrderMatchesIndependentDoubleReference` — référence indépendante (FP16 → `Double`, produit scalaire en `Double`) : même ensemble top-K, scores par ligne à tolérance, ordre imposé seulement entre paires dont l’écart de score indépendant dépasse la tolérance ; départage par chemin, top-K, k > n. | `ExactScanTests` | FR-006 |
| V-13 | Classement par entrées : filtrer d’abord, aucun fichier filtré ne revient, coupe à 200, moins de 200, égalités | `ContentRankingTests` | FR-004, FR-006 |
| V-14 | Cinq situations de couple, comptages `E + Σ = T` | `ContentRankingCoupleTests` | FR-005, US4 |
| V-15 | Péremption : fichier remplacé, vecteur d’un autre espace, bibliothèque masquée, photo absente | `ContentRankingStalenessTests` | FR-005, US4 |
| V-16 | Contrôleur : vingt requêtes rapprochées, la dernière gagne, résultat périmé jamais publié, annulation au changement de bibliothèque, chargement du modèle annulable | `ContentSearchControllerTests` | FR-018 |
| V-17 | Intégration `recomputeDisplayedPhotos` : vue + filtres + classement, sélection conservée ou vidée, retrait de pastille, sens de tri enregistré inchangé, caractérisation sans recherche **inchangée** | `ContentSearchModelTests`, `ContentSearchCharacterizationTests` | FR-003, FR-004, FR-009 |
| V-18 | Chaîne réelle : encodeur de texte Core ML + tokenizer + corpus de 32 images : concordance des rangs avec la référence Python | `ContentSearchRealModelOptInTests` (**opt-in**, variables `MEDIAHUB_SEMANTIC_MODEL_ROOT`, `MEDIAHUB_SEMANTIC_CORPUS_IMAGES`) | US6 |
| V-19 | Grille : flèches bornées, `P R X U`, avance bornée, ⌘A, glisser, aperçu | `ContentSearchGridTests` (glisser : `testDragOfferCarriesRankedDisplayedPhotos` ; aperçu/vue agrandie : `testViewerNavigatesWithinRankedResults` hors fenêtre complète — pas de dépôt réel en collection ni VoiceOver) | FR-015, US5 |
| V-20 | Disposition à 1 020 × 640 : champ, pastille, en-tête, panneau d’état, note de limites | `ContentSearchLayoutTests` | FR-012 |
| V-21 | Textes : aucun mot interdit, aucun nombre de similarité, tous les états ont un texte | `ContentSearchTextTests` | FR-007, FR-012 |
| V-22 | Collection intelligente indisponible pendant la recherche, de nouveau disponible après retrait | `ContentSearchModelTests` | FR-016 |
| V-23 | Aucune écriture : octets des photos, lignes `cull_*`, `src_*`, `ai_*` identiques avant/après | `ContentSearchNoWriteTests` | FR-017 |
| V-24 | Analyse depuis l’interface : démarrage explicite, progression, annulation, aucun démarrage automatique | `ContentSearchAnalysisTests` | FR-013, US3 |
| V-25 | Résultat figé, « Actualiser », mention des nouvelles analyses, sélection conservée | `ContentSearchRefreshTests` | FR-008, US3 |
| V-26 | Modèle déchargé après inactivité (horloge injectée), rechargé à la requête suivante, libéré au retrait | `SemanticTextEncoderLifecycleTests` | FR-019 |
| V-27 | Mode « Nom » inchangé (frappe filtre, aucune requête de contenu) | `FilterBarModelTests` existants **inchangés** + `ContentSearchModeTests` | FR-001 |

## Mutations ciblées (copie jetable, constitution VI)

Réservées aux protections critiques ; restauration et SHA-256 contrôlés.

| ID | Mutation | Doit être détectée par |
|---|---|---|
| M1 | Classer toute la bibliothèque puis filtrer (inverser temps 2 et 4) | V-13 |
| M2 | Servir un vecteur sans `binding.matches` | V-09, V-15 |
| M3 | Copier le score du JPEG sur le DNG d’un couple séparé | V-14 |
| M4 | Publier un résultat plus ancien après un plus récent | V-16 |
| M5 | Écrire `librarySortDirection` en choisissant « Proximité » | V-17 |

## Essais que la suite automatisée ne couvre pas (à dire dans verification.md)

- Vrai paquet, vrai `tokenizer.json`, vraies images : V-02 (opt-in, corpus complets) et V-18.
- Qualité en français sur photos réelles, sur copies de laboratoire ; **jamais** sur photothèque personnelle sans accord (principe VI).
- Rendu réel (pastille, panneau, en-tête, état atténué pendant calcul), VoiceOver, Tab réel.
- Mesures de latence et de mémoire : [measures.md](../measures.md) à créer (T036) ; Mac 8 Gio **non mesuré**.
- HEIC, DNG seul : hors périmètre.
