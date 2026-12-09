# Contrat : États d’analyse

## Énumération

| État | Signification | Servi en lecture ? |
|---|---|---|
| `pending` | Éligible, pas encore encodé ou ré-enfile après invalidation | Non |
| `inProgress` | Encodage commencé, vecteur pas encore validé | Non |
| `valid` | Vecteur FP16 présent, empreinte et espace concordent | Oui (API interne) |
| `stale` | Vecteur obsolète (fichier, espace ou photo) | Non |
| `failed` | Erreur récupérable (décodage, Core ML, disque) | Non |
| `unsupported` | Format ou configuration refusé de façon stable | Non |

## Transitions autorisées

- `pending` → `inProgress` : une seule tâche à la fois par `(asset_id, space)` (verrou logique).
- `inProgress` → `valid` : vecteur écrit en une transaction.
- `inProgress` → `failed` : pas de vecteur partiel servi.
- `inProgress` → `pending` : annulation lot (ré-enfile).
- `valid` → `stale` : dérive de binding (bibliothèque, chemin, empreinte), changement d’espace actif, ou photo retirée ([invalidation-encodage.md](invalidation-encodage.md)).
- `inProgress` → (aucun `valid`) : commit rejeté (supersédé, annulé, source changée) ; la ligne reste `pending` ou `inProgress` selon transaction de `beginEncoding` / abandon.
- `failed` → `pending` : retry explicite ou politique automatique avec `attemptCount` max et délai minimum.
- `*` → `unsupported` : décision définitive tant que format/modèle inchangé.

## Nouvelle tentative

- `attemptCount` incrémenté à chaque `failed`.
- Backoff minimal : configurable, défaut ≥ 60 s pour même `asset_id` sans changement empreinte.
- Pas de boucle infinie sur même fichier illisible : basculer `unsupported` après N tentatives (N à fixer en impl., défaut 3).

## Progression UI (future)

Cette slice expose des compteurs bruts (`pending`, `valid`, `failed`) pour tests ; pas d’interface recherche.