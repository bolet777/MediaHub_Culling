# Recherche — en-tête compact (slice 056)

## 1. Où sont les quatre blocs

**Décision** : ne pas déplacer la bande de période dans l'en-tête. Elle reste dans `KeywordFilterBar`, sous `library-header`. La hauteur « de la capture » est l'union des repères `library-header` et `keyword-filter-bar`.

**Constat** : `LibraryContent.header` (`LibraryWindow.swift`) empile déjà à 8 pt : titre, champ (`FilterSearchRow`), pastilles (`FilterChips`), bandeau (`ContentSearchResultHeader`). Le panneau d'état (`ContentSearchStatePanel`) est absent dès qu'une recherche est active. Le vide visible entre le champ et les pastilles n'est donc pas un panneau : c'est l'empilement (espacement 8, marges du champ, `.padding(.top, 5)` du bouton « Tout effacer », `.padding(.bottom, 12)` de l'en-tête). La bande de période est en dessous, avec `.padding(.bottom, 10)` sur `KeywordFilterBar`.

**Alternative écartée** : fondre la bande de vue dans `library-header`. Les tests de fenêtre minimale mesurent déjà la barre là où elle est ; la déplacer changerait des repères sans gain de présentation.

## 2. Un seul « Tout effacer »

**Décision** : le compositeur garde l'action `clearContentSearch` (les tests de modèle et le résumé parlé ne changent pas). La rangée nominale, uniquement rendue dans `FilterChips`, ne dessine plus ce bouton. Le bandeau `searchFailed` le garde, via `bannerActions`, avec le marqueur `content-search-clear`.

**Raison** : `clearAllFilters()` retire déjà les filtres et la recherche par contenu, et ne quitte pas la vue. La croix de la pastille retire seulement ce critère. Le second bouton orange répète un libellé visible (« Tout effacer ») pour une action plus étroite.

**Alternative écartée** : retirer l'action du modèle. Les tests de présentation (`actions.contains(.clearContentSearch)`) et le bandeau d'erreur en dépendent.

## 3. Rangée

**Décision** : dans `FilterChips`, pastilles puis le texte d'état (coche seulement si le segment affiché est « Analyse terminée » / `ContentSearchText.Analysis.finished`), puis un espace flexible, puis les actions nominales sauf `clearContentSearch`, un filet de 1 pt, puis le bouton global gris. Les autres actions (pause, analyser, actualiser) restent dans ce groupe, avant « Détails ». `ViewThatFits` existant replie ce groupe dans le menu « Détails » quand la largeur manque ; le bouton global reste dehors.

**Coche** : `checkmark`, `accessibilityHidden(true)`, teinte secondaire. Pas de nouvelle chaîne.

## 4. Carte « aucune correspondance »

**Décision** : `ViewThatFits` horizontal. Variante large : loupe pêche, filet, titre gras + sous-titre gris, pastille bordée à droite. Variante étroite : le bouton sous le texte. Aucun `.fixedSize(horizontal: false, vertical: true)`. Le texte a un `lineLimit` et se comprime dans la largeur proposée. La colonne de texte de la variante large a un `minWidth` modeste pour que `ViewThatFits` bascule avant d'écraser le bouton ; la variante étroite reste la taille minimale, afin que la fenêtre ne dépasse pas 1 020 × 640.

**Repères conservés** : `content-search-weak-banner`, `content-search-show-despite`. Le plafond `maxHeight: 56` est retiré s'il coupe la carte ; l'assertion de `testV04721` est alors relevée en gardant l'intention (le bandeau ne mange pas la fenêtre), et le changement est noté dans `verification.md`.

## 5. Bandes de vue

**Décision** : un composant `ScopeBar` + `ScopeExitButton` (flèche `arrow.right`, `QuietButtonStyle`, `fixedSize()` sur le bouton seulement, comme « Tout effacer »). Icônes décoratives, `accessibilityHidden(true)` :

| Vue | Icône |
|-----|--------|
| Période | `folder` |
| Collection | `square.stack` |
| Collection manuelle | `folder` |
| Personne | `person` |
| Note | `star` |
| Mot-clé | `tag` |

Texte existant, une ligne, troncature au milieu, infobulle existante. Le bouton de sortie garde son libellé et son `accessibilityLabel`. La collection manuelle garde en plus le bouton « retirer la photo ». Fond `Theme.card`, bord `Theme.separator`, coins arrondis. Pas de nouveau `LayoutMarker` : `note-filter-bar` et `note-filter-clear` restent sur la note.

**Alternative écartée** : recopier le style six fois. Un seul endroit évite un retour au bloc brun.

## 6. Hauteur

**Décision** : mesurer l'union `library-header` ∪ `keyword-filter-bar` sur la scène capture (recherche faible « eau », période mars 2024, fenêtre 1 280 × 800) avant et après. Resserrer les marges qui créent le vide (bouton, bas d'en-tête, bas de barre) sans descendre l'espacement de l'en-tête sous 8 pt, et sans augmenter la taille minimale de fenêtre (1 020 × 640).

## 7. Langues

**Décision** : aucune édition de `Localizable.xcstrings`. Les tests de largeur forcent `AppLanguage.apply(.en)` après le réglage français du harnais, puis le remettent. Phrases surveillées : « Show anyway », « Whole library », « Clear all », et les françaises correspondantes.
