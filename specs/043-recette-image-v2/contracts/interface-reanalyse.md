# Contrat : Interface réanalyse (ancienne recette)

## Textes autorisés (français)

- « Analyse sur l’**ancienne recette** — à refaire »
- « **n** photos analysées avec la recette actuelle » (couverture v2)
- « **k** photos encore sur l’ancienne analyse »
- Bouton existant : « Analyser le contenu des photos de cette bibliothèque » (inchangé 042)

## Textes interdits (reprise 042 FR-007)

- probabilité, confiance, certitude, reconnu, identifié, correspond
- Aucun score de similarité

## Compteurs (panneau Détails / en-tête)

| Ligne | Signification |
|-------|---------------|
| Analysées (recette actuelle) | `valid` espace v2 dans la vue |
| Ancienne analyse | `valid` v1 sans `valid` v2 |
| Non analysées / échec / non pris en charge | règles 042 inchangées sur périmètre v2 |

## Comportement

- MUST NOT lancer l’analyse automatiquement à la détection de v1.
- MUST afficher clairement que la recherche ne s’appuie **que** sur v2.
- Import modèle : si manifeste texte paired v1 → refus avec message « Le paquet correspond à une ancienne recette d’image ; importez la version mise à jour du modèle. »