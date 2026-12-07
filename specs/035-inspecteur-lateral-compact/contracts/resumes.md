# Contrat : résumés fermés

Les champs sont ceux de [data-model.md](../data-model.md).

## Détails techniques

Fermée : chevron et « Détails techniques » seulement. Pas de résumé, pas de « + », même si des indicateurs sont prêts.

Ouverte : l’en-tête reste chevron et titre. Le contenu est l’état, les lignes d’indicateurs, l’avertissement, « Détails du calcul » et les commandes de lecture déjà existants. Ouvrir ne lance pas une lecture. Fermer ne l’annule pas.

## Mots-clés

| Situation | En-tête fermé |
|---|---|
| Mots-clés affichés | pastilles du préfixe `ResumeMotsCles.visibleCount`, puis « +N » si `ResumeMotsCles.hiddenCount` ≥ 1. Une seule ligne |
| Vraiment aucun, sans réserve | titre et chevron seulement |
| Attente, échec ou incomplétude sans mot-clé | `StatutLecture.text` sur une ligne |
| Mots-clés et avis déjà existant | pastilles, « +N » s’il y a lieu, et `MarqueAvertissement.visible` |

« +N » affiche le nombre masqué, par exemple « +4 ». Son libellé accessible dit ce nombre et qu’il déplie la section. L’activer met `EtatDepliage.keywordsOpen` à vrai et ne filtre pas.

Section ouverte : les pastilles et « +N » quittent l’en-tête. Toutes les pastilles, les provenances et les avis sont dans le contenu. Une pastille filtre, ouverte ou fermée, sans changer le dépliage.

## Collections

| Situation | En-tête |
|---|---|
| Une photo, section présente | `CompteurCollections.count`, y compris 0, section ouverte ou fermée |
| Zéro | pas de phrase « Dans aucune collection. » sur l’en-tête. Cette phrase reste dans le contenu ouvert |
| Plusieurs photos, ou aucune | la ligne n’est pas affichée. Le compteur n’est pas publié |

Une collection intelligente n’entre pas dans `count`.

## Personnes

| Situation | En-tête fermé |
|---|---|
| Noms, ou vraiment aucune personne | `CompteurPersonnes.count`, y compris 0 |
| Attente, échec, ou vide incomplet | `StatutLecture.text` |
| Nombre affiché et avis, visage sans nom ou région invalide | le nombre et `MarqueAvertissement.visible` |

« Aucune personne inscrite » reste dans le contenu ouvert quand le compteur est 0 pour une lecture vraiment vide. Elle n’est pas sur l’en-tête fermé.

Section ouverte : le compteur peut rester sur l’en-tête. Les noms, provenances, visages sans nom, régions invalides et avis sont dans le contenu.
