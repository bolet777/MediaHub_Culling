# Démonstration : HEIC

**Date** : 2026-12-03. Slice close. Validation manuelle de l'utilisateur le 2026-12-03 : la lecture des indicateurs HEIC fonctionne après `./Scripts/run-app.sh`. Les trois contrôles ci-dessous ne sont pas présentés comme exécutés. Les variantes HEIC, le HDR et les profondeurs indéterminées ne sont pas couverts par ce retour.

Le parcours habituel est l'application de développement :

```bash
./Scripts/run-app.sh
```

Elle reconstruit `.build/app/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling`, et rouvre cette copie. Le catalogue déjà utilisé par cet identifiant est conservé. La copie `.build/app-test` n'est pas ce parcours.

Les gestes utiles se font dans cette application : sélectionner une photo, « Lire les indicateurs ». Le calcul à la sélection (slice 015) n'existe pas. Un dossier synthétique n'est utile que pour un essai séparé, jamais comme substitut d'une photo d'appareil.

Dossier temporaire hors du dépôt, fabriqué par le script à partir de pixels synthétiques. Pas de photo personnelle, pas de fichier d'iPhone copié. Si l'encodeur HEIC du système manque, la démonstration ne se fait pas : le script le dit, il ne télécharge rien.

```bash
Scripts/demo-heic-indicators.sh
```

Le dossier par défaut est `/tmp/culling-014-demo`. Un autre chemin sous `/tmp` ou `$TMPDIR` est accepté. Le script refuse un dossier qui n'est pas vide, un lien symbolique, et tout dossier hors répertoire temporaire. Il ne supprime rien.

Fichiers : `ordinaire.heic` (synthétique), `plat.jpg`, et soit `limite.heic` (profondeur annoncée, pas une carte de gain d'appareil) soit `tronque.heic`. `compte-rendu.txt` dit lequel, et rappelle qu'aucun fichier n'est une photo d'iPhone. Le HEIF d'encodeur et le conteneur adapté ne sont pas dans ce dossier : ils ne sont pas des preuves.

Ouvrir ce dossier avec l'application lancée par `./Scripts/run-app.sh`. Rien dans `/Applications`.

## Contrôles manuels (trois)

1. Ouvrir le dossier par le panneau. Sélectionner `ordinaire.heic`. « Lire les indicateurs ». Quatre lignes, détails fermés. Les ouvrir : identifiant `srgb8-white-matte-exif-long-edge-1600-imageio-heif`, mention que ce n'est pas un JPEG sRGB. Aucun mot de jugement.
2. Lire aussi `plat.jpg`. Les comparer. L'avertissement « Conditions de calcul différentes : ces indicateurs ne se comparent pas. » apparaît. Une décision posée sur le HEIC reste.
3. Demander la lecture de `limite.heic` s'il est là, sinon de `tronque.heic`. Aucun nombre. La limite ou l'erreur est visible sans ouvrir les détails.

L'invalidation par remplacement de fichier n'est pas un contrôle manuel. Les fichiers réels d'iPhone ou d'appareil ne font pas partie de ces trois contrôles.

## Réserves à conserver après coup

Couleur à l'écran, VoiceOver, photothèque réelle, HEIF d'appareil (l'encodeur n'en a pas produit sur la machine du 2026-12-03), HDR réel (la fixture n'a pas de carte de gain). Un conteneur seulement adapté, même accepté par ImageIO, n'est pas un HEIF vérifié.
