# Quickstart : Examiner une photo en grand (slice 009)

> **État au 2026-12-02 : implémenté et testé automatiquement ; les cinq contrôles ci-dessous ont été réalisés et réussis par l'utilisateur le 2026-12-02, sans détail communiqué (verification.md, § 8).** Les commandes ci-dessous n'ont **pas** été lancées sur `/tmp/culling-demo-viewer` ni sur l'application : seul le script a été éprouvé par `ViewerDemoFixturesTests`, sur des dossiers temporaires. Les fixtures sont **synthétiques** ; elles ne disent rien de la forme de vos vraies photos (couleur, formats, tailles réelles).

## Préparer (après implémentation ; depuis la racine du projet)

**Copie à ouvrir : la copie isolée de test**, `.build/app-test/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling.test` (catalogue et réglages à part, rien dans `/Applications`), reconstruite par `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` (n'ouvre rien). **Le dossier de démonstration est neuf** : si `D` ou `D.ref` existe, prenez un autre chemin ; **rien n'est supprimé ni écrasé**.

```bash
cd /Volumes/Photos/_DevTools/MediaHub_Culling
D=/tmp/culling-demo-viewer
REF="$D.ref"
manifest() { ( cd "$D" && LC_ALL=C find . -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256 ); }
ref()   { manifest > "$REF" && echo "référence prise : $(wc -l < "$REF" | tr -d ' ') fichiers"; }
check() { manifest | diff -u "$REF" - && echo "OK : chemins et contenus identiques à la référence"; }
[ -e "$D" ] || [ -e "$REF" ] && echo "EXISTE : autre chemin" || { Scripts/demo-library.sh --viewer "$D" && ref; }
open .build/app-test/MediaHubCulling.app
```

`ref` enregistre **chemins et contenus** (SHA-256 de chaque fichier) ; `check` compare à la dernière référence. Reprenez `ref` après chaque modification **volontaire** du dossier (`disparition`, `grande`) ; lancez `check` après vos essais : il doit répondre « OK » (la vue agrandie **ne doit rien écrire** dans le dossier).

Dans l'application : « Ajouter un dossier… », choisissez `D`, attendez la fin de la lecture. Une seule fois chacune : `Scripts/demo-library.sh --viewer-move "$D" disparition && ref` (le contrôle 5) et `Scripts/demo-library.sh --viewer-move "$D" grande && ref` (le contrôle 3) ; **actualisez (⌘R)** après chaque étape.

## Les cinq contrôles (à faire à la main, par vous)

1. **Ouvrir, naviguer, revenir.** Sélectionnez une photo, **Espace** : elle apparaît au centre, la barre dit le nom et « n sur N », le panneau de droite suit. **← / →** : photos voisines, arrêt aux extrémités. **Échap** : retour à la grille, **la dernière photo vue est sélectionnée et visible**, les flèches de la grille répondent. Cliquez dans le champ de filtre des mots-clés puis tapez **Espace** : **rien ne s'ouvre**, l'espace va dans le champ. Ouvrez « Rapprochements » (feuille) : **Espace** n'ouvre rien.
2. **100 % : un pixel d'image = un pixel physique.** Ouvrez `mire-3000x2000.png`, **Z**. L'indication dit « 100 % » **seulement quand la pleine résolution est là** (avant : « Chargement de la pleine résolution… » et l'image **n'est pas agrandie**). **Capture d'écran** (⇧⌘4) du carré marqué « 200 × 200 px » : le fichier de capture doit le montrer large de **200 pixels** (sur un écran Retina comme sur un écran 1×). Le damier d'un pixel doit être net, sans flou ni moiré d'interpolation. Ouvrez `scene-nette.jpg` puis `scene-floue.jpg` : **à 100 %**, la différence se voit ; en mode ajusté, elle est atténuée.
3. **Déplacer et tailles.** À 100 % : glisser, trackpad, **Maj + flèches** ; l'image **ne dépasse jamais** ses bords. Essayez `panorama-9000x1200.jpg` (un seul axe), `portrait-1200x9000.jpg`, `minuscule-16x16.png` (**jamais agrandie**, « déjà à 100 % »), `orient-1.jpg` à `orient-8.jpg` (la lettre « F » est **debout** et lisible dans chaque cas ; dimensions annoncées de l'image orientée), `trop-grande-12000x9000.png` (**100 % refusé avec une explication chiffrée**, l'application reste fluide). Passez à la photo suivante : elle s'ouvre **ajustée**.
4. **Trier depuis la vue agrandie.** Dans la vue agrandie : **P**, **R**, **X**, **U** posent la décision **sur la photo affichée**, la barre l'affiche. Enchaînez vite : **X**, **→**, **P**, **←** : chaque décision se retrouve sur **sa** photo (revenez à la grille et vérifiez). Activez « Passer à la photo suivante après une décision » dans le panneau de droite : après **P** la vue passe à la suivante **ajustée** ; après **U**, sur la dernière photo ou en cas d'erreur, elle reste.
5. **Échecs, sans alerte ni écriture.** `vide-0octet.jpg`, `texte-deguise.jpg`, `tronquee.jpg` : « Image illisible » (ou, pour la tronquée, ce que le système décode : **notez ce que vous voyez**) ; Z dit pourquoi il est inactif ; **← / →** et **P** fonctionnent. Après l'étape `disparition` et ⌘R : `a-supprimer.jpg` absente ou « Ce fichier ne peut pas être affiché », rien n'est retiré à votre insu. Renommez **temporairement** le dossier `D` dans le Finder, actualisez : la photo est **indisponible** (vignette atténuée si elle existe, **jamais l'original**), vous pouvez encore naviguer et décider ; remettez le nom. Puis `check` : **OK**.

Résultat à noter : réussi ou pas, **avec vos propres mots**, consigné **à part** des tests.

## Ce que ces contrôles ne disent pas

- Les **écrans à échelle non entière** (modes « mis à l'échelle » de macOS) : le 100 % est relatif à la mémoire d'affichage, pas toujours au pixel du panneau ; **non vérifié**.
- La **couleur** (aucune vérification colorimétrique), **VoiceOver** (libellés testés comme textes, non écoutés), le **plein écran** macOS.
- Les **vraies photos** : tailles, formats, profils de couleur, fichiers corrompus réels ; les fixtures sont synthétiques.
- La **comparaison** de deux prises : **slice suivante**, non construite.
- Les **performances** : aucune promesse ; la mesure de décodage (T004) est une mesure de catalogue de test sur images synthétiques, pas une validation de l'application.
