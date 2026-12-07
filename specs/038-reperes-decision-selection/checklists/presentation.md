# Presentation Checklist: Repères de décision et sélection

**Purpose**: Qualité des exigences visuelles (repères, voile, sélection, inspecteur) avant implémentation
**Created**: 2026-12-07
**Feature**: [spec.md](../spec.md)

**Note**: Liste de revue des exigences, produite pour cette slice.
**Review Ownership**: Cette liste appartient au relecteur. Cocher un item signifie que l’exigence est jugée assez claire, pas que l’écran est fait.
**Marker Semantics**: `[x]` valide la qualité de l’exigence. Ce n’est pas une tâche d’implémentation terminée.

## Complétude

- [ ] CHK001 Les quatre décisions ont-elles chacune une forme, une teinte et une règle de visibilité ? [Complétude, Spec §FR-001, Spec §FR-003]
- [ ] CHK002 Le voile est-il exigé pour la partie photo seulement, en grille et sur la petite vignette de liste ? [Complétude, Spec §FR-005, Spec §FR-007]
- [ ] CHK003 Les surfaces qui doivent rester fidèles (aperçu détaillé, vue agrandie, comparaison) sont-elles nommées ? [Complétude, Spec §FR-006]
- [ ] CHK004 La sélection multiple, la photo principale et le focus clavier ont-ils chacun une exigence distincte ? [Complétude, Spec §FR-010, Spec §US3]
- [ ] CHK005 Les états repos, survol, actif et inactif des commandes d’inspecteur sont-ils tous exigés ? [Complétude, Spec §FR-012]

## Clarté

- [ ] CHK006 L’opacité 0,50, le dépassement de la plage initiale 0,75–0,85 et le lieu du contrat sont-ils écrits ? [Clarté, Spec §FR-008, Assumptions, contracts/voile.md]
- [ ] CHK007 « Cadre cuivre autour de l’image » précise-t-il qu’il n’entoure ni le nom ni les étoiles ? [Clarté, Spec §FR-009, Spec §US3]
- [ ] CHK008 La différence entre le repère « conserver » et la coche des autres photos sélectionnées est-elle exigée sans ambiguïté ? [Clarté, Spec §US3 scénario 5]
- [ ] CHK009 « Petites et grandes vignettes » désigne-t-il la fenêtre étroite, la fenêtre large et la liste, plutôt qu’un nouveau réglage ? [Clarté, Assumptions]
- [ ] CHK010 Les titres et la légende de la planche sont-ils explicitement hors de l’application ? [Clarté, Spec §FR-018, Input]

## Cohérence

- [ ] CHK011 La grille, la liste et la ligne d’état de l’inspecteur sont-elles tenues à la même famille de repères, tandis que les commandes restent au bronze du thème ? [Cohérence, Spec §FR-004, Spec §FR-012, Spec §FR-013]
- [ ] CHK012 Une photo rejetée sélectionnée cumule-t-elle voile sur la photo, grand X centré et cadre cuivre entièrement visible, sans contradiction entre US1, US2 et US3 ? [Cohérence, Spec §US1, Spec §US2, Spec §US3]
- [ ] CHK013 L’absence de décision est-elle la même règle en vignette, en liste et sur la ligne d’état (pas de pastille colorée) ? [Cohérence, Spec §FR-003, Spec §US4]

## Couverture des scénarios

- [ ] CHK014 Le passage rejeté → conservé → sans décision est-il un scénario, y compris la stabilité de la photo affichée ? [Couverture, Spec §US2 scénario 7, Spec §SC-005]
- [ ] CHK015 Les photos claires et sombres, sélectionnées et non sélectionnées, sont-elles dans les essais exigés ? [Couverture, Spec §FR-017, Spec §SC-002, Spec §SC-003]
- [ ] CHK016 La réutilisation après défilement, filtre et changement de mode est-elle exigée pour le voile, le grand X, l’icône et le cadre ensemble ? [Couverture, Spec §FR-015]

## Cas limites

- [ ] CHK017 Le cumul avec une photo indisponible ou illisible, et l’absence d’image encore chargée, sont-ils tranchés ? [Cas limite, Edge Cases]
- [ ] CHK018 « Ne pas ressembler à une cellule désactivée » est-il distingué du traitement d’indisponibilité déjà existant ? [Clarté, Spec §FR-008, Edge Cases]

## Mesure et hors champ

- [ ] CHK019 Les critères de réussite séparent-ils l’essai dans la vraie fenêtre, les tests automatisés et les captures hors écran ? [Mesure, Spec §SC-001, Spec §SC-008, Spec §FR-018]
- [ ] CHK020 Les comportements à ne pas changer (décisions enregistrées, étoiles, gestes, filtres, tri, ouverture, métadonnées) sont-ils listés comme exigence ? [Couverture, Spec §FR-016, Hors périmètre]

## Notes

- Profondeur : standard. Public : relecture avant implémentation.
- Questions de cadrage non reposées : la demande fixe la variante du bas, les quatre formes, le cadre cuivre et l’exclusion des annotations.
- `[ ]` est volontaire. `/speckit-implement` peut lire ces cases et ne doit pas les cocher à la place du relecteur.
