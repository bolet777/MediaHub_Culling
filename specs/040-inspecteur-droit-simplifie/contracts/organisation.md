# Contrat : sections d’organisation

Références : C-50 à C-59 de [correspondance.md](correspondance.md). Slices d’origine : 035 (structure), 036 (mots-clés), 015 (indicateurs), 040 ne change aucun contenu.

## Ordre et en-têtes

| Rang | Section | Marqueur | Titre | Résumé fermé | Action sur l’en-tête |
|---|---|---|---|---|---|
| 1 | Mots-clés | `keywords` | « Mots-clés » | pastilles, « +N », compteur | « + » (sélecteur de 036) |
| 2 | Collections | `collections` | `ManualCollectionText.panelTitle` | pastilles, « +N », compteur | « + » (menu des collections manuelles) |
| 3 | Personnes | `people` | `PeopleText.panelTitle` | pastilles, « +N », compteur | aucune |
| 4 | Détails techniques | `technical` | `TechnicalCopy.title` | résumé de lecture existant | aucune |

Les en-têtes sont des `InspectorLine` (hauteur 32 pt, chevron, focalisables, liseré cuivre). Le « + » est une zone distincte de 28 × 28 pt au moins, qui **ne déplie ni ne replie**.

## Contenu déplié

Inchangé pour chaque section : mêmes cartes, pastilles, retrait de collection par pastille, phrases de lecture, avertissements, `KeywordPicker`, « Nouvelle collection… », mesures techniques, « Détails du calcul », « Lire les indicateurs », « Recalculer les indicateurs », « Lecture en cours… », « Annuler la lecture », progression et refus.

## Sélection multiple (C-53)

| Section | Comportement |
|---|---|
| Mots-clés | comme 036 pour plusieurs photos |
| Collections | ligne présente, **sans compteur** ; « + » = « Ajouter la sélection à une collection… » (même menu, même effet : `GroupCollectionModel`) ; contenu déplié : « Sélectionnez une seule photo pour la retirer d’une collection. » |
| Personnes | comme 035 pour plusieurs photos |
| Détails techniques | cible = sélection entière, comme aujourd’hui |

## Dépliage

`EtatDepliage` (mémoire de la fenêtre) : `technicalOpen`, `keywordsOpen`, `collectionsOpen`, `peopleOpen`, `calculationDetailsOpen` et, nouveau, `fileDetailsOpen` (« 2 fichiers »). Valeurs par défaut : tout fermé. Plusieurs ouverts à la fois. Conservé à travers : changement de photo, de bibliothèque, de tri, d’affichage, de sélection vide. Perdu au relancement (aucune préférence).

## Test

`InspectorSectionOrderTests` (ordre, « + » ne déplie pas, Personnes sans « + », plusieurs ouvertes, état conservé après trois changements de photo, `fileDetailsOpen`), `InspectorGroupCollectionsTests` (« + » en groupe, phrase, aucun retrait groupé). Existants conservés : `InspectorFoldTests`, `KeywordPanelTests`, `KeywordLayoutTests`, `ManualCollectionLayoutTests`, `PeopleLayoutTests`, `TechnicalReadingLayoutTests` ; à adapter (ordre) et consigner : `InspectorLayoutTests`, `InspectorSnapshotTests`.
