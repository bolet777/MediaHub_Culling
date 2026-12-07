# Research: Section Note compacte

**Date** : 2026-12-07  
**Constitution** : 2.10.0  
**Maquette** : [`Maquette/droite-compact.png`](../../Maquette/droite-compact.png) (deux états sur une planche ; libellés « ÉCRITURE CONFIRMÉE », « FORMAT NON PRIS EN CHARGE » et « 2e clic » hors application).

## 1. Inventaire UI actuel

| Zone | Fichier | Rôle |
|------|---------|------|
| Panneau une photo | `DecisionPanel.swift` | Passe `compactRating: true`, caption, différence, file write flags à `DecisionCommandBar` |
| Barre décision + note | `DecisionCommandBar.swift` | `DecisionRatingRow` compact : titre, étoiles, `N/5`, carte différence, ligne stockage ; `FileWriteRow` en dessous |
| Groupe | `GroupActionPanel.swift` | `DecisionCommandBar` sans compact : étoiles + légende, bouton release dans le corps non compact |
| Textes | `DecisionRatingCopy`, `FileWriteCopy`, `NoteFilterText`, `NotePanelPresentation` | Statuts, résolution, captions |
| Vignettes | `PhotoGrid.swift` → `ThumbnailStarClick` | Bascule 1→sans note |
| Modèle | `MediaHubCullingApp.swift` | `rate`, `releaseNote`, write/restore/grant, `selectedFileWriteCaption`, `ratingConflictText` |

## 2. Écart parité étoiles

- **Vignettes** : `ThumbnailStarClick.value(clicked:current:)` — reclic sur 1 retire la note (`StarGridTests.testClickingAStarRatesTheSelectionAndClearsOnlyARepeatedOne`).
- **Inspecteur** : `starButton` appelle toujours `rate(PhotoRating(rank))` — **pas de bascule**.

**Décision** : réutiliser `ThumbnailStarClick` (ou extraire un helper partagé dans `MediaHubCulling`) pour tous les clics d’étoiles inspecteur. Ne pas dupliquer la logique.

## 3. Cartographie ancien → nouveau

| Aujourd’hui | Demain (compact) |
|-------------|------------------|
| `Text(fraction)` « N / 5 » | Supprimé |
| Carte cuivre « Notes différentes » | Statut S12 + menu Résoudre (A7/A8) |
| `storageLine` lock / explanation | Statut court + ⓘ |
| `FileWriteRow` boutons | Menu A1–A5 |
| `releaseButton` sous étoiles (mode non compact groupe) | Menu A6 ; groupe peut garder lien ou menu |
| `ratingConflictText` sous panneau | Intégré au statut S11 + détail ⓘ |
| `help()` survol seul | ⓘ + help secondaire |

## 4. Logique de statut (pure)

Proposer `NoteCompactStatus` (nom provisoire) dans `MediaHubCulling` :

**Entrées** : `DisplayedNote`, `FileWriteRecord?`, `ExternalNote`, `RatingSyncState?`, `ratingConflictText`, `noteDifference`, flags `canWrite`, `needsGrant`, `showsActivation`, `writeInFlight`, extension écrivable.

**Sortie** : `StatusLine` : `id` (S0–S19), `icon`, `shortLabel`, `detailText`, `menuActions` (liste d’IDs A*).

Règles de priorité : voir `contracts/statuts.md`. Les phrases longues restent produites par `FileWriteCopy.caption` et alliés — le mapper ne réinvente pas le texte juridique d’écriture.

## 5. Tests existants à étendre

- `StarGridTests` : référence parité.
- `FileWriteModelTests` : écriture, restore, sans note.
- `NoteFilterModelTests` : affichage, release.
- Disposition : nouveau fichier type `NoteCompactLayoutTests.swift` (même approche que `InspectorLayoutTests`).

## 6. Risques

| Risque | Mitigation |
|--------|------------|
| Faux succès fichier | Tests sur S7 vs S11/S12 ; ne pas appeler `storage(.lock(writtenInFile))` si conflit |
| Actions cachées | Checklist actions ; entrées menu désactivées visibles ou regroupées |
| Focus clavier cassé sur grille | Après `rate`, garder `requestGridFocus()` |
| Régression groupe | Pas de `showsFileWrite` dans groupe |

## 7. Hors périmètre confirmé

Pas de changement `CullingMedia/RatingFileWrite`, `RatingSyncRules`, sandbox, scripts `run-app.sh` / `install-app.sh`.