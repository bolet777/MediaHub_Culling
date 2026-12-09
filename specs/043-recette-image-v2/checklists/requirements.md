# Checklist : qualité de la spécification

**Objet** : [spec.md](../spec.md) — 2026-12-09

## Qualité du contenu

- [x] Scénarios orientés utilisateur (portraits, débit, ancienne analyse)
- [x] Principe I : résultat visible (recherche + analyse + signal)
- [x] Sections obligatoires remplies

## Complétude des exigences

- [x] Exigences FR-001 à FR-010 testables
- [x] SC-001 à SC-006 mesurables ; budgets perf marqués « à mesurer » in-app
- [x] Cas limites et hors périmètre explicites
- [x] Porte T001 après mesures documentée

## Cohérence

- [x] Alignement [plan.md](../plan.md), [research.md](../research.md), [data-model.md](../data-model.md)
- [x] Manifeste image 041 inchangé
- [x] Constitution III–VI respectée

## Prêt pour implémentation

- [x] Contrats, tâches, quickstart, measures (Release) présents
- [ ] PORTE T001 : validation utilisateur (chemin `thumb512-transform`, seuil invariance min 0,97 vs cible 0,99)