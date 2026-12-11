# Essai manuel : slice 047

Bibliothèque : démo ou `TestMediaHubCulling`. Pas de photothèque personnelle sans accord.

## Ligne unique

- [ ] Recherche active, analyse terminée, couverture OK : une seule ligne ~ hauteur puce ; pas de bouton Limites sous la ligne
- [ ] Pastille et résumé sur la même ligne visuelle
- [ ] VoiceOver lit d'abord la pastille, puis le résumé, puis les actions (ordre cohérent)

## Priorités

- [ ] Vue < 20 % analysée : message pourcentage + Analyser ; pas de bandeau « rien ne ressort »
- [ ] Vue ≥ 20 %, requête faible : bandeau 046 ; résumé proximité absent de la ligne
- [ ] Modèle non prêt pendant recherche : bandeau unique + Réglages

## Détails et limites

- [ ] Détails = popover ; comptes + pause visibles
- [ ] ⓘ dans le champ Contenu ouvre la feuille Limites (même texte qu'avant)

## Pagination

- [ ] « Afficher 200 de plus » uniquement sous la grille

## Migration 045

- [ ] Plus de texte copie modèle sous le champ
- [ ] Réglages > Avancé : notice + retrait double ; indicateur sur Réglages si applicable

## Régressions

- [ ] Pause/reprise 044 inchangée
- [ ] Actualiser recalcule et réinitialise atténuation 046
- [ ] ⌘A, flèches, P/R/X/U sur résultat classé