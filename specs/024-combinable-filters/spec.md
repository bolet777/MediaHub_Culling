# Feature Specification: Barre de filtres combinables

**Feature Branch**: `024-combinable-filters`

**Created**: 2026-12-04

**Status**: **implémentée le 2026-12-04, à essayer** (validation manuelle de Cyril non faite ; commit et push non faits à sa demande). Voir [verification.md](verification.md).

**Input**: Ajouter la barre de filtres combinables validée dans la maquette [`Maquette/filtrage.png`](../../Maquette/filtrage.png), en réutilisant l'existant, sans refonte générale.

## Ce que la slice livre

- **Barre** au-dessus de la grille : Décisions, Étoiles, Mots-clés, recherche par nom de fichier, « Plus de filtres » (formats de fichier présents dans la bibliothèque). Style sombre et cuivre, aucune largeur minimale nouvelle : la barre passe à la ligne (`FlowLayout`) au lieu de déborder.
- **Chips** retirables, une par critère actif, « Tout effacer », et compteur « n photos sur N » dans l'en-tête.
- **« Enregistrer comme collection intelligente… »**, visible seulement quand la combinaison peut être enregistrée exactement.
- **Collections intelligentes combinées** : règle persistante version 2 dans `cull_collection.rule_json`, sans migration de schéma.

## Règles

1. Les catégories se combinent par **ET** ; plusieurs décisions (ou formats) choisis se combinent par **OU**. « Sans décision » est un état à part entière.
2. Les filtres s'appliquent **dans la vue courante** (bibliothèque, collection, personne, période). Affiché = vue ∩ filtres. « Tout effacer » retire les filtres, pas la vue.
3. **Étoiles** : évaluées sur la note **affichée** (celle que la grille montre sous la vignette), avec les mêmes choix que le filtre livré en 019.
4. **Nom** : texte contenu dans le **nom du fichier** (extension comprise, dossier exclu), casse ignorée, accents conservés, 200 caractères au plus.
5. **Mot-clé** choisi dans la liste : critère de la barre (descendants compris), combinable. Le filtre par mot-clé hérité (vue) et les collections par mot-clé existantes sont inchangés.
6. **Enregistrement** : une collection reste liée à une bibliothèque. Un mot-clé seul s'enregistre comme avant (**version 1, octet pour octet**). Toute autre combinaison s'enregistre en **version 2**. Son contenu évolue avec les données (décisions, notes, mots-clés) ; le nombre de la barre latérale et la grille viennent du même code (`FilterContext`) et ne peuvent pas diverger.
7. Une règle illisible (version inconnue, champ inconnu, valeur invalide, clé en trop) est **conservée telle quelle, jamais évaluée ni réécrite** ; la collection se renomme et se supprime.
8. Aucun filtre ne s'enregistre dans le catalogue sauf par « Enregistrer… ». Un relancement, ou un changement de bibliothèque, remet la barre à zéro.

## Choix documentés

| Choix | Raison |
|---|---|
| Filtres = couche indépendante de `ViewScope`, pas de nouvelle vue exclusive | Le contrat des vues exclusives (010, 018, 019) reste intact ; les points d'entrée hérités (`applyNoteFilter`, `applyKeywordFilter`) ne changent pas. |
| Seuls les critères présents sont écrits dans la règle (1 à 5 règles, champ unique) | Lecture stricte et canonique, comparaison par texte possible. |
| Bouton d'enregistrement caché hors « bibliothèque entière » (période, personne, collection, vue Note) et quand deux mots-clés différents seraient en jeu | Une règle ne sait pas reproduire une période, une personne ou une sélection manuelle ; mieux vaut ne rien offrir qu'enregistrer autre chose que ce qui est affiché. |
| Après enregistrement, la collection devient la vue et les chips s'effacent | La combinaison est devenue la règle ; la garder en chips doublerait le critère. |
| Menus remplacés par des fenêtres flottantes (`popover`) | Un `Menu` natif ne dessine ni le fond ni le chevron ; les trois contrôles ne se ressemblaient pas. |
| `Aucune photo ne correspond à ces filtres.` sans second bouton | « Tout effacer » est déjà dans la barre ; un second bouton ferait grandir la hauteur minimale. |

## Reports (non faits, volontairement)

- Critères supplémentaires (date, note de plage, personne, EXIF, orientation) et « OU » entre catégories.
- Enregistrer depuis une vue autre que la bibliothèque entière (période, personne).
- Renommer ou modifier la règle d'une collection (seul le nom se change, comme en 004).
- Filtres mémorisés d'un lancement à l'autre.
- Collection intelligente sur la note de Culling seule : toujours reportée (voir `specs/README.md`).
- Aucune écriture dans un dossier de photos ; constitution et sandbox inchangées.
