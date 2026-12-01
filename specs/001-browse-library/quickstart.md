# Quickstart: Parcourir une bibliothèque

Essai manuel de la slice, sur un dossier temporaire. Il ne remplace pas les
tests XCTest, et il n'est pas un palier à grande échelle (`docs/03-plan.md`,
section 3). Ne pas désigner une bibliothèque, un catalogue ou un disque réels.

Prérequis : macOS 14, les outils en ligne de commande de Xcode, et les outils
`sips`, `base64` et `stat`. Depuis la racine du dépôt :

```bash
swift test               # tests automatisés (images synthétiques, dossiers temporaires)
Scripts/run-app.sh       # construit .build/app/MediaHubCulling.app, la signe, l'ouvre
```

`Scripts/run-app.sh` assemble une application sandboxée dans `.build/app/`. Elle
n'installe rien dans `/Applications`. Un `swift run` simple lancerait un
exécutable sans sandbox : il ne sert pas à cet essai. Si un trousseau contient
une identité « Apple Development », elle signe l'application et les signets de
dossier survivent aux reconstructions ; sinon la signature est ad hoc et un
dossier devra être rechoisi après une reconstruction.

## 1. Fabriquer le dossier

```bash
ROOT=$(mktemp -d /tmp/culling-browse-XXXX)
SEED=$(mktemp /tmp/culling-seed-XXXX.png)
mkdir -p "$ROOT/a" "$ROOT/b"
base64 -D > "$SEED" << 'EOF'
iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==
EOF
for i in $(seq -w 1 12); do
  sips -s format jpeg "$SEED" --out "$ROOT/a/photo-$i.jpg" >/dev/null
done
for i in $(seq -w 1 9); do
  cp "$SEED" "$ROOT/b/photo-$i.png"
done
for i in $(seq -w 1 4); do
  sips -s format heic "$SEED" --out "$ROOT/a/photo-$i.heic" >/dev/null
done
for i in $(seq -w 1 3); do
  sips -s format tiff "$SEED" --out "$ROOT/b/photo-$i.tif" >/dev/null
done
for i in $(seq -w 1 2); do
  sips -s format gif "$SEED" --out "$ROOT/b/photo-$i.gif" >/dev/null
done
printf 'pas une image' > "$ROOT/a/broken.jpg"
printf 'sidecar' > "$ROOT/a/photo-01.jpg.xmp"
printf 'raw' > "$ROOT/b/ignore.cr2"
rm "$SEED"
find "$ROOT" -type f -exec stat -f '%N %z %m' {} \; | sort > "$ROOT.before"
echo "$ROOT"
```

Le dossier contient 30 photos prises en charge : 12 JPEG, 9 PNG, 4 HEIC,
3 TIFF et 2 GIF. Il contient aussi un JPEG illisible, un sidecar et un RAW,
qui ne comptent pas parmi les 30. WebP et HEIF ne sont pas produits par
`sips` sur cette machine ; les tests XCTest les couvrent avec ImageIO.

## 2. Parcourir

1. Lancer l'application avec `Scripts/run-app.sh`. Aucune bibliothèque n'est encore là.
2. Ouvrir le panneau (⌘O, ou « Ajouter un dossier »). Annuler une fois, et vérifier que rien n'a été ajouté. Dans le panneau, ⇧⌘G permet de saisir le chemin de `$ROOT`.
3. Ajouter `$ROOT` : confirmer le panneau. Des vignettes apparaissent avant la fin, avec un compteur. La fenêtre reste déplaçable et cliquable (SC-001, dans la limite de 30 secondes pour les photos prises en charge).
4. Vérifier que le RAW et le sidecar n'apparaissent pas comme des photos, et que `broken.jpg` est distingué sans empêcher les 30 autres (SC-006).
5. Sélectionner vingt photos à la suite. L'aperçu et le nom suivent. Pas d'étoiles ni d'analyse (SC-002).
6. Choisir de nouveau `$ROOT`. La barre latérale ne gagne pas une seconde entrée.
7. Clavier, **sans cliquer dans la grille** : juste après l'ouverture, la flèche droite choisit la première photo, puis les flèches se déplacent ; l'aperçu et le nom suivent à chaque pression. Refaire la même chose après : un clic sur une vignette, un clic sur une autre bibliothèque de la barre latérale (avec un second dossier temporaire), et ⌘O suivi de Échap. Vingt pressions de suite : le nom affiché est toujours celui de la photo en surbrillance.

## 3. Relancer

1. Quitter l'application complètement (⌘Q ou fermer la fenêtre).
2. Relancer avec `Scripts/run-app.sh`. `$ROOT` est de nouveau proposé sans panneau, et les photos reviennent (SC-003).

## 4. Dossier absent

1. Quitter. `mv "$ROOT" "$ROOT.away"`.
2. Relancer. L'application s'ouvre, la bibliothèque reste, un message la dit absente, les photos connues sont indisponibles (SC-004).
3. Quitter. `mv "$ROOT.away" "$ROOT"`. Relancer. Les photos redeviennent parcourables.

## 5. Aucune écriture

```bash
find "$ROOT" -type f -exec stat -f '%N %z %m' {} \; | sort > "$ROOT.after"
diff -u "$ROOT.before" "$ROOT.after"
rm -rf "$ROOT" "$ROOT.before" "$ROOT.after"
```

`diff` ne doit rien montrer (SC-005). Le fichier illisible reste distingué
pendant l'étape 2 (SC-006). Effacer le dossier temporaire termine l'essai
(SC-007).

## 6. Repartir de zéro (facultatif)

Ne supprimez pas le conteneur de l'application que vous utilisez. Pour un
essai propre, lancez plutôt une copie isolée, avec un autre identifiant et son
propre conteneur :

```bash
CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh
```

Cette copie vit dans `.build/app-test/` ; son conteneur est
`~/Library/Containers/com.mediahub.MediaHubCulling.test/`. Elle ne touche pas à
la mémoire de l'application normale. Pour la réinitialiser, quittez-la puis
supprimez uniquement ce conteneur de test.
