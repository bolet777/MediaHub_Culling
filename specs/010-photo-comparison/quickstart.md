# Quickstart : Comparer deux prises (slice 010)

> **État au 2026-12-02 : slice close.** L'utilisateur a réalisé et réussi cinq contrôles manuels le 2026-12-02 (ouverture et sortie, zoom et activation des volets, décisions sans avance automatique, indépendance du volet valide, disposition à la largeur minimale), **sans détail communiqué** ; les étapes `disparition` et `grandes` ci-dessous ne sont **pas** présentées comme essayées à la main (`verification.md`, § 7). `Scripts/demo-library.sh --compare` et `--compare-move … disparition` ont aussi été essayés par l'assistant sur un dossier jetable (supprimé ensuite). Les fixtures sont **synthétiques** ; elles ne disent rien de la forme de vos vraies photos (couleur, formats, tailles réelles).

## Préparer (après implémentation ; depuis la racine du projet)

**Copie à ouvrir : la copie isolée de test**, `.build/app-test/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling.test` (catalogue et réglages à part, rien dans `/Applications`), reconstruite par `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` (n'ouvre rien). **Le dossier de démonstration est neuf** : si `D` ou `D.ref` existe, prenez un autre chemin ; **rien n'est supprimé ni écrasé**.

```bash
cd /Volumes/Photos/_DevTools/MediaHub_Culling
D=/tmp/culling-demo-compare
REF="$D.ref"
manifest() { ( cd "$D" && LC_ALL=C find . -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256 ); }
ref()   { manifest > "$REF" && echo "référence prise : $(wc -l < "$REF" | tr -d ' ') fichiers"; }
check() { manifest | diff -u "$REF" - && echo "OK : chemins et contenus identiques à la référence"; }
[ -e "$D" ] || [ -e "$REF" ] && echo "EXISTE : autre chemin" || { Scripts/demo-library.sh --compare "$D" && ref; }
open .build/app-test/MediaHubCulling.app
```

`ref` enregistre **chemins et contenus** (SHA-256 de chaque fichier) ; `check` compare à la dernière référence. Reprenez `ref` après chaque modification **volontaire** du dossier (`disparition`, `grandes`) ; lancez `check` après vos essais : il doit répondre « OK » (la comparaison **ne doit rien écrire** dans le dossier).

Dans l'application : « Ajouter un dossier… », choisissez `D`, attendez la fin de la lecture. Deux étapes, **une seule fois chacune**, quand le contrôle le demande : `Scripts/demo-library.sh --compare-move "$D" disparition && ref` (contrôle 4) et `Scripts/demo-library.sh --compare-move "$D" grandes && ref` (contrôle 5) ; **actualisez (⌘R)** après chaque étape.

## Les cinq contrôles (à faire à la main, par vous)

1. **Choisir, ouvrir, revenir.** Sélectionnez `prise-1a.jpg`, **C** : un bandeau dit « Photo à comparer : prise-1a.jpg… » et **rien ne s'ouvre**. Sélectionnez `prise-1b.jpg`, **C** : la comparaison s'ouvre, **1a à gauche, 1b à droite**, l'étiquette et le cadre **« Active »** sont sur 1b, le panneau de droite montre 1b. **Échap** : retour à la grille, **1b est sélectionnée et visible**, les flèches de la grille répondent, plus de bandeau. Refaites **C** sur 1a puis **C** de nouveau sur 1a : la marque disparaît. Ouvrez une feuille (« Rapprochements ») ou cliquez le champ de filtre des mots-clés : **C** ne fait rien. Depuis la vue agrandie (Espace), **C**, flèche, **C** ouvre aussi la comparaison.
2. **Détails à 100 %, tailles et orientations.** Ouvrez `prise-2a.jpg` (gauche) et `prise-2b.jpg` : chaque volet dit **son** pourcentage « Ajusté : n % » et ses dimensions (différentes). Sur le volet actif, **Z** : « Chargement de la pleine résolution… » (image **non agrandie**) puis « 100 % » ; **l'autre volet ne bouge pas**. **Tab**, **Z** : les deux sont à 100 %. Déplacez l'image au glisser, au défilement, et avec **Maj + flèches** (volet actif) : elle ne dépasse jamais ses bords. Sur `prise-1a.jpg` / `prise-1b.jpg` à 100 %, comparez le **détail** de la texture. Sur `prise-3a.jpg` / `prise-3b.jpg`, la lettre « F » du portrait est **debout** et ses dimensions sont celles de l'image orientée. **Cliquez le volet inactif** : il devient actif **sans** glisser ni zoomer.
3. **Décider sur la bonne photo, remplacer.** Avec 1a et 1b : **X** sur la photo active, **Tab**, **P** : revenez à la grille, **chaque** photo a **sa** décision. Activez « Passer à la photo suivante après une décision » dans le panneau de droite : pendant la comparaison la case est **grisée** (« Inactif pendant la comparaison ») et **aucune photo ne change** après une décision ; au retour à la grille, l'option **agit comme avant**. Ouvrez la paire `prise-4b` / `prise-4d`, volet droit actif : **→** remplace la photo de droite par `prise-4e` (jamais par `prise-4d`) ; **←** la remplace en **sautant** `prise-4d` ; le volet gauche **ne change pas** et la nouvelle photo s'ouvre ajustée.
4. **Échecs et photo disparue, sans rendre l'autre inutilisable.** Comparez `prise-5-illisible.jpg` et `prise-5-ok.jpg` : le volet illisible dit « Image illisible », **Z** y dit pourquoi il est inactif, l'autre volet se comporte **normalement** ; **P** et **flèches** fonctionnent. Puis ouvrez la comparaison de `prise-5-a-supprimer.jpg` (gauche) et `prise-5-ok.jpg` (droite, active) et **laissez-la ouverte** ; dans le terminal : `Scripts/demo-library.sh --compare-move "$D" disparition && ref`, puis **⌘R** dans l'application : le volet gauche (photo inactive retirée) dit « Cette photo n'est plus dans la liste. » **sans alerte**, `Tab` et le clic **ne l'activent pas**, le volet droit **continue** (décision, **Z**). Renommez **temporairement** le dossier `D` dans le Finder, actualisez : les photos sont **indisponibles** (vignette atténuée si elle existe, **jamais l'original**) ; remettez le nom. Puis `check` : **OK**.
5. **Mémoire : deux grandes images, et la fenêtre étroite.** Après `grandes`, comparez `grande-6a.png` (48 Mpx) et `grande-6b.png` (56 Mpx). **Z** sur la première : « 100 % ». **Tab**, **Z** sur la seconde : **refus avec chiffres** (« … dépassent les 100 millions disponibles pour deux photos. Repassez l'autre photo en mode ajusté (Z)… »), **sans jamais** afficher l'image ajustée sous « 100 % » ; l'application reste fluide. **Tab**, **Z** (la première repasse en ajusté), **Tab**, **Z** : la seconde passe à 100 %. Réduisez ensuite la fenêtre à sa **taille minimale** : les deux volets restent lisibles (noms tronqués, rien de superposé), même étroits. (Vous pouvez observer la mémoire dans le Moniteur d'activité ; **aucun seuil n'est promis**.)

Résultat : consigné **à part** des tests dans `verification.md`, § 7.

## Ce que ces contrôles ne disent pas

- La **mémoire réelle** sur votre machine et avec vos vraies photos : la mesure (T004) porte sur des images synthétiques, sur la machine de développement ; une machine à 8 Go peut être plus juste.
- Les **écrans à échelle non entière** (modes « mis à l'échelle ») : le 100 % est relatif à la mémoire d'affichage ; **non vérifié**.
- La **couleur** (aucune vérification colorimétrique), **VoiceOver** (libellés testés comme textes, non écoutés), le **plein écran** macOS.
- Les **vraies photos** : tailles, formats, profils de couleur, fichiers corrompus réels ; un **JPEG tronqué** peut être affiché sans avertissement (009).
- Le **zoom synchronisé**, l'échange des volets, trois photos ou plus, le regroupement de prises proches : **non construits**.
