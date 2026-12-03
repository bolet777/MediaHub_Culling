# Contrat : lecture technique

**Date** : 2026-12-02, mise à jour le même jour.

## Voie retenue : résultat en processus

Réimplémentation Swift. Pas un échange avec un programme Facet. Pas de note sur 10.

Identifiants : `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`, et `srgb8-white-matte-exif-long-edge-1600-area` ou `srgb8-white-matte-exif-long-edge-1600-imageio`. Définitions dans [research.md](../research.md), voie retenue.

Une lecture réussie porte : variance du laplacien, ou son absence si l'image a moins de 3 pixels de côté ; luminance moyenne entre 0 et 1 ; proportion de tons `≤ 29` ; proportion de tons `≥ 225` ; largeur et hauteur stockées, après orientation, et analysées ; étiquette d'orientation ; redressement effectué ou non ; réduction effectuée ou non.

Une lecture échouée ne porte aucun de ces nombres. Codes : `missing`, `unreadable`, `unsupported`, `tooLarge` (plus de 100 000 000 pixels pondérés, plafond de la vue agrandie), `changed` (le fichier a bougé pendant la lecture).

Phrase d'accompagnement, pas un verdict : « Variance du laplacien et proportions de tons. Ce n'est pas une décision. »

Mots interdits dans les textes de cette lecture : mauvaise, ratée, floue, mal exposée, sous-exposée, surexposée, meilleure, garder, rejeter, conserver.

## Textes de l'interface

Titre : « Indicateurs techniques ». Lignes compactes, icônes discrètes, valeurs lisibles. Pas de jauge de netteté, pas de pastille verte, pas de ligne « Doublons ».

- Netteté : l'indice seul, par exemple « 12,5 ». Pas de qualification « Excellente » ni d'autre seuil.
- Luminance moyenne : le niveau entre 0 et 1, par exemple « 0,500 ». Ce n'est pas une qualité d'exposition.
- Tons sombres et tons clairs : des pourcentages, par exemple « 0 % » et « 25 % ».
- « Détails du calcul », fermé par défaut : les quatre explications, la taille analysée, le redressement, `formula_id`, `parameter_id`, et « Variance du laplacien et proportions de tons. Ce n'est pas une décision. »
- Bouton : « Lire les indicateurs » avant une lecture réussie de la sélection ; « Lecture en cours… », désactivé, pendant la demande ; « Recalculer les indicateurs » dès qu'une photo de la sélection a déjà une lecture réussie. « Annuler la lecture » reste à part, visible seulement pendant la demande.
- Deux photos aux conditions différentes : « Conditions de calcul différentes : ces indicateurs ne se comparent pas. »
- En attente : « Lecture technique en cours. » Les nombres précédents de cette photo ne sont pas montrés.
- Échec : « Cette photo n'a pas pu être lue. » puis la phrase du code, sans nombre, sans ouvrir les détails.
- Fichier différent de celui qui a été lu : « Cette lecture ne correspond plus au fichier. » Les nombres ne sont pas montrés comme actuels.
- Refus : « Sélectionnez entre une et douze photos. » ou « Douze photos au plus. La sélection en compte ‹n›. »

Mots absents de ces textes : mauvaise, ratée, floue, mal exposée, sous-exposée, surexposée, meilleure, garder, rejeter, conserver, bouchée, brûlée. Pas de note sur 10.

L'annexe Python qui suit n'est pas le contrat de cette interface.

## Annexe : échange Python, non retenu

**Version de contrat** : 1. Écrit pour un adaptateur qui importerait le commit Facet. Cette voie est abandonnée pour la slice. Le texte reste comme trace. L'adaptateur n'est pas le programme de la slice.

Les événements sont du JSON, une ligne par événement, sur la sortie standard. Le fichier de tâche est dans le dossier privé de la demande.

## 1. Fichier de tâche

```text
{
  protocol: "1",
  job_id: texte,
  formula_id: "facet-2dadc489/sharpness-laplacian-div50-cap10/exposure-histogram-v1",
  parameter_id: "long-edge-1600-inter-area-exif-transpose-scipy-kurtosis",
  items: [{ asset_id, path, size, mtime }]
}
```

`items` compte de 1 à 12. `path` est un chemin absolu déjà autorisé par le signet du dossier. L'adaptateur ne choisit pas d'autres fichiers.

## 2. Événements

| Événement | Champs | Quand |
|---|---|---|
| `hello` | `protocol`, `engine_name`, `engine_version`, `engine_commit`, `formula_id`, `parameter_id` | au démarrage, avant toute photo. Un commit ou une formule inattendus : Swift arrête la demande et n'enregistre rien. |
| `progress` | `job_id`, `current`, `total`, `asset_id` | après chaque photo, réussie ou non. `current` ne dépasse pas `total`. |
| `result` | `job_id`, `asset_id`, `sharpness_display`, `sharpness_raw`, `exposure_display`, `mean_luminance`, `shadow_mass`, `highlight_mass`, `source_width`, `source_height`, `analyzed_width`, `analyzed_height`, `orientation_tag`, `orientation_applied`, `input_size`, `input_mtime` | photo réussie. Les nombres respectent `data-model.md`, section 1. |
| `error` | `job_id`, `asset_id`, `code`, `message` | photo non lue. `code` est l'un de `unreadable`, `missing`, `unsupported`, `too_large`. `message` ne contient pas « mauvaise », « ratée », « floue » ni « mal exposée ». |
| `done` | `job_id`, `status` | `completed` ou `cancelled`. Dernier événement de la demande. |

## 3. Règles

- Un `result` ou un `error` pour un `asset_id` absent de la tâche est ignoré par Swift.
- Après `done`, tout événement suivant est ignoré.
- Annulation : Swift demande l'arrêt du processus et n'accepte plus de `result`. Les `result` déjà enregistrés pour ce `job_id` restent.
- Empreinte : si `input_size` ou `input_mtime` diffère de la photo au moment d'écrire, la ligne n'est pas écrite.
- Bibliothèque : si la bibliothèque affichée n'est plus celle de la demande, les événements sont ignorés.
- Deux demandes : Swift ne lance pas un second processus tant que le premier n'a pas émis `done` ou n'a pas été arrêté.
- Annulation pendant une photo : aucun événement `error` pour cette photo, aucune ligne écrite pour elle. Les `result` déjà enregistrés pour ce `job_id` restent. Il n'y a pas de code `cancelled_incomplete`.
- Processus terminé sans `done` : Swift classe la demande `failed`. C'est un échec du processus, distinct de l'échec d'une photo. Les lignes déjà écrites restent. Aucune ligne nouvelle n'est écrite. L'adaptateur n'émet pas ce statut : `done.status` reste `completed` ou `cancelled`.
- Changement de vue (période, collection, filtre, personne) : la liste figée au lancement continue. Les mesures restent attachées à leurs photos. La vue affichée ne montre pas les nombres d'une autre photo.

## 4. Textes affichés

Indicateurs, pas des verdicts.

- Netteté : « Netteté technique : ‹n› ». Dessous : « Variance du laplacien ‹brute›, image analysée ‹largeur›×‹hauteur› px, grand côté plafonné à 1 600. Une valeur basse décrit peu de contours à cette taille. Ce n'est pas un jugement. »
- Exposition : « Indicateur d'exposition : ‹n› ». Dessous : « Répartition des tons, luminance moyenne ‹mean›. Une image sombre ou très contrastée peut avoir un indicateur bas. Ce n'est pas un jugement. »
- Conditions : « Formule ‹formula_id court›, paramètres ‹parameter_id court›, redressement ‹oui ou non›. »
- Si deux photos affichées n'ont pas le même `formula_id` ou le même `parameter_id` : « Conditions de calcul différentes : ces indicateurs ne se comparent pas. »
- En attente : « Lecture technique en cours. » Pas de nombre tant que cette photo, dans cette demande, n'a pas de `result` ni d'`error`.
- Échec : « Cette photo n'a pas pu être lue. » suivi du code, sans nombre.
- Moteur absent : « La lecture technique n'est pas installée. Le tri reste disponible. »

Mots interdits dans ces textes : mauvaise, ratée, floue, mal exposée, sous-exposée, surexposée, meilleure, garder, rejeter.

## 5. Ce que l'adaptateur ne fait pas

Il n'écrit pas à côté des photos. Il n'ouvre pas la base du Facet personnel. Il n'appelle pas `get_exposure_score`, `get_iso_adjusted_sharpness`, ni `score_photo_from_pil`. Il ne télécharge rien au moment d'une lecture.
