# Modèle de données : lecture technique

**Date** : 2026-12-02, mise à jour le même jour.

**Migration `v8-technical`, table `ai_technical`.** Le nom de table vient du croquis du matin. Le contenu n'est pas une analyse IA et pas une note Facet. Une ligne par photo, remplacée par la lecture suivante. Pas de clé étrangère vers `src_asset`, `cull_decision` ou `cull_member`.

Les champs de note sur 10 du croquis Python (`sharpness_display`, `exposure_display`, `engine_commit`) ne sont pas créés.

## 1. Lecture technique (`TechnicalReading`, table `ai_technical`)

Une ligne par photo. Une nouvelle lecture réussie ou un échec **remplace** la ligne. Il n'y a pas d'historique. L'état « en attente » vit dans la demande en mémoire : il n'est pas une ligne.

| Champ | Contrainte | Rôle |
|---|---|---|
| `asset_id` | entier, clé primaire, `> 0` | la photo (`src_asset.id`). Pas de clé étrangère : supprimer la photo ne doit ni détruire ni bloquer autre chose par cascade. Un identifiant n'est pas réattribué. |
| `lib_id` | entier `> 0`, obligatoire | bibliothèque au moment de la lecture. Contexte, pas une identité de remplacement. |
| `state` | `ready` ou `failed` | `ready` : luminance et proportions présentes. La variance peut manquer si un côté analysé est inférieur à 3. `failed` : aucun nombre. |
| `laplacian_variance` | réel `>= 0`, ou nul | variance du laplacien. Nul si `failed`, ou si l'image est trop petite. |
| `mean_luminance` | réel de 0 à 1, ou nul | niveau moyen. Nul si `failed`. |
| `shadow_proportion` | réel de 0 à 1, ou nul | part des tons `≤ 29`. Nul si `failed`. |
| `highlight_proportion` | réel de 0 à 1, ou nul | part des tons `≥ 225`. Nul si `failed`. |
| `formula_id` | texte non vide | `culling-swift/laplacian-interior-4/mean-shadow29-highlight225` |
| `parameter_id` | texte non vide | `…-area` ou `…-imageio`, selon que le fichier a été réduit. |
| `stored_width`, `stored_height` | entiers, ou nuls ensemble | taille stockée dans le fichier. |
| `source_width`, `source_height` | entiers, ou nuls ensemble | taille après orientation, avant réduction. |
| `analyzed_width`, `analyzed_height` | entiers, ou nuls ensemble | taille passée au laplacien. Nuls si `failed`. |
| `orientation_tag` | entier 1 à 8, ou nul | étiquette EXIF. |
| `orientation_applied` | `0` ou `1` | `1` si l'étiquette est 2 à 8. |
| `computed_at` | réel obligatoire | fin du calcul de cette photo. |
| `job_id` | texte non vide | demande qui a produit la ligne. |
| `input_size` | entier `>= 0` | taille du fichier au moment de la lecture. |
| `input_mtime` | réel | date de modification du fichier au moment de la lecture. |
| `rel_path` | texte non vide, sans `/` initial | copie de contexte. Ne rattache pas la lecture à un autre fichier. |
| `error_code` | texte, ou nul | nul si `ready`. Obligatoire si `failed`. |
| `error_text` | texte, ou nul | phrase affichable si `failed`. Nul si `ready`. |

Cohérence de ligne :

- `state = ready` : `mean_luminance`, `shadow_proportion`, `highlight_proportion`, `analyzed_width` et `analyzed_height` sont présents ; `error_code` et `error_text` sont nuls.
- `state = failed` : variance, luminance, proportions et taille analysée sont nuls ; `error_code` est présent.
- Les paires de dimensions sont toutes deux présentes ou toutes deux nulles.

`error_code` admis : `missing`, `unreadable`, `unsupported`, `tooLarge`, `changed`.

L'annulation n'écrit pas de ligne pour la photo en cours. Les lignes déjà écrites restent. Il n'y a pas de code `cancelled_incomplete`. Une demande interrompue ne reprend pas au relancement. Si la taille ou la date du fichier n'est plus celle enregistrée, les nombres ne sont plus présentés comme actuels.

## 2. Demande en mémoire (`TechnicalRequest`, pas une table)

Figée au lancement :

| Champ | Contrainte |
|---|---|
| `job_id` | texte non vide, nouveau à chaque demande |
| `library_id` | la bibliothèque affichée |
| `asset_ids` | 1 à 12 identifiants, sans doublon, tous dans la vue affichée à cet instant |
| `formula_id`, `parameter_id` | ceux du moteur prêt ; une demande ne mélange pas deux formules |

Transitions : `idle` → `running` → `completed`, `cancelled` ou `failed` (échec du processus, distinct de l'échec d'une photo). Annuler depuis `running` mène à `cancelled`. Un résultat dont le `job_id` n'est pas celui de la demande `running` est ignoré.

## 3. Décision manuelle

Inchangée : table `cull_decision` déjà livrée. Cette slice ne la lit que pour prouver qu'une lecture ne la modifie pas. Aucun champ de décision n'est copié dans `ai_technical`.

## 4. Ce qui n'est pas stocké

Histogramme binaire de Facet, note globale, esthétique, visages, série, classement, chemin absolu comme clé, base Facet.
