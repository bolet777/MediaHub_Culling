# Vérification — slice 047

**Date** : 2026-12-11  
**Périmètre** : partie 1 (T010–T033) + partie 2 (T011, T040–T042, T050, T060–T061).

## Build & tests (shell propre, sans `MEDIAHUB_*`)

| Commande | Résultat |
|----------|----------|
| `swift build` | OK |
| `swift test` (complet) | OK — **MediaHubCullingTests** : 1024 exécutés, 19 ignorés, 0 échec ; **CullingMediaTests** : 771 / 62 ignorés / 0 échec ; **CullingCoreTests** : 477 / 0 ignoré / 0 échec |
| `./Scripts/run-app.sh --build` | OK → `.build/app/MediaHubCulling.app` |
| `codesign --verify --deep --strict` sur le `.app` | OK |

Commit de clôture code : voir `git log` (message `feat(recherche): zone d'état unifiée sous la barre de recherche (047)`).

## Matrice présentation (V-047-01…13)

- `ContentSearchStatusLinePresentationTests` : vert (dont V-047-08 P1a × weak 046).

## Layout (V-047-20…23)

- `ContentSearchStatusLineLayoutTests` : ligne `content-search-status-line` ≤ 32 pt (1020×640, 720×640) ; bandeau faible ≤ 56 pt si présent ; menu `content-search-details-menu` si `ViewThatFits` compact.
- `ContentSearchLayoutTests` : V-047-23 — `content-search-limits-field` en mode Contenu uniquement.
- `ContentSearchChromeTests` : vert (régression hauteur en-tête).
- `ContentSearchLimitsLayoutTests` : feuille Limites / popover Détails sans grossir l'en-tête.

## Textes (T011)

- Nouveaux libellés : `limitsFieldAccessibility`, `Details.analyzed`, `Details.limitsLink`, `Details.analysisSettingsLink`, `StatusLine.detailsMenu`.
- Zone d'état : pas de « non analysées » ni « restantes » sur les chaînes de résumé testées (`ContentSearchTextTests.testStatusLineAndDetailsCopyForSlice047`).

## Hauteur ligne (mesure layout tests)

- Avant refactor (042) : en-tête empilé (couverture + analyse + pastilles + Limites + pagination) — ordre de grandeur > 28 pt sur plusieurs lignes.
- Après 047 : marqueur `content-search-status-line` cible 24–28 pt (`minHeight` 24, `maxHeight` 28) ; tests assert ≤ 32 pt ; bandeaux 046 / erreur hors ligne nominale.

## Livré partie 2

- **Détails** : popover (`content-search-details-popover`) — comptes, ETA, pause/reprise, liens Limites et Réglages d'analyse ; menu « Détails ▾ » si largeur insuffisante.
- **Limites** : ⓘ dans le champ Contenu ; plus de bouton sous l'en-tête.
- **Afficher 200 de plus** : pied grille (`content-search-grid-show-more`).
- **Migration 045** : plus de bandeau sous le champ ; notice + retrait en Réglages › Avancé ; point cuivre sur Réglages si `redundantImport`.

## Reste

- **T062** : essai manuel [checklists/essai-manuel.md](checklists/essai-manuel.md) (VoiceOver, migration réelle, pagination > 200).