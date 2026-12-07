# Checklist : Couples DNG+JPEG

**Purpose** : Qualité des exigences de regroupement, de consultation, de ciblage et d’écriture, avant implémentation.
**Created** : 2026-12-07
**Feature** : [spec.md](../spec.md)
**Depth** : standard
**Audience** : relecteur de la spécification, avant le code

**Note** : Cette liste teste les exigences, pas le comportement livré. `[x]` signifie que le relecteur juge l’exigence assez claire. Ce n’est pas une tâche faite.
**Review Ownership** : Liste tenue par le relecteur. Cette commande ne coche pas les points qu’elle crée.

Les questions de cadrage ne sont pas reposées : la demande fixait déjà le périmètre (regroupement, filtres, consultation, écriture, persistance), la profondeur (spécification complète, pas une porte de diffusion) et le lecteur (relecture avant implémentation).

## Requirement Completeness

- [ ] CHK001 Les exigences d’accepter le DNG et de garder un fichier illisible sont-elles toutes les deux écrites ? [Completeness, Spec §FR-001, Spec §FR-002]
- [ ] CHK002 Le refus des RAW propriétaires est-il distinct de l’acceptation du DNG ? [Completeness, Spec §FR-001]
- [ ] CHK003 Les conditions de candidat (même bibliothèque, même dossier, même nom, exactement un JPEG et un DNG) sont-elles toutes nommées ? [Completeness, Spec §FR-004]
- [ ] CHK004 Les contradictions de prise de vue (instant, numéro de boîtier, identifiant d’image) et le cas d’un champ absent sont-ils spécifiés ? [Completeness, Spec §FR-005]
- [ ] CHK005 Le devenir d’un sidecar `nom.xmp` à l’arrivée du DNG est-il spécifié, y compris l’interdiction de le copier ? [Completeness, Spec §FR-013]
- [ ] CHK006 Les commandes « Voir le JPEG », « Voir le DNG », « Afficher séparément » et « Revenir au regroupement » sont-elles nommées ? [Completeness, Spec §FR-006]

## Requirement Clarity

- [ ] CHK007 L’écart de 2 secondes est-il une comparaison exacte, et non une différence laissée au jugement ? [Clarity, Spec §FR-005]
- [ ] CHK008 Le badge est-il fixé au texte « DNG + JPG » ? [Clarity, Spec §FR-006]
- [ ] CHK009 La phrase « JPEG écrit · DNG : dans Culling uniquement » est-elle le bilan exigé quand seul le JPEG est écrit ? [Clarity, Spec §FR-012]
- [ ] CHK010 La représentation initiale est-elle définie à la fois pour la session et pour le relancement ? [Clarity, Spec §FR-006, Spec §FR-015]
- [ ] CHK011 Le libellé du fichier consulté est-il distingué d’une promesse de rendu développé ? [Clarity, Spec §Assumptions]

## Requirement Consistency

- [ ] CHK012 La clarification « entrée groupée seulement si les deux membres sont dans le résultat » est-elle la même règle dans FR-008, l’histoire 4 et le contrat de publication ? [Consistency, Spec §Clarifications, Spec §FR-008]
- [ ] CHK013 « Une valeur nouvelle s’applique aux deux » reste-t-il compatible avec « ne pas uniformiser les valeurs déjà différentes » et avec l’exclusion par filtre ? [Consistency, Spec §FR-008, Spec §FR-009]
- [ ] CHK014 « Le regroupement n’écrit rien » reste-t-il compatible avec la conservation des écritures JPEG déjà accordées ? [Consistency, Spec §FR-011, Spec §FR-012]
- [ ] CHK015 Les trois formes du compteur (photos, photos sur N, prises de vue et fichiers) sont-elles alignées entre FR-010 et le contrat de publication ? [Consistency, Spec §FR-010]

## Scenario Coverage

- [ ] CHK016 Les extensions en majuscules et `.jpeg` ont-ils des scénarios ? [Coverage, Spec §US1]
- [ ] CHK017 Les candidats ambigus et les mêmes noms dans des dossiers différents ont-ils des scénarios ? [Coverage, Spec §US2]
- [ ] CHK018 L’arrivée tardive, la disparition et l’indisponibilité d’un membre sont-elles spécifiées sans perte des données de l’autre ? [Coverage, Spec §US6, Spec §FR-013]
- [ ] CHK019 La persistance de « Afficher séparément » après recréation du modèle est-elle exigée ? [Coverage, Spec §FR-015]

## Edge Case Coverage

- [ ] CHK020 Un DNG impossible à décoder est-il à la fois conservé dans la liste et interdit comme aperçu substitué par le JPEG ? [Edge Case, Spec §FR-002, Spec §FR-007]
- [ ] CHK021 Le cas où le filtre laisse passer les deux membres est-il spécifié, et pas seulement le cas où il en exclut un ? [Edge Case, Spec §US4]
- [ ] CHK022 Les confirmations déjà existantes doivent-elles nommer les fichiers visés, et l’absence de nouvelle suppression est-elle écrite ? [Edge Case, Spec §FR-016]
- [ ] CHK023 ⌘A et une action groupée ont-ils une règle d’unicité mesurable ? [Measurability, Spec §SC-006]

## Dependencies & Assumptions

- [ ] CHK024 Les accords d’écriture JPEG sont-ils des dépendances inchangées, et non de nouveaux droits ? [Dependency, Spec §FR-011]
- [ ] CHK025 L’écart avec l’étude d’architecture est-il signalé sans réécrire cette étude ? [Dependency, plan.md Constitution Check]
- [ ] CHK026 Les essais synthétiques sont-ils empêchés de tenir lieu d’un essai sur de vrais DNG ? [Assumption, Spec §SC-009, Spec §FR-017]

## Notes

- 26 points. Aucun n’est coché par la génération.
- Le diagnostic technique reste dans [diagnostic.md](../diagnostic.md). Il n’est pas une exigence de présentation.
