# Vérification slice 056

Présentation seulement. Aucune clé de catalogue, aucun texte français ou anglais modifié. Pas de commit : les essais manuels de Cyril ne sont pas faits.

## Hauteur de l'en-tête (scène de la capture)

Scène : fenêtre 1 280 × 800, recherche par contenu « eau » à correspondance faible, période mars 2024. Hauteur = union de `library-header` et `keyword-filter-bar`, coordonnées fenêtre. Écart = bas du champ (`filter-search-field.minY`) moins haut des pastilles (`filter-chips.maxY`).

Mesure avant modification d'interface (`HeaderCompactLayoutTests`, 2026-12-14) :

```
height=274.0 header=231.0 gap=50.0 clears=1 contentClears=1 banner=56.0 period=43.0
```

Mesure après :

```
height=224.0 header=179.0 gap=10.0 clears=1 contentClears=0 banner=48.0 period=45.0
```

**224 pt < 274 pt** (−50 pt). L'écart champ → pastilles passe de 50 pt à 10 pt (espacement d'en-tête 8 pt, plus 2 pt : le rang du champ est cadré à 40 pt et le champ mesure 38 pt). Bandeau faible 56 → 48 pt. Bande de période 43 → 45 pt.

Un seul `filters-clear-all`. Aucun `content-search-clear` sur la rangée nominale. Le bouton « Afficher quand même » est à droite du texte à cette largeur.

## Assertions de mise en page

Aucune assertion existante n'a été réécrite. Suites vertes le 2026-12-14, avant les profils :

`ContentSearchLayoutTests`, `ContentSearchHeaderLayoutTests`, `ContentSearchStatusLineLayoutTests` (plafond 56 pt du bandeau faible toujours tenu), `FilterBarLayoutTests`, `PeriodLayoutTests` (fenêtre ajustée 1 020 × 640 inchangée), `CollectionLayoutTests`, `PeopleLayoutTests`, `KeywordLayoutTests`, `ManualCollectionLayoutTests`, `NoteCompactLayoutTests`, `StarLayoutTests`, `HeaderSnapshotTests` (saut : `CULLING_HEADER_SNAPSHOT` absent).

`HeaderCompactLayoutTests` (5 tests) : un seul effacement global, échec de recherche qui garde `content-search-clear`, carte étroite (bouton sous le texte, français et anglais), barre de période 340 / 640 / 1 000 pt en français et en anglais, rangée anglaise sans débordement.

`ScopeBar.swift` est au plafond 0 dans `Tests/Support/localization-literal-ceiling.json` (aucun littéral visible).

## Profils

```bash
./Scripts/test.sh fast
```

**2026-12-14** : `PROFILE fast: OK` — 1 414 réussis, 52 ignorés, 0 échec. Un premier passage avait échoué sur le seul plafond manquant de `ScopeBar.swift` ; corrigé avant ce passage.

```bash
./Scripts/test.sh full
```

**2026-12-14** : `PROFILE full: OK` — 2 264 réussis, 81 ignorés, 0 échec. La même scène y réimprime `height=224.0` (`header=179.0 gap=10.0 banner=48.0 period=45.0`).

## Essais manuels (Cyril)

Distincts des tests. `./Scripts/run-app.sh`. Anglais : `CULLING_FORCE_LANGUAGE=en ./Scripts/run-app.sh`. Français : `CULLING_FORCE_LANGUAGE=fr ./Scripts/run-app.sh`.

1. Recherche par contenu « eau » en français, une période affichée. Une seule fois « Tout effacer », gris, à droite de « Détails », filet entre les deux. La pastille « Contenu : eau » garde sa croix. Coche discrète devant « Analyse terminée ». « Tout effacer » retire la recherche et les filtres ; le mois reste. La croix de la pastille n'enlève que la recherche.
2. Si « Aucune photo ne ressort nettement pour cette requête. » apparaît : carte arrondie, loupe, titre gras, sous-titre gris, « Afficher quand même » en pastille à droite. Le clic affiche quand même.
3. Le même parcours en anglais : « Clear all », « Details », « Show anyway », « Whole library » tiennent dans la rangée, la carte et la bande.
4. Bandes période, collection, collection manuelle, personne, note, mot-clé : carte, icône, texte habituel sur une ligne, sortie avec une flèche. Sur une collection manuelle, retirer la photo sélectionnée fonctionne encore.
5. Fenêtre étroite, jusqu'au minimum habituel : « Afficher quand même » / « Show anyway » passe sous le texte. La fenêtre n'exige pas d'être plus large qu'avant. La bande de période ne déborde pas.
6. Si un échec de recherche s'affiche, son bandeau a encore l'action pour effacer la recherche (et réessayer). Ce n'est pas un second « Tout effacer » sur la rangée des pastilles.
