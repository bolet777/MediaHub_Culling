# Research — slice 050 (lots F et A)

**Date** : 2026-12-13  
**Périmètre** : codes structurés dans `CullingCore` / `CullingMedia` ; catalogue + pont `L10n` dans `MediaHubCulling` ; lot A (décisions, notes, groupe).

## Lot F — choix par zone

| Zone | Côté bibliothèque | Traduction app (`L10n` / `LibraryL10n`) |
|------|-------------------|----------------------------------------|
| `DecisionChoice`, `FileFormat.title` | Clés `DecisionChoice.*.title`, `FileFormat.*.title` | `L10n.text` |
| `FilterCriteria.summary`, `starsTitle` | Supprimés du core ; logique d’assemblage dans `FilterCriteriaL10n` | Clés `FilterCriteria.*` avec arguments |
| `CollectionRule.displayText` | Supprimé ; `CollectionRuleL10n.displayText(_:)` | Clés `CollectionRule.*` |
| `CapturePairText`, `CoupleWriteReport` | Enums `CapturePairCopyKey`, états `CoupleWriteReport` sans `text` FR | `CapturePairL10n` |
| `RatingSync.sentence` | `RatingConflictFacts` structurée | `RatingSyncL10n.sentence` |
| `KeywordWriteReconcile` libellés sources | `KeywordSourceLabel` enum | `L10n.text` |
| `GroupRatingSummary.mixedPhrase`, `starName` | Comptes seulement ; phrases dans `GroupRatingL10n` | pluriels catalogue |
| `TechnicalFailureText` | `(code:)` uniquement ; plus de `text` FR persisté | `TechnicalL10n.failureMessage(code:detail:)` |
| `TechnicalCopy`, `TechnicalChipRules` badges | `TechnicalChipLevel`, `TechnicalStatusKey`, etc. | `TechnicalL10n` ; **builder déplacé** vers `MediaHubCulling` |
| `TechnicalPresentation` | Champs structurés (`TechnicalNotice`, `TechnicalDetailLine`) | `TechnicalL10n.render` pour SwiftUI |
| `HEICNoteRefusal.message` | `Code.localizationKey` (`HEICNoteRefusal.*`) + `detail` ; bilan : clé dans `diagnostic` | `HEICNoteL10n.localizedDiagnostic` ; tests media : `Tests/Support/HEICNoteRefusalFrench.swift` |
| `ContentSearchWeakMatchText` | `ContentWeakMatchCopyKey` ; `Output` expose les clés | `ContentSearchL10n` + relais `ContentSearchText.WeakMatch` ; bannière UI : `ContentSearchL10n.WeakMatchPresentation` |
| `SemanticModelLaunch`, `EmbeddedSemanticPackageGuard` | `SemanticModelNotice` sur les issues `damaged` / `invalid` / `reimportRequired` | `ContentSearchL10n.semanticNotice` |
| `Discovery` reprise note | `DiscoveryFailureReason.ratingResumeFailed` (autres : `unexpected`) | `ContentSearchL10n.discoveryFailureMessage` |
| `KeywordFileWrite` | `KeywordWriteFailureKind` sur `KeywordFileOutcome` | `KeywordWriteL10n.failureMessage` (catalogue + mots-clés catalogue) |
| `TechnicalReadingAction.title` | Cas enum | `TechnicalL10n` |
| `TechnicalIndicators.statement` | Clé catalogue | `L10n` |

### Hors lot F (listés pour 051/052)

- `TechnicalCopy.forbiddenWords`, `ViewerText.forbiddenWords`, `CompareText.forbiddenWords`, `ContentSearchText.forbiddenWords` — logique métier, pas le catalogue.
- Messages internes HEIC (`throw HEICNoteRefusal(..., detail)`) : diagnostics techniques (exemption cliquet `heic_internal_diagnostics`) ; l’écran passe par `FileWriteCopy.blocked.detail` → `HEICNoteL10n.localizedDiagnostic(detail)` qui ne rend que les clés catalogue `HEICNoteRefusal.*` (`MediaHubCullingApp` ~4019).
- `SemanticModelStore.onStep` : migré slice 050 — `SemanticModelImportStep` + `ContentSearchL10n.importStep` (plus de chaînes FR dans le store).

### `PhotoPreview` — logique ↔ texte

`unsupported` : compare `TechnicalNotice.isUnsupportedFormat` (code `unsupported` / refus format) au lieu de `localizedCaseInsensitiveContains("pris en charge")`.

## Lot A — clés

Enums migrés intégralement vers `Localizable.xcstrings` : `DecisionRatingCopy`, `DecisionChoiceCopy`, `FileWriteCopy`, `RatingText`, `GroupActionText` (reste), `DecisionMarkStyle` (accessibilité), littéraux SwiftUI des fichiers décision/groupe.

Raccourcis et textes affichés inchangés ; une clé = un message complet ; pluriels via variations.

## Cliquet (correctif clôture)

- Scanner : **tous** les littéraux `"…"` dans `Sources/MediaHubCulling`, `CullingCore`, `CullingMedia` (`LocalizationLiteralScanner`), hors commentaires, hors `L10n.*`, hors marqueurs techniques (`accessibilityIdentifier`, `String(format:)`, littéraux avec `\(...)` sans accent, etc.).
- Mesure : `Scripts/measure-localization-literals.py` → `localization-literal-ceiling.json` + bloc `exemptions` (justification par id).
- **Référence 051/052** : **697** littéraux, plafonds par fichier ; lots **F** et **A** forcés à **0** (hors fichiers exemptés nommément).
- Exemptions techniques (lot F, non UI) : `HEICNoteWriter` / `HEICNoteXMP` / `HEICNoteContainer`, `MetadataReader`, `TechnicalJob` (forbidden words), `KeywordWriteFailureKind` (table legacy DB), erreurs `Catalog*.invalidRead`, `RatingFileWrite` (parse + diagnostic NSError), `TechnicalAnalysisConversion.specimen`.

## §3 — Audit français restant Core/Media → écran

| Source | Texte | Atteint l’écran ? | Action 050 |
|--------|-------|-------------------|------------|
| `HEICNoteRefusal.detail` | français technique dans `throw` | Oui, via `bilan.diagnostic` → clé catalogue ou `HEICNoteL10n` | Codes + clés ; `detail` brut **non** affiché si non mappé |
| `MetadataReader.unreadable(String)` | message parse | Non (agrégé / codes côté app) | Exemption cliquet |
| `SemanticModelImportStep` | — | Oui (barre d’étape import) | Codes + `ContentSearchL10n` |
| `EcritureFailure` / `BilanEcriture.diagnostic` | souvent `error.localizedDescription` (système) | Partiel (détail technique) | Cause **système** explicitement tolérée ; motif enum via L10n app |
| `KeywordWriteFailureKind.legacyFrenchToKind` | anciennes valeurs FR | Non (lecture seule) | Exemption cliquet (tolérance sans migration SQL) |

## Persistance texte — audit app (`grep` setters / SQL)

| Colonne / API | Avant 050 | Après 050 |
|---------------|-----------|-----------|
| `cull_keyword.failure_reason` | phrases FR (`accès`, `vérification`, `KeywordWriteL10n…`) | `KeywordWriteFailureKind.storageCode` ; lecture `fromStored` + `KeywordWriteFailure.unknown` |
| `file_write.failure` (et assimilés) | déjà `FileWriteFailure.rawValue` | inchangé (codes) |
| `semantic_index.failure_reason` | codes anglais techniques | inchangé ; pas de phrase FR produite par l’app |
| Autres `set*…"français"` dans `MediaHubCulling` | — | **aucune** occurrence accentuée trouvée dans les setters catalogues (audit 2026-12-13) |