# Checklist : qualité de la spécification

**Objet** : valider [spec.md](../spec.md) avant l’implémentation. Relue le 2026-12-09.

## Qualité du contenu

- [x] Les scénarios décrivent ce que voit l’utilisateur, pas le code (les noms de fonctions sont dans le plan et les contrats)
- [x] L’usage visible est livré dans la slice (principe I)
- [x] Les sections obligatoires sont remplies
- [x] Les mots interdits sont listés et testables (FR-007)

## Complétude des exigences

- [x] Aucune question bloquante restante (section « Questions bloquantes » vide)
- [x] Les exigences sont testables (FR-001 à FR-021) et reliées à une preuve ([contracts/validation.md](../contracts/validation.md))
- [x] Les critères de succès sont vérifiables (SC 1 à 9)
- [x] Chaque histoire a un scénario d’acceptation et un test indépendant
- [x] Cas limites : modèle absent ou corrompu, description vide ou trop longue, bibliothèque trop grande ou hors ligne, couples, vecteurs périmés, changement de vue pendant le calcul
- [x] Périmètre explicite : plancher de score, pause, DNG seul, HEIC, changement de modèle, index approché et autres sont reportés
- [x] Hypothèses et dépendances documentées (041, 039, paquet produit hors application)
- [x] Les budgets sont **proposés** et déclarés non mesurés (NFR-001 à 006)

## Cohérence

- [x] Aucune table ni migration ; `FilterCriteria` inchangé ; espace d’image inchangé ([data-model.md](../data-model.md))
- [x] Portée = vue + filtres + entrées présentées ([contracts/classement.md](../contracts/classement.md))
- [x] La porte du tokenizer porte le numéro T008 dans la spec, le plan et les tâches
- [x] Alignement constitution : aucun amendement requis ([plan.md](../plan.md))

## Prêt pour l’implémentation

- [x] Plan, recherche, modèle de données, contrats, tâches, quickstart écrits
- [x] Premier incrément défini (Phase 2, cœur sans interface)
- [x] Réserves connues nommées : mesures sur 8 Gio, licence de diffusion du modèle, qualité réelle en français, VoiceOver
