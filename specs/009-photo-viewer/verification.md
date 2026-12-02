# Vérification : 009 Examiner une photo en grand

**Date** : 2026-12-02 | **Statut** : **close le 2026-12-02** : implémentée et testée automatiquement ; essais graphiques faits par l'assistant sur captures de la vraie fenêtre ; **cinq contrôles manuels réalisés et réussis par l'utilisateur le 2026-12-02** (§ 8, à distinguer des tests). Commit local dédié, aucun push.

Ce document sépare ce qui est **vérifié par test automatisé**, ce qui est **mesuré**, ce qui a été **regardé sur une capture** et ce qui est **non vérifié**. Tout a été fait sur des **images, dossiers et catalogues synthétiques temporaires** : aucune bibliothèque réelle, image réelle, sidecar, catalogue digiKam, application installée ni projet voisin n'a été touché ; rien n'a été installé dans `/Applications` ; aucune touche système synthétique ; aucun commit ni push. La comparaison de deux prises (slice 010) **n'est pas construite**.

## 1. Résultat de la suite

`swift build` : réussi. `swift test` (une seule passe complète, après la dernière modification) : **944 tests, 0 échec, 17 sautés par construction**. Par cible : `MediaHubCullingTests` 424 (1 sauté), `CullingMediaTests` 253 (16 sautés), `CullingCoreTests` 267. Avant la slice : 830 tests, 10 sautés ; la 009 en ajoute **114** (dont 7 sautés d'eux-mêmes : mesure T004 ×3, exportations de fixtures ×2, très grande image écrite ×1, captures de la fenêtre ×1, tous activés par variable d'environnement).

| Fichier | Tests | Ce qu'il prouve |
|---|---|---|
| `CullingMediaTests/ViewerGeometryTests` | 12 | zoom ajusté ≤ 1 ; taille en points = pixels ÷ b pour b ∈ {1 ; 1,5 ; 2 ; 3} (6 000 × 4 000 à b = 2 : 3 000 × 2 000 points) ; « 100 % » seulement pour un zoom exactement 1 ; origine alignée sur la grille physique ; aucune marge vide, centrage sur l'axe où l'image tient ; panorama sur un seul axe ; point visé ; invariants I6 et I7 sur entrées aléatoires (graine fixe) |
| `CullingMediaTests/ViewerDrawingTests` | 5 | grille de lignes d'un pixel **identique à la source pixel pour pixel** à b = 1, 2, 3, contexte retourné ou non ; origine alignée (aucun pixel mélangé) ; 100 % ≠ « un pixel par point » ; taille demandée en mode ajusté ; **l'interpolation `none` n'invente aucune couleur** (V02) |
| `CullingMediaTests/ViewerImageLoaderTests` | 16 | en-tête sans décodage ; orientations 1 à 8 ; **aperçu embarqué jamais utilisé** ; image ajustée à la taille de la zone en pixels physiques ; petite image jamais agrandie ; formats (WebP seulement en 1 × 1) ; plafond **avant** décodage et poids 16 bits ; échecs nommés ; JPEG tronqué (comportement observé, § 4) ; annulation ; **une** pleine résolution à la fois ; rien retenu au repos ; **aucun fichier créé** dans le dossier |
| `CullingMediaTests/ViewerDemoFixturesTests` | 7 (1 sauté) | étape `--viewer` et `--viewer-move` de `Scripts/demo-library.sh` : refus (marqueur, lien symbolique, hors temporaire, non vide), une seule application |
| `CullingMediaTests/ViewerFixtureExportTests`, `ViewerDecodeMeasureTests` | 2 + 3 (sautés) | fabrication du dossier de démonstration ; mesure T004 |
| `MediaHubCullingTests/ViewerCharacterizationTests` | 3 | écrits **avant** la production et verts sur le code inchangé : Espace et double-clic sans effet dans la grille, `selectPhoto(after:)`, `requestGridFocus` après un bouton |
| `MediaHubCullingTests/ViewerTextTests` | 7 | libellés, accessibilité, chiffres arrondis (pixels vers le haut, limite vers le bas), **aucun mot interdit** (net, flou, netteté vérifiée, HD, qualité) |
| `MediaHubCullingTests/ViewerShortcutTests` | 4 | Espace, Échap, Z ajoutés **sans toucher** `P` `R` `X` `U` ; **même garde** que les décisions (feuille, panneau modal, champ, fenêtre inactive, répétition, modificateurs, sans sélection) |
| `MediaHubCullingTests/ViewerControllerTests` | 23 | vignette provisoire **seulement si déjà en mémoire** ; vingt navigations rapides, décodeur retardé dans le désordre : **seule la photo courante est publiée** ; niveau véridique (« 100 % » jamais pour une image réduite) ; refus de taille chiffré, **rien décodé** ; une pleine résolution vivante, libérée au retour à l'ajusté ; résultats périmés **rejetés par leur génération** (V03) ; écrans d'échelle différente ; illisible, disparue, **indisponible sans jamais lire l'original** ; navigation libre après un échec ; libération totale à la fermeture |
| `MediaHubCullingTests/ViewerModelTests` | 17 | modèle réel dans la vraie fenêtre `LibraryWindow` hors écran : ouverture sous la garde, double-clic, fermeture et retour au clavier de la grille, **photo vue en dernier sélectionnée et visible**, navigation dans la grille **affichée** (jamais une photo masquée), **fermeture forcée** à chaque changement de bibliothèque, période, collection, personne, filtre, sélection vidée, `ViewScope` inchangé ; décisions sur **la photo affichée**, touches enchaînées (SC-004), avance selon la règle de la 002 ; boutons du panneau qui rendent le clavier ; libération de la vue et des images à la fermeture ; **aucune écriture hors `setDecision`**, dossier d'images **inchangé** (empreinte) |
| `MediaHubCullingTests/ViewerLayoutTests` | 14 | taille en points de la surface de dessin ; déplacement borné (glisser, molette, Maj + flèches de 64 points) ; un seul axe pour panorama et portrait ; recentrage au point visé ; point visible conservé au redimensionnement ; **pixels réels** : la lettre « F » orientée est debout (comparaison au repère le plus proche, la gestion des couleurs décale les valeurs) ; fenêtre à sa taille minimale 1 020 × 640 avec la vue agrandie et un nom très long |
| `MediaHubCullingTests/ViewerSnapshotTests` | 1 (sauté) | écrit des PNG de la vraie fenêtre (§ 5) |

**Tests existants** : **aucun n'a été modifié**. GridKeyboardTests, DecisionShortcutTests, DecisionGridTests, DecisionSelectionTests, GridScrollTests, AppModelFocusTests et `ViewerCharacterizationTests` passent sans changement d'assertion. Seul le code de production de la grille et de la garde a été **étendu** (Espace, double-clic, `isAllowed`, révélation après retour).

## 2. Garanties et ce qui les établit

| Garantie | Établie par |
|---|---|
| 100 % = un pixel d'image par pixel **physique** (b = 2 : 6 000 px = 3 000 points) | `ViewerGeometryTests`, `ViewerDrawingTests` (bitmap à b = 1, 2, 3) |
| « 100 % » affiché **seulement** pour une image non réduite dessinée à zoom 1 ; « Chargement de la pleine résolution… » sans agrandir la vignette | `ViewerControllerTests`, `ViewerTextTests` |
| Jamais une vignette ou un aperçu agrandi présenté comme vérification | `ViewerImageLoaderTests` (aperçu embarqué ignoré), `ViewerControllerTests` (provisoire jamais « 100 % ») |
| Aucun résultat périmé ne remplace l'image demandée | `ViewerControllerTests` (navigations rapides, résultats périmés présentés directement à la publication) |
| Mémoire bornée, une seule pleine résolution, demandes obsolètes annulées, rien retenu à la fermeture | `ViewerImageLoaderTests`, `ViewerControllerTests`, `ViewerModelTests` |
| Photo manquante ou illisible : état clair, **navigation et décisions libres**, aucune alerte, aucune écriture | `ViewerControllerTests`, `ViewerModelTests` |
| `P` `R` `X` `U` sans conflit, sur la photo visée au geste ; même garde que la 002 | `ViewerShortcutTests`, `ViewerModelTests`, tests existants inchangés |
| Sélection cohérente à l'aller et au retour ; bibliothèques, filtres, périodes, personnes, collections, décisions, rapprochements **inchangés** | `ViewerModelTests`, suites existantes |
| Aucune table, migration ni préférence ajoutée (catalogue **v7**) | revue du diff, tests de schéma existants |

## 3. Mutations (T027)

Six mutations, sur une **copie jetable** (`/tmp`, copie du dossier sans `.build` ni `.git`), le fichier de production restauré après chacune ; **aucune autre mutation**. Le dossier de travail n'a été touché par aucune.

| # | Mutation | Résultat |
|---|---|---|
| V01 | le 100 % ignore le facteur d'échelle (taille en points = pixels) | **détectée** (`ViewerDrawingTests`, `ViewerGeometryTests`) |
| V02 | interpolation active à 100 % (paramètre ignoré dans le dessin) | **survivante au premier passage** : à 1 : 1 aligné, lisser ou non donne les mêmes pixels. **Test ajouté** (`testNoInterpolationNeverInventsAColourAndSmoothingDoes`, image étirée) ; **détectée** ensuite |
| V03 | un résultat d'une génération précédente est accepté (jeton de génération retiré, ajustée et pleine résolution) | **survivante au premier passage** : trois garde-fous indépendants (annulation du chargeur, `Task.isCancelled`, jeton) la masquaient. **Trois tests ajoutés** présentant un résultat périmé **directement** à la publication (`publishFit`, `publishFull`, devenues internes, avec `fitToken` et `fullToken` lisibles) ; **détectée** ensuite |
| V04 | la décision suit la sélection à l'arrivée (touche exécutée un tour plus tard) | **détectée** (`testDecisionKeysActOnTheDisplayedPhotoAndChainedKeysEachOnTheirOwn`) |
| V05 | l'ouverture par Espace ignore la garde | **détectée** (`testSpaceIsRefusedUnderTheSameGuardAsTheDecisions`) |
| V06 | le plafond de taille n'est pas appliqué avant le décodage | **détectée** (11 échecs : refus, 16 bits, aucun décodage) |

**Intégrité** : SHA-256 de l'ensemble du dossier de travail (chemins et contenus, hors `.build` et `.git`) avant la campagne : `a3202506…0fcb` ; après : `2b9d4a8b…865b`. **La différence est celle des deux tests ajoutés pour V02 et V03 et du passage de deux fonctions de privé à interne**, voulue ; ce second condensat est **identique** à celui de la copie jetable restaurée, ce qui montre qu'aucune mutation n'a fui dans le dossier de travail et que la copie a bien été remise à l'état d'origine. V04 à V06 et V01 ont été jouées avant l'ajout des tests ; ces tests ne les affaiblissent pas et la suite complète est repassée ensuite (§ 1).

## 4. Mesures (T004) et comportements observés

Mesure **sur demande** (`CULLING_VIEWER_MEASURE=1`), images synthétiques en dégradé, **cette machine**, aucune assertion de temps. Détail et conditions dans `research.md`, section 4.

- `maxPixel` = grand côté donne l'image **entière orientée** pour JPEG (orientations 1 et 6), PNG, TIFF, HEIC et GIF. WebP : **1 × 1 seulement** testé.
- Décodage : 24 Mpx ≈ 0,13–0,18 s ; 48 Mpx 0,15–0,31 s ; 100 Mpx 0,28 s (JPEG) à 0,58 s (PNG). Image décodée : 92 Mo (24 Mpx 8 bits), 183 Mo, 366 Mo, 381 Mo (100 Mpx 8 bits). **Crête du processus pendant le décodage ≈ 3 × la taille décodée, ≈ 1,1 Go pour 100 Mpx.**
- ImageIO **n'est pas interruptible** : une petite image demandée 0,1 s après l'annulation d'un décodage de 100 Mpx a attendu **0,48 s**.
- **Décision** : le plafond de **100 Mpx pondérés tient** ; le **repli par tuiles n'est pas construit**. **Réserve** : sur une machine à 8 Go, la crête de ~1,1 Go est à surveiller ; le plafond est la constante `ViewerImageLoader.defaultPixelLimit`.
- **JPEG tronqué à 40 %** : ImageIO **rend une image aux dimensions complètes** (1 200 × 900), partie manquante grise ou vide. La vue l'affiche donc **comme une image lisible** et l'indication « 100 % » reste exacte pour ce qui est décodé ; **elle ne signale pas la troncature**. À noter à la main (contrôle 5) ; non corrigé dans cette slice.

## 5. Essais graphiques (par l'assistant, **pas** une validation de l'utilisateur)

Captures de la **vraie fenêtre** (`LibraryWindow`, 1 280 × 800 points, mémoire d'affichage ×2, hors écran), écrites par `ViewerSnapshotTests` et **regardées** une à une : grille ; mire ajustée (« Ajusté : 46 % », 3 000 × 2 000 px, image centrée) ; mire à 100 % (« 100 % », la ligne d'aide « 1 pixel de l'image = 1 pixel physique de l'écran » visible, la zone centrale unie de la mire) ; fichier illisible (« Image illisible », navigation et panneau de décision présents) ; image 16 × 16 à 100 % (carré de 8 points, jamais agrandi) ; `orient-6.jpg` (le « F » **debout**, couleurs des coins correctes, dimensions de l'image orientée) ; retour à la grille (photo sélectionnée visible et entourée). Un défaut a été relevé et corrigé grâce à elles : l'aide d'échelle n'était visible que dans une info-bulle ; la ligne est maintenant affichée.

**Ces captures ne remplacent pas les cinq contrôles de l'utilisateur** : elles passent par `cacheDisplay`, hors écran ; la barre latérale y apparaît **blanche** (artefact de capture, non regardé en vrai) ; aucun écran réel, aucune capture d'écran du système, aucune lecture de pixel sur le panneau physique.

## 6. Écarts déclarés

- **Surface de dessin** : `ViewerCanvasView` (une vue AppKit qui dessine et gère elle-même glisser, molette et clavier) à la place de `NSScrollView` + `ViewerScrollView.swift` prévus. Raison : le calcul pur de la géométrie (pixels ÷ b, origine alignée, bornes) est la source de vérité et se teste sans fenêtre ; un `NSScrollView` aurait ajouté un second calcul du décalage. **Écart avec `docs/02-architecture.md` (signalé, non corrigé là)** : le document prévoit un aperçu de ~2 048 px et un zoom par `NSScrollView` avec agrandissement ; le code garde son aperçu de **1 600 px** (inchangé) et la vue agrandie **décode sa propre image ajustée** à la taille de la zone, puis la pleine résolution à la demande, sans aucun agrandissement d'une image. L'écart est noté dans `docs/README.md` ; `docs/02-architecture.md` n'est pas réécrit sans décision de l'utilisateur.
- **`PhotoArea`** : petite vue extraite de `LibraryWindow.swift` qui échange la grille et la vue agrandie.
- **Deux cases de `checklists/requirements.md`** restent non cochées, comme annoncé avant l'implémentation (« pas de détail d'implémentation » : la spec nomme des gestes et des textes du contrat ; « écarts avec `docs/` » : notés ci-dessus et dans `docs/README.md`).
- Les tests de disposition (T026) et de pixels réels couvrent la géométrie et un rendu hors écran, **pas** l'apparence sur un écran réel.

## 7. Non vérifié, limites maintenues

- **Écrans à échelle non entière** (modes « mis à l'échelle ») : le 100 % est relatif à la mémoire d'affichage (`backingScaleFactor`), pas toujours au pixel du panneau.
- **VoiceOver** (libellés testés comme textes, non écoutés), **couleur** (aucune vérification colorimétrique), **plein écran macOS**, **vrai clavier et vraie souris du système**.
- **Vraies photos** : tailles, formats, profils, fichiers corrompus réels ; WebP seulement en 1 × 1 ; fixtures synthétiques.
- **Performances de bout en bout** : non mesurées ; seule la mesure de décodage (§ 4) existe, sur images synthétiques.
- La vue **ne signale pas** un JPEG tronqué (§ 4).
- **Comparaison de deux prises** : slice 010, non construite.

## 8. Validation de l'utilisateur

**2026-12-02** : l'utilisateur a indiqué **avoir réalisé lui-même les cinq contrôles manuels de `quickstart.md` et qu'ils passent**, avec la copie isolée de test (`com.mediahub.MediaHubCulling.test`) et un dossier de démonstration synthétique. Résultats rapportés **par lui**, consignés ici **tels qu'il les a énoncés** :

1. **ouverture et retour à la grille** ;
2. **navigation** ;
3. **zoom et déplacement** ;
4. **petites images et orientations** ;
5. **décisions sur la bonne photo et navigation malgré les fichiers illisibles**.

**Aucun détail supplémentaire n'a été communiqué** : aucune mesure de pixels, aucune capture, aucun constat chiffré, aucune observation sur le JPEG tronqué n'est consignée ici, et **rien n'est déduit** de cet accord au-delà de ces cinq phrases. Ces constats sont **distincts des tests automatisés** (§ 1 à 4) et des captures de l'assistant (§ 5) : ils ne les remplacent pas et ne prouvent rien de plus que ce qu'ils disent.

**Réserves maintenues, non levées par cette validation** :
- **L'exactitude du zoom sur écran Retina n'a pas été mesurée à la main** (la capture du carré « 200 × 200 px » n'est pas rapportée) ; elle ne repose que sur les tests de géométrie et de dessin sur bitmap.
- Un **JPEG tronqué peut être affiché sans avertissement** (§ 4).
- **Consommation mémoire** : mesure T004 sur images synthétiques seulement (crête ≈ 1,1 Go pour un décodage de 100 Mpx) ; rien n'a été observé sur l'application en marche.
- **Couleur** : aucune vérification colorimétrique. **L'apparence de la barre latérale n'est pas considérée comme validée par ce retour** (elle apparaît blanche sur les captures hors écran, artefact de capture non confirmé en vrai).
- **VoiceOver**, écrans à échelle non entière, plein écran macOS, vraies photos, performances de bout en bout : non vérifiés (§ 7).
