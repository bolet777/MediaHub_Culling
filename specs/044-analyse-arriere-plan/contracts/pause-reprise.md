# Contrat : Pause et reprise

## Actions utilisateur

| Action | Disponible quand | Effet |
|--------|------------------|-------|
| **Mettre en pause** | Run actif (`running` / encodage) | `userPaused = true` ; arrêt coopératif workers après image courante |
| **Reprendre** | `userPaused` ou pause système **sans** `userPaused` | Si pause utilisateur : `userPaused = false` puis relance run ; si pause système seule : `forceResume` ignore throttle **jusqu’à** prochain événement thermique/batterie |
| **Analyser** (explicite 042) | Non en cours et non `userPaused` | Démarre run ; équivalent reprise sans flag pause |
| **Annuler** (explicite 042) | Run actif | `cancelSemanticIndexing` ; **ne modifie pas** `userPaused` |

## Sémantique pause utilisateur

- **Persistée** entre lancements (`UserDefaults`).
- Tant que `userPaused == true` : **aucun** auto-start ([demarrage-auto.md](demarrage-auto.md)).
- Distinct de l’état DB `idle` : l’UI affiche **En pause** même si `SemanticIndexingStatus.phase == .idle`.

## Fin d’image en cours

- Alignement [etats-analyse](../041-indexation-semantique-locale-persistante/contracts/etats-analyse.md) :
  - Commit réussi → `valid`.
  - Interruption avant commit → `pending` (recovery).
- **Interdit** : servir un vecteur pour `inProgress` interrompu.

## Pause système

- Ne change pas `userPaused`.
- Réduit workers ou stoppe selon [politique-thermique.md](politique-thermique.md).
- Message UI + bouton « Reprendre l’analyse » (libellé sans jargon).

## Coexistence interactive

- Recherche Contenu : **autorisée** pendant pause ou run.
- Défilement : **aucun** blocage prolongé du fil principal (FR-009).

## Accessibilité

- Libellés VoiceOver distincts : « Analyse en pause », « Analyse en cours », « Reprendre l’analyse ».