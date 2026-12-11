# Data model : présentation ligne d'état (047)

Pas de nouveau schéma catalogue. Types **purs** dérivés de l'état existant.

## Entrées (lecture seule)

| Source | Champs utilisés |
|--------|-----------------|
| `AppModel` | `isContentSearchActive`, `contentSearch`, `contentSearchController?.lastCoverage`, `contentSearchWeakMatchPresentation`, `contentSearchAnalysisPresentation`, `contentSearchNewlyAnalyzedPresentation`, `contentSearchMigrationNotice` (hors ligne) |
| `ContentSearchPanelPresentation` | panneau sous champ (hors ligne active) |
| `CoverageReport` | `entriesInView`, `eligible`, `shown` |
| `ContentSearchAnalysisPresentation` | S0–S6 |
| `ContentWeakMatchPolicy` | seuil 20 % (via `lowSharePercent`) |

## `ContentSearchStatusLineModel` (à introduire)

```text
struct ContentSearchStatusLineModel: Equatable {
  enum PrioritySurface: Equatable { case line, priorityBanner(ErrorKind), weakBanner046 }
  enum ErrorKind: Equatable { case searchFailed, modelBlocked }
  var surface: PrioritySurface
  var chipTitle: String?
  var chipAccessibility: String
  var primarySegment: String          // un seul bloc texte
  var secondarySegment: String?       // ex. « Analyse terminée » accolé
  var showsProximitySummary: Bool
  var actions: [ContentSearchStatusAction]
  var accessibilitySummary: String
}
enum ContentSearchStatusAction: Equatable {
  case pause, resume, resumeDespiteSystem, analyze, refresh, details, clearContentSearch, openSettings
}
```

## Fonction de composition

```text
makeStatusLine(
  contentSearch: ContentSearchState,
  coverage: CoverageReport?,
  analysis: ContentSearchAnalysisPresentation?,
  weakMatch: ContentSearchWeakMatchPresentation.Output?,
  lowSharePercent: Int?,
  refreshOffer: Bool,
  truncated: Bool
) -> ContentSearchStatusLineModel?
```

Règles : implémentent [etats-et-priorites.md](contracts/etats-et-priorites.md) ; **aucune** logique réseau/modèle nouvelle.

## Popover

```text
struct ContentSearchDetailsPopoverModel: Equatable {
  var statusLineFull: String
  var countedRows: [(String, String)]
  var legacyHeader: [String]
  var controlActions: [ContentSearchStatusAction]
  var links: [detailsLimits, detailsAnalysisSettings]
}
```

## Marqueurs layout (tests)

| Nom | Rôle |
|-----|------|
| `content-search-status-line` | ligne unifiée |
| `content-search-limits-field` | ⓘ champ |
| `content-search-grid-show-more` | pied grille |
| `content-search-details-popover` | popover |

Supprimer ou déprécier marqueur `content-search-header` empilé une fois migré.

## Pied de grille

Réutiliser `ContentSearchDisplayWindow.canShowMore` ; vue `ContentSearchGridFooter` dans colonne centrale (sibling grille).