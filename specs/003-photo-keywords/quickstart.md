# Quickstart: Mots-clés des photos et filtre par mot-clé

> **État au 2026-12-01 : jalon 1 (lecture et affichage, T001 à T022) implémenté et validé à la main par l'utilisateur ; story 2 (filtre, T023 à T033) implémentée et validée à la main par l'utilisateur le 2026-12-01 ; story 3 (actualisation, T034 à T041) implémentée et testée automatiquement ; livraison acceptée par l'utilisateur sur la base des tests automatisés, procédure manuelle d'actualisation (section 5) non exécutée.** Les sections 1 et 2 sont l'essai du jalon 1 (fait) ; 2 bis, 3 et 4 celui de la story 2 (fait) ; la **section 5** est la procédure de la story 3, **non exécutée** (disponible si vous voulez la faire plus tard) ; les sections 6 et suivantes appartiennent à la finition (T047), **non exécutées**. Ce guide décrit l'essai que **l'utilisateur** fera, avec son clavier et sa souris. Rien ici n'est déclaré réussi par l'agent. Les chiffres (29 photos, 8 correspondances ; 7 après modification) sont confirmés par `KeywordIndexingTests`, `KeywordFilterTests` et `KeywordRefreshModelTests`.

Cet essai se fait sur la copie isolée, **jamais** sur une bibliothèque réelle
ni sur les applications installées. Les fixtures sont synthétiques.

## Prérequis

- Copie isolée reconstruite : `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` (rien n'est installé dans `/Applications`).
- Un **dossier temporaire de fixtures**. Pour le jalon 1 (T042, script remplacé par ces commandes) : `CULLING_EXPORT_FIXTURES=/tmp/culling-keyword-fixtures swift test --filter KeywordFixtureExportTests` (écrit 41 fichiers, photos F01 à F22 de `plan.md` et sidecars, dans un dossier **vide ou à créer**, refuse tout dossier non vide ; sans la variable, le test est sauté). Un tel dossier peut déjà exister dans `/tmp/culling-keyword-fixtures` (essais précédents). Aucun autre dossier n'est touché. Aucun script séparé n'existe (T042 remplacée).
- Un dossier de fixtures **différent** de toute bibliothèque réelle.
- Avant de commencer, prendre l'empreinte du dossier (section 8).

## 1. Ouvrir et suivre la lecture

1. Lancer la copie isolée, ajouter le dossier de fixtures par ⌘O.
2. La grille apparaît **avant** la fin de la lecture ; sous le nom de la bibliothèque, « · Lecture des mots-clés… n sur N » se voit un instant (29 photos : elle peut être trop brève pour être vue), puis disparaît.
3. Pendant la lecture, une flèche et un raccourci de décision agissent aussitôt.

## 2. Voir les mots-clés d'une photo

Sélectionner chaque photo ci-dessous et lire le bloc « Mots-clés » (sous « Votre décision ») :

| Photo (fixture) | Attendu |
|---|---|
| `archi-champs-multiples` (F01) | **un seul** mot-clé « Lieux › Architecture », provenance « image » |
| `sans-mot-cle` (F03) | « Aucun mot-clé » |
| `sidecar-seul` (F10) | « Lieux › Architecture », provenance « sidecar ». Prouve la lecture d'un sidecar dans un dossier choisi par le panneau système (sandbox) |
| `image-et-sidecar` (F11) | **deux** mots-clés réunis : « Architecture » (image) et « Paris » (sidecar). Le sidecar ne masque pas l'image |
| `reunion-commune` (F11b) | « Lieux › Architecture » (image et sidecar) et « Paris » (image et sidecar) : un seul exemplaire chacun |
| `architecture-ambigue` (F11c) | **trois** mots-clés distincts : « Architecture », « Lieux › Architecture », « Styles › Architecture » |
| `iptc-seul` (F08) | « Architecture » et « Paris », provenance « image » |
| `xmp-et-iptc` (F09) | « Architecture » (image) seulement : le mot-clé « Paris », propre au bloc IPTC, **n'est pas lu** (limite d'ImageIO) ; **sous** la liste, une ligne discrète avec un triangle : « Lecture potentiellement incomplète : les mots-clés IPTC de cette image ne sont pas lus. ». La provenance « image » ne mentionne pas l'IPTC. Aucune autre photo des fixtures n'a cette ligne |
| `sidecar-illisible` (F15) | « Paris » (image) et une ligne « Le sidecar « sidecar-illisible.jpg.xmp » est illisible : ses mots-clés ne sont pas retenus. » |
| `deux-sidecars` (F14) | « Lieux › Architecture » (sidecar) et une ligne sur le sidecar écarté, moins récent |
| `ambigu` (F13) | « Aucun mot-clé » et une ligne sur le sidecar `ambigu.xmp` non rattaché |
| `illisible` (F16) | « Mots-clés non lus », **pas** « Aucun mot-clé » |
| `eglise-formes` (F05) | un seul « Église » |
| `animation.gif` (F21) | « Paris » (sidecar) et une ligne : les mots-clés intégrés au GIF et au WebP ne sont pas lus |
| `image.webp` (F21) | « Mots-clés non lus » et la même ligne |
| `xmp-abime` (F22) | caractérisation : « Zeta » est lu malgré le XMP abîmé, sans signalement |

Dans tous les cas, la décision de la photo reste lisible dans le bloc voisin.

## 2 bis. Reprise après la correction de disposition : ouverture, fermeture, défilement

À faire **avant** la section 3 (copie isolée reconstruite le 2026-12-01 après la correction ; quittez l'ancienne instance de la copie `.test` avant de relancer).

1. Lancer la copie isolée, ouvrir le dossier de fixtures, attendre la grille.
2. Cliquer **« Mots-clés »** : la liste s'ouvre sous le bouton ; la barre latérale garde ses bibliothèques, les **trois colonnes gardent leur largeur**, le titre et le bouton restent visibles, la grille est un peu plus basse.
3. Faire défiler la grille à la molette ou au pavé tactile, liste ouverte puis fermée : elle défile.
4. Cliquer de nouveau **« Mots-clés »** : la liste se ferme, la disposition redevient celle d'avant.
5. Rouvrir, cliquer un mot-clé : la liste se ferme, la barre « Filtre : … » apparaît, le bouton « Mots-clés » reste là, la grille défile. « Retirer le filtre » : disposition d'origine.
6. Rouvrir, cliquer dans le champ, taper quelques lettres, fermer par le bouton : puis flèches et `P` agissent sur la grille.

Si l'un de ces points échoue, arrêtez-vous là : la suite n'a pas de sens.

## 3. Choisir un mot-clé et filtrer

1. Ouvrir la liste des mots-clés (bouton « Mots-clés » de la barre de filtres).
2. Taper « arch » dans le champ de la liste : la liste se réduit ; la grille **ne change pas**.
3. Choisir « Lieux › Architecture » : la grille ne montre que les photos de ce mot-clé et de ses descendants (F01, F06, F10, F11b, F11c, F12, F14 et `branche-a` de F20) ; la barre dit « Filtre : Lieux › Architecture · 8 photos sur 29 » (nombres confirmés par T042).
4. Vérifier que « Architecture » (racine, F02, F04), « Lieux/Architecture » (F07, un seul nom) et « Styles › Architecture » (F20) sont des mots-clés **distincts**.
5. Cliquer le mot-clé d'une photo dans son bloc : le filtre s'applique de la même manière.
6. Choisir « Retirer le filtre » : les 29 photos reviennent.

## 4. Clavier, décisions et avance avec un filtre

1. Filtre actif, flèches : seules les photos affichées se parcourent ; la sélection reste visible.
2. Après avoir cliqué dans la liste ou la barre, `P`, `R`, `X`, `U` et les flèches agissent aussitôt.
3. `P` sur une photo du filtre : la décision s'enregistre, la pastille apparaît, la photo **reste** visible.
4. Activer « Passer à la photo suivante » : `P` avance à la photo **suivante de la grille filtrée**, jamais à une photo masquée ; sur la dernière photo affichée, la décision s'enregistre et la sélection reste.
5. Ouvrir la liste puis **cliquer dans son champ** : taper `p`, `r`, `x`, `u` écrit des lettres et ne décide rien. Fermer la liste (bouton « Mots-clés », ou Échap dans le champ) : les raccourcis agissent de nouveau.
6. Sélectionner `sans-mot-cle` (aucun mot-clé), puis choisir « Lieux › Architecture » : la sélection est **vidée** et l'aperçu est vide (elle ne saute pas à une autre photo). Retirer le filtre ne la rend pas.
7. Choisir « Architecture » : sous la barre, une ligne discrète « Résultat potentiellement incomplet : les mots-clés IPTC de 1 photo ne sont pas lus. » (la liste porte la même limite sous ses nombres). Les chiffres de la barre et de la liste doivent concorder.
8. Changer de bibliothèque (ajouter un second dossier de photos de test) : le filtre disparaît, et ne revient pas au retour.

## 5. Actualiser après une modification (story 3, procédure disponible, NON EXÉCUTÉE)

**Sur un dossier neuf, jamais sur `/tmp/culling-keyword-fixtures` ni sur une bibliothèque réelle.** La modification est faite **une seule fois** par la commande ci-dessous, qui ne touche qu'un dossier de fixtures intact (elle refuse un dossier sans les fichiers attendus, avec `.mediahub`, ou déjà modifié). Elle simule un autre outil ; l'application, elle, n'écrit rien dans le dossier.

**Préparation** (dossier **différent** de celui de la section 1, par exemple `/tmp/culling-refresh-fixtures`) :

```bash
CULLING_EXPORT_FIXTURES=/tmp/culling-refresh-fixtures swift test --filter KeywordFixtureExportTests/testExportFixturesWhenAskedTo
```

1. Lancer la copie isolée, ajouter ce dossier (⌘O), attendre la grille.
2. Faire quelques décisions (par exemple `P` sur `archi-champs-multiples`, `X` sur `sidecar-seul`, `R` sur `branche-b`). Noter la liste des mots-clés : « Lieux › Architecture » **8** photos, « Architecture » **6**, « Styles › Architecture » **2**.
3. Choisir le filtre « Lieux › Architecture » (8 photos) et sélectionner `gothique` (qui y reste).
4. **Sans quitter l'application**, modifier le dossier depuis un terminal :

   ```bash
   CULLING_MUTATE_FIXTURES=/tmp/culling-refresh-fixtures swift test --filter KeywordFixtureExportTests/testMutateFixturesWhenAskedTo
   ```

   Elle affiche les six changements :
   - `archi-champs-multiples` : l'image perd « Lieux › Architecture » (reste « Paris ») ;
   - `sidecar-seul` : son sidecar est supprimé (plus aucun mot-clé) ;
   - `sans-mot-cle` : un sidecar est ajouté avec « Lieux › Architecture » ;
   - `image-et-sidecar` : son sidecar est remplacé par un fichier tronqué (l'image garde « Architecture ») ;
   - `branche-b` : l'image perd « Styles › Architecture » (reste « Rome ») ;
   - `architecture-ambigue` : l'image perd « Styles › Architecture » (reste « Lieux › Architecture »).
5. Dans l'application : **Fichier › Actualiser** (⌘R). Pendant la lecture, une ligne « Actualisation : … » est visible ; elle peut être trop brève pour 29 photos.

**Attendu** :

| Point | Attendu |
|---|---|
| Grille | ne se vide pas, même un instant ; mêmes 29 photos en bibliothèque |
| Filtre | « Lieux › Architecture » reste actif ; la barre dit **7 photos sur 29** ; deux photos sortent (`archi-champs-multiples`, `sidecar-seul`), une entre (`sans-mot-cle`) |
| Sélection | `gothique` reste sélectionnée, aperçu inchangé |
| Liste « Mots-clés » | « Lieux › Architecture » **7**, « Architecture » **5** (`architecture-ambigue` n'a plus qu'un chemin qui finit par ce nom : son « Architecture » plat est absorbé par lui), « Styles › Architecture » **absent** |
| Décisions | toutes celles d'avant, pastilles comprises, y compris sur les photos sorties du filtre (retirer le filtre pour les voir) |
| Bilan | « Actualisation terminée : 9 photos relues. 4 photos ont un fichier illisible (image ou sidecar)… » : les six photos modifiées, plus les trois fichiers déjà illisibles (`illisible`, `illisible-sidecar-ok`, `sidecar-illisible`) retentés ; les quatre illisibles sont ces trois-là et `image-et-sidecar`. Le bilan se ferme |
| `image-et-sidecar` | « Architecture » (image) et une ligne : sidecar illisible ; **jamais** « Aucun mot-clé » |
| `sidecar-seul` | « Aucun mot-clé » (le sidecar n'existe plus) |
| Pas de ligne « Données anciennes » | la lecture est complète |

6. Second ⌘R **sans** rien modifier : le bilan dit **4 photos relues** et **4 illisibles** (seuls les fichiers illisibles sont retentés), rien d'autre ne change.
7. **Cas où la sélection sort des résultats** (second dossier neuf, même préparation sous un autre nom, par exemple `/tmp/culling-refresh-fixtures-2`) : filtre « Lieux › Architecture », sélectionner `archi-champs-multiples` **au lieu de** `gothique`, modifier, ⌘R : la sélection et l'aperçu sont **vidés** et **aucune autre photo n'est choisie** ; la photo existe toujours (retirer le filtre).
8. Pendant une actualisation, ⌘R est inactif (le menu est grisé) ; une seconde demande ne relance rien.
9. Filtre sur un mot-clé que plus aucune photo ne porte (« Styles › Architecture » après la modification, choisi **avant** le ⌘R) : le filtre **reste**, avec « Aucune photo ne porte plus ce mot-clé. » et « Retirer le filtre ».
10. Empreinte : **après** l'étape 4 et avant le ⌘R, prendre l'empreinte du dossier (section 8) ; après les ⌘R, elle doit être **identique** (l'application n'écrit rien).

Non vérifiable ici (essai de l'utilisateur) : le vrai ⌘R du menu, le rendu de la ligne d'avancement, de l'avertissement et du bilan, VoiceOver.

## 6. Persistance et fichiers non relus

1. Quitter (⌘Q) puis relancer. La bibliothèque revient **sans filtre**, les mots-clés sont déjà là (la liste est pleine tout de suite), les décisions et pastilles sont celles d'avant.
2. Aucune relecture complète n'a lieu : l'indicateur de lecture n'apparaît pas, ou à peine.

## 7. Une limite à connaître, pas à valider

Renommer une photo décidée (dans le Finder, dossier de fixtures seulement), puis actualiser (⌘R) : la photo renommée est une **nouvelle** photo **sans décision** ; l'ancienne décision n'est pas retrouvée. C'est la limite d'identité des slices 001 et 002, **non résolue** (`research.md`, section 3). Ne pas la prendre pour un défaut de cette slice.

## 8. Fichiers inchangés

Avant l'essai, puis après toutes les étapes ci-dessus, **hors la modification de la section 5** (prendre l'empreinte juste après elle, voir l'étape 10) :

```bash
find <dossier-de-fixtures> -type f -print0 | sort -z | xargs -0 shasum -a 256 > /tmp/empreinte-avant.txt
# … essai …
find <dossier-de-fixtures> -type f -print0 | sort -z | xargs -0 shasum -a 256 > /tmp/empreinte-apres.txt
diff /tmp/empreinte-avant.txt /tmp/empreinte-apres.txt
```

Résultat attendu : aucune différence (et aucun fichier nouveau, aucun sidecar créé
par l'application). Si tu as appliqué la modification de la section 5, compare après elle et avant la suite.

## Non essayé volontairement

- Le message d'erreur d'écriture du catalogue : non provoquable à la main sans abîmer le catalogue.
- VoiceOver : à essayer à part si tu le souhaites ; aucun test hors écran n'en valide l'arbre d'accessibilité.
- Une **bibliothèque réelle** : aucun essai. Leurs fichiers contiennent peut-être aucun mot-clé (digiKam ne les écrit pas par défaut) ; cela se vérifie sur des copies, plus tard (`docs/03-plan.md`, section 5).
- Des fichiers **écrits par un vrai digiKam** et un outil qui réécrit un fichier **pendant** une actualisation : non couverts par les fixtures ni par les tests.
