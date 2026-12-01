# Feature Specification: Mots-clés des photos et filtre par mot-clé

**Feature Branch**: `003-photo-keywords`

**Created**: 2026-12-01

**Status**: Spécifiée, planifiée, tâches et analyse de cohérence prêtes (2026-12-01). **Ajustée le 2026-12-01** : les mots-clés de l'image et ceux des sidecars sont **réunis** avec leur provenance (aucune priorité), la fusion d'un mot-clé plat avec un chemin exige une correspondance non ambiguë, et le point « XMP et IPTC » est **tranché** le 2026-12-01 : avertissement explicite, lecture complète de l'IPTC différée (`research.md`, 1 ter). **Jalon 1 (User Story 1, T001 à T022) implémenté et validé à la main par l'utilisateur le 2026-12-01** (`verification.md`). **User Story 2 (filtre, T023 à T033) implémentée et validée à la main par l'utilisateur le 2026-12-01**, après correction du défaut de disposition de son premier essai (`verification.md`, 3 et 4 bis). **User Story 3 (actualisation, T034 à T041) implémentée et testée automatiquement. Livraison acceptée par l'utilisateur sur la base des tests automatisés ; procédure manuelle d'actualisation non exécutée.** (`quickstart.md`, section 5 non exécutée). **Slice close le 2026-12-01 avec ces réserves**, commit local dédié, aucun push.

**Input**: User description: "Je peux lire les mots-clés présents dans les images et leurs sidecars, les consulter et sélectionner « Architecture » pour retrouver les photos correspondantes, sans modifier mes fichiers."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Voir les mots-clés d'une photo (Priority: P1)

L'utilisateur sélectionne une photo. Un bloc « Mots-clés » de la zone d'aperçu
liste les mots-clés que l'image et son sidecar portent, **réunis**, et dit d'où
chacun vient : « image », « sidecar » ou « image et sidecar ». Une photo sans
mot-clé le dit. Une photo dont
les métadonnées n'ont pas pu être lues le dit aussi, et ne se fait jamais passer
pour une photo sans mot-clé. L'application a d'abord lu ces mots-clés et les a
rangés dans son catalogue privé ; rien n'est écrit dans les dossiers de photos.

**Why this priority**: Rien ne se filtre ni ne se retrouve sans une lecture
fiable. Cette story est essayable seule : elle montre ce que les fichiers
contiennent réellement, y compris leurs écarts.

**Independent Test**: Dans une bibliothèque temporaire dont les fixtures
couvrent « Architecture », une photo sans mot-clé, un même mot-clé écrit dans
plusieurs champs, un sidecar et des métadonnées illisibles, sélectionner chaque
photo et constater que le bloc « Mots-clés » dit ce que la photo porte, d'où
cela vient, et un seul exemplaire de chaque mot-clé.

**Acceptance Scenarios**:

1. **Given** une photo dont l'image porte « Lieux/Architecture » dans plusieurs champs de mots-clés, **When** l'utilisateur la sélectionne, **Then** le bloc montre un seul mot-clé « Lieux › Architecture », avec la provenance « image ».
2. **Given** une photo sans aucun mot-clé dans l'image ni sidecar, **When** elle est sélectionnée, **Then** le bloc dit « Aucun mot-clé », et ce texte est distinct de « Mots-clés non lus ».
3. **Given** une photo dont l'image ne porte aucun mot-clé et dont le sidecar en porte, **When** elle est sélectionnée, **Then** les mots-clés du sidecar s'affichent avec la provenance « sidecar ».
4. **Given** une photo dont l'image et le sidecar portent des mots-clés différents, **When** elle est sélectionnée, **Then** le bloc montre **tous** les mots-clés des deux sources, chacun avec sa provenance ; un mot-clé présent dans les deux n'apparaît qu'une fois, avec « image et sidecar » ; aucun mot-clé de l'image n'est masqué par le sidecar, ni l'inverse ; tous sont filtrables.
4. bis. **Given** un mot-clé retiré du sidecar mais encore présent dans l'image, **When** la photo est sélectionnée, **Then** il reste affiché, avec la provenance « image » : l'application ne dit pas quelle source a raison (voir « Conséquence de la réunion » ci-dessous).
5. **Given** une photo dont le sidecar est illisible, **When** elle est sélectionnée, **Then** le bloc affiche les mots-clés de l'image s'il y en a, et signale que le sidecar n'a pas pu être lu.
6. **Given** une photo dont les métadonnées de l'image sont illisibles et qui n'a pas de sidecar lisible, **When** elle est sélectionnée, **Then** le bloc dit « Mots-clés non lus » avec la cause, et **jamais** « Aucun mot-clé ».
7. **Given** une photo dont la lecture n'a pas encore eu lieu, **When** elle est sélectionnée, **Then** le bloc dit que la lecture est en cours ou à venir, sans afficher « Aucun mot-clé ».
8. **Given** une photo sélectionnée, **When** l'utilisateur change de photo, **Then** le bloc montre les mots-clés de la nouvelle photo seulement, et la décision de tri reste lisible dans le bloc voisin.

---

### User Story 2 - Filtrer la bibliothèque par un mot-clé (Priority: P2)

L'utilisateur ouvre la liste des mots-clés de la bibliothèque active, avec le
nombre de photos de chacun, y choisit « Architecture » (ou clique un mot-clé du
bloc de la photo), et la grille ne montre plus que les photos correspondantes.
Une barre au-dessus de la grille indique le filtre actif et le nombre de photos
montrées ; un geste le retire et rend toute la bibliothèque.

**Why this priority**: C'est l'usage « retrouver » de la constitution (principe I),
mais il suppose la lecture (P1).

**Independent Test**: Dans la même bibliothèque temporaire, choisir
« Lieux › Architecture » : la grille montre exactement les photos attendues, la
barre dit « 8 photos sur 29 », puis retirer le filtre rend les 29 photos.

**Acceptance Scenarios**:

1. **Given** une bibliothèque lue, **When** l'utilisateur ouvre la liste des mots-clés, **Then** il voit chaque mot-clé distinct avec son nombre de photos, les sous-mots-clés étant comptés dans leur parent.
2. **Given** la liste des mots-clés, **When** l'utilisateur choisit un mot-clé, **Then** la grille ne montre que les photos qui le portent (descendants compris), la barre nomme le mot-clé et affiche « n photos sur N ».
3. **Given** un filtre actif, **When** l'utilisateur le retire, **Then** la grille montre de nouveau toutes les photos de la bibliothèque, et la sélection est conservée si la photo est toujours visible.
4. **Given** un filtre actif et une photo sélectionnée qui n'y correspond pas, **When** le filtre est appliqué, **Then** la sélection est vidée (aucune photo n'est choisie à la place de la personne) et le clavier revient à la grille.
5. **Given** un filtre actif, **When** l'utilisateur applique une décision (bouton ou `P` `R` `X` `U`) à une photo visible, **Then** la décision et la pastille sont ceux de cette photo, et la photo reste visible : le filtre ne porte pas sur les décisions.
6. **Given** un filtre actif et l'option « Passer à la photo suivante », **When** une décision est enregistrée, **Then** la sélection avance à la photo suivante **dans la grille filtrée**, jamais à une photo masquée, et reste en place après la dernière photo affichée.
7. **Given** un filtre actif, **When** l'utilisateur choisit une autre bibliothèque, **Then** le filtre n'est pas appliqué à cette dernière, et la bibliothèque précédente est montrée sans filtre à son retour.
8. **Given** la lecture des mots-clés encore en cours, **When** l'utilisateur filtre, **Then** la barre dit que le résultat est partiel ; elle ne le présente pas comme complet.
9. **Given** une liste de mots-clés longue, **When** l'utilisateur saisit du texte dans le champ de la liste, **Then** la liste se réduit aux mots-clés qui contiennent ce texte (casse ignorée, accents conservés) ; la grille n'est pas filtrée par cette saisie.
10. **Given** un filtre actif, **When** la liste, la barre ou le bloc de la photo ont été utilisés, **Then** les flèches et les raccourcis de décision agissent aussitôt sur la grille (le clavier est revenu à la grille).

---

### User Story 3 - Actualiser les mots-clés sans toucher aux décisions (Priority: P3)

L'utilisateur modifie des mots-clés avec un autre outil (ajout dans une image,
changement dans un sidecar), puis demande « Actualiser » (⌘R) ou rouvre la
bibliothèque. Les mots-clés du catalogue suivent les fichiers. Les décisions de
tri ne bougent pas. Les fichiers inchangés ne sont pas relus.

**Why this priority**: Le catalogue serait périmé sans cela, mais l'usage de
lecture et de filtre existe déjà sans actualisation (P1 et P2).

**Independent Test**: Retirer « Architecture » d'une photo, l'ajouter à une autre
(image pour l'une, sidecar seul pour l'autre) dans le dossier temporaire,
actualiser : la première sort du filtre, la seconde y entre ; les décisions de
toutes les photos sont identiques ; les photos non modifiées n'ont pas été
relues.

**Acceptance Scenarios**:

1. **Given** un mot-clé ajouté dans une image, **When** l'utilisateur actualise, **Then** la photo porte le mot-clé et entre dans le filtre correspondant.
2. **Given** un mot-clé ajouté ou retiré dans le sidecar seul (image inchangée), **When** l'utilisateur actualise, **Then** la photo suit le sidecar.
3. **Given** un sidecar supprimé, **When** l'utilisateur actualise, **Then** la photo revient aux mots-clés de son image.
4. **Given** une photo décidée dont les mots-clés changent, **When** l'utilisateur actualise, **Then** la photo est la même et garde sa décision, sa pastille et sa place.
5. **Given** un fichier ni modifié ni déplacé, **When** l'utilisateur actualise, **Then** il n'est pas relu (ni l'image ni le sidecar), et ses mots-clés restent.
6. **Given** un filtre actif sur un mot-clé que plus aucune photo ne porte après actualisation, **When** l'actualisation se termine, **Then** le filtre reste actif, la grille est vide avec un message qui le dit, et le retrait du filtre est proposé : rien ne se retire en silence.
7. **Given** une photo sélectionnée, **When** l'utilisateur actualise, **Then** la sélection est conservée si la photo existe encore et est visible.
8. **Given** un fichier illisible ou en cours d'écriture par un autre outil, **When** l'utilisateur actualise, **Then** ce fichier est signalé « non lu » sans arrêter la lecture des autres, et une actualisation suivante le relit.

---

### Edge Cases

- **Photo sans mot-clé** : « Aucun mot-clé » ; absente de toute liste, présente dans la grille sans filtre.
- **Même mot-clé dans plusieurs champs** (hiérarchique, plat, `|` ou `/`) : un seul mot-clé.
- **Mot-clé plat contenant `/` ou `|`** : un mot-clé de premier niveau dont le nom contient ce signe ; aucune hiérarchie n'est créée.
- **« Architecture » et « architecture »** : un seul mot-clé ; l'orthographe affichée est celle du fichier (la plus fréquente de la bibliothèque, à égalité la comparaison binaire, majuscule initiale d'abord).
- **Même mot en deux formes Unicode** (« Église » composé et décomposé) : un seul mot-clé. **« Eglise » sans accent** : un autre mot-clé (les accents comptent).
- **Même nom dans deux branches** (`Lieux/Architecture`, `Styles/Architecture`) : deux mots-clés ; choisir l'un ne trouve pas l'autre.
- **Mot-clé plat égal à la dernière composante d'un chemin de la même photo** : absorbé par ce chemin (forme abrégée) **seulement si ce chemin est le seul de la photo à finir par ce nom** (toutes sources réunies). Si deux chemins ou plus finissent par « Architecture » (`Lieux/Architecture`, `Styles/Architecture`), le mot-clé plat reste un mot-clé de premier niveau et les distinctions sont conservées. Égal à une composante intermédiaire seulement, ou à aucune : il reste un mot-clé de premier niveau.
- **Chemin hiérarchique avec composante vide** (`Lieux||Architecture`) ou valeur vide : l'entrée est ignorée et comptée comme anomalie de lecture, sans arrêter la photo.
- **Mots-clés IPTC** : ImageIO ne réunit pas XMP et IPTC : quand le XMP porte des mots-clés, les mots-clés propres à l'IPTC ne sont visibles par aucune de ses API et ne sont pas lus (`research.md`, 1 bis). **Décidé le 2026-12-01** : quand une image porte les deux blocs, la photo affiche « Lecture potentiellement incomplète : les mots-clés IPTC de cette image ne sont pas lus. », les mots-clés effectivement lus sont conservés avec leur provenance, et sans mot-clé lu le bloc dit « Aucun mot-clé lu ». Le filtre devra signaler des résultats potentiellement incomplets quand la bibliothèque compte de telles photos. La **lecture complète de l'IPTC est différée**, aucun lecteur binaire dans cette slice. La détection d'un XMP intégré corrompu n'est pas acquise (`research.md`, 1 ter).
- **Sidecar `nom.ext.xmp` et `nom.xmp` pour la même photo** : le plus récemment modifié est retenu, l'autre est signalé. **`nom.xmp` quand plusieurs photos du dossier portent le même nom de base** (`a.jpg`, `a.heic`) : rattaché à aucune, signalé « ambigu ».
- **Sidecar sans photo** : ignoré, ni photo ni anomalie.
- **Sidecar tronqué ou mal formé** : illisible en entier, jamais lu à moitié.
- **Sidecar lisible mais sans mot-clé** (autre logiciel) : n'enlève rien à l'image.
- **Conséquence de la réunion** : un ancien mot-clé encore présent dans une source **reste visible**, avec la provenance de cette source. Cette slice ne résout pas la synchronisation entre sources : elle ne choisit pas la source qui a raison. Un mot-clé retiré de toutes les sources disparaît à l'actualisation suivante.
- **Image tronquée ou métadonnées abîmées** : « Mots-clés non lus » quand l'image n'est pas lisible ; jamais « Aucun mot-clé ». Un JPEG tronqué avant ses données de pixels est illisible ; tronqué après, il est lisible et ses mots-clés intacts sont lus (`research.md`, 1 bis). Une métadonnée XMP abîmée dans une image lisible peut n'être pas détectée par le système (limite de la lecture, voir `research.md`, section 1).
- **GIF et WebP** : les mots-clés **intégrés** ne sont pas lus (décision conservée ; ImageIO en a lus sur des fichiers synthétiques, preuve partielle : `research.md`, 1 bis) ; le bloc le dit. Un sidecar de ces photos est lu.
- **Photo « Rejetée » ou « Indisponible »** : filtrée comme les autres ; le filtre ne masque ni ne montre rien d'après la décision.
- **Bibliothèque absente ou inaccessible** : les mots-clés déjà lus restent consultables et filtrables ; aucune relecture n'est tentée.
- **Fichier renommé, déplacé, ou vu absent puis recréé** : nouvelle photo (règle de la slice 002, inchangée) ; ses mots-clés sont lus à neuf, sans décision.
- **Fichier remplacé sur place** (même chemin, autre contenu) : même photo, décision conservée, mots-clés relus.
- **Fichier modifié pendant la lecture** : la lecture de ce fichier peut échouer ; il est signalé « non lu ». Sa taille et sa date sont relevées avant la lecture : à la passe suivante elles diffèrent, et il est relu.
- **Photo qui disparaît pendant l'actualisation** : retirée par la découverte comme avant ; ses mots-clés disparaissent avec elle (donnée recalculable) ; sa décision reste enregistrée mais inerte (slice 002, inchangée).
- **Arrêt de l'application pendant la lecture** : les lignes déjà écrites sont complètes (une transaction par photo) ; la lecture reprend à la prochaine ouverture là où les fichiers ne sont pas lus.

## Requirements *(mandatory)*

### Functional Requirements

**Lecture et indexation**

- **FR-001**: L'application DOIT lire les mots-clés intégrés aux images **JPEG, HEIC/HEIF, TIFF et PNG**, et ceux des sidecars XMP de **toute** photo prise en charge. Pour **GIF et WebP**, seuls les sidecars sont lus ; le bloc de la photo le dit.
- **FR-002**: Les champs lus sont, en XMP (image ou sidecar) : `dc:subject` (mots-clés à plat), `lr:hierarchicalSubject` (chemins séparés par `|`), `digiKam:TagsList` (chemins séparés par `/`) et `MicrosoftPhoto:LastKeywordXMP` (chemins séparés par `/`) ; et, pour une image seulement, les mots-clés IPTC **que ImageIO expose** (il ne les expose que si le XMP n'a pas de mots-clés ; règle IPTC **en attente**, `research.md`, 1 bis). Aucun autre champ n'est lu (`mediapro:CatalogSets`, `acdsee:categories`, `Exif XPKeywords`, notes, personnes, régions, marqueur de Facet).
- **FR-003**: Un sidecar se rattache à une photo ainsi : `nom.ext.xmp` à la photo exacte ; `nom.xmp` à la seule photo du dossier de même nom de base, et à aucune s'il y en a plusieurs (signalé « ambigu »). Deux sidecars pour une photo : le plus récemment modifié est retenu, l'autre signalé. Un sidecar est cherché dans le dossier de la photo et nulle part ailleurs.
- **FR-004**: Un sidecar n'est utilisé que s'il est **bien formé en entier**. Un sidecar tronqué, mal formé, vide ou illisible est « illisible » : aucun de ses mots-clés n'est retenu, et le fait est visible.
- **FR-005**: Les mots-clés lus DOIVENT être enregistrés dans le catalogue privé de l'application, avec, pour chaque valeur, sa **provenance** : image ou sidecar, et le champ d'origine. Un mot-clé consolidé porte l'ensemble de ses sources. Cette provenance DOIT rester distincte de celle de tout mot-clé futur (catalogue digiKam, IA, ajouté dans Culling) : aucune donnée de ces origines n'est écrite, lue ni mélangée par cette slice.
- **FR-006**: La lecture DOIT ne rien écrire dans les dossiers de photos : ni image, ni sidecar, ni fichier annexe, ni dossier, ni changement de date ou de nom.
- **FR-007**: La lecture DOIT tourner hors de l'interface, **après** l'apparition de la grille, montrer sa progression (« Lecture des mots-clés : n sur N »), pouvoir être annulée (changement de bibliothèque, fermeture), et ne jamais bloquer le clavier ni le défilement.
- **FR-008**: Un fichier illisible n'arrête pas la lecture des autres. Un fichier non lu est signalé ; il est relu dès que sa taille ou sa date changent, et par « Actualiser ». Il n'est pas relu à l'ouverture ni au relancement s'il est inchangé.
- **FR-009**: Une photo est dans l'un de ces états de lecture, tous distingués à l'écran : **lue avec des mots-clés**, **lue sans mot-clé**, **non lue** (illisible, format non pris en charge, ou lecture à venir ou en cours).

**Consolidation**

- **FR-010**: Un mot-clé est un **chemin** : une suite de composantes (`Lieux`, puis `Architecture`). Les champs hiérarchiques sont découpés selon leur propre séparateur. Un mot-clé à plat est un chemin d'une composante, même s'il contient `/` ou `|`.
- **FR-011**: La comparaison de deux mots-clés ignore la **casse**, les différences de **forme Unicode** (composé ou décomposé) et les espaces en trop (début, fin, doublés). Elle **conserve les accents** : « Église » et « Eglise » sont deux mots-clés.
- **FR-012**: Pour une même photo, des chemins identiques issus de champs ou de sources différents n'en font qu'un et **gardent toutes leurs sources**. Un mot-clé à plat égal à la dernière composante d'**un seul** chemin de la même photo (toutes sources réunies) est absorbé par ce chemin. S'il y a plusieurs chemins qui finissent par ce nom, il n'est pas absorbé et les distinctions sont conservées. Aucune hiérarchie n'est déduite d'un séparateur dans un champ à plat.
- **FR-013**: Un mot-clé affiché prend l'orthographe du fichier : à défaut d'unité, la plus fréquente dans la bibliothèque, puis, à égalité, la comparaison binaire des octets UTF-8 (la forme à majuscule initiale d'abord).
- **FR-014**: Les mots-clés de l'**image** et ceux du **sidecar** retenu sont **réunis** pour l'affichage et le filtre, chacun avec sa provenance (image, sidecar ou les deux). Aucune source ne masque l'autre. Un sidecar sans mot-clé, illisible, ambigu ou écarté n'enlève rien à l'image. Un mot-clé encore présent dans une source reste visible même s'il a été retiré de l'autre : la synchronisation entre sources n'est pas résolue ici.

**Consultation et filtre**

- **FR-015**: Le bloc « Mots-clés » de la photo sélectionnée DOIT lister ses mots-clés retenus, avec leur provenance, les écarts de FR-014, et les états de FR-009. Il est lisible sans la couleur seule et porte des libellés d'accessibilité.
- **FR-016**: L'application DOIT proposer la liste des mots-clés de la **bibliothèque active** : chaque mot-clé distinct, son nombre de photos (sous-mots-clés compris), un champ de saisie qui réduit la liste.
- **FR-017**: Choisir un mot-clé (dans la liste ou dans le bloc d'une photo) applique un **filtre unique** : la grille ne montre que les photos qui portent ce chemin ou l'un de ses descendants. Un seul mot-clé à la fois ; aucune combinaison.
- **FR-018**: Une barre au-dessus de la grille DOIT nommer le filtre actif, donner « n photos sur N », signaler un résultat partiel pendant la lecture, et offrir le retrait du filtre. Retirer le filtre rend la bibliothèque entière.
- **FR-019**: Le filtre est propre à la bibliothèque active, jamais conservé après un changement de bibliothèque ni après un relancement. Il ne porte que sur les mots-clés, jamais sur les décisions, l'état d'une photo ni sa disponibilité.
- **FR-020**: Quand une photo sélectionnée sort de la grille par le filtre, la sélection est vidée. La sélection ne passe jamais d'elle-même à une autre photo. Le clavier revient à la grille après tout choix, retrait ou saisie dans la liste.
- **FR-021**: Les flèches, les raccourcis de décision, les pastilles et l'option « Passer à la photo suivante » agissent sur **la grille affichée** : l'avance suit l'ordre affiché, filtre compris, et ne dépasse pas la dernière photo affichée.
- **FR-022**: Un filtre dont plus aucune photo ne correspond (après une actualisation) reste actif et affiche un message vide avec son retrait ; il ne se retire jamais en silence.

**Actualisation et identité**

- **FR-023**: L'application DOIT proposer « Actualiser » (⌘R) pour la bibliothèque active. Les mots-clés sont aussi relus à l'ouverture d'une bibliothèque et au relancement. Un fichier dont la **taille et la date** (image ou sidecar) n'ont pas changé depuis la dernière lecture n'est pas relu. Un sidecar qui apparaît, change ou disparaît est pris en compte.
- **FR-024**: Une actualisation DOIT conserver la sélection et le filtre actif lorsque la photo existe encore et reste visible, sans vider la grille.
- **FR-025**: Lire, actualiser, ou effacer et refaire l'index des mots-clés NE DOIT jamais modifier, supprimer ni réattribuer une décision de tri. Les données `cull_` sont identiques avant et après.
- **FR-026**: Une modification de métadonnées (image ou sidecar) n'est **pas** un changement d'identité : l'identité d'une photo reste son chemin dans sa bibliothèque (slice 001, inchangée). Une photo dont seul le contenu des métadonnées change reste la même photo et garde sa décision. Cette slice **ne promet pas** de conserver une décision quand la découverte voit le fichier absent (renommé, déplacé, ou supprimé puis recréé, y compris par un outil qui réécrit un fichier en le remplaçant) : la photo devient une nouvelle photo « Sans décision » (limite de la slice 002, inchangée).
- **FR-027**: Les mots-clés d'une photo retirée du catalogue par la découverte disparaissent avec elle. Aucune donnée de mot-clé ne retient, ne recrée ni ne bloque une photo.

**Sûreté et périmètre**

- **FR-028**: L'application NE DOIT créer, modifier, déplacer, renommer ni supprimer aucun fichier d'une bibliothèque, sidecars compris, et ne lit aucun autre dossier que ceux que l'utilisateur a ajoutés.
- **FR-029**: L'index des mots-clés DOIT être **recalculable** : le supprimer puis actualiser redonne les mêmes mots-clés et ne modifie aucune décision.
- **FR-030**: Un échec d'écriture dans le catalogue pendant la lecture est signalé par un message non modal ; il ne modifie ni la grille ni les décisions.

### Hors périmètre

- Collections enregistrées et collections intelligentes (la création d'une collection « Architecture » à partir d'un mot-clé viendra ensuite) ; combinaisons de filtres (ET, OU, SAUF) ; recherche libre par nom dans toutes les branches ; filtre « sans mot-clé ».
- Personnes, régions de visage, catalogue digiKam, Facet et toute IA ; marqueur `facet:KeywordState`.
- Écriture de métadonnées : ajout, retrait, renommage de mots-clés, création de sidecars, export.
- Champs `mediapro:CatalogSets`, `acdsee:categories`, `Exif XPKeywords`, notes (`xmp:Rating`) et dates.
- Règle de **synchronisation ou de priorité** entre image et sidecar (qui a raison quand elles divergent), réglable ou non.
- Rapprochement d'un fichier renommé, déplacé ou recréé, et toute identité durable (chantier ouvert de `specs/README.md`, non résolu ici).
- RAW, vidéos, sidecars dans un autre dossier que la photo, sidecars `.aae`.
- Mesures de performance à grande échelle.

### Key Entities *(include if feature involves data)*

- **Mot-clé de fichier** : un chemin (suite de composantes) lu dans une photo, avec sa provenance (image, sidecar ou les deux). Distinct d'un tag de digiKam, d'une suggestion d'IA et d'un tag ajouté dans Culling, qui n'existent pas encore.
- **Source de métadonnées** : l'image (XMP intégré, IPTC tel qu'ImageIO l'expose) ou un sidecar XMP rattaché ; porte sa taille et sa date lues, son état (lue, illisible, ambiguë, remplacée).
- **Lecture d'une photo** : l'état et la date de la dernière lecture : mots-clés présents, absents, non lus et pourquoi.
- **Filtre actif** : un mot-clé choisi pour la bibliothèque affichée ; temporaire, jamais enregistré.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur la bibliothèque de fixtures (29 photos, matrice de `plan.md`), choisir « Lieux › Architecture » montre exactement les photos attendues et le nombre de la barre égale le nombre de cellules, une fois la lecture terminée ; retirer le filtre rend toutes les photos.
- **SC-002**: 100 % des cas de la matrice de fixtures (`plan.md`, F01 à F22 : doublons entre champs, casse, accents, hiérarchie, IPTC, sidecars, illisibles) donnent l'ensemble de mots-clés attendu.
- **SC-003**: Aucune photo aux métadonnées illisibles n'est jamais présentée comme « Aucun mot-clé » (0 cas sur la matrice).
- **SC-004**: Après relancement sans modification de fichier, 0 fichier est relu (y compris les fichiers déjà non lus, qui ne sont relus que par « Actualiser ») ; après modification de **un** fichier (image ou sidecar), un seul est relu.
- **SC-005**: Après chacun des scénarios d'actualisation (ajout, retrait, sidecar seul, sidecar supprimé, image remplacée sur place), les lignes de décision sont identiques à l'octet près, y compris `updated_at`.
- **SC-006**: Le dossier de photos de test, sidecars compris, est identique avant et après lecture, filtre et actualisation (nom, taille, date, empreinte du contenu).
- **SC-007**: Pendant une lecture de la bibliothèque de fixtures, une flèche et un raccourci de décision agissent aussitôt, la progression est visible, et un changement de bibliothèque arrête la lecture.
- **SC-008**: Avec un filtre actif, vingt décisions enchaînées avec l'avance activée tombent chacune sur la bonne photo de la grille affichée, sans jamais sélectionner une photo masquée.
- **SC-009**: Supprimer l'index des mots-clés puis actualiser redonne exactement les mêmes mots-clés ; les tables `cull_` n'ont pas changé.
- **SC-010**: Une seule famille de tables est ajoutée au catalogue (`src_`), recalculable, et aucune table `cull_` n'est ajoutée ni modifiée.

## Assumptions

- **Les photos réelles contiennent peut-être des mots-clés, peut-être pas.** Par défaut, digiKam ne les écrit pas dans les fichiers (`docs/01-etude-existant.md`, section 4 ; vérification à faire sur copies : `docs/03-plan.md`, section 5). Cette slice se vérifie sur des fixtures et des copies. Elle ne dit rien de ce que contient une bibliothèque réelle, et ne la touche pas.
- Les formats de mots-clés **réellement pris en charge** sont ceux de FR-001 et FR-002, vérifiés le 2026-12-01 par une sonde ImageIO sur fichiers synthétiques (`research.md`, section 1). La seconde sonde (T002, même jour) a montré qu'ImageIO ne réunit pas XMP et IPTC, que GIF et WebP peuvent être lus sur fichiers synthétiques (décision conservée : non lus) et que la lisibilité d'un JPEG tronqué dépend de l'endroit de la coupure (`research.md`, 1 bis). Les champs écartés et les fichiers réellement écrits par digiKam ne sont pas vérifiés ; la liste n'est pas étendue sans nouvelle vérification.
- L'identité d'une photo reste son chemin (slice 001, inchangée). Aucune refonte ni aucun rapprochement ne fait partie de cette slice ; voir FR-026 et `research.md`, section 3.
- La **réunion** de l'image et du sidecar est la règle fixe de cette slice (écart avec l'étude, `plan.md`, « Écarts signalés ») ; elle n'est pas réglable. Sa conséquence est assumée : un mot-clé retiré d'une source mais présent dans l'autre reste visible.
- La comparaison de mots-clés est insensible à la casse et aux variantes Unicode (composé ou décomposé), conserve les accents, et ne déduit aucune hiérarchie d'un séparateur dans un champ à plat. Décision de l'utilisateur, 2026-12-01.
- La détection d'un changement repose sur la taille et la date de modification ; une modification qui conserverait les deux ne serait pas vue (limite acceptée, `research.md`, section 4).
- Le filtre et la liste des mots-clés se présentent d'une manière que l'implémentation choisit dans le respect de `Maquette/maquette2.png` ; l'emplacement exact n'est pas une exigence.
- Les tests utilisent des fixtures temporaires générées et ne lisent aucune bibliothèque ni aucun sidecar réel.
- Les raccourcis et la garde de la slice 002 restent inchangés, sauf l'ordre d'avance (FR-021).
