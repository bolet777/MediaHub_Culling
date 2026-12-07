# Accessibilité Checklist: Repères de décision et sélection

**Purpose**: Qualité des exigences d’annonce, de focus, de survol et de distinction sans la seule couleur
**Created**: 2026-12-07
**Feature**: [spec.md](../spec.md)

**Note**: Liste de revue des exigences, produite pour cette slice.
**Review Ownership**: Cette liste appartient au relecteur. Cocher un item signifie que l’exigence est jugée assez claire, pas que VoiceOver a été essayé.
**Marker Semantics**: `[x]` valide la qualité de l’exigence. Ce n’est pas un essai VoiceOver réalisé.

## Complétude

- [ ] CHK001 Chaque décision, y compris l’absence, a-t-elle une annonce exigée, distincte de la sélection ? [Complétude, Spec §FR-014, Spec §US5]
- [ ] CHK002 Les trois états de sélection (non sélectionnée, sélectionnée, photo principale) sont-ils nommés dans les exigences ? [Complétude, Spec §US5 scénario 1]
- [ ] CHK003 Le focus clavier, le survol des commandes et les réglages « plus de contraste » et « sans la couleur » sont-ils couverts ? [Complétude, Spec §FR-017, Edge Cases]
- [ ] CHK004 Les commandes d’inspecteur ont-elles une exigence de distinction qui ne repose pas seulement sur la teinte de l’icône ? [Complétude, Spec §FR-012]

## Clarté

- [ ] CHK005 « Annoncer séparément » précise-t-il que l’un des deux faits ne doit pas être déduit de l’autre ? [Clarté, Spec §FR-014, Spec §US3]
- [ ] CHK006 Les formes (coche, horloge, croix) sont-elles exigées comme support quand la couleur ne suffit pas ? [Clarté, Spec §FR-002]
- [ ] CHK007 Le focus clavier est-il décrit comme distinct du cadre de sélection, sans nouvel anneau par cellule ? [Clarté, Assumptions, Spec §FR-010]

## Cohérence

- [ ] CHK008 Les libellés de décision déjà compris (conservée, à revoir, rejetée) restent-ils alignés avec l’ajout de « Sans décision » et du fait de sélection ? [Cohérence, Spec §US5, Spec §FR-014]
- [ ] CHK009 La liste et la grille sont-elles tenues à la même paire d’annonces, pas à deux vocabulaires ? [Cohérence, Spec §FR-004, Spec §FR-014]
- [ ] CHK010 Le soulignement et le contour des commandes actives restent-ils exigés quand la couleur est renforcée ou mise de côté ? [Cohérence, Spec §US4, Edge Cases]

## Couverture

- [ ] CHK011 Une photo rejetée non sélectionnée et une photo sans décision qui est la principale d’un groupe sont-elles toutes deux des cas d’annonce ? [Couverture, Spec §SC-007, quickstart §6]
- [ ] CHK012 L’essai VoiceOver est-il distinct des tests automatisés et des captures hors écran ? [Couverture, Spec §SC-008, Spec §FR-018]
- [ ] CHK013 Le survol est-il exigé pour les commandes, et l’absence d’un survol qui imiterait une décision est-elle claire pour les vignettes ? [Couverture, Spec §FR-012, Spec §FR-010]

## Cas limites

- [ ] CHK014 Une cellule réutilisée a-t-elle une exigence pour que l’annonce ne garde pas la décision ou la sélection de la photo précédente ? [Cas limite, Spec §FR-015, Spec §US5]
- [ ] CHK015 Le cas « différencier sans la couleur » porte-t-il à la fois sur les trois symboles et sur l’épaisseur du cadre de groupe ? [Cas limite, Edge Cases, Spec §FR-002, Spec §FR-010]

## Mesure

- [ ] CHK016 SC-007 donne-t-il un échantillon vérifiable (quatre décisions et une sélection multiple) plutôt qu’un souhait général ? [Mesure, Spec §SC-007]
- [ ] CHK017 Peut-on échouer l’exigence si une annonce dit la décision sans dire la sélection, ou l’inverse ? [Mesure, Spec §FR-014]

## Notes

- Profondeur : standard. Public : relecture avant implémentation.
- Les formulations exactes des annonces sont dans [selection.md](../contracts/selection.md), pour que l’exigence FR-014 soit testable sans inventer les phrases au moment du code.
- `[ ]` est volontaire.
