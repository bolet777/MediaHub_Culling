# Research : Écriture des mots-clés hors d'`AppModel`

## 1. Pourquoi pas la comparaison

Mesurée le 2026-12-15, la comparaison occupe environ 145 lignes d'`AppModel` (marque, ouverture, fermeture, volets, pas, synchronisations). Les volets eux-mêmes sont déjà dans `CompareController`. Le code restant lit à chaque ligne la sélection, la grille affichée, les couples JPEG + DNG, la vue agrandie, le panneau de filtres et le focus. Une extraction aurait demandé une dizaine de rappels pour retirer environ 100 lignes. La balise « MARK » de cette section couvrait 323 lignes parce qu'elle englobe d'autres sujets (avance automatique, relecture d'une bibliothèque, indexation).

## 2. Ce que l'écriture des mots-clés lit d'`AppModel`

| Lecture | Devient |
|---|---|
| `catalog` | donné au coordinateur |
| `libraries.first { $0.id == … }` (accord relu à chaque photo) | rappel `library(id)` |
| `photos.first { $0.id == … }` | rappel `photo(id)` |
| `sessions[library.id]?.url ?? lastPath` | rappel `root(library)` |
| `keywordNotice = AppShellText.keywordWriteStatus(…)` | rappel `onTally(tally)` |

Points d'appel : deux, tous deux dans `considerKeywordWrite` (écriture directe si l'accord existe ; reprise après une activation).

## 3. Ordre et isolation

Le code d'avant tournait sur le fil principal (`AppModel` est `@MainActor`) et ne quittait ce fil que pour `KeywordFileWrite.ecrire`, dans `FileActivitySerializer`. Le coordinateur est `@MainActor` et garde exactement ce découpage.
