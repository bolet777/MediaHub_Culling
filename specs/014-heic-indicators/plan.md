# Plan : lecture HEIC des indicateurs techniques

**Date** : 2026-12-03. **Statut** : **close le 2026-12-03**. Validation manuelle limitée dans [verification.md](verification.md). Commit local, aucun push. La slice 015 n'est pas commencée.

## Résumé

Étendre le bouton déjà livré aux images fixes HEIC, et aux HEIF seulement quand ImageIO les présente comme une image fixe admissible. Même formule. Nouvel identifiant de paramètres. Profondeur ou HDR : limite visible, zéro nombre. Fixtures temporaires distinctes des fichiers d'appareil.

## Contexte technique

La slice 013 est commitée (`5a6bbcfa4a9a833778b0bde0ba45f5cd1e59647c`). `measure(file:)` refuse tout ce qui n'est pas JPEG ou PNG. `ImageDecoder` sait déjà lire un en-tête et une vignette orientée. `rgbBitmap` produit le buffer sRGB 8 bits. Le détail est dans [research.md](research.md).

Constitution : Swift seul, sandbox inchangée, originaux intacts, décisions intactes, tests synthétiques, validation manuelle séparée.

## Structure

Cette slice ne vise que le chemin explicite.

- Politique pure, testable sans fichier : type d'image, nombre d'images, profondeur, présence d'une carte de gain → admettre, `deepColor`, ou `unsupported`.
- `measure(file:)` appelle cette politique avant la vignette. Le chemin JPEG/PNG ne change pas d'identifiant.
- Texte de `deepColor` dans les phrases déjà affichées sans ouvrir « Détails du calcul ».
- Les détails d'une lecture admise nomment l'identifiant nouveau et disent que ce n'est pas un JPEG sRGB.
- Pas de préférence, pas de file d'attente, pas de calcul à la sélection.

## Identifiants

| Cas | `formula_id` | `parameter_id` | Nombres |
|---|---|---|---|
| JPEG/PNG non réduit | inchangé | `…-area` | oui |
| JPEG/PNG réduit par ImageIO | inchangé | `…-imageio` | oui |
| HEIC/HEIF fixe, 8 bits annoncés, carte de gain non rapportée | inchangé | `srgb8-white-matte-exif-long-edge-1600-imageio-heif` | oui, non comparables aux deux lignes du dessus |
| HEIC/HEIF, clé de profondeur absente ou illisible | aucun | aucun | non, code `undetermined` |
| Profondeur > 8 ou carte de gain | aucun | aucun | non, code `deepColor` |
| Séquence, AVIF, TIFF, autre | aucun | aucun | non, `unsupported` |

Comparaison : l'avertissement existant suffit quand les identifiants diffèrent. Pas de nouvelle formule.

## Tests prévus

Méthode allégée, au moment de l'implémentation, pas maintenant.

- Politique : HEIC 8 bits admis ; HEIF image fixe admis avec la même réserve de fixture ; séquence refusée ; profondeur 10 ou 16 → `deepColor` ; carte de gain → `deepColor` ; clé de profondeur absente → `undetermined` ; JPEG inchangé.
- Fichier, si l'encodeur existe : HEIC synthétique, quatre nombres, identifiant nouveau, décision identique, orientation si l'étiquette s'écrit, erreur sur un fichier tronqué.
- Si l'encodeur manque : test ignoré par conception, phrase dans le compte rendu. Pas de téléchargement.
- Conteneur adapté : s'il est lu, le compte rendu dit qu'il ne prouve pas un HEIF d'appareil.
- Schéma : pas de nouvelle migration si `error_code` reste un texte. `deepColor` est une valeur de plus, pas une colonne.

Pas de campagne de mutations. Le test de catalogue qui vérifie la décision inchangée est reconduit sur un HEIC synthétique quand l'encodeur existe.

Une passe complète et une compilation seulement à la fin de l'implémentation future. Pas pour ces documents.

## Démonstration

`quickstart.md` : au plus trois contrôles manuels, fichiers temporaires. Les fichiers réels d'iPhone ou d'appareil restent une réserve, pas une étape.

## Arrêt

Aucun code, aucun HEIC créé, aucun commit de ces documents dans la slice 013.
