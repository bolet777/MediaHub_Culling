# Inventaire — migration des textes (post slice 050 lots F et A)

**Date** : 2026-12-13 (post-correctifs clôture 050)  
**Méthode** : cliquet `LocalizationLiteralCeilingTests` + `Scripts/measure-localization-literals.py` → `Tests/Support/localization-literal-ceiling.json`.

## État slice 050 (lots F et A) — fait (correctifs clôture)

| Lot | Statut | Plafond littéraux (cliquet) |
|-----|--------|-----------------------------|
| **F** — `CullingCore` / `CullingMedia` | Fait (codes + pont app ; exemptions techniques nommées dans le JSON) | **0** sur tous les fichiers non exemptés |
| **A** — décisions, notes, groupe | Fait | **0** (fichiers listés ci-dessous) |

Fichiers lot **A** à plafond **0** : `DecisionCommandBar.swift`, `RatingText.swift`, `GroupActionText.swift`, `DecisionMarkStyle.swift`, `DecisionPanel.swift`.

### Baseline cliquet pour 051/052

| Métrique | Valeur |
|----------|--------|
| Total littéraux français comptés | **697** |
| Fichiers avec plafond > 0 | **37** / 227 |
| **051** (lots **B + D**) | **436** |
| **052** (lots **C + E + G**) | **261** |

Principaux restes : `ContentSearchText.swift` (**139**), `RelocationProposalViews.swift` (**97**), `FilterBar.swift` (**43**), `MediaHubCullingApp.swift` (**40** — lot G).

## 1. Enums et fichiers de texte (`MediaHubCulling`) — historique pré-050

| Fichier / enum | Clés estimées | Notes |
|----------------|---------------|--------|
| `GroupActionText` | ~35 | Beaucoup de pluriels / accords ; pilote partiel 049 |
| `RatingText` | ~15 | Participes ; pilote `notesCleared` |
| `DecisionRatingCopy` + `DecisionCommandBar` | ~80 | Aide, états note, écriture fichier |
| `DecisionAction.label` | 4 | **Migré** (catalogue) |
| `ContentSearchText` | ~120 | Lignes d’état, détails, interdits `forbiddenWords` |
| `FilterBarText` | ~40 | Compteurs, messages filtres |
| `KeywordFilterText` / `KeywordRefreshText` | ~45 | IPTC, actualisation |
| `CollectionText` / `ManualCollectionText` | ~50 | Sidebar collections |
| `PeopleText` | ~35 | |
| `PeriodText` | ~30 | |
| `RelocationText` / `RelocationProposalViews` | ~40 | Dates via `AppLocale` |
| `LibraryText` / `LibraryActivityText` | ~25 | |
| `ViewerText` | ~40 | `forbiddenWords` (logique métier) |
| `CompareText` | ~25 | `forbiddenWords` |
| `PickSyncText` / `PhotoDragText` | ~20 | |
| `NoteFilterText` | ~15 | |
| `InspectorFooter` / pieds / chrome | ~15 | Pilote `InspectorFooter.settingsButton` |
| `Text("…")` / `.help` dispersés | ~50 | Fichiers : `LibraryWindow`, `FilterBar`, `DecisionCommandBar`, `CollectionSidebar`, etc. |
| Messages `notice` / `keywordError` / `decisionError` dans `MediaHubCullingApp` | ~35 | Souvent `error.localizedDescription` en cause |
| **Sous-total UI** | **~650–750** | |

`Format.photoCount` : **migré** (catalogue pluriel).

## 2. Texte visible dans `CullingCore` / `CullingMedia` (→ codes en 050)

| Zone | Exemples | Action 050 |
|------|----------|------------|
| `TechnicalFailureText`, `TechnicalJob.label` | Libellés progression technique | Codes + traduction dans l’app |
| `HEICNoteContainer.message` / `TechnicalCopy` | Messages structure fichier | Idem |
| `CapturePairText` | Paires RAW/JPEG | Idem |
| `FilterCriteria.title`, `Decision`, `Collection`, `RatingSync` | Titres / libellés modèle | Idem |
| Erreurs `localizedDescription` exposées | Chaînes système FR | Mapper vers clés catalogue ou codes |

**Clés estimées** : ~25–40 côté core/media aujourd’hui.

## 3. Dépendances logique ↔ texte affiché (audit initial)

| Lieu | Risque | Piste 050 |
|------|--------|-----------|
| `PhotoPreview.swift` | `.localizedCaseInsensitiveContains("pris en charge")` | Constante / code format, pas le libellé UI |
| `ViewerText` / `CompareText` / `ContentSearchText` / `TechnicalJob` | `forbiddenWords` teste du texte rendu | Codes interdits ou liste hors catalogue |
| Tests (~3 300 lignes FR) | Assertions sur phrases exactes | Garder locale `fr` forcée + clés stables |
| Contrats `contracts/*.md` | Phrases françaises normatives | Référencer clés catalogue ou copier FR comme référence |

## 4. Scripts shell et specs « en français »

| Élément | Rôle inventaire |
|---------|-----------------|
| `Scripts/run-app.sh`, `install-app.sh`, `embed-*.sh` | Messages stderr/stdout FR — hors migration 050 (utilisateur) |
| `specs/**/contracts/*.md`, checklists | Français exigé pour relecture humaine |
| `Tests/README.md` | Descriptions de profils en français |

## 5. Découpage proposé pour la slice 050

| Lot | Périmètre | Clés ~ |
|-----|-----------|--------|
| **A** | Décisions, note, groupe (`Decision*`, `RatingText`, `GroupActionText` restant) | 120 |
| **B** | Filtres, sidebar, collections, personnes, périodes | 180 |
| **C** | Recherche par contenu (`ContentSearch*`, analyse, inspecteur recherche) | 150 |
| **D** | Relocalisation, bibliothèque, explorations, technique visible | 100 |
| **E** | Viewer, comparaison, drag, divers `Text` / `.help` | 120 |
| **F** | `CullingCore` / `CullingMedia` → codes + pont `L10n` | 40 |
| **G** | Messages d’erreur / notices `MediaHubCullingApp` | 40 |

Ordre recommandé : **F** (règle « pas de texte dans core/media ») en parallèle du début de **A**, puis **A → B → C** (forte densité de tests).

## 6. Backlog slice 053 (anglais et finition locale)

| Sujet | Détail |
|-------|--------|
| Valeurs `[TEST en]` | Remplacer par la traduction anglaise produit dans `Localizable.xcstrings` ; déclarer `en` dans `CFBundleLocalizations`. |
| `L10n.locale` et `AppLocale.formatting` | Une seule source de vérité (langue affichée + formats dérivés), sans divergence silencieuse. |
| `Format.bytes` / `ByteCountFormatter` | Aligner sur la locale de l'application, pas la locale système brute. |
| `forbiddenWords` | Remplacer les listes de textes affichés par des codes ou règles hors catalogue (cf. § 3). |