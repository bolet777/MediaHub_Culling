# Feature Specification: Liste enrichie

**Created**: 2026-12-21

**Status**: Close le 2026-12-21, validée par l'auteur après essai manuel.

**Input**: demande de l'auteur du 2026-12-21 : enrichir la vue liste en gardant une ligne par photo ; colonnes miniature et nom, date et heure de prise de vue, réglages (focale, ouverture, vitesse, ISO), format et poids, étoiles, puis l'icône de décision actuelle ; métadonnées en texte atténué, colonnes alignées ; colonnes visibles choisies dans « Affichage » ; dans une fenêtre étroite, masquer d'abord le poids, puis les réglages ; style visuel conservé.

## Décisions

- **D1 — Source des données.** Le catalogue ne garde que le jour de prise de vue (`src_capture`, 080) et aucun réglage. La date, l'heure et les réglages sont lus dans l'EXIF rendu par ImageIO (`ShootingDetails`, `CullingMedia`), **à la demande, pour les lignes affichées**, hors du fil principal (deux lectures au plus en parallèle), annulés quand la ligne quitte l'écran, comme les miniatures. Résultat gardé en mémoire par fichier (chemin, taille, date de modification), borné. Rien n'est écrit : ni catalogue, ni original, ni cache disque. Pas de migration.
- **D2 — Date.** `DateTimeOriginal`, sinon `DateTimeDigitized`, validés comme en 080 ; affichés tels qu'écrits, sans décalage horaire. Format numérique à deux chiffres (`AppLocale`).
- **D3 — Format et poids.** Format : extension en capitales. Poids : taille du fichier du catalogue (`Format.bytes`). Aucune lecture de fichier.
- **D4 — Colonnes.** Largeurs fixes posées depuis le bord droit (`ListRowMetrics`) : toutes les lignes ayant la même largeur, chaque colonne est au même x d'une ligne à l'autre. Le nom prend le reste. Réglages en quatre sous-colonnes (focale, ouverture, vitesse, ISO), chiffres à chasse fixe. Pas d'en-tête de colonnes.
- **D5 — Choix des colonnes.** Menu « Affichage » de la barre, section « Colonnes de la liste », seulement en mode liste : Date et heure, Réglages, Format et poids, Étoiles. Miniature, nom et décision restent toujours. Préférence d'application (`libraryListHiddenColumns` : colonnes masquées). Choisir une colonne abandonne un brouillon de filtres ouvert, comme les autres choix d'Affichage (096 D7).
- **D6 — Fenêtre étroite.** Si le nom descendait sous 140 pt : masquer le poids, puis les réglages. La date, le format, les étoiles et la décision restent.
- **D7 — Style.** Nom inchangé (`nsTextSecondary`). Métadonnées en `nsTextTertiary` (même teinte que `Theme.textTertiary`). Hauteur de ligne, miniature, étoiles et décision inchangées.
- **D8 — Accessibilité.** Le libellé de la ligne ajoute, après le nom, les textes des colonnes choisies (indépendamment de la largeur).

## Requirements

- **FR-001** : une ligne par photo, colonnes dans l'ordre de la demande.
- **FR-002** : seules les lignes affichées sont lues ; une ligne hors écran annule sa lecture.
- **FR-003** : aucune écriture (catalogue, original, sidecar, cache disque).
- **FR-004** : colonnes alignées d'une ligne à l'autre, quelle que soit la longueur du nom.
- **FR-005** : choix des colonnes mémorisé ; écrit seulement quand il change.
- **FR-006** : poids masqué avant les réglages quand la largeur manque.
- **FR-007** : textes par `L10n` (fr, en) ; nombres et dates par `AppLocale`.

## Tests

`ShootingDetailsTests` (lecture EXIF, original inchangé, cache, annulation, borne), `ListColumnsTests` (préférence, ordre de masquage, formats français, alignement, couleurs, accessibilité), `ListColumnMenuModelTests` (menu Affichage), `ListColumnsGridTests` (vrais fichiers, lignes affichées seulement).

## Hors périmètre

En-tête de colonnes, tri par colonne, largeurs réglables, réglages dans les vignettes ou l'inspecteur, lecture dans le catalogue.
