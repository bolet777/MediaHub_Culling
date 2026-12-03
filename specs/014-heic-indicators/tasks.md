# Tasks : lecture HEIC

**Statut** : **close le 2026-12-03.** Validation manuelle limitée, consignée dans [verification.md](verification.md). Commit local, aucun push. La slice 015 n'est pas commencée.

- [x] T001 Politique pure : admettre, `deepColor`, `unsupported`, et `undetermined` quand le type, la profondeur, l'orientation ou la carte de gain ne sont pas lisibles. Correction du 2026-12-03 : une clé de profondeur absente sur HEIC/HEIF est `undetermined`, aucun nombre. JPEG et PNG ne sont pas reclassés. Tests sans fichier réel.
- [x] T002 `measure(file:)` admet un HEIC/HEIF fixe après le type décodé, la profondeur, l'orientation, la carte de gain, le plafond et le dessin sRGB. JPEG et PNG gardent leurs identifiants. Plafond de poids inchangé.
- [x] T003 Texte `deepColor` et `undetermined` visibles sans ouvrir les détails. Détails d'une lecture admise : `srgb8-white-matte-exif-long-edge-1600-imageio-heif` et « Ce n'est pas un JPEG sRGB ».
- [x] T004 Fixture HEIC temporaire. Quatre nombres, décision inchangée, orientation 6 relue, fichier tronqué sans nombre. HEIF d'encodeur : test ignoré, l'encodeur ne l'a pas produit.
- [x] T005 Compte rendu : synthétique, HEIF d'encodeur non produit, conteneur adapté accepté par ImageIO mais non vérifié, fichier d'appareil non utilisé.
- [x] T006 Tests ciblés, puis une passe complète (`swift test`, 2026-12-03 : 1 265 tests, 39 ignorés par conception, 0 échec) et la compilation de `.build/app-test/MediaHubCulling.app`. Correction de la clé absente : filtre `TechnicalAdmissionTests|HEICIndicatorTests` (22 tests, 2 ignorés, 0 échec), puis reconstruction de la copie isolée. Passe complète non relancée après cette correction. Pas de téléchargement, pas de photothèque, pas de campagne de mutations.
- [x] T007 Démonstration écrite (`quickstart.md`, trois contrôles). Clôture du 2026-12-03 : l'utilisateur a validé que la lecture des indicateurs HEIC fonctionne après `./Scripts/run-app.sh`. Ce retour ne couvre pas toutes les variantes HEIC, le HDR, ni les profondeurs indéterminées. Les trois contrôles synthétiques ne sont pas présentés comme faits. Documents seulement : aucune passe de tests relancée pour cette clôture.

La slice 015 ne commence pas dans ces tâches.
