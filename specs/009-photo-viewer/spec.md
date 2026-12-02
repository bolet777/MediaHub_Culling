# Feature Specification: Examiner une photo en grand

**Feature Branch**: `009-photo-viewer`

**Created**: 2026-12-02

**Status**: **Close le 2026-12-02** : implémentée, testée, cinq contrôles manuels réalisés et réussis par l'utilisateur le même jour ([verification.md](verification.md)). Slice **découpée** : cette slice couvre la **vue agrandie et le zoom à 100 %** ; la **comparaison de deux prises** est la slice suivante (`research.md`, section 10), conservée dans la feuille de route (`specs/README.md`).

**Input**: User description : « Je peux examiner une photo en grand, vérifier sa netteté à 100 % et comparer deux prises proches pour choisir laquelle conserver. » Périmètre de cette slice : ouvrir la photo sélectionnée dans une vue agrandie et revenir à la grille ; l'afficher ajustée à la fenêtre ou à 100 %, avec déplacement dans l'image ; trier depuis cette vue ; navigation au clavier, focus et retour à la sélection cohérents ; chargement progressif sans bloquer l'interface et sans jamais montrer l'image d'une autre photo. **Hors périmètre** : comparaison (slice suivante), recadrage, retouche, écriture de métadonnées, étoiles, reconnaissance de similarité, IA, zoom autre que « ajusté » et « 100 % ».

Cette slice suit la **002** (décisions `P` `R` `X` `U`, avance automatique, garde de focus), la **001** (aperçu et vignettes, photo illisible ou indisponible) et la **005** à **008** (vues, relocalisation) dont elle **ne change aucune règle**. Elle n'ajoute **ni table, ni migration, ni écriture sur un fichier** : le catalogue reste en `v7`.

## Vocabulaire (à tenir dans les textes, le code et les tests)

- **Vignette** : l'image d'environ 512 px de la grille (cache disque). Elle ne sert **jamais** à juger la netteté.
- **Aperçu** : l'image réduite (1 600 px sur le grand côté) du panneau de droite, déjà existante. Il ne sert **jamais** à juger la netteté.
- **Image ajustée** : l'image décodée **à la taille de la zone d'affichage** (en pixels physiques), au plus 4 096 px sur le grand côté, **toujours réduite** si l'original est plus grand. C'est ce que montre la vue agrandie en mode « Ajusté ». Elle est **annoncée comme réduite** (« Ajusté : 38 % ») et **n'est pas un contrôle de netteté**.
- **Pleine résolution** : l'image décodée **sans réduction** depuis l'original (orientation appliquée). C'est la seule source du mode « 100 % ».
- **100 %** : **un pixel de l'image occupe exactement un pixel physique de l'écran** (le pixel de la mémoire d'affichage, `backingScaleFactor`). Sur un écran Retina de facteur 2, un pixel de l'image occupe **0,5 point** et une image de 6 000 px de large mesure **3 000 points** à l'écran. **Ce n'est pas** « un pixel de l'image par point » (ce serait un agrandissement par deux, donc une image **moins** nette que l'original). Détail et limites : `research.md`, section 2.
- **Photo visée** : la photo **affichée** dans la vue agrandie au moment du geste. C'est aussi la photo sélectionnée dans la grille (la vue agrandie **est** la sélection, vue en grand).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ouvrir la photo en grand et revenir à la grille (Priority: P1)

L'utilisateur sélectionne une photo dans la grille, appuie sur **Espace** (ou double-clique sa vignette). Au centre de la fenêtre, **à la place de la grille**, la photo apparaît d'abord en vignette (si elle est déjà en mémoire), puis en **image ajustée** à la zone d'affichage. Le panneau de droite (décision, collections, mots-clés, personnes) reste visible et suit la photo. Une barre fine donne le nom, la position (« 12 sur 240 »), la décision, ce qui est affiché (« Ajusté : 38 % ») et un bouton « Retour à la grille ». **Flèche gauche / droite** : photo précédente / suivante dans l'ordre de la grille **affichée** (jamais une photo masquée par un filtre) ; elles s'arrêtent aux extrémités. **Échap** ou **Espace** : retour à la grille, **la dernière photo regardée est sélectionnée et visible**, le clavier est à la grille.

**Why this priority** : c'est le socle de la demande (« examiner en grand ») et du zoom ; sans lui, rien d'autre n'a de support. Essayable seul.

**Independent Test** : sur la bibliothèque de démonstration de `quickstart.md`, ouvrir une photo, naviguer de trois photos puis revenir : la grille montre la troisième sélectionnée, le clavier est à la grille, aucune photo n'a changé de décision, aucun fichier n'a été modifié.

**Acceptance Scenarios** :

1. **Given** une photo sélectionnée et la grille au premier plan, **When** l'utilisateur appuie sur Espace, **Then** la vue agrandie affiche cette photo, le panneau de droite montre la même photo, la sélection ne change pas.
2. **Given** la vue agrandie, **When** l'utilisateur appuie sur Échap, **Then** la grille revient, la photo vue en dernier est sélectionnée **et défilée dans la zone visible**, le clavier est à la grille (flèches et `P` `R` `X` `U` agissent).
3. **Given** la vue agrandie sur la 12e photo de la grille affichée, **When** l'utilisateur appuie sur la flèche droite, **Then** la 13e photo **de la grille affichée** est montrée et sélectionnée ; sur la dernière photo, la flèche droite ne fait rien (pas de retour au début).
4. **Given** un filtre de mot-clé qui masque certaines photos, **When** l'utilisateur navigue dans la vue agrandie, **Then** seules les photos affichées par la grille sont atteintes.
5. **Given** un champ de saisie actif (filtre, nom de collection) ou une feuille ouverte, **When** l'utilisateur appuie sur Espace, **Then** la vue agrandie **ne s'ouvre pas** et la frappe va au champ (même garde que les raccourcis de décision).
6. **Given** la vue agrandie ouverte, **When** l'utilisateur change de bibliothèque, de période, de collection ou de personne, **Then** la vue agrandie se ferme et la sélection suit **les règles existantes** de ce changement de vue.
7. **Given** une photo dont la vignette est en mémoire, **When** la vue agrandie s'ouvre, **Then** la vignette est montrée **tout de suite**, marquée « provisoire », puis remplacée par l'image ajustée sans saut de position.

---

### User Story 2 - Vérifier la netteté à 100 % et se déplacer dans l'image (Priority: P2)

Dans la vue agrandie, **Z** (ou un double-clic sur l'image) passe de « Ajusté » à « 100 % » **centré sur le point visé** (le centre pour `Z`, le point cliqué pour le double-clic), puis revient. À 100 %, l'indication dit « **100 %** : 1 pixel de l'image = 1 pixel physique de l'écran » et les dimensions de l'image (« 6 000 × 4 000 px »). L'image se **déplace** au glisser, au défilement (molette, trackpad) et à **Maj + flèches** ; elle **ne dépasse jamais** ses bords. Tant que la **pleine résolution** n'est pas arrivée, la vue **reste ajustée**, dit « Chargement de la pleine résolution… » et **n'affiche pas** d'image agrandie : elle ne montre jamais un aperçu agrandi sous l'étiquette « 100 % ».

**Why this priority** : c'est le contrôle de netteté demandé ; il dépend de la vue agrandie.

**Independent Test** : avec la mire de `quickstart.md` : à 100 %, le carré marqué « 200 × 200 px » mesure **200 pixels** sur une capture d'écran de l'écran (en pixels de la capture), sur un écran à facteur 1, 2 ou autre ; une paire nette / floue est distinguable à 100 % et ne l'est pas toujours en mode ajusté.

**Acceptance Scenarios** :

1. **Given** la mire en mode ajusté, **When** l'utilisateur appuie sur Z, **Then** l'image est affichée avec **un pixel d'image par pixel physique** (taille à l'écran = pixels ÷ facteur d'échelle de l'écran), **sans interpolation**, et l'indication dit « 100 % ».
2. **Given** le mode 100 % **dont la pleine résolution n'est pas encore décodée**, **When** l'utilisateur regarde la vue, **Then** elle affiche l'image ajustée (jamais agrandie), l'indication « Chargement de la pleine résolution… » et **aucune** mention « 100 % ».
3. **Given** l'image à 100 % plus grande que la zone, **When** l'utilisateur la fait glisser vers un bord, **Then** elle s'arrête au bord (jamais de vide au-delà de l'image).
4. **Given** une image **plus petite** que la zone d'affichage, **When** l'utilisateur appuie sur Z, **Then** l'image est déjà à 100 % (elle n'est **jamais agrandie** au-delà de 100 % en mode ajusté) ; l'indication le dit et rien ne bouge.
5. **Given** la fenêtre déplacée sur un écran de facteur d'échelle différent, **When** elle y arrive, **Then** l'image **reste à 100 %** de **cet** écran (la taille en points est recalculée).
6. **Given** le mode 100 % sur une photo, **When** l'utilisateur passe à la photo suivante, **Then** la photo suivante s'ouvre en mode **ajusté** (le zoom n'est pas conservé) et la position précédente est oubliée.
7. **Given** une image dont les pixels dépassent la **limite de mémoire** (`research.md`, section 5), **When** l'utilisateur appuie sur Z, **Then** le 100 % est **refusé avec une explication** (« Image trop grande pour le 100 % : n millions de pixels, limite m ») ; rien n'est décodé, l'application reste fluide.

---

### User Story 3 - Trier depuis la vue agrandie (Priority: P3)

Depuis la vue agrandie, `P`, `R`, `X`, `U` (et les boutons du panneau de droite) posent la décision **sur la photo visée uniquement** : l'identifiant est **capturé au moment du geste**, jamais relu à l'arrivée du résultat. Si l'option « Passer à la photo suivante après une décision » est active, la vue agrandie passe à la photo suivante de la grille affichée **seulement après une écriture réussie** (même règle que la grille : pas pour « Sans décision », pas sur la dernière photo, pas en cas d'erreur). La décision s'affiche dans la barre de la vue agrandie.

**Why this priority** : c'est ce qui rend la vue utile au tri (voir, décider, suivant). Elle réutilise l'écriture de la slice 002 sans la changer.

**Independent Test** : naviguer rapidement d'une photo à l'autre en posant des décisions : chaque décision se retrouve sur la photo qui était affichée au moment de la touche, jamais sur sa voisine.

**Acceptance Scenarios** :

1. **Given** la vue agrandie sur la photo A, **When** l'utilisateur appuie sur `X`, **Then** A est rejetée (et elle seule), la barre l'affiche, la vue reste sur A si l'avance est désactivée.
2. **Given** l'avance activée et la vue sur A (suivie de B), **When** l'utilisateur appuie sur `P`, **Then** A est conservée **puis** la vue passe à B, ouverte en mode ajusté.
3. **Given** l'avance activée, **When** l'utilisateur appuie sur `U` ou se trouve sur la dernière photo ou que l'écriture échoue, **Then** la vue ne change pas de photo (règle de la slice 002) et l'erreur d'écriture est signalée comme dans la grille.
4. **Given** deux touches enchaînées plus vite que l'écriture (« X » puis flèche droite puis « P »), **When** les écritures aboutissent, **Then** chaque décision est sur **sa** photo (celle affichée à la frappe).
5. **Given** un champ de saisie actif ou une feuille ouverte, **When** l'utilisateur tape `P`, **Then** rien n'est décidé (garde de la slice 002, étendue à la vue agrandie).
6. **Given** une photo illisible ou indisponible dans la vue agrandie, **When** l'utilisateur tape `P`, **Then** la décision est posée comme dans la grille (le tri ne dépend pas de la lisibilité du fichier).

---

### User Story 4 - Rester juste quand le fichier ou l'utilisateur change vite (Priority: P4)

Une photo **illisible** (ImageIO n'y trouve pas d'image), **indisponible** (volume absent, accès refusé) ou **disparue** depuis la liste montre un état clair, **sans fenêtre d'alerte**, sans écriture dans le catalogue, et **la navigation et le tri restent possibles**. Un changement rapide de photo ne montre **jamais** l'image d'une photo précédente, même si son décodage finit en retard. Les décodages devenus inutiles sont **annulés** ; à la fermeture, **aucune image décodée n'est gardée**.

**Why this priority** : c'est la fiabilité du jugement (une mauvaise image à l'écran fausse un tri) ; elle dépend des trois premières.

**Independent Test** : fixtures d'échec de `quickstart.md` ; test avec décodages retardés dans le désordre.

**Acceptance Scenarios** :

1. **Given** une photo illisible, **When** elle est affichée, **Then** un espace réservé dit « Image illisible » avec le texte déjà utilisé par l'aperçu ; Z n'a aucun effet et le dit.
2. **Given** une photo indisponible (volume absent), **When** elle est affichée, **Then** la vignette en cache, si elle existe, est montrée **atténuée** et marquée indisponible, **jamais** l'original ; Z est inactif et le dit ; décisions et navigation restent possibles.
3. **Given** un fichier **supprimé après** l'affichage de la liste, **When** il est ouvert, **Then** « Ce fichier ne peut pas être affiché. Il reste dans la liste. » ; rien n'est retiré du catalogue.
4. **Given** vingt navigations rapides avec des décodages qui finissent dans le désordre, **When** l'utilisateur s'arrête, **Then** l'image affichée est celle de la **dernière** photo et **aucun instant** n'a montré l'image d'une autre photo sous le nom de la photo courante.
5. **Given** la vue agrandie fermée, **When** on regarde la mémoire du contrôleur, **Then** **aucune** image (ajustée ni pleine résolution) n'est retenue ; les demandes en cours sont annulées.
6. **Given** un fichier tronqué ou dont le contenu n'est pas une image, **When** il est ouvert, **Then** il est traité comme illisible ou, si ImageIO en rend une partie, **affiché tel que décodé** sans prétendre qu'il est complet (**comportement observé et consigné**, non garanti).

---

### Edge Cases

- **Orientation EXIF** (1 à 8) : les dimensions annoncées et le 100 % portent sur l'image **orientée** ; une photo portrait tournée de 90° s'affiche debout.
- **Formats** : ceux déjà pris en charge (JPEG, HEIC/HEIF, PNG, TIFF, GIF, WebP) ; une **animation** GIF montre sa **première image** ; un TIFF à plusieurs pages montre la **première**. Les RAW restent hors périmètre.
- **Image minuscule** (16 × 16) : jamais agrandie ; **panorama** (9 000 × 1 200) et **portrait très haut** : déplacement sur un seul axe à 100 %.
- **Fenêtre redimensionnée** pendant l'affichage : l'image ajustée est **recalculée** sans perdre la photo ; à 100 %, le point visible est conservé.
- **Profondeur de couleur** : 16 bits (TIFF/PNG) compte double dans la limite de mémoire (`research.md`, section 5).
- **Espace colorimétrique** : l'image est affichée avec le traitement de couleur du système ; la slice **ne vérifie pas** la couleur (limite déclarée).
- **Photo disparue pendant l'affichage après actualisation** : si la sélection est vidée (règle existante), la vue agrandie se ferme ; si la photo devient indisponible, la vue le dit et reste.
- **Deux fenêtres** : la slice ne prévoit qu'une fenêtre (comportement actuel de l'application).
- **Plein écran macOS** : non traité par une règle propre ; l'écran de la fenêtre détermine le facteur d'échelle (un écran « à échelle » non entière est une **limite déclarée**, section 2 de `research.md`).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : La vue agrandie s'ouvre sur la photo **sélectionnée** par **Espace** ou **double-clic** d'une vignette, **sous la garde des raccourcis** : grille premier répondeur, fenêtre principale de l'application active, aucune feuille ni panneau modal, une photo sélectionnée, pas de répétition de touche ; sans cela, aucun effet.
- **FR-002** : La vue agrandie remplace la **grille** (zone centrale) ; le panneau de droite, la barre latérale et leurs états **restent** ; la **vue de portée** (`ViewScope`) **ne change pas** ; la sélection est celle de la photo affichée.
- **FR-003** : **Échap**, **Espace** ou le bouton « Retour à la grille » ferment la vue agrandie : la photo vue en dernier est **sélectionnée, visible dans la grille**, et le clavier est **rendu à la grille**.
- **FR-004** : **Flèche gauche / droite** changent de photo dans l'ordre de la grille **affichée** ; elles s'arrêtent aux extrémités ; **flèche haut / bas** sont sans effet dans la vue agrandie ; la sélection de l'application suit la photo affichée.
- **FR-005** : Tout changement de bibliothèque, de période, de collection, de personne ou de filtre **ferme** la vue agrandie ; la sélection suit les règles existantes. Une photo qui n'est plus affichée ou sélectionnée **ferme** la vue.
- **FR-006** : Le **chargement est progressif** et **hors du thread d'interface** : vignette en mémoire (provisoire), puis **image ajustée**, puis, **à la demande seulement**, **pleine résolution**. Rien n'est décodé pour le 100 % tant que l'utilisateur ne le demande pas.
- **FR-007** : L'image ajustée est décodée à la taille de la zone d'affichage **en pixels physiques**, au plus 4 096 px sur le grand côté, **orientation appliquée**, **sans jamais utiliser l'aperçu embarqué du fichier** ; elle est annoncée **réduite** avec son pourcentage réel (« Ajusté : 38 % »). **Aucun texte** ne la présente comme un contrôle de netteté.
- **FR-008** : **100 %** signifie **un pixel d'image pour un pixel physique** de l'écran de la fenêtre (facteur d'échelle de cet écran) ; l'image est dessinée **sans interpolation**, alignée sur la grille de pixels physiques ; la taille à l'écran est recalculée si la fenêtre change d'écran ou si le facteur d'échelle change.
- **FR-009** : L'indication du niveau affiché est **toujours visible** et **dit la vérité** : « Ajusté : n % », « 100 % », « Chargement de la pleine résolution… », « 100 % indisponible : … ». Elle n'affiche « 100 % » **que** lorsque la pleine résolution est affichée à l'échelle 1 pixel pour 1 pixel physique.
- **FR-010** : Le mode ajusté **n'agrandit jamais** une image au-delà de 100 %. **Z** ou le double-clic bascule entre « Ajusté » et « 100 % » ; le 100 % est centré sur le point visé et **borné aux bords** de l'image.
- **FR-011** : Le déplacement à 100 % se fait au glisser, au défilement et à **Maj + flèches** (pas de 64 points) ; jamais de vide au-delà de l'image.
- **FR-012** : Au changement de photo, la nouvelle photo s'ouvre en mode **ajusté** ; zoom et position **ne sont pas conservés**.
- **FR-013** : Les décisions `P`, `R`, `X`, `U` agissent sur la **photo visée**, identifiant **capturé au geste**, avec les **mêmes** écritures, garde et gestion d'erreur que la grille (slice 002) ; **aucune** règle de décision n'est modifiée.
- **FR-014** : L'avance automatique (option existante) s'applique **dans la vue agrandie** avec la règle de la slice 002 : seulement après une écriture réussie, jamais pour « Sans décision », jamais sur la dernière photo ; la photo suivante s'ouvre en mode ajusté.
- **FR-015** : Une photo **illisible**, **indisponible** ou **disparue** montre l'état de l'aperçu existant (mêmes textes), **sans alerte**, **sans écriture** dans le catalogue ; Z est inactif **et le dit** ; la navigation et le tri restent possibles. Une photo indisponible montre la **vignette en cache, atténuée**, **jamais l'original**.
- **FR-016** : Une image dont le nombre de pixels (pondéré par la profondeur de couleur) dépasse la **limite de mémoire** n'est **pas** décodée en pleine résolution ; le 100 % est refusé **avec une explication** chiffrée.
- **FR-017** : **Au plus une** image en pleine résolution est vivante ; **au plus une** demande d'image ajustée et **une** de pleine résolution sont en cours ; une demande nouvelle **annule** la précédente de la même voie ; un résultat dont la photo n'est plus la photo affichée est **ignoré** ; la fermeture **annule** les demandes et **libère** les images.
- **FR-018** : La vue agrandie **n'écrit** ni dans le catalogue (hors décisions), ni dans les dossiers de photos, ni dans des sidecars ; elle ne crée **aucun** fichier à côté des photos ; son cache, s'il en a, est dans le dossier de caches de l'application (la slice **n'en ajoute pas** de nouveau, `plan.md`).
- **FR-019** : Les textes disent « photo », « image ajustée », « pleine résolution », « 100 % » ; **jamais** « netteté vérifiée », « net », « flou » (la slice **ne juge pas** la netteté, elle permet de la regarder) ni « HD ».
- **FR-020** : Accessibilité et disposition : libellés lisibles par VoiceOver (textes testés, écoute **non** vérifiée) ; la fenêtre garde sa **taille minimale** avec la vue agrandie ouverte ; la photo active, l'état et le niveau sont lisibles **sans la couleur seule**.
- **FR-021** : Aucune **sélection multiple**, aucun **recadrage**, aucune **retouche**, aucune **écriture de métadonnées**, aucune **mesure automatique de netteté**, aucune **reconnaissance de similarité**, aucun **moteur IA** (hors périmètre explicite).
- **FR-022** : Aucune migration ; le catalogue reste en `v7` ; aucune préférence nouvelle (l'option d'avance existante est réutilisée).

### Key Entities *(include if feature involves data)*

- **Vue agrandie** : un état **en mémoire** (ouverte ou non, photo visée, niveau demandé « ajusté » ou « 100 % », point visé, génération de demande). **Rien n'est stocké**, rien n'est restauré au relancement.
- **Image ajustée** et **pleine résolution** : des images **décodées en mémoire**, une seule de chaque au plus, liées à **l'identifiant de la photo visée** ; jamais conservées après fermeture ni changement de photo.
- **Niveau affiché** : `vignette provisoire`, `ajusté (n %)`, `chargement de la pleine résolution`, `100 %`, `100 % indisponible (raison)`, `illisible`, `indisponible`. Modèle précis : `data-model.md`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Ouvrir puis fermer la vue agrandie après trois navigations **ramène la sélection** sur la troisième photo, **visible**, avec le clavier à la grille, **sans changer** une décision, une collection ni un fichier (empreinte du dossier identique) : test sur dossier temporaire.
- **SC-002** : À 100 %, la taille à l'écran en points est **pixels ÷ facteur d'échelle** pour les facteurs 1, 2, 3 **et 1,5** (test de géométrie pure), et le **dessin** d'une grille de lignes d'un pixel est **identique pixel pour pixel** à la source (test sur bitmap) ; **à la main**, le carré « 200 × 200 px » de la mire mesure **200 pixels** sur une capture d'écran (contrôle 2 de `quickstart.md`).
- **SC-003** : Sur vingt navigations rapides avec décodages finissant dans le désordre, **zéro** image d'une autre photo n'est exposée (test avec décodeur retardé qui journalise ce qui est publié).
- **SC-004** : Chaque décision posée pendant des navigations rapides se retrouve **sur la photo affichée à la frappe** dans 100 % des cas du test (identifiant capturé au geste).
- **SC-005** : **Aucun** fichier n'est créé, modifié ou supprimé dans le dossier de photos pendant tout le parcours (empreinte avant / après).
- **SC-006** : Après fermeture ou changement de photo, **aucune** image décodée n'est retenue (référence faible), et **au plus une** pleine résolution est vivante à tout instant (compteur d'un décodeur de test).
- **SC-007** : Les tests existants (830 à la clôture de la 008) **passent sans qu'une assertion soit modifiée** ; à défaut, la modification est voulue, motivée et consignée.
- **SC-008** : Les cinq contrôles manuels de `quickstart.md` sont **faits par l'utilisateur** et consignés à part des tests.
- **SC-009** : Le catalogue reste en `v7`, aucune table ni préférence n'est ajoutée.

## Assumptions

- Une seule fenêtre ; la zone d'affichage est la zone centrale de la fenêtre (la barre latérale et le panneau de droite restent), conformément à `docs/02-architecture.md` (« au centre : grille, vue détaillée ou comparaison ; inspecteur à droite »).
- Les photos et vignettes sont celles des slices précédentes ; la vignette provisoire n'est utilisée que si elle est **déjà en mémoire** (aucun disque pour le provisoire).
- La limite de mémoire par défaut (100 millions de pixels) est **une hypothèse à confirmer par la mesure T004** ; si la mesure la contredit, elle change **avant** l'implémentation de l'US2.
- La vue agrandie ne persiste rien : un relancement revient à la grille (comportement actuel de la restauration).
- Les écrans « à échelle non entière » (modes mis à l'échelle de macOS) ne sont **pas** garantis : le 100 % est relatif à la mémoire d'affichage, pas toujours au pixel du panneau.
- La **comparaison** (deux prises côte à côte) est la slice suivante ; son cadrage (geste de sélection, avance automatique, focus) est écrit dans `research.md`, section 10, pour que cette slice ne l'empêche pas, **sans la construire**.
