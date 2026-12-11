# Plan d'implémentation : UX zone d'état recherche

**Branch** : `047-ux-zone-etat-recherche`  
**Spec** : [spec.md](spec.md)  
**Date** : 2026-12-11

## Résumé technique

Introduire `ContentSearchStatusLineModel` + vue `ContentSearchStatusLine` ; **remplacer** l'empilement `ContentSearchResultHeader` par ligne + bandeaux prioritaires ; déplacer limites, pagination, migration ; convertir feuille Détails en popover. **Aucun** changement `ContentRanking`, `ContentWeakMatchPolicy`, coordinateurs 044.

## Contexte technique

| Élément | Choix |
|---------|--------|
| Fichiers touchés | `FilterBar.swift`, `LibraryWindow.swift`, `ContentSearchText.swift`, nouveau fichier présentation ligne, pied grille (LibraryWindow ou grid host) |
| Hors périmètre | `.vendor`, modèles, index, politique weak match, 048 |
| Tests | Présentation pure + layout hors écran |
| Risque layout | Commentaires `ContentSearchChromeTests` / pas de `fixedSize` vertical |

## Phases

1. **Textes & contrat** — ajuster `ContentSearchText` (libellés interface.md) ; étendre `allUserFacingStrings`.
2. **Présentation pure** — `ContentSearchStatusLineModel.make` + tests table-driven V-047-01…13.
3. **UI ligne** — remplacer `ContentSearchResultHeader` VStack par ligne ; conserver bandeau 046.
4. **Popover Détails** — `NSPopover` ou `.popover` SwiftUI macOS ; retirer `.sheet` détails.
5. **Champ ⓘ** — `FilterSearchField` ; retirer bouton Limites zone.
6. **Pied grille** — bouton show more.
7. **Migration** — retirer `LibraryWindow` bannière ; badge Réglages (Q-047-2).
8. **Layout & régression** — V-047-20…23, suite §3 validation.md.

## Ordre des tâches

Voir [tasks.md](tasks.md) — **T010** (présentation pure) avant **T020** (UI) ; **T030** (textes) en parallèle possible.

## Risques

| Risque | Mitigation |
|--------|------------|
| Régression hauteur fenêtre | Chrome tests + mutation |
| VoiceOver trop verbeux | `accessibilityElement(children: .contain)` sur ligne |
| Popover focus macOS | essai manuel checklist |
| Conflit Header.truncated vs spec raccourcie | popover porte le détail T/E |