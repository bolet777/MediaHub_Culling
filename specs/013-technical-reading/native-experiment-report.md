# Bilan : expérimentation native Swift

**Date** : 2026-12-02. La voie Python reste dans [experiment-report.md](experiment-report.md) et n'est pas retenue pour cette slice. Aucune migration, aucune table, aucune interface. Droits de sandbox inchangés. Dépôt Facet et `/Applications/Facet.app` inchangés (mêmes empreintes qu'avant la sonde). Conteneur habituel de Culling inchangé. Pas de catalogue créé par la copie d'essai.

## Formules

`formula_id` : `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`

`parameter_id` : `srgb8-white-matte-exif-long-edge-1600-area`

- Gris : `(77×R + 150×G + 29×B + 128) >> 8`, après composite sur blanc en sRGB 8 bits, réarrangement EXIF, puis réduction de surface si le grand côté dépasse 1 600. Pas d'agrandissement.
- Netteté : variance de population du laplacien 4-voisins sur les pixels intérieurs. Cadre exclu. Absente si un côté est inférieur à 3. Pas de division par 50, pas de plafond.
- Exposition : luminance moyenne `ΣY / (N×255)`, proportion de `Y ≤ 29`, proportion de `Y ≥ 225`.

## Résultats vérifiés

17 tests ciblés, 0 échec. Cas calculés à part : noir, blanc, gris 128, moitié-moitié, pixel central (variance 144 500), moyenne de quatre pixels (128), huit orientations EXIF.

Copie sandboxée `com.mediahub.MediaHubCulling.technical-experiment`, douze fichiers dans son conteneur. Les deux passages donnent les mêmes nombres. Un fichier hors conteneur est refusé. Le JPEG illisible n'a pas de nombre.

| Image | Variance | Luminance | Sombres | Clairs | Taille analysée |
|---|---:|---:|---:|---:|---|
| noir | 0 | 0 | 1 | 0 | 32×32 |
| blanc | 0 | 1 | 0 | 1 | 32×32 |
| gris 128 | 0 | 0,501961 | 0 | 0 | 32×32 |
| moitiés | 4 335 | 0,5 | 0,5 | 0,5 | 32×32 |
| mire | 260 100 | 0,5 | 0,5 | 0,5 | 64×48 |
| mire, flou 1 | 28 201 | 0,5 | 0 | 0 | 64×48 |
| mire, flou 3 | 4 812 | 0,498 | 0 | 0 | 64×48 |
| mire, flou 6 | 1 365 | 0,498 | 0 | 0 | 64×48 |
| orientation 6, gris 90 | 0 | 0,352941 | 0 | 0 | 16×40 (stockée 40×16) |
| large | 0 | 0,156863 | 0 | 0 | 1 600×18 (stockée 1 800×20) |

Le flou progressif fait baisser la variance. Il ne la transforme pas en verdict.

## Différences avec Facet

Aucun chiffre Facet n'a été produit : la sonde Python n'a pas atteint les calculs. Les écarts sont ceux des définitions. Le gris n'est pas celui d'OpenCV. Les bords ne sont pas reflétés. Il n'y a pas de note `/ 50` ni de note d'exposition (pas de kurtosis, pas de pénalités). La réduction est une moyenne de surface, pas `INTER_AREA`. Le passage sRGB et le fond blanc n'existent pas dans le décodage Pillow. Ces nombres ne sont pas `tech_sharpness` ni `exposure_score`.

## Temps et mémoire

Dans la copie sandboxée : une image 0,0028 s ; douze images 0,052 s puis 0,054 s. Le second passage ne raccourcit pas le premier. Résident 13,5 Mo avant, 16,3 Mo après (+2,8 Mo).

Dans le test, douze images uniformes en mémoire : 0,022 s, résident d'environ 29,2 Mo à 29,5 Mo.

## Sandbox

Le calcul tourne dans le processus signé avec les droits actuels. Il quitte avant l'interface et n'ouvre pas de catalogue. Aucune exception de sandbox.

## Limites et recommandation

Les images sont synthétiques et petites. Une photothèque réelle n'a pas été lue. La variance dépend encore du contenu et du cadre analysé : deux photos de proportions différentes ne deviennent pas comparables par le seul plafond de 1 600. Texture, bruit et flou choisi déplacent le nombre sans dire s'il faut garder la photo.

Je ne recommande pas d'ouvrir la migration ni l'interface sur ce seul essai. Les formules tiennent, le coût de ces douze fichiers est faible, et rien n'oblige à revenir à OpenCV pour les imiter. L'intégration reste une décision à part.

## Suite du 2026-12-02 : vérifications, puis version essayable

La décision suivante a ouvert l'intégration. Deux vérifications l'ont précédée.

**Dossier autorisé par le panneau.** La copie `com.mediahub.MediaHubCulling.test`, droits inchangés, a résolu le signet déjà créé par le panneau pour `/private/tmp/culling-demo-collections`. Avant le signet, la lecture du JPEG était refusée. Après, 916 octets ont été lus, la taille exacte du fichier. Un fichier hors conteneur est resté refusé. Le catalogue d'essai (date 1796254337, 172 032 octets), le JPEG et le conteneur habituel de Culling (date 1796154995, 128 octets) n'ont pas changé.

**24 et 48 Mpx, en décodage réduit.** Le décodage ImageIO au grand côté 1 600 et le calcul sont séparés. Compilation de débogage, images synthétiques moitié noire moitié blanche.

| Fichier | Décodage | Calcul ensuite | Taille analysée | Écart de mémoire de la lecture |
|---|---:|---:|---|---:|
| JPEG 24 Mpx | 0,036 s | 0,54 s | 1 600×1 067 | +21 Mo |
| PNG 24 Mpx | 0,040 s | 0,53 s | 1 600×1 067 | +16 Mo |
| JPEG 48 Mpx | 0,041 s | 0,61 s | 1 600×1 200 | +22 Mo |
| PNG 48 Mpx | 0,096 s | 0,61 s | 1 600×1 200 | +16 Mo |

Le calcul domine, et ce temps est celui du Swift non optimisé. Le décodage ne garde pas l'image entière. Au-delà de 100 millions de pixels pondérés, le plafond déjà utilisé par la vue agrandie, rien n'est décodé.

Sur une mire fine de 3 200×1 800, la réduction de surface donne une variance de 1,000 et la réduction ImageIO 1,499, à luminance 0,500 et 0,501. Même taille analysée, 1 600×900. Ce n'est pas le même nombre. Le fichier réduit porte donc `srgb8-white-matte-exif-long-edge-1600-imageio`. Le gris, le laplacien et les seuils restent ceux de `…-area`. Les deux ne sont pas présentés comme comparables, ni comme des scores Facet.

L'intégration qui suit cette mesure est dans l'application : sélection figée, calcul en arrière-plan, annulation, table `ai_technical`, textes « Indicateurs techniques ». La passe `swift test` du 2026-12-02 compte 1 242 tests, 37 ignorés par conception, 0 échec. La copie isolée est `.build/app-test/MediaHubCulling.app`. La validation manuelle du 2026-12-03 est dans [verification.md](verification.md).

Le 2026-12-03, le panneau devient quatre lignes compactes (netteté, luminance moyenne, tons sombres et clairs en pourcentages). Les explications, dimensions, orientation et identifiants sont dans « Détails du calcul », fermé par défaut. Les formules et la table ne changent pas. L'utilisateur valide ce panneau et les cinq contrôles le même jour. Ce n'est pas une exécution de Facet ni une analyse IA. La clôture est dans [verification.md](verification.md).
