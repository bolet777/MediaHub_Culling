# Recherche : Examiner une photo en grand (slice 009)

**Date** : 2026-12-02 | **Statut** : étude ciblée avant plan, puis **mesure T004 consignée (section 4)** ; le reste décrit l'état **avant** implémentation (voir `verification.md` pour les écarts). Elle repose sur la **lecture du code existant** (rien n'a été exécuté ni mesuré pour cette slice ; ce qui doit l'être est dans la section 12). Chaque décision peut être renversée à la revue ; les points à relire sont en section 13, **aucun n'est bloquant** pour commencer.

## 1. Ce que le code fait déjà (lu, non modifié)

| Sujet | État actuel | Conséquence pour la slice |
|---|---|---|
| **Vignette** | `ThumbnailLoader` : ~512 px, cache mémoire (800) et disque (dossier de caches), `memoryImage(for:)` sans disque | sert de **provisoire** seulement ; jamais un contrôle de netteté |
| **Aperçu** | `PreviewCoordinator` (acteur) : **1 600 px** sur le grand côté, `ImageDecoder.thumbnail(of:maxPixel:)`, une demande annule la précédente ; `PreviewController` : une seule demande compte, résultat tardif ignoré | **même principe** pour la vue agrandie (génération, annulation, résultat ignoré) ; **taille différente** |
| **Décodage** | `CGImageSourceCreateThumbnailAtIndex` avec `…CreateThumbnailWithTransform: true` (orientation appliquée), `…FromImageAlways: true` (jamais l'aperçu embarqué), `…ShouldCacheImmediately: true` | le même appel, avec `maxPixel` = grand côté, **donne la pleine résolution orientée** (à confirmer, T004) |
| **Décisions** | `AppModel.decide(_:)` : identifiant **capturé** (`selectedPhotoID`), `setDecision`, avance via `selectPhoto(after:)` seulement après écriture réussie | **réutilisées telles quelles** ; la vue agrandie navigue en changeant `selectedPhotoID` |
| **Raccourcis** | `GridCollectionView.keyDown` : flèches, puis `DecisionShortcut.action(…)` avec `Environment` (grille premier répondeur, fenêtre principale active, pas de feuille, pas de modal, une sélection, pas de répétition) | la vue agrandie **réutilise la garde** ; Espace / Z / Échap s'y ajoutent |
| **Sélection** | simple (`allowsMultipleSelection = false`) ; `selectedPhotoID` ; vidée si la photo n'est plus affichée (règle existante) | **aucune sélection multiple n'est introduite** |
| **Disposition** | `NavigationSplitView` : barre latérale, centre (grille), panneau de droite (`PhotoPreview` : aperçu 220 pt, décision, collections, mots-clés, personnes) | la vue agrandie occupe le **centre** ; le panneau de droite **reste** (décision, option d'avance) |
| **États d'une photo** | `PhotoState` : `present`, `unreadable`, `unavailable` ; `PreviewController.effectiveState` ; textes de `PhotoPreview` | **mêmes états, mêmes textes** |

**Écart avec `docs/02-architecture.md`** (à signaler, constitution « Governance ») : le document prévoit un « aperçu d'environ 2 048 px pour le détail » ; le code a **1 600 px**. Cette slice **ne s'appuie sur aucun des deux** pour la vue agrandie : l'**image ajustée** a la taille de la zone d'affichage (section 4). Résolution proposée : noter l'écart dans `docs/` à la clôture si l'utilisateur valide. Le même document dit « zoom : `NSScrollView` avec agrandissement ; passage à la pleine résolution au-delà d'un seuil » : la slice **n'utilise pas l'agrandissement du `NSScrollView`** (il rééchantillonne), voir section 6.

## 2. Ce que « 100 % » veut dire sur un écran Retina

**Définition retenue.** Soit `b` le facteur d'échelle de la mémoire d'affichage de l'écran de la fenêtre (`NSWindow.backingScaleFactor`, 1, 2 ou 3 sur du matériel actuel). **Le zoom z est le rapport entre des pixels physiques à l'écran et des pixels de l'image** :

`z = (largeur de l'image à l'écran, en pixels physiques) ÷ (largeur de l'image, en pixels)`.

**100 % ⇔ z = 1** : un pixel de l'image occupe **exactement un pixel physique**. En **points** (l'unité d'AppKit) : `taille en points = pixels de l'image ÷ b`.

| Écran | `b` | Une image de 6 000 × 4 000 px mesure à 100 % | Un pixel de l'image |
|---|---|---|---|
| non Retina | 1 | 6 000 × 4 000 points | 1 point |
| Retina | 2 | **3 000 × 2 000 points** | **0,5 point** |
| Retina haute densité | 3 | 2 000 × 1 333,3 points | 0,333 point |
| `b` = 1,5 (rare) | 1,5 | 4 000 × 2 666,7 points | 0,667 point |

**Ce que ce n'est pas.**

- **Pas « un pixel d'image par point ».** À `b = 2`, ce serait z = 200 % : chaque pixel serait étalé sur 4 pixels physiques, l'image paraîtrait **moins nette que l'original** et ne dirait rien de sa vraie netteté. C'est l'erreur à éviter.
- **Pas le mode ajusté.** Un affichage ajusté montre en général z < 1 : l'image est **réduite**, ce qui **masque** un défaut de netteté. L'indication dit le z réel (« Ajusté : 38 % »).
- **Pas l'aperçu agrandi.** Un aperçu de 1 600 px montré à z = 1 (ou plus) n'est **pas** la photo à 100 % : ses pixels ont été calculés par réduction. Le mode 100 % **n'utilise que la pleine résolution**.

**Conditions de justesse (à tester).**

1. **Aucune interpolation** à 100 % (`interpolation = none`) : chaque pixel de l'image devient un pixel physique, sans lissage.
2. **Alignement** : l'origine de l'image est alignée sur la grille des pixels physiques (en points : multiple de `1/b`) ; sinon un demi-pixel de décalage floute toute l'image.
3. **Recalcul** quand la fenêtre change d'écran ou que `b` change (notification `NSWindow.didChangeBackingPropertiesNotification`) : l'image **reste à 100 % de l'écran où elle est**.
4. **Orientation appliquée** : les dimensions du 100 % sont celles de l'image **orientée** (un 6 000 × 4 000 tourné de 90° est 4 000 × 6 000).

**Limites déclarées (non vérifiées, non contournables par l'application).**

- **Modes « mis à l'échelle »** de macOS (résolution non native) : le système dessine une mémoire d'affichage de `b` fois la taille logique puis la **rééchantillonne** vers le panneau. L'application garantit **un pixel d'image par pixel de la mémoire d'affichage**, pas toujours **un pixel du panneau**. Texte d'aide : « 100 % est relatif à l'affichage du système ; en mode d'échelle non natif, le panneau peut rééchantillonner. » **Non mesuré** (aucun écran de ce type essayé).
- **Couleur** : l'image est affichée avec la gestion de couleur du système ; **aucune vérification colorimétrique**.
- **Loupe logicielle d'accessibilité / zoom du système** : hors périmètre.

**Comment le vérifier à la main** (`quickstart.md`, contrôle 2) : la mire contient un carré marqué « 200 × 200 px ». À 100 %, une **capture d'écran** (⇧⌘4) du carré donne un fichier dont la largeur du carré fait **200 pixels** (une capture macOS est en pixels de la mémoire d'affichage). C'est un contrôle objectif, sans instrument.

## 3. Quatre niveaux d'image, à ne pas confondre

| Niveau | Source | Taille | Où | Juge la netteté ? |
|---|---|---|---|---|
| **Vignette** | cache `ThumbnailLoader` | ~512 px | grille ; provisoire de la vue agrandie | **Non** |
| **Aperçu** | `PreviewCoordinator` | 1 600 px | panneau de droite (existant, **inchangé**) | **Non** |
| **Image ajustée** | décodage de l'original | taille de la zone en pixels physiques, ≤ 4 096 px, jamais agrandie | vue agrandie, mode « Ajusté » | **Non** (réduite, annoncée comme telle) |
| **Pleine résolution** | décodage de l'original, **sans réduction** | pixels de l'original, orientés | vue agrandie, mode « 100 % » | **Oui**, c'est le seul niveau qui permet de juger (sous les limites de la section 2) |

Même à pleine résolution, **l'application ne juge rien** : elle montre ; elle n'affiche **aucune note ni mesure** de netteté (FR-019, FR-021).

## 4. Décodage

**Décision** : un seul appel ImageIO pour les deux niveaux décodés, déjà éprouvé dans le code : `CGImageSourceCreateThumbnailAtIndex` avec `kCGImageSourceCreateThumbnailFromImageAlways: true` (**jamais** l'aperçu embarqué, souvent minuscule), `…WithTransform: true` (orientation), `…ShouldCacheImmediately: true` (le décodage a lieu **dans la tâche d'arrière-plan**, pas à l'affichage). L'image ajustée utilise `maxPixel = min(grand côté de l'original, ceil(grand côté de la zone × b), 4 096)` ; la pleine résolution utilise `maxPixel = grand côté de l'original orienté`.

**Pourquoi pas `CGImageSourceCreateImageAtIndex`** : il ne rend **pas** l'orientation EXIF (à appliquer à la main) ; plus de code pour le même résultat.

**Points à vérifier par la mesure T004** (sinon la décision change) :

1. `maxPixel` = grand côté **donne bien l'image entière** sans réduction, pour JPEG, HEIC, PNG, TIFF, GIF, WebP.
2. **Temps et mémoire** réels d'un décodage de 24, 48 et 100 millions de pixels, en 8 et en 16 bits.
3. Si la mémoire est inacceptable : **repli par tuiles** (dessin d'une sous-région d'une `CGImage` paresseuse par `NSView`), **non construit** tant que la mesure ne l'exige pas ; la limite de la section 5 s'applique alors par tuile et plus par image. **Décision à prendre avant l'US2**, pas pendant.

**Résultats de la mesure T004** (2026-12-02, `ViewerDecodeMeasureTests`, sur demande avec `CULLING_VIEWER_MEASURE=1`, images synthétiques en dégradé, **cette machine** ; ce ne sont pas des chiffres de vraies photos, plus bruitées, ni d'une machine moins dotée en mémoire) :

1. **`maxPixel` = grand côté donne l'image entière orientée** pour JPEG (orientation 1 et 6), PNG, TIFF, HEIC et GIF (2 000 × 1 500 en sortie, y compris avec `maxPixel` doublé : pas d'agrandissement). WebP : seule une image 1 × 1 a pu être testée (le décodage fonctionne, pas de mesure de taille). **Confirmé.**
2. **Temps** (dégradé, très compressible) : 24 Mpx 0,13–0,15 s ; 48 Mpx 0,15 s (JPEG 8 bits) à 0,31 s (PNG 16 bits) ; 100 Mpx 0,28 s (JPEG) à 0,58 s (PNG 8 bits). **Mémoire** : l'image décodée pèse 92 Mo (24 Mpx 8 bits), 183 Mo (24 Mpx 16 bits ou 48 Mpx 8 bits), 366 Mo (48 Mpx 16 bits), 381 Mo (100 Mpx 8 bits). La **crête d'empreinte du processus pendant le décodage** vaut environ **3 fois** l'image décodée : +276 Mo, +497 Mo, +1 006 Mo, +1 145 Mo pour 24 Mpx 8 bits, 24 Mpx 16 bits, 48 Mpx 16 bits, 100 Mpx 8 bits. L'empreinte **de l'image tenue** n'est pas lisible par cette mesure (+0 à +2 Mo : le tampon décodé n'est pas compté par `phys_footprint` ici) ; la borne à retenir est donc la taille décodée (`octets par ligne × hauteur`). Après libération, l'empreinte revient au niveau de départ.
3. **Annulation** : une petite image (6 Mpx, 0,06 s seule) demandée 0,1 s après le début d'un décodage de 100 Mpx annulé attend la fin de celui-ci : **0,48 s**. ImageIO n'est pas interruptible, comme annoncé ; le coût est borné par le plus gros décodage permis.

**Décision après mesure** : le plafond de **100 Mpx pondérés** **tient** (crête ≈ 1,1 Go pour **un seul** décodage à la fois, sans conservation ensuite) ; le **repli par tuiles n'est pas construit**. Réserve : la crête de ~1,1 Go suppose une machine confortable en mémoire ; elle serait à reconsidérer pour une machine à 8 Go (abaisser le plafond est un changement d'une constante, `ViewerImageLoader.defaultPixelLimit`).

## 5. Limites mémoire et annulation

| Règle | Valeur par défaut | Raison |
|---|---|---|
| Pleine résolution vivante | **une** à la fois | une image de 100 Mpx en 8 bits RGBA pèse ~400 Mo |
| Plafond de pixels de la pleine résolution | **100 millions** (pondérés : 16 bits = ×2, pixels × octets / 4) ; au-delà : **refus expliqué** | borne la mémoire sans pause ; **hypothèse**, confirmée ou changée par T004 |
| Image ajustée | **une**, ≤ 4 096 px (≈ 64 Mo) | taille de la zone, pas de l'original |
| Demandes en cours | **une** par voie (ajustée, pleine résolution) ; une nouvelle **annule** l'ancienne | le principe de `PreviewCoordinator` |
| Concurrence de décodage de la vue agrandie | **1** pleine résolution à la fois (limiteur), l'ajustée n'attend pas | éviter plusieurs gros décodages cumulés |
| À la fermeture ou au changement de photo | demandes **annulées**, images **libérées** (aucune référence) | SC-006 |
| Préchargement des voisines | **aucun** en pleine résolution ; **aucun** en ajustée dans cette slice | borne la mémoire ; à reconsidérer après usage (D4) |

**Limite de l'annulation (dite)** : ImageIO **n'est pas interruptible** pendant un décodage. Une demande annulée dont le décodage a commencé **va jusqu'au bout** en arrière-plan et son résultat est **jeté**. Le limiteur à 1 empêche qu'elles s'empilent, mais **un 100 % demandé juste après une grosse annulation attend** la fin de celle-ci. Ce coût est **mesuré** (T004), pas promis.

## 6. Rendu et déplacement

**Décision** : `NSScrollView` **sans agrandissement** (`allowsMagnification = false`) autour d'une vue de dessin dont la **taille en points est fixée par le calcul de la section 2** (`pixels ÷ b`) ; le dessin se fait avec `interpolation = none` à 100 % et haute qualité en mode ajusté. L'**agrandissement natif** du `NSScrollView` est écarté : il rééchantillonne et fausserait le 100 %.

**Écart à l'implémentation (2026-12-02)** : la décision ci-dessus n'a **pas** été suivie à la lettre ; la surface est une vue AppKit propre (`ViewerCanvas.swift`, `ViewerCanvasView`) qui dessine elle-même et gère glisser, molette et clavier, **sans `NSScrollView`** (un second calcul de décalage aurait doublé la géométrie pure, source de vérité testée). Le contrat reste le même : taille en points = pixels ÷ b, aucune image agrandie, interpolation `none` à 100 %, origine alignée. Voir `verification.md`, section 6.

- **Géométrie pure** (`ViewerGeometry`, sans AppKit, testable) : zoom ajusté = `min(1, zone en pixels physiques ÷ taille de l'image)` ; taille en points ; borne du décalage ; point visé → décalage à 100 %.
- **Dessin pur** (`ViewerDrawing`) : dessine une `CGImage` dans un `CGContext` à l'échelle `b`, **testable sur un bitmap** (une grille de lignes d'un pixel doit ressortir identique, au pixel près).
- **Déplacement** : glisser, défilement (`scrollWheel`, trackpad), **Maj + flèches** (pas de 64 points), borné aux bords.
- **Aucune dépendance nouvelle.**

## 7. Transitions

| De | Vers | Geste | Effet sur la sélection | Focus |
|---|---|---|---|---|
| Grille | Vue agrandie | Espace, double-clic (garde, FR-001) | inchangée | à la vue agrandie |
| Vue agrandie | Grille | Échap, Espace, « Retour » | la dernière photo vue **est** la sélection ; défilée dans la zone visible | **rendu à la grille** (`requestGridFocus`) |
| Vue agrandie | autre photo | ← / → ; avance après décision | la sélection **suit** | reste à la vue agrandie |
| Vue agrandie | Grille (forcé) | changement de bibliothèque, période, collection, personne ou filtre ; sélection vidée | règles **existantes** de ce changement de vue | rendu à la grille |
| Vue agrandie | (rien) | feuille ouverte (« Rapprochements »…) | — | la garde bloque Espace / Z / décisions comme dans la grille |
| Vue agrandie « Ajusté » | « 100 % » | Z, double-clic | — | inchangé |
| « 100 % » | « Ajusté » | Z, double-clic, changement de photo | — | inchangé |

La **comparaison** (deuxième vue, slice suivante) s'insère dans ce tableau en section 10.

## 8. Focus et clavier

Le focus reste le point le plus fragile de l'application (slices 001 et 002). Règles :

- **Un seul premier répondeur à la fois** : à l'ouverture, la **vue agrandie** reçoit le focus ; à la fermeture, **la grille** (comme après une décision par bouton).
- Les **raccourcis de décision** utilisent **la même garde** (`DecisionShortcut.Environment`), en remplaçant « la grille est le premier répondeur » par « **la vue qui porte le clavier** (grille ou vue agrandie) est le premier répondeur ».
- Espace, Z, Échap et les flèches **ne se déclenchent pas** dans un champ de saisie, une feuille ou un panneau modal.
- **Pas de répétition** : une touche maintenue n'ouvre ni ne ferme rien (`isARepeat`), mais **les flèches** répètent (parcours rapide), comme dans la grille.
- Les boutons du panneau de droite **rendent le clavier** à la vue qui l'avait.

## 9. États d'une photo

Voir `contracts/vue-agrandie.md`, « États ». Résumé : **illisible** → espace réservé + texte existant ; **indisponible** → vignette en cache atténuée (jamais l'original) ; **disparue depuis la liste** → « Ce fichier ne peut pas être affiché » ; dans les trois cas : **pas d'alerte, pas d'écriture, Z inactif et dit, navigation et décisions possibles**.

## 10. Cadrage de la comparaison (slice suivante, **non construite ici**)

Les décisions ci-dessous sont **prises maintenant** pour que la slice 009 ne les contredise pas ; la spécification complète de la comparaison viendra avec sa propre slice.

- **Pourquoi une slice séparée** : la comparaison **réutilise deux fois** le chemin de décodage pleine résolution (le risque mémoire de la section 5 double), ajoute **un geste de sélection**, **une photo active** (identité, focus, décisions) et **une mise en page** à deux volets ; le tout s'appuie sur une vue agrandie **déjà juste**. Les deux ensemble feraient un chantier trop large pour une validation à la main.
- **Geste de sélection (sans sélection multiple générale)** : **`C`** sur une photo de la grille la **marque pour la comparaison** (une seule marque, visible : « À comparer »). `C` sur une **autre** photo ouvre la comparaison **marquée à gauche, courante à droite**. `C` sur la photo marquée, ou Échap, **retire la marque**. Aucune sélection multiple, aucun glisser-déposer ; la marque est **en mémoire** (jamais enregistrée, jamais confondue avec une décision ou une collection). Un clic droit propose les mêmes actions.
- **Photo active** : un cadre **épais plus une étiquette « Active »** (jamais la couleur seule) ; **Tab** ou un clic bascule ; les décisions `P` `R` `X` `U` n'agissent que sur la photo **active** (identifiant capturé au geste).
- **Navigation** : ← / → changent la photo **active** dans l'ordre de la grille affichée, **sans** jamais afficher deux fois la même photo ; Échap ferme et sélectionne la photo active dans la grille.
- **Avance automatique pendant la comparaison** : **désactivée** (le bouton est grisé avec une explication) ; une décision ne déplace **aucune** photo (le choix de laquelle conserver exige de **voir le résultat**) ; l'option de l'utilisateur **n'est pas modifiée**.
- **Zoom** : mode **ajusté** ou **100 %** par photo ; le **zoom synchronisé** (même position relative sur les deux) est **reporté** : il élargit sensiblement la slice (cohérence des tailles différentes, orientations, panoramas).
- **Limites de mémoire** : **deux** pleines résolutions vivantes au plus, plafond **par photo** moitié du plafond de la section 5 si la mesure l'exige ; au-delà, refus expliqué du 100 % pour **cette** photo seulement.
- **États** : une photo illisible ou indisponible peut être **active** (décisions possibles) et montre son état dans son volet ; **jamais** deux fois la même photo.
- **Formats** : ceux déjà pris en charge.
- **Hors périmètre de la comparaison** : trois photos ou plus, détection de prises proches, similarité, recadrage, retouche.

## 11. Découpage et feuille de route

| Slice | Contenu | État |
|---|---|---|
| **009** | vue agrandie, ajusté / 100 %, déplacement, décisions et avance depuis la vue, états d'échec, limites mémoire | **préparée** (ce dossier) |
| **010** | comparaison de deux photos (section 10) | **cadrée, non spécifiée** ; inscrite dans `specs/README.md` |

## 12. Fixtures temporaires (jamais une vraie image)

Générées dans un dossier temporaire par `Tests/Support/ViewerFixtures.swift`, **et** écrites par `Scripts/demo-library.sh --viewer <dossier>` (mêmes garde-fous que les démonstrations précédentes : marqueur `.culling-demo-fixtures`, refus d'un lien symbolique, d'un dossier hors des répertoires temporaires ou non vide ; **aucun `rm -rf`**).

| Famille | Fichiers | Ce qu'ils permettent de juger |
|---|---|---|
| **Mire** | `mire-3000x2000.png` : carré marqué « 200 × 200 px », règle graduée tous les 100 px, damier d'un pixel, lignes d'un pixel alternées, coins marqués | **100 %** (capture d'écran), interpolation, alignement |
| **Net / flou** | `scene-nette.jpg`, `scene-floue.jpg` (4 000 × 3 000, même scène à texture fine, la seconde adoucie) | distinguer à 100 % ce que l'ajusté masque ; réutilisées par la comparaison |
| **Orientations** | `orient-1.jpg` … `orient-8.jpg` (600 × 400, lettre « F » asymétrique, coins colorés, EXIF 1 à 8) | orientation appliquée, dimensions annoncées |
| **Dimensions** | `minuscule-16x16.png`, `panorama-9000x1200.jpg`, `portrait-1200x9000.jpg`, `grande-8000x6000.jpg` (48 Mpx) | jamais agrandie, déplacement sur un axe, mémoire |
| **Formats** | un `.heic` (si l'encodeur du système le permet, sinon saut **dit**), `.tif`, `.gif` animé (3 images), `.webp` (si lisible ; sinon saut **dit**) | première image, TIFF, formats pris en charge |
| **Échecs** | `vide-0octet.jpg`, `texte-deguise.jpg` (du texte), `tronquee.jpg` (JPEG coupé à 40 %), `a-supprimer.jpg` (supprimée par l'étape `disparition`) | illisible, tronquée (**comportement observé**), disparue depuis la liste |
| **Trop grande** | `trop-grande-12000x9000.png` (108 Mpx, plat) : **uniquement** par l'étape `grande` du script et un test **sur demande** (variable d'environnement, comme les autres exports) | refus expliqué du 100 % au plafond réel |

Les **tests automatiques** n'écrivent **pas** la très grande image : ils **injectent un plafond réduit** (1 Mpx) pour tester le refus. Environ 28 fichiers, quelques mégaoctets (hors la très grande, plate donc compacte).

## 13. Défauts et choix à relire (aucun bloquant)

| Réf. | Choix par défaut | Alternative |
|---|---|---|
| **D1** | Espace ouvre et ferme ; double-clic ouvre ; Échap ferme | Entrée à la place d'Espace (conflit potentiel avec les boutons focalisés) |
| **D2** | la vue agrandie remplace la **grille** ; le panneau de droite **reste** (décision et option d'avance visibles) | plein centre + panneau masqué : plus d'espace, boutons de décision à refaire |
| **D3** | au changement de photo, retour en mode **ajusté** | conserver « 100 % » (utile pour juger une série, mais la position n'a pas de sens d'une photo à l'autre) |
| **D4** | **aucun préchargement** de la voisine | précharger l'image ajustée de la suivante (parcours plus rapide, mémoire +64 Mo ; à décider **après usage**) |
| **D5** | plafond de 100 Mpx (pondérés) en un décodage entier | tuiles (T004 décide) |
| **D6** | `Z` pour basculer | `1` / `0` à la manière de Aperçu |
| **D7** | Maj + flèches pour déplacer au clavier ; flèches seules changent de photo | flèches déplacent à 100 % (casse le parcours rapide) |
| **D8** | un seul niveau intermédiaire (ajusté) et 100 % ; **pas** de zoom libre | molette de zoom, `+` / `−` (hors périmètre) |

**Limites non vérifiées d'avance** : écrans à échelle non entière ; VoiceOver ; couleur ; temps réels de décodage sur de grandes images (T004) ; comportement d'ImageIO sur un JPEG tronqué (observé puis consigné) ; plein écran macOS.
