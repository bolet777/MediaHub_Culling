# Checklist exigences — domaine analyse arrière-plan

Questions **requirements quality** (pas de vérification de code).

## Politique de démarrage

- [ ] Les conditions de démarrage auto sont-elles exhaustives et mutuellement cohérentes ?
- [ ] Le comportement si le modèle devient non prêt **pendant** le délai est-il défini ?
- [ ] L’interaction annulation manuelle vs auto-start est-elle sans ambiguïté ?

## Pause

- [ ] La distinction pause utilisateur / pause système est-elle claire sur tous les écrans ?
- [ ] La persistence pause est-elle scoped (global vs par bibliothèque) de façon explicite ?

## Thermique / batterie

- [ ] Chaque seuil a-t-il un comportement UI associé ?
- [ ] Les textes français évitent-ils le jargon (« thermalState », « worker ») ?

## Couverture UI

- [ ] Chaque état S0–S6 a-t-il un seul libellé primaire ?
- [ ] Les compteurs Détails ne contredisent pas le bloc principal ?

## Performance

- [ ] La règle « mesurer avant optimiser » est-elle contraignante dans spec + plan ?
- [ ] Les budgets SC-001 / SC-002 sont-ils réalistes vs M6 043 ?

## Non-régression

- [ ] L’évolution FR-013 / V-24 est-elle traçable pour la clôture 042 ?
- [ ] Les garanties 041 recovery restent-elles explicitement héritées ?