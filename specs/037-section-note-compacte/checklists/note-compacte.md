# Checklist exigences : Section Note compacte

**Purpose** : Valider la qualité des exigences (pas l’implémentation).
**Created** : 2026-12-07
**Feature** : [spec.md](../spec.md)

## Complétude des statuts

- [ ] Chaque ligne de `contracts/statuts.md` a un libellé court unique (pas de doublon trompeur entre format refusé, activation et échec).
- [ ] Le statut « écrit dans le fichier » exige concordance relecture + écriture vérifiée, comme aujourd’hui `NotePanelPresentation.readAgrees`.
- [ ] Un conflit actif empêche un libellé de succès fichier, même si un journal d’écriture passée existe.
- [ ] Les états « à vérifier » reprennent les cinq `ReviewKind` sans les fusionner avec « sans note ».

## Parité des gestes

- [ ] Les règles de bascule des étoiles sont identiques entre vignette et inspecteur (documentées dans `contracts/etoiles.md`).
- [ ] Raccourcis 0–5 et sélection multiple restent mentionnés dans la spec et le quickstart.
- [ ] Retirer la note n’est jamais décrit comme « rejeter » dans les libellés utilisateur.

## Menu et actions

- [ ] Chaque action de `contracts/actions.md` mappe une capacité actuelle (bouton, menu Résoudre ou commande menu app).
- [ ] « Annuler l’écriture » garde les mêmes conditions que `canRestoreSelectedFile` et la file active.
- [ ] Les actions de résolution nomment Fichier / Sidecar / Image selon `NoteProvenance` et contradiction image/sidecar.

## Présentation et accessibilité

- [ ] Absence de « N / 5 » est une exigence testable (FR-002).
- [ ] ⓘ est activable au clavier ; Échap ramène le focus (FR-012).
- [ ] Menu « … » a un nom accessible explicite (FR-012, story 4).
- [ ] Panneau étroit : exigence de non-chevauchement quantifiée (SC-004).

## Périmètre

- [ ] Aucune exigence ne modifie formats pris en charge, sidecar ou accords constitutionnels.
- [ ] Messages de décision digiKam restent hors section Note (edge case spec).
- [ ] Annotations de maquette exclues de l’UI (edge case spec).

## Cohérence inter-artefacts

- [ ] `plan.md` cite les mêmes fichiers source que `research.md`.
- [ ] `tasks.md` référence les contrats par identifiant de tâche.
- [ ] `quickstart.md` couvre tous les statuts principaux de la table.
- [ ] La référence visuelle pointe vers `Maquette/droite-compact.png` (copie de travail : `captures/reference-maquette.png`).