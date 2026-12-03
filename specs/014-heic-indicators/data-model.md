# Données : HEIC

Pas de table nouvelle. La ligne `ai_technical` reste une par photo, remplaçable, sans lien vers les décisions.

Ajouts de valeurs, pas de colonnes :

- `parameter_id` = `srgb8-white-matte-exif-long-edge-1600-imageio-heif` quand la photo est admise.
- `error_code` = `deepColor` quand la profondeur annoncée dépasse 8 bits ou qu'une carte de gain HDR est présente. Tous les nombres et les tailles analysées restent vides, comme pour les autres échecs.
- `error_code` = `undetermined` quand le type décodé, la profondeur, l'orientation ou la carte de gain ne peuvent pas être déterminés. Une clé `kCGImagePropertyDepth` absente sur un HEIC ou un HEIF entre dans ce cas. Aucun nombre n'est enregistré.
- `formula_id` inchangé sur une lecture réussie. Absent sur un échec, comme aujourd'hui.

Une lecture `deepColor` n'est pas une lecture périmée par la taille : elle décrit le fichier lu. Elle est remplacée seulement par une nouvelle demande explicite. Le calcul automatique (slice 015) ne devra pas la relancer en boucle.

Les identifiants JPEG et PNG ne sont pas réécrits.
