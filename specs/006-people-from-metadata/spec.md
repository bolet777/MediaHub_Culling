# Feature Specification: Personnes issues des métadonnées

**Feature Branch**: `006-people-from-metadata`

**Created**: 2026-12-01

**Status**: **Close le 2026-12-02** : 606 tests automatisés (5 sautés par construction) et 16 mutations toutes détectées ; **cinq contrôles manuels réalisés et réussis par l'utilisateur le même jour**, à distinguer des tests ; **l'actualisation des personnes n'a pas été essayée à la main** ; **la compatibilité avec des fichiers digiKam réels n'est pas vérifiée** ([verification.md](verification.md)). Commit local dédié, aucun push.

**Input**: User description : « Je peux retrouver mes photos à partir des noms de personnes explicitement enregistrés dans les métadonnées des images ou de leurs sidecars, sans refaire de reconnaissance faciale. » Périmètre : lecture des **noms** et, quand elles existent, des **zones de visage** dans des formats explicitement pris en charge ; section « PERSONNES » de la barre latérale ; choisir une personne montre les photos qui portent ce nom ; nombre, persistance, actualisation ; provenance image ou sidecar conservée ; absence de donnée distinguée d'une lecture impossible ou non prise en charge. Hors périmètre : reconnaissance faciale, regroupement automatique, renommage ou fusion de personnes, écriture de métadonnées, lecture du vrai catalogue digiKam, moteur Facet.

Cette slice suit la **003** (lecture des mots-clés, dont elle partage le passage de lecture, les sidecars, la provenance et les états), la **004** et la **005** (sections de barre latérale, vue exclusive, compteur « provisoire »). Elle est la première à lire des **structures XMP imbriquées** : c'est son inconnue technique principale (`research.md`, sections 2 et 3). Elle ne présume pas que les photos de l'utilisateur contiennent ces données (section « Hypothèses »).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Retrouver les photos d'une personne inscrite dans les fichiers (Priority: P1)

L'utilisateur ouvre une bibliothèque dont certaines photos portent des noms de personnes dans leurs
métadonnées (zones de visage nommées, ou noms seuls), dans l'image ou dans un sidecar `.xmp`. Après la
lecture, la barre latérale montre une section « PERSONNES » : une ligne par nom, avec un avatar neutre,
le nom et le nombre de photos (« Camille 7 »). Il clique « Camille » : la grille montre exactement ces
photos, dans l'ordre de la bibliothèque, avec la sélection, l'aperçu, les pastilles de décision, les
flèches et les touches de tri habituels. Une barre rappelle « Personne : Camille · 7 photos sur 29 » et
propose de quitter. Au relancement, la section est là, avec les mêmes nombres, **sans relire les
fichiers**.

**Why this priority**: c'est l'usage demandé : retrouver des photos par les noms que les fichiers
contiennent, sans reconnaissance. Essayable seule : elle ne demande ni bloc de photo, ni actualisation.

**Independent Test**: sur les fixtures temporaires (`research.md`, section 8), après lecture : les
personnes attendues avec leurs nombres exacts ; cliquer « Camille » montre les 6 photos attendues ;
relancer (nouveau modèle sur le même catalogue) : mêmes lignes, mêmes nombres, aucun fichier ouvert ;
décisions et dossier de photos inchangés.

**Acceptance Scenarios**:

1. **Given** une photo dont une zone de visage de type « visage » porte le nom « Camille », **When** la bibliothèque est lue, **Then** « Camille » figure dans « PERSONNES » et la photo compte pour 1.
2. **Given** une photo qui ne porte qu'un **nom sans zone** dans un format pris en charge, **When** la bibliothèque est lue, **Then** le nom est une personne comme les autres (la recherche ne dépend pas de la géométrie).
3. **Given** la même personne dans l'image **et** dans le sidecar, **When** la lecture se termine, **Then** la photo compte **une fois** et la provenance conserve les deux sources.
4. **Given** « Camille » écrit dans deux structures (régions MWG et Microsoft) et deux zones de la même photo portant ce nom, **When** la lecture se termine, **Then** la photo compte **une fois** pour « Camille ».
5. **Given** la section affichée, **When** l'utilisateur clique une personne, **Then** la grille montre **exactement** ses photos, dans l'ordre de la bibliothèque, le nombre de la ligne, celui de la barre et celui de la grille sont égaux, et les flèches et `P` agissent aussitôt.
6. **Given** la vue d'une personne, **When** l'utilisateur clique « Quitter la personne » ou la ligne de la bibliothèque (comme « Quitter la collection » de la 005), **Then** toute la bibliothèque est affichée, la sélection étant conservée si sa photo y est.
7. **Given** plus de 8 personnes, **When** la section est affichée, **Then** les 8 premières (plus de photos d'abord, puis nom) sont visibles et « Toutes les personnes (N) » déplie le reste sur place.
8. **Given** aucune personne lue, **When** la section est affichée, **Then** elle le dit (« Aucune personne inscrite dans les fichiers ») ; pendant la lecture elle dit « Lecture des fichiers… » ; elle n'est jamais absente en silence.
9. **Given** une bibliothèque relancée, **When** l'application démarre, **Then** les mêmes personnes et nombres sont là, sans relire les fichiers inchangés.

---

### User Story 2 - Voir, sur une photo, les noms lus et leur provenance (Priority: P2)

L'utilisateur sélectionne une photo. Le panneau de droite montre un bloc « Personnes » : chaque nom lu
avec sa provenance (« image », « sidecar » ou « image et sidecar ») et sa nature (« zone de visage » ou
« nom seul »). Une photo sans personne dit « Aucune personne inscrite » ; une photo dont la lecture a
échoué dit « Personnes non lues » avec la raison ; une photo pas encore lue dit « pas encore lues ».
Ces trois situations ne se confondent jamais. Cliquer un nom ouvre la vue de cette personne.

**Why this priority**: sans ce bloc, l'utilisateur ne sait pas pourquoi une photo est, ou n'est pas,
dans une personne. Essayable seule sur la photo sélectionnée.

**Independent Test**: sur les fixtures, pour chaque photo (`research.md`, section 8), le bloc montre les
noms, provenances et états attendus ; un fichier illisible, un GIF, un sidecar tronqué et des régions
non interprétables ne disent jamais « Aucune personne inscrite ».

**Acceptance Scenarios**:

1. **Given** une photo à trois personnes, **When** elle est sélectionnée, **Then** le bloc liste les trois noms triés (casse ignorée), chacun avec sa provenance et sa nature.
2. **Given** une photo lue sans aucun nom, **When** elle est sélectionnée, **Then** le bloc dit « Aucune personne inscrite ».
3. **Given** une image illisible, un GIF ou un WebP, ou un sidecar illisible sans autre source, **When** la photo est sélectionnée, **Then** le bloc dit « Personnes non lues » avec la raison, jamais « Aucune personne inscrite ».
4. **Given** des régions de visage présentes mais que la lecture n'a pas pu interpréter, **When** la photo est sélectionnée, **Then** le bloc le dit (« Zones de visage présentes, non interprétées ») et ne conclut pas à l'absence de personne.
5. **Given** une zone de visage **sans nom**, **When** la photo est sélectionnée, **Then** le bloc dit « 1 visage sans nom » ; ce n'est pas une personne et n'ajoute aucune ligne à la section.
6. **Given** une photo avec le mot-clé « Camille » mais aucun nom de personne, **When** elle est sélectionnée, **Then** « Camille » reste un mot-clé (bloc « Mots-clés ») et le bloc « Personnes » dit « Aucune personne inscrite ».
7. **Given** un nom du bloc, **When** l'utilisateur le clique, **Then** la vue de cette personne s'ouvre (comme depuis la barre latérale) et le clavier revient à la grille.
8. **Given** la lecture en cours, **When** la photo n'a pas encore été relue, **Then** le bloc dit « Personnes pas encore lues », jamais « Aucune personne ».

---

### User Story 3 - Une règle d'affichage prudente : un nom n'est pas une identité (Priority: P3)

Une personne affichée est **un nom tel que les fichiers l'écrivent**, pas un individu identifié. Deux
photos portant « Camille » sont réunies sous une ligne, même si ce sont deux personnes différentes ;
« Camille » et « Camille Durand » restent deux lignes. Un simple mot-clé ne devient jamais une personne.
La section et la barre le disent en une phrase, sans prétendre résoudre l'identité.

**Why this priority**: sans cette règle, l'application laisserait croire à une reconnaissance qu'elle ne
fait pas. Les règles sont testées sur fixtures dès la lecture (P1) ; cette story en fixe la **parole**
(textes, infobulle, étiquettes d'accessibilité) et les cas limites.

**Independent Test**: fixtures de casse, d'espaces, d'accents, de variantes de nom, de mot-clé seul, de
zone sans nom, de région d'animal : les entrées attendues, aucune de plus ; les textes de la section
et de la barre contiennent la mention de prudence.

**Acceptance Scenarios**:

1. **Given** « Camille », « camille » et « CAMILLE » sur trois photos, **When** la lecture se termine, **Then** une seule ligne (forme de comparaison commune, orthographe la plus fréquente affichée) compte les trois photos.
2. **Given** « Camille » et « Camille Durand », **When** la lecture se termine, **Then** deux lignes : aucune fusion, aucune inclusion.
3. **Given** « Éloïse » et « Eloise », **When** la lecture se termine, **Then** deux lignes : les accents sont conservés (comme pour les mots-clés).
4. **Given** un mot-clé « Camille » ou « People/Thomas » sans nom de personne, **When** la lecture se termine, **Then** aucune ligne n'est créée.
5. **Given** une région de type animal, code-barres ou mise au point nommée « Rex », **When** la lecture se termine, **Then** aucune personne n'est créée.
6. **Given** un nom vide, d'espaces, ou plus long que la limite, **When** la lecture se termine, **Then** il est ignoré et ne devient pas une ligne.
7. **Given** la section et la vue d'une personne, **When** elles s'affichent, **Then** un texte explique que ce sont des noms inscrits dans les fichiers et que des personnes de même nom y sont réunies.

---

### User Story 4 - Actualisation, changement de bibliothèque, filtres et collections (Priority: P4)

Un autre outil ajoute ou retire un nom dans un fichier ou son sidecar. « Actualiser » (⌘R) relit **les
seuls fichiers modifiés** : les lignes et les nombres suivent. Une personne dont plus aucune photo ne
porte le nom reste affichée si sa vue est ouverte (avec un message), jamais retirée en silence. Choisir
une personne, un mot-clé, une collection intelligente ou une collection manuelle **remplace** la vue
précédente : une seule portée à la fois, pas de combinaison.

**Why this priority**: les fichiers évoluent hors de l'application ; la vue doit rester vraie et simple.

**Independent Test**: sur les fixtures, modifier un fichier et un sidecar (dossier temporaire), relire :
nombres à jour, seuls ces fichiers relus ; supprimer le dernier nom : la vue reste avec un message ;
passer d'une personne à un filtre, à une collection, à une autre bibliothèque : un seul état cohérent.

**Acceptance Scenarios**:

1. **Given** un nom ajouté dans un sidecar, **When** l'utilisateur actualise, **Then** la photo rejoint la personne (nombre et grille à jour) et seuls les fichiers modifiés ont été relus.
2. **Given** un nom retiré du dernier fichier qui le portait, **When** l'utilisateur actualise, **Then** la ligne disparaît de la section, sauf si la vue de la personne est ouverte : elle reste, grille vide, message qui le dit et « Quitter ».
3. **Given** une personne affichée, **When** l'utilisateur choisit un mot-clé, une collection intelligente ou une collection manuelle, **Then** la vue personne se ferme et la nouvelle prend sa place ; **inversement** aussi.
4. **Given** une personne affichée, **When** l'utilisateur change de bibliothèque, **Then** la vue personne se ferme ; les noms d'une bibliothèque n'apparaissent jamais dans une autre.
5. **Given** une lecture ou une actualisation en cours, **When** les nombres changent, **Then** ils sont signalés **provisoires** (« … ») jusqu'à la fin.
6. **Given** un catalogue de la slice précédente (photos déjà lues pour leurs mots-clés), **When** la version qui lit les personnes démarre, **Then** chaque photo est relue **une fois** (progression de la lecture existante), sans toucher aux décisions ni aux collections ; la fois suivante, aucun fichier inchangé n'est relu.
7. **Given** un dossier inaccessible, **When** l'application démarre, **Then** les personnes déjà lues restent affichées comme les mots-clés (sans relecture possible) ; rien n'est effacé.

---

### Edge Cases

- **Image et sidecar en désaccord** : union des noms, provenance par nom ; aucune source ne prime ni ne supprime l'autre (comme pour les mots-clés de la 003). Un nom retiré de l'image mais présent dans un ancien sidecar reste visible, avec la provenance « sidecar ».
- **Même visage, deux structures** : MWG et Microsoft décrivent en général les mêmes visages : le nom compte **une fois** par photo ; la provenance garde les deux schémas. Aucun rapprochement par recouvrement de rectangles dans cette slice (inutile pour retrouver des photos).
- **Deux visages portant le même nom** sur une photo : une photo, un nom.
- **Zone sans nom** : comptée dans la photo (« 1 visage sans nom »), jamais une personne.
- **Région d'un type autre que visage** (animal, code-barres, mise au point) : ignorée.
- **Géométrie invalide** (hors de 0 à 1, largeur nulle, valeur non numérique, unité MWG autre que « normalized ») : le **nom est conservé**, la zone est marquée invalide ; elle n'est ni dessinée ni utilisée. **Aucune géométrie n'est persistée** : seule la validité l'est.
- **Orientation EXIF** (valeurs 6 et 8) : sans effet sur les noms ; aucune géométrie n'est convertie ni conservée (la slice ne dessine rien).
- **Mêmes noms en mot-clé et en personne** : deux informations distinctes ; la photo apparaît dans les deux vues. Aucune déduplication, aucun lien.
- **Noms contenant `/`, `|` ou des majuscules** : un nom est une chaîne à plat, jamais une hiérarchie.
- **Sidecar illisible** : ses noms ne sont pas retenus ; ceux de l'image le sont ; sans autre source, la photo est « non lue », pas « sans personne ».
- **XMP embarqué corrompu** : ImageIO lit ce qu'il peut sans le dire (constat de la 003, F22) : cette slice ne promet pas de le détecter (limite déclarée).
- **GIF et WebP** : XMP embarqué non lu (décision de la 003) ; **les personnes de leurs sidecars sont lues**, et seulement elles.
- **HEIC et HEIF** : les noms des régions MWG ne sont **pas pris en charge** (ImageIO ne les rend pas, essai T002) ; Microsoft et `PersonInImage` sont lus. La photo porte alors l'avertissement « Lecture des noms de personnes potentiellement incomplète » ; les noms lus ailleurs (autres structures, sidecar) sont conservés ; la photo n'est **jamais** « aucune personne inscrite » ni « visages sans nom ». HEIF n'est testé que par une **fixture adaptée** (un HEIC dont la marque est `mif1`) : **non présenté comme vérifié**.
- **Photo qui disparaît** : ses personnes disparaissent avec elle (donnée recalculable) ; sa décision reste (slice 002).
- **Fichier modifié pendant la lecture** : relu à la passe suivante (règle de la 003).
- **Bibliothèque très peuplée** (plusieurs centaines de noms) : la section reste bornée (8 lignes) ; la liste complète se déplie ; **aucune recherche** dans cette slice.
- **Choix d'une personne pendant la lecture** : la vue est partielle, signalée « résultat partiel, lecture en cours » (comme le filtre de la 003).
- **Nom d'une très grande longueur ou de caractères de contrôle** : nettoyé comme un mot-clé ; au-delà de la limite, ignoré.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: L'application DOIT lire les **noms de personnes explicitement inscrits** dans les **formats pris en charge** : régions de visage du Metadata Working Group, régions de visage Microsoft Photo et « personne représentée » de l'IPTC Extension ; dans le XMP de l'image et dans celui du sidecar `.xmp` rattaché (règles de rattachement de la 003). **Formats d'image (confirmés le 2026-12-02 d'après l'essai T001 à T004, `research.md`, 3.3)** : JPEG, TIFF et PNG : MWG, Microsoft et IPTC `PersonInImage` ; HEIC et HEIF : Microsoft et `PersonInImage`, **noms MWG non pris en charge, signalé** (HEIF sous réserve, fixture adaptée seulement) ; GIF et WebP : **sidecars seuls**. Aucune reconnaissance faciale, aucune détection, aucun fichier écrit.
- **FR-002**: Un **mot-clé** NE DOIT JAMAIS devenir une personne, quels que soient son texte ou sa branche. Aucune branche « personnes » n'est désignée dans cette slice.
- **FR-003**: Un nom DOIT être nettoyé comme un mot-clé (caractères de contrôle, espaces, NFC) ; sa **forme de comparaison** est celle des mots-clés (NFC, minuscules, accents conservés) ; il n'est **jamais** découpé en hiérarchie. Un nom vide après nettoyage, ou de plus de 200 caractères, DOIT être ignoré. Une entrée = une forme de comparaison ; les variantes restent distinctes ; l'orthographe affichée est la plus fréquente (égalité : ordre alphabétique).
- **FR-004**: Seules les régions de **type visage** DOIVENT donner une personne. Une région d'un autre type est ignorée. Une région de visage **sans nom** est comptée comme visage sans nom, pas comme personne.
- **FR-005**: Chaque nom d'une photo DOIT garder sa **provenance** : conteneur (`image` ou `sidecar`), schéma (`mwg`, `mp`, `iptc`) et nature (`zone de visage` ou `nom seul`). Les sources sont **réunies** : aucune ne prime. Un même nom dans deux sources compte une fois.
- **FR-006**: La géométrie d'une zone DOIT être lue **seulement pour décider** si la zone est valide (`valid`, `invalid`, ou `none` pour un nom seul). **Aucune géométrie (x, y, largeur, hauteur, dimensions de référence) NE DOIT être persistée** ; elle n'est ni convertie, ni dessinée, ni utilisée pour retrouver une photo. Une géométrie invalide DOIT être marquée invalide sans retirer le nom.
- **FR-007**: L'état de lecture des personnes d'une photo DOIT être l'un de : **pas encore lue**, **avec personnes**, **aucune personne inscrite**, **non lue** (image illisible, GIF ou WebP sans nom de sidecar, sidecar illisible sans autre source). Ces états ne se confondent jamais ; seul « lue en entier, aucun nom, aucune limitation » dit « Aucune personne inscrite ». Quand la lecture est **potentiellement incomplète** (noms MWG d'un HEIC ou HEIF non pris en charge, ou zones de visage présentes mais non interprétées), l'état est « Aucune personne **lue** » avec l'avertissement « **Lecture des noms de personnes potentiellement incomplète** » ; les noms correctement lus ailleurs sont conservés ; la photo n'est **jamais** « aucune personne inscrite » ni « visages sans nom », comme « Aucun mot-clé lu » de la 003.
- **FR-008**: La barre latérale DOIT montrer, **sous** « Collections intelligentes » (ordre de la maquette), une section « PERSONNES » de la bibliothèque affichée : une ligne par forme de comparaison (avatar neutre, nom, nombre), triée par nombre de photos décroissant puis nom ; 8 lignes visibles, « Toutes les personnes (N) » déplie le reste sur place. Elle DOIT montrer un état vide (« Aucune personne inscrite dans les fichiers »), un état de lecture (« Lecture des fichiers… ») et, quand c'est le cas, deux lignes de limite distinctes (« N photos : personnes non lues. » ; « Lecture des noms de personnes potentiellement incomplète (N photos). »). Elle n'est **jamais absente en silence**.
- **FR-009**: Cliquer une personne DOIT afficher **exactement** les photos de la bibliothèque qui portent ce nom, dans l'ordre de la bibliothèque, avec les mêmes sélection, aperçu, pastilles, clavier et avance automatique. Une barre DOIT dire « Personne : Camille · 7 photos sur 29 », rappeler que ce sont des noms inscrits dans les fichiers, et proposer « Quitter ».
- **FR-010**: Le nombre d'une personne DOIT être le nombre de **photos** de la bibliothèque qui portent ce nom (chaque photo une fois), et être **le même ensemble** que la grille. Pendant une découverte ou une lecture, il est signalé **provisoire** (« … »).
- **FR-011**: La vue d'une personne DOIT être **exclusive** : elle remplace le filtre par mot-clé, la collection intelligente et la collection manuelle affichés, et inversement. Aucune combinaison de critères. « Quitter » rend toute la bibliothèque.
- **FR-012**: Quand une photo est sélectionnée, le panneau de droite DOIT montrer un bloc « Personnes » (noms triés casse ignorée, provenance, nature, visages sans nom, état) ; un nom DOIT pouvoir ouvrir la vue de cette personne.
- **FR-013**: Les personnes DOIVENT être **persistées dans le catalogue** et retrouvées au relancement sans relire les fichiers. Les photos DOIVENT être relues dans le **même passage** que les mots-clés, aux **mêmes conditions** (taille ou date de l'image ou du sidecar modifiées, jamais lue). **Une photo lue par la 003 mais jamais lue pour ses personnes est relue une fois.**
- **FR-014**: « Actualiser » (⌘R) DOIT relire les seuls fichiers changés ; les lignes et les nombres DOIVENT suivre. Une personne dont plus aucune photo ne porte le nom DOIT rester affichée (à 0) **tant que sa vue est ouverte**, avec un message ; elle ne se retire jamais en silence.
- **FR-015**: Changer de bibliothèque DOIT fermer la vue d'une personne. Les noms de deux bibliothèques ne se mêlent jamais.
- **FR-016**: Aucune lecture, relecture, actualisation, reconstruction ou affichage NE DOIT écrire dans un dossier de photos, un sidecar ou un fichier `.mediahub/`, ni dans `cull_decision`, `cull_collection`, `cull_member`, `src_asset` ni les tables de mots-clés. Une migration (`v6`) ajoute **deux** tables de la famille `src_` et rien d'autre.
- **FR-017**: La lecture d'une photo (mots-clés **et** personnes) DOIT être rangée dans **une seule transaction** : aucune photo n'est lue à moitié. Une lecture plus ancienne n'écrase jamais une plus récente (règle de la 003). La reconstruction de l'index efface aussi les personnes ; elle ne touche ni décisions ni collections.
- **FR-018**: La disposition et le clavier DOIVENT rester ceux de la 005 : taille minimale inchangée, trois colonnes, grille qui défile, le focus revient à la grille après toute action de la section ou du bloc, étiquettes VoiceOver sur les lignes et le bloc.
- **FR-019**: Les textes DOIVENT être honnêtes sur la portée : « noms inscrits dans les fichiers », « des personnes de même nom sont réunies », « GIF et WebP : seuls les sidecars sont lus ». L'application NE DOIT PAS parler de reconnaissance, d'identification ni de « même personne ».
- **FR-020**: Dans cette slice, les personnes NE SONT PAS modifiables : ni renommage, ni fusion, ni création, ni suppression, ni association à une collection. Elles sont **recalculées** à partir des fichiers.
- **FR-021**: Aucune extraction de visage, aucun portrait ni vignette dédiée : l'avatar est **le même** pour toutes les personnes.
- **FR-022**: Un dossier de démonstration DOIT pouvoir être préparé par **une** commande (`Scripts/demo-library.sh --people`), uniquement dans un dossier temporaire créé par le script, avec des photos et des sidecars **synthétiques**.

### Key Entities *(include if feature involves data)*

- **Nom de personne (lu)** : une valeur de nom lue dans un fichier, avec sa provenance (conteneur, schéma, nature), sa forme de comparaison et, si elle existe, sa zone. Ligne de `src_person`. **Recalculable** : elle ne contient aucun choix de l'utilisateur.
- **Lecture des personnes d'une photo** : l'état (lue, non lue et pourquoi), le nombre de visages sans nom et la date de lecture. Ligne de `src_person_read`.
- **Personne (affichée)** : une forme de comparaison de nom dans une bibliothèque, avec son orthographe affichée et son nombre de photos. **Pas une entité stockée** : elle est calculée, et **n'est pas une identité**.
- **Vue personne** : un état d'affichage de la grille, exclusif avec le filtre et les collections, non persisté.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur les fixtures de `research.md` (section 8), la section montre exactement les personnes attendues avec leurs nombres exacts (figés à T005 : Thomas 8, Camille 7, Sophie 5, Éloïse 2, Camille Durand 1, sur 29 photos) et **aucune de plus** : en particulier aucune pour un mot-clé, une région d'animal, une zone sans nom ou un nom vide.
- **SC-002**: Une photo compte **une fois** par personne, même avec deux structures, deux sources ou deux zones de même nom.
- **SC-003**: Le nombre de la ligne, celui de la barre et le nombre de photos de la grille sont **égaux** pour chaque personne des fixtures, après lecture, après actualisation et après relancement.
- **SC-004**: Chaque photo des fixtures a l'état de lecture attendu ; **aucune photo non lue ou à lecture potentiellement incomplète n'est jamais présentée comme « Aucune personne inscrite »**.
- **SC-005**: Les octets du dossier de photos (images, sidecars), de `cull_decision`, `cull_collection`, `cull_member` et des tables `src_` existantes sont **identiques** avant et après lecture, actualisation, reconstruction et relancement.
- **SC-006**: Après relancement, **0 fichier relu** pour des fichiers inchangés ; après actualisation, seuls les fichiers modifiés sont relus.
- **SC-007**: Depuis un catalogue de la slice 005, chaque photo est relue **une fois** ; la fois suivante, **0** ; décisions, collections et appartenances inchangées.
- **SC-008**: La vue d'une personne reste cohérente avec les autres : après toute séquence de choix (personne, mot-clé, collection intelligente, collection manuelle, bibliothèque), **un seul état de portée** est actif.
- **SC-009**: Taille minimale de fenêtre inchangée, trois colonnes, avec **41 personnes de noms très longs** et une photo portant 41 noms : aucun contenu coupé ni débordement.
- **SC-010**: La procédure manuelle de l'utilisateur tient en **moins de 10 gestes** sur un dossier préparé par **une** commande (`quickstart.md`).
- **SC-011**: Aucune capacité n'est présentée comme acquise sans essai : la liste des formats pris en charge de la documentation, de l'application et des tests est **la même**, et chaque entrée de cette liste a une fixture qui la lit.

## Assumptions

- **Les photos de l'utilisateur ne contiennent pas forcément ces données** : digiKam n'écrit noms et zones dans les fichiers que si « Face Tags » est activé (désactivé par défaut, d'après l'étude). La slice est livrée et validée **sur des fixtures synthétiques** ; la proportion de photos réelles concernées est inconnue et **n'est pas mesurée** ici.
- Les formats de zones lus sont ceux que **décrit l'étude** (`docs/01-etude-existant.md`, section 4) ; elle ne dit pas ce que contiennent de vrais fichiers de vrais outils. Les fixtures synthétiques prouvent **uniquement les cas testés** : que Culling lit ce qu'elles contiennent. La compatibilité avec les **fichiers réels de digiKam** (ou d'un autre outil) **n'est pas acquise**.
- Les espaces de noms XMP sont **vérifiés par niveaux** (normatif, confirmé par ExifTool ou Exiv2, observé) dans `research.md`, section 2 bis ; **la spécification MWG elle-même n'a pas pu être obtenue**, ses éléments sont donc confirmés par outils seulement.
- ImageIO lit les structures imbriquées d'un XMP embarqué pour JPEG, TIFF et PNG ; pour HEIC il perd le nom MWG (essai T002, fixtures synthétiques, un seul système). Le sidecar, lui, est un fichier XML déjà analysé par l'application : sa lecture ne dépend pas d'ImageIO.
- Les RAW ne sont pas découverts par l'application (`SupportedFormats`) : leur XMP embarqué n'est pas concerné.
- L'identité des photos reste le chemin (slices 001 à 005) : les personnes sont **recalculées** d'après les fichiers, elles ne portent aucune appartenance de l'utilisateur ; aucune refonte d'identité.
- Aucune désignation d'une branche de mots-clés comme branche de personnes (prévue par l'étude, étape 3) : renvoyée à une slice ultérieure si l'usage la demande.
- Le portrait de la maquette est **illustratif** ; l'avatar neutre suffit.

## Hors périmètre (cette slice)

Reconnaissance ou détection de visages, regroupement automatique, renommage, fusion ou création de personnes, désignation d'une branche de mots-clés, collection intelligente « personne » (règle sur une personne), recherche dans la liste des personnes, écriture de métadonnées, dessin des zones sur l'aperçu, portraits, conversion de repère d'orientation, instantané du catalogue digiKam, lecture du vrai catalogue digiKam, moteur Facet, lecture binaire de l'IPTC ou d'un XMP que ImageIO n'expose pas (voir `research.md`, section 3, pour le **repli prévu** si l'essai échoue).
