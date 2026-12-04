# Checklist — spécification 020

**Objet** : qualité du texte avant toute planification. Ce n'est pas un essai de l'application, et cocher ne signifie pas que la slice est codée.

**Date** : 2026-12-03

**Spécification** : [spec.md](../spec.md)

## Qualité du texte

- [x] Aucun langage, cadre ou interface de programmation n'est nommé.
- [x] Le texte porte sur l'usage : trouver le filtre, lire la note, ne pas couvrir la photo.
- [x] Une personne qui n'a pas le code peut le lire.
- [x] Les sections obligatoires sont remplies. Il n'y a pas de troisième parcours vide.

## Complétude

- [x] Aucun point n'est laissé en attente de clarification.
- [x] Chaque exigence se vérifie par un résultat visible.
- [x] Les critères de succès sont mesurables.
- [x] Ces critères ne nomment pas de technologie.
- [x] Les scénarios d'acceptation couvrent le bouton et la bande.
- [x] Les cas limites sont écrits : lecture en cours, image illisible, groupe, vue agrandie, relancement.
- [x] Le périmètre est borné : pas de score, pas de « Meilleur choix », pas de notation sur la vignette, pas d'écriture.
- [x] La dépendance au filtre et à la note déjà calculée est écrite, ainsi que les hypothèses.

## Prêt pour la suite

- [x] Chaque exigence a un résultat observable dans un scénario ou un critère de succès.
- [x] Les deux parcours principaux sont couverts.
- [x] Les critères de succès correspondent à ces parcours.
- [x] Le texte dit ce que la personne voit, pas comment le coder.

## Notes

- 16 critères, relus sur `spec.md` le 2026-12-03. Aucun échec.
- Pas de `.specify/extensions.yml` : aucun hook.
- Cette liste ne déclenche pas d'implémentation.
