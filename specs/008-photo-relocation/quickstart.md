# Quickstart : Retrouver une photo renommée ou déplacée (livraisons 1 et 2)

> **État au 2026-12-02 : livraison 1 validée manuellement par l'utilisateur (sans détail des scénarios consigné) ; livraison 2 implémentée, corrigée de deux défauts (oubli 005, listes tronquées) et validée manuellement par l'utilisateur le 2026-12-02 (les quatre contrôles ci-dessous ont été faits par lui, sans détail consigné au-delà de leur réussite)** (section « Livraison 2 » plus bas). L'agent n'a émis ni touche ni clic système, n'a pas lancé l'application et n'a rien installé. Les scripts ci-dessous ont été exécutés sur des dossiers temporaires ; l'application, elle, n'a jamais ouvert ces dossiers.
>
> Les fixtures ne prouvent **que les cas qu'elles contiennent** : ce que vous verrez ne dit rien de la forme réelle de vos dossiers, ni du comportement d'un volume HFS+, exFAT, réseau ou synchronisé (la reconnaissance automatique est **limitée à APFS** et n'a été essayée que sur une machine).

## Préparer (depuis la racine du projet)

```bash
Scripts/demo-library.sh --relocation            # crée /tmp/culling-demo-relocation : 20 photos synthétiques
Scripts/run-app.sh                              # copie isolée de l'application (rien dans /Applications)
```

Si le dossier existe déjà, le script **refuse** sans rien supprimer ; donnez-lui un autre chemin. Dans l'application : « Ajouter un dossier… », choisissez ce dossier, attendez la fin de la lecture, **posez des décisions** (touches `P`, `R`, `X`) sur plusieurs photos — notamment `IMG_1001`, `IMG_1002`, `IMG_1003`, `IMG_1005` et `IMG_1011` — et rangez-en deux dans une collection manuelle. **Actualisez une fois (⌘R)** : cela prend la **référence** du fichier de chaque photo (un renommage fait *avant* cette première actualisation ne serait pas reconnu : limite des anciennes données).

Les étapes qui modifient le dossier ne touchent **que** ce dossier de démonstration (marqueur `.culling-demo-fixtures`, refus d'un lien symbolique ou d'un dossier hors des répertoires temporaires) et **une seule fois par étape**. Aucune de vos bibliothèques n'est concernée.

## Les contrôles (à faire à la main, par vous)

1. **Ranger, puis retrouver.** `Scripts/demo-library.sh --relocation-move /tmp/culling-demo-relocation rangement` (renomme `IMG_1001` en `Mariage-eglise.jpg`, déplace `IMG_1011` dans `2024/05/Fete/`, échange les noms de `IMG_1002` et `IMG_1003`). Dans l'application : **Actualiser (⌘R)**. Attendu : un avis annonce **4 photos retrouvées** ; chaque photo décidée a gardé **sa** décision (pour l'échange : la décision suit le fichier, pas le nom) ; la collection contient toujours ses photos ; une photo **sans** décision renommée apparaîtrait comme nouvelle (voulu : il n'y avait rien à conserver).
2. **Comprendre et défaire.** Ouvrez « Rapprochements » (barre latérale ou bouton de l'avis). Attendu : les photos **Retrouvées**, avec ancien et nouvel emplacement ; l'explication cite les signaux (même identifiant de fichier, même taille, même date) et ne dit ni « identique » ni « même image ». Choisissez **Défaire**, confirmez : le fichier à son nouvel emplacement redevient une **photo sans décision**, la décision reste avec la photo d'origine, **mise à part**. Actualisez : la paire défaite n'est **pas** rapprochée de nouveau. Si vous changez la décision d'une photo retrouvée **puis** tentez de défaire, l'application **refuse** et le dit.
3. **Remplacement au même chemin.** `Scripts/demo-library.sh --relocation-move /tmp/culling-demo-relocation remplacement` (écrit un **autre** fichier à la place de `IMG_1005`, par suppression puis création : nouvel identifiant). Actualisez. Attendu : l'ancienne photo est **mise à part** avec sa décision (section « Mises à part », cause « remplacé »), le nouveau fichier est une photo **sans décision** : la décision n'est **pas** appliquée à l'autre image. Rappel : un remplacement **sur place** (même identifiant, contenu changé) reste **non détectable** ; c'est une limite déclarée.
4. **Dossier ou volume douteux : rien n'est retiré.** Renommez **temporairement** le dossier de démonstration dans le Finder, actualisez : la bibliothèque est marquée introuvable, **toutes** les photos et décisions sont encore là. Remettez le nom, actualisez : tout est comme avant. Un autre volume monté au même chemin ou un dossier vidé sont couverts **par des tests sur dossiers temporaires et un observateur de test** ; **ne démontez aucun volume réel**.

Résultat à noter : réussi ou pas, **avec vos propres mots**. Ce que vous constatez est consigné **à part** des tests (`verification.md`).

## Ce que ces contrôles ne disent pas

La **forme réelle** de vos volumes (HFS+, exFAT, réseau, iCloud Drive, Dropbox : **non vérifiés**, aucun rapprochement automatique prévu hors APFS) ; **VoiceOver** (libellés testés comme textes, pas écoutés) ; un volume externe réellement débranché ; la **performance** sur de vraies bibliothèques (mesure de catalogue seulement, sans parcours de dossier) ; les **décisions antérieures à la 008** dont le fichier avait déjà disparu (non rapprochées, slice suivante) ; les **éditeurs qui enregistrent par fichier temporaire** (le fichier a alors un nouvel identifiant : traité comme un remplacement, décisions mises à part, non perdues).

## Livraison 2 : propositions à confirmer (4 contrôles courts, à faire par vous)

**Copie à ouvrir : la copie isolée de test**, `.build/app-test/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling.test` (catalogue et réglages **à part** de toute autre copie ; rien dans `/Applications`). Elle est reconstruite par `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` (n'ouvre rien).

**Préparatifs** (le dossier de démonstration est **neuf** ; si `D` existe déjà, ou `D.ref`, prenez un autre chemin, **rien n'est supprimé ni écrasé**) :

```bash
cd /Volumes/Photos/_DevTools/MediaHub_Culling
D=/tmp/culling-demo-relocation-l2
REF="$D.ref"
manifest() { ( cd "$D" && LC_ALL=C find . -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256 ); }
ref()   { manifest > "$REF" && echo "référence prise : $(wc -l < "$REF" | tr -d ' ') fichiers"; }
check() { manifest | diff -u "$REF" - && echo "OK : chemins et contenus identiques à la référence"; }
[ -e "$D" ] || [ -e "$REF" ] && echo "EXISTE : autre chemin" || { Scripts/demo-library.sh --relocation "$D" && ref; }
open .build/app-test/MediaHubCulling.app
```

`ref` enregistre **les chemins et le contenu** (SHA-256 de chaque fichier, robuste aux espaces) ; `check` compare à la dernière référence et affiche les différences. **Reprenez une référence (`ref`) après chaque modification volontaire du dossier** (`copie`, `retouche`) ; lancez `check` après les actions de l'application (confirmer, refuser, rattacher, défaire, oublier, actualiser) : il doit répondre « OK ». (L'ancienne commande `snap` calculait l'empreinte de la **liste des chemins** et ne voyait pas un changement de contenu : elle est abandonnée.)

Dans l'application : « Ajouter un dossier… », choisissez `D`, attendez la fin de la lecture. Posez `P` sur `IMG_1015`, rangez `IMG_1015` dans une collection manuelle, posez `R` sur `IMG_1018`. **Actualisez (⌘R)** pour prendre la référence des fichiers. Faites `ref` si vous avez touché au dossier. Les étapes sont à lancer **une seule fois** chacune ; elles ne modifient que `D`.

1. **Proposition, collection protégée.** `Scripts/demo-library.sh --relocation-move "$D" copie && ref`, puis **⌘R**. Attendu : un avis dit qu'une photo mise à part a peut-être été déplacée et qu'aucune n'a été modifiée ; la copie `2024/06/Sauvegarde/IMG_1015.jpg` est sans décision. « Rapprochements », section **À rapprocher** : `IMG_1015` avec sa décision et sa collection, une raison qui dit « taille et date de modification identiques », « l'identifiant de fichier est différent : ce peut être une copie », « rien ne prouve que ce soit le même fichier » ; **Examiner…** ouvre la confirmation, **aucune action présélectionnée**, **Échap** revient sans rien changer. **Puis ouvrez la collection qui contient `IMG_1015`** : l'avis des photos introuvables dit « 1 de ces photos attend un rapprochement… », **« Oublier » est grisé** et la raison est écrite. `check` : OK.
2. **Refus mémorisé, puis rattachement à la main.** **Ce n'est pas la même** : la proposition disparaît, la photo reste dans « Mises à part » avec sa décision ; **⌘R** : elle ne revient pas. Posez `X` sur la copie. **Rattacher à une photo…**, `Sauvegarde`, **Choisir** : l'écran dit que les deux décisions diffèrent et exige un choix (« Rattacher » inactif sans choix). Choisissez, **Rattacher** : l'entrée est dans « Retrouvées » (« Confirmé par vous… Cela ne prouve pas que ce soit le même fichier »). `check` : OK.
3. **Défaire restitue tout.** **Défaire** puis confirmez : `IMG_1015` est de nouveau mise à part avec sa décision et sa collection, la copie retrouve sa décision `X`. (Si vous aviez changé la décision ou une collection de la photo rattachée avant, l'application refuse et le dit.) `check` : OK.
4. **Aucun signal commun, puis « Oublier » toujours protégé.** `Scripts/demo-library.sh --relocation-move "$D" retouche && ref`, **⌘R**. `IMG_1018` est mise à part **sans** proposition ; **Rattacher à une photo…**, `retouche`, **Choisir** : « Aucun signal commun n'a été relevé : ce rattachement repose uniquement sur votre choix ». Annulez ou confirmez. `check` : OK.

**Listes longues** : « Afficher davantage » (historique, mises à part, propositions, candidats, recherche) et les totaux exacts avec « n affichés sur N » ne se voient qu'au-delà de 50 entrées (20 groupes, 20 candidats, 40 résultats) : **ce n'est pas faisable avec cette démonstration de 20 photos**. Ils sont vérifiés **par tests** (au franchissement des vraies limites au niveau du catalogue ; avec des pages réduites au niveau du modèle) ; **leur rendu graphique n'a jamais été regardé**.

Ces contrôles ne disent rien de la **forme réelle de vos volumes** (HFS+, exFAT, réseau : l'identifiant « indisponible » n'est simulé que par des tests), de **VoiceOver** (libellés testés comme textes, non écoutés) ni du **rendu graphique** (la géométrie est testée, pas l'apparence). Notez le résultat **avec vos propres mots** : il sera consigné **à part** des tests.
