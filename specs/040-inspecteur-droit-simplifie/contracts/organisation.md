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

## Couple groupé (C-52, E04)

Correctif du 2026-12-21. Un couple JPEG/DNG groupé n’est **pas** une sélection multiple pour la section Collections. La section garde le comportement d’une photo seule : compteur, une ligne par collection, retrait par la croix, « + » du menu des collections manuelles. Seule la sélection multiple (`InspectorContext.usesGroupCollections`) prend le comportement C-53. L’ajout et le retrait visent toujours les deux fichiers du couple (039, FR-014). Avant ce correctif, un couple présentait la ligne C-53 : pas de compteur, pas de liste. La section paraissait vide alors que les deux fichiers étaient membres d’une collection.

**Limite connue, règles inchangées.** La section lit les collections de l’**identité** de l’entrée groupée, c’est-à-dire le JPEG (039 : les collections restent adressées par identité de photo). Conséquences quand un seul fichier du couple est membre :

- seul le DNG est membre : la collection n’apparaît pas dans la section du couple. Elle reste visible dans la barre latérale, et la collection affichée montre le DNG seul (FR-014) ;
- seul le JPEG est membre : la collection apparaît. Dans le menu « + », elle est cochée et inactive, alors que le DNG n’y est pas. La croix retire le JPEG. Pour le DNG absent, rien n’est écrit ;
- pour ajouter le DNG manquant, il faut le glisser sur la collection, ou passer par « Afficher séparément ».

Montrer l’union des deux fichiers, ou un état « partiel », serait une nouvelle règle. Elle n’est pas décidée.

## Dépliage

`EtatDepliage` (mémoire de la fenêtre) : `technicalOpen`, `keywordsOpen`, `collectionsOpen`, `peopleOpen`, `calculationDetailsOpen` et, nouveau, `fileDetailsOpen` (« 2 fichiers »). Valeurs par défaut : tout fermé. Plusieurs ouverts à la fois. Conservé à travers : changement de photo, de bibliothèque, de tri, d’affichage, de sélection vide. Perdu au relancement (aucune préférence).

## Test

`InspectorSectionOrderTests` (ordre, « + » ne déplie pas, Personnes sans « + », plusieurs ouvertes, état conservé après trois changements de photo, `fileDetailsOpen`), `InspectorGroupCollectionsTests` (« + » en groupe, phrase, aucun retrait groupé), `InspectorCollectionMembershipTests` (couple groupé, A → B → A, plusieurs collections, ajout et retrait sans changer de sélection, sélection multiple), `InspectorModelsTests.testOnlyAMultipleSelectionUsesGroupCollections` (règle, sans fenêtre). Existants conservés : `InspectorFoldTests`, `KeywordPanelTests`, `KeywordLayoutTests`, `ManualCollectionLayoutTests`, `PeopleLayoutTests`, `TechnicalReadingLayoutTests` ; à adapter (ordre) et consigner : `InspectorLayoutTests`, `InspectorSnapshotTests`.
