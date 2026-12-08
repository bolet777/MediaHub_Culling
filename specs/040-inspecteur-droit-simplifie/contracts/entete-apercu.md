# Contrat : en-tête, aperçu et sélecteur de membre

Références : C-01 à C-16 de [correspondance.md](correspondance.md). Maquette : [`Maquette/decision.png`](../../../Maquette/decision.png).

## Disposition (de haut en bas, largeur de contenu 300 pt)

1. **En-tête** (`inspector-header`)
   - Ligne 1 : titre (nom de fichier, ou nom commun d’un couple), gras 14 pt, 2 lignes au plus, troncature au milieu, `textSelection`, nom complet en aide ; à droite, menu « … » (`inspector-header-menu`) **s’il a au moins une entrée**.
   - Ligne 2 (selon le contexte) :
     - couple groupé : badge « DNG + JPG » (pastille `Theme.card`, texte secondaire) puis « 2 fichiers » avec chevron (`inspector-files-toggle`) ;
     - entrée d’un couple séparé : « 2 fichiers · séparés » avec chevron ;
     - sélection multiple : « Photo principale · N photos sélectionnées » (non cliquable) ;
     - photo seule : aucune ligne 2.
   - Ligne 3 : message de membre manquant ou d’indisponibilité (C-08), jamais replié.
   - Détails « 2 fichiers » (repliés par défaut, `EtatDepliage.fileDetailsOpen`) : pour chaque membre, nom complet (sélectionnable), format, taille, disponibilité ; puis « Afficher séparément » ou « Revenir au regroupement ».
2. **Aperçu** (`preview-box`) : boîte de **proportion 300 : 184** et de largeur égale à celle du contenu (300 × 184 pt à 340 pt de panneau : référence de disposition, pas une largeur fixe ; un panneau étroit rétrécit la boîte sans débordement), fond `Theme.card`, coin 10 pt, photo entière (`scaledToFit`), jamais recadrée ni agrandie au-delà de sa taille. États : chargement (`ProgressView`), image, échec (placeholder « Image illisible »), indisponible (placeholder « Photo indisponible », image atténuée).
3. **Sélecteur et agrandissement** (`preview-member-picker`, `preview-expand`) : pour un couple groupé, deux segments JPEG | DNG à largeur égale (hauteur 32 pt) et le bouton d’agrandissement 32 × 32 pt à droite ; hors couple groupé, le bouton d’agrandissement seul, aligné à droite.
4. **Ligne compacte** (`preview-info-line`) : « JPEG · 10,8 Mo · 7 déc. 2026 », 11,5 pt tertiaire, une ligne, troncature au milieu. En couple, le membre est le fichier consulté.

## Règles

| Règle | Contenu |
|---|---|
| Source du fichier montré | `model.consultedFile(forEntry:)` (inchangé) ; l’identité de l’entrée reste `photo.id` |
| Segment actif | membre consulté (`consultedByEntry`) ; valeur accessible « Consulté : JPEG » ou « Consulté : DNG » |
| Choisir un segment | appelle `consultJPEG()` / `consultDNG()` ; ne change ni `selectedPhotoID`, ni la sélection, ni `actionTargetPhotoIDs()` ; n’écrit rien |
| Segment d’un membre manquant | désactivé, avec la phrase existante du membre manquant en aide ; l’autre membre n’est pas substitué |
| Échec d’un DNG | l’aperçu dit l’échec du DNG ; le JPEG n’est pas montré à sa place ; revenir à JPEG rétablit l’image du JPEG |
| Chargement | l’image affichée est celle de `shown.id` (`controller.photoID == shown.id`), sinon chargement ; inchangé |
| Vue agrandie ouverte | suit le fichier consulté, comme aujourd’hui (`consult` resynchronise) |
| Bouton d’agrandissement | appelle `openViewer()` ; sans photo, absent ; en comparaison, ce que `openViewer()` fait aujourd’hui |
| Menu « … » de l’en-tête | couple groupé : « Afficher séparément » ; entrée séparée liée : « Revenir au regroupement » ; autre : absent |
| Hauteur | l’aperçu ne dépend pas du contenu de l’image : portrait, paysage, panorama et image minuscule occupent la même boîte |

## Pas de répétition

À l’état normal : nom 1 fois (en-tête), format 1 fois (ligne compacte), « présent » 0 fois. Un couple replié : nom commun 1 fois, aucun nom de membre visible. L’indisponibilité et l’illisibilité sont toujours dites.

## Test

- `InspectorHeaderTests` : un nom, une ligne, badge, « 2 fichiers » replié ; menu absent/présent ; membre manquant visible replié.
- `InspectorPreviewTests` : boîte 300 × 184 pt à 340 pt, proportion conservée à 280 pt sans débordement, portrait et paysage, sélecteur, aucune écriture, mêmes entrée et cible avant et après.
