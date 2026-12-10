# Contrat : étape build « embed semantic model »

## Scripts concernés

- `Scripts/embed-semantic-model.sh` (nouveau)
- Invoqué par `Scripts/run-app.sh` et `Scripts/install-app.sh` **après** copie binaire/icône, **avant** `codesign`

## Variables

| Variable | Défaut | Effet |
|---|---|---|
| `MEDIAHUB_SEMANTIC_MODEL_SOURCE` | `$REPO_ROOT/.vendor/semantic-msiglip-paquet-v2` | Dossier paquet source |
| `CULLING_SKIP_EMBED_SEMANTIC_MODEL` | non défini | Si `1` et bundle cible `app-test` isolé uniquement : skip (à implémenter si requis pour tests script) |

## Erreurs (messages utilisateur / développeur)

| Condition | Code sortie | Message (substance) |
|---|---|---|
| Source absente | ≠ 0 | Indiquer variable et quickstart § préparer le paquet |
| Manifeste manquant / JSON invalide | ≠ 0 | Paquet incomplet |
| SHA artefact ≠ manifeste | ≠ 0 | Empreinte invalide + relatif path (sans chemin home complet) |
| `pairedImageVectorSpaceID` ≠ v2 | ≠ 0 | Paquet pas v2 |
| Échec re-vérification post-copie | ≠ 0 | Erreur copie vers staging |

## Non-régression scripts

Les tests `RunAppScriptTests` / `InstallAppScriptTests` MUST continuer à valider :

- Identifiant `com.mediahub.MediaHubCulling`
- Pas de `kill -9` / SIGKILL
- Pas de toucher Containers / Application Support
- Refus arguments inconnus

Ajouter assertions sur l'appel embed (présence dans le script source).