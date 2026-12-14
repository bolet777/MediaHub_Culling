# Modèle — en-tête compact (slice 056)

Aucun état nouveau, aucune table. La slice ne fait que présenter des valeurs déjà calculées.

## Rangée de filtres

| Champ | Source actuelle | Présentation |
|-------|-----------------|--------------|
| Pastilles | `model.filterChips` | à gauche, croix inchangée |
| Segment d'état | `ContentSearchStatusLineModel.primarySegment` / `secondarySegment` | à côté des pastilles. Coche si le segment vaut `ContentSearchText.Analysis.finished` |
| Actions nominales | `actions` sauf `clearContentSearch` quand le bouton global est affiché | à droite, avant le filet |
| Tout effacer global | `clearAllFilters()` | un seul bouton gris, marqueur `filters-clear-all`. Retire les filtres et la recherche ; la vue reste |
| Effacement d'erreur | `clearContentSearch` dans `bannerActions` pour `.searchFailed` | marqueur `content-search-clear`, inchangé |

Le compositeur continue d'ajouter `clearContentSearch` au modèle. Seul le dessin de la rangée nominale le masque.

## Bandeau de correspondance faible

| Champ | Source | Présentation |
|-------|--------|--------------|
| Titre | `bannerTitle` | gras, texte catalogue |
| Sous-titre | `bannerSubtitle` | gris, texte catalogue |
| Bouton | `showDespiteButton` | pastille bordée ; `setContentSearchShowDespiteWeakMatch()` |
| Icône | aucune donnée | loupe décorative |

Large : bouton à droite du texte. Étroit : bouton dessous. Repères `content-search-weak-banner` et `content-search-show-despite`.

## Bande de vue

Même disposition pour période, collection, collection manuelle, personne, note et mot-clé.

| Champ | Contrainte |
|-------|------------|
| Texte | chaîne déjà produite (`PeriodText.bar`, `CollectionText.bar`, etc.), une ligne, troncature au milieu |
| Infobulle | celle déjà posée (`help`), sinon aucune nouvelle |
| Accessibilité | libellé déjà posé sur le texte et sur le bouton de sortie |
| Sortie | action déjà branchée (`leavePeriod`, `leaveCollection`, `leavePerson`, `clearNoteFilter`, `clearKeywordFilter`) |
| Accessoire | collection manuelle : le bouton retirer la photo reste, à côté de la sortie |

Pas de transition d'état nouvelle : quitter la vue et effacer les filtres restent deux gestes distincts.
