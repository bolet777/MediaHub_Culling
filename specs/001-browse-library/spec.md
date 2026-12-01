# Feature Specification: Parcourir une bibliothèque

**Feature Branch**: `001-browse-library`

**Created**: 2026-12-01

**Status**: Livrée et clôturée le 2026-12-01, avec des limites non vérifiées (performances, volumes externes, vraies photos HEIC et WebP, EXIF et orientation) : voir [verification.md](verification.md)

**Input**: User description: "En tant qu'utilisateur, je peux choisir un dossier comme bibliothèque, parcourir ses photos dans une grille native et retrouver cette bibliothèque lorsque je relance l'application."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Choisir un dossier et voir les photos (Priority: P1)

L'utilisateur ajoute lui-même un dossier. La fenêtre, avec une barre latérale
et une grille, montre les photos de ce dossier au fur et à mesure qu'elles
sont trouvées. La fenêtre reste utilisable pendant cette découverte.

**Why this priority**: Sans ce geste, il n'y a rien à trier ni à retrouver.
C'est le premier usage essayable.

**Independent Test**: Créer un dossier temporaire d'environ 30 photos prises
en charge, réparties dans au moins deux sous-dossiers. L'ajouter. Constater
que des vignettes apparaissent avant la fin du parcours, puis que toutes les
photos prises en charge sont atteignables dans la grille.

**Acceptance Scenarios**:

1. **Given** une application sans bibliothèque, **When** l'utilisateur choisit un dossier qui contient des photos prises en charge, **Then** ce dossier apparaît dans la section Bibliothèques de la barre latérale et ses photos s'affichent dans la grille.
2. **Given** un dossier qui contient des photos dans des sous-dossiers, **When** l'utilisateur l'ajoute, **Then** les photos des sous-dossiers apparaissent aussi, sans que les dossiers soient réorganisés.
3. **Given** une découverte en cours, **When** l'utilisateur regarde la fenêtre, **Then** le nombre de photos déjà trouvées est visible, de nouvelles vignettes s'ajoutent, et la fenêtre accepte encore ses actions.
4. **Given** le panneau de choix de dossier, **When** l'utilisateur annule, **Then** aucune bibliothèque n'est ajoutée et les bibliothèques déjà présentes restent inchangées.
5. **Given** une bibliothèque déjà ajoutée, **When** l'utilisateur choisit de nouveau le même dossier, **Then** la barre latérale ne montre qu'une seule entrée pour ce dossier.

---

### User Story 2 - Sélectionner une photo et voir un aperçu (Priority: P2)

L'utilisateur sélectionne une photo de la grille et la reconnaît dans un
aperçu plus grand, accompagné de son nom de fichier.

**Why this priority**: La grille sert à parcourir. L'aperçu confirme quelle
photo est sélectionnée. Les décisions de tri viendront ensuite.

**Independent Test**: Dans une bibliothèque déjà affichée, sélectionner
vingt photos l'une après l'autre. Chaque sélection met à jour l'aperçu et le
nom de fichier, sans quitter la fenêtre.

**Acceptance Scenarios**:

1. **Given** une grille qui contient des photos, **When** l'utilisateur en sélectionne une, **Then** l'aperçu montre cette photo et son nom de fichier.
2. **Given** une photo déjà sélectionnée, **When** l'utilisateur en sélectionne une autre, **Then** l'aperçu et le nom suivent la nouvelle sélection.
3. **Given** l'aperçu, **When** l'utilisateur le regarde, **Then** il ne présente ni étoiles, ni décision, ni mot-clé, ni personne, ni résultat d'analyse.

---

### User Story 3 - Retrouver la bibliothèque au relancement (Priority: P3)

L'utilisateur quitte l'application et la rouvre. Les bibliothèques qu'il a
ajoutées sont encore là, avec les photos déjà découvertes, sans qu'il ait à
redésigner le dossier tant que l'accès accordé reste valable.

**Why this priority**: Une bibliothèque que l'on doit retrouver à la main à
chaque lancement n'est pas encore une bibliothèque de travail.

**Independent Test**: Ajouter un dossier temporaire, attendre la fin de la
découverte, quitter, relancer. Le même dossier est présenté et les photos
déjà découvertes sont listées.

**Acceptance Scenarios**:

1. **Given** au moins une bibliothèque ajoutée, **When** l'utilisateur quitte puis relance l'application, **Then** chaque bibliothèque réapparaît dans la barre latérale.
2. **Given** un dossier encore accessible, **When** l'application se relance, **Then** elle n'exige pas un nouveau choix de dossier pour cette bibliothèque.
3. **Given** des photos déjà découvertes et un dossier encore accessible, **When** l'application se relance, **Then** ces photos sont de nouveau listées, et les photos ajoutées dans le dossier entre-temps sont découvertes.
4. **Given** la mémoire de l'application, **When** on inspecte le dossier de photos après un relancement, **Then** cette mémoire n'y a pas été écrite.

---

### User Story 4 - Comprendre un dossier absent ou inaccessible (Priority: P4)

Le disque est débranché, le dossier a disparu, ou l'accès est refusé.
L'application s'ouvre quand même, conserve la bibliothèque et explique la
situation. Elle ne présente pas cette bibliothèque comme un dossier vide.

**Why this priority**: Les photos sont souvent sur un disque externe. Un échec
silencieux ferait croire que la bibliothèque ne contient plus rien.

**Independent Test**: Ajouter un dossier temporaire, quitter, déplacer ce
dossier, relancer. L'application s'ouvre, la bibliothèque reste listée, et un
message indique qu'elle est absente. Remettre le dossier à sa place, relancer,
et constater que les photos réapparaissent.

**Acceptance Scenarios**:

1. **Given** une bibliothèque déjà découverte, **When** son dossier est absent au relancement, **Then** la bibliothèque reste listée, les photos déjà connues restent visibles comme indisponibles, et un message dit que le dossier est absent.
2. **Given** une bibliothèque dont l'accès est refusé, **When** l'utilisateur ouvre l'application, **Then** la bibliothèque reste listée et un message dit que le dossier est inaccessible. Elle n'est pas affichée comme vide.
3. **Given** une bibliothèque absente ou inaccessible, **When** l'utilisateur sélectionne une de ses photos, **Then** l'aperçu explique qu'elle est indisponible et l'application ne plante pas.
4. **Given** une bibliothèque qui redevient lisible, **When** l'utilisateur relance l'application, **Then** les photos lisibles redeviennent parcourables.

---

### Edge Cases

- Dossier vide, ou dossier qui ne contient que des fichiers non pris en charge : la bibliothèque est conservée et la grille explique qu'aucune photo prise en charge n'a été trouvée.
- Fichier pris en charge mais illisible, au milieu de photos valides : ce fichier est distingué dans la grille, les autres photos s'affichent, la découverte continue.
- Fichier RAW, sidecar ou fichier annexe : il n'apparaît pas comme une photo de cette livraison.
- Dossier accessible et fichier déjà connu qui n'est plus dedans : la photo quitte la liste. Cette slice ne conserve encore aucune décision qui justifierait de la garder.
- Dossier absent ou inaccessible : les photos déjà connues restent, marquées indisponibles. Elles ne sont pas effacées de la mémoire de l'application.
- Ajout du même dossier une seconde fois : une seule bibliothèque.
- Annulation du choix de dossier : aucun changement.
- Sous-dossiers nombreux : la découverte continue et la fenêtre reste utilisable.
- L'utilisateur quitte pendant la découverte : le travail s'arrête, et le relancement retrouve ce qui a déjà été retenu.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: L'utilisateur DOIT pouvoir ajouter un dossier par un choix explicite. L'application NE DOIT PAS parcourir les disques ni les bibliothèques connues d'une autre application de sa propre initiative.
- **FR-002**: La fenêtre DOIT présenter une barre latérale, une grille et une zone d'aperçu, dans l'esprit de `Maquette/maquette2.png` (référence visuelle validée) et des ajustements de `docs/02-architecture.md`, section 5. La section Bibliothèques DOIT montrer chaque dossier ajouté. Les sections des slices suivantes NE DOIVENT PAS apparaître comme des commandes utilisables.
- **FR-003**: L'application DOIT découvrir les photos prises en charge dans le dossier choisi et ses sous-dossiers, et DOIT les montrer dans une grille de vignettes au fur et à mesure. Le nombre déjà trouvé DOIT être visible. La fenêtre DOIT rester utilisable pendant la découverte.
- **FR-004**: Cette livraison DOIT prendre en charge JPEG, HEIC, PNG, TIFF, GIF et WebP. Un fichier RAW ou tout autre fichier NE DOIT PAS être présenté comme une photo.
- **FR-005**: L'utilisateur DOIT pouvoir sélectionner une photo et voir un aperçu reconnaissable de cette photo avec son nom de fichier. L'aperçu NE DOIT PAS afficher de décision, d'étoiles, de mot-clé, de personne ni de résultat d'analyse.
- **FR-006**: L'application DOIT retenir chaque bibliothèque ajoutée et l'accès que l'utilisateur a accordé. Au relancement, elle DOIT les présenter de nouveau sans nouveau choix, tant que cet accès reste valable.
- **FR-007**: Si un dossier est absent ou si l'accès est refusé, l'application DOIT rester utilisable, DOIT conserver la bibliothèque et les photos déjà découvertes, et DOIT expliquer l'état. Elle NE DOIT PAS présenter cette bibliothèque comme un dossier vide.
- **FR-008**: Un fichier pris en charge mais illisible DOIT être distingué dans la grille et NE DOIT PAS interrompre la découverte des autres photos.
- **FR-009**: L'application NE DOIT PAS créer, modifier, supprimer, déplacer ni renommer quoi que ce soit dans le dossier choisi, y compris les sidecars et les fichiers annexes.
- **FR-010**: La découverte et la préparation des vignettes NE DOIVENT PAS bloquer la fenêtre. Ce travail DOIT s'arrêter si l'utilisateur quitte la bibliothèque en cours de parcours ou ferme l'application.
- **FR-011**: Les tests automatisés DOIVENT fabriquer leur propre dossier temporaire. Ils NE DOIVENT PAS ouvrir les bibliothèques, images, sidecars ou catalogues réels de l'utilisateur.
- **FR-012**: Lorsque le dossier est lisible, une photo déjà connue qui n'y est plus DOIT quitter la liste. Lorsque le dossier est absent ou inaccessible, cette photo DOIT rester listée comme indisponible.

### Key Entities *(include if feature involves data)*

- **Bibliothèque** : un dossier explicitement ajouté. Elle a un nom affiché, l'emplacement connu en dernier, l'accès accordé par l'utilisateur, et un état : en ligne, absente ou inaccessible. Deux ajouts du même dossier désignent une seule bibliothèque.
- **Photo** : un fichier pris en charge découvert sous une bibliothèque. Elle a un emplacement relatif à ce dossier, un nom de fichier, et un état : présente, illisible ou indisponible. Une photo indisponible reste rattachée à sa bibliothèque tant que le dossier ne peut pas être relu.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur un dossier temporaire de 30 photos prises en charge, réparties dans au moins deux sous-dossiers, les premières vignettes et le compteur apparaissent avant la fin de la découverte, et les 30 photos sont atteignables dans la grille en moins de 30 secondes.
- **SC-002**: Vingt changements de sélection successifs mettent chacun à jour l'aperçu et le nom de fichier, sans quitter la fenêtre et sans échec visible.
- **SC-003**: Après une fermeture complète et un relancement, chaque bibliothèque ajoutée est de nouveau présentée sans nouveau choix de dossier, et les photos déjà découvertes sont listées.
- **SC-004**: Si le dossier a été déplacé avant le relancement, l'application s'ouvre, la bibliothèque reste listée, un message indique qu'elle est absente, et les photos déjà connues restent marquées indisponibles. L'application ne se ferme pas d'elle-même.
- **SC-005**: Après l'essai, chaque fichier du dossier temporaire a le même nom, la même taille et la même date de modification qu'avant. Aucun fichier ni dossier nouveau n'y est apparu.
- **SC-006**: Un fichier illisible placé parmi des photos valides est distingué, et toutes les photos valides restent atteignables.
- **SC-007**: L'essai de cette slice tient dans un dossier temporaire d'une trentaine de fichiers, supprimé à la fin. Il est distinct des paliers à grande échelle décrits dans `docs/03-plan.md`, section 3, qui ne sont pas des critères de cette livraison.

## Assumptions

- Une seule personne utilise l'application sur son Mac. Il n'y a pas de compte ni de partage.
- Le choix du dossier passe par le panneau du système. L'application n'invente pas un emplacement.
- Le nom affiché d'une bibliothèque est le nom du dossier choisi.
- JPEG inclut les extensions usuelles `.jpg` et `.jpeg`. HEIC inclut HEIF. TIFF inclut `.tif` et `.tiff`.
- Les fichiers RAW, les sidecars et les autres fichiers annexes peuvent être présents. Ils sont ignorés comme photos, pas signalés un par un.
- La sélection en cours n'est pas conservée d'un lancement à l'autre.
- L'arborescence par années et par mois, prévue dans `docs/02-architecture.md`, section 5, n'est pas exigée ici. La barre latérale montre les bibliothèques ajoutées.
- Reconnaître un dossier MediaHub à son `library.json` fait partie de l'étude (`docs/03-plan.md`, section 1) mais pas de cette slice. Le report est volontaire : la connexion à MediaHub est hors périmètre. L'architecture n'est pas retirée.
- Aucune branche Git n'est créée pour cette slice. `001-browse-library` est le répertoire de spécification.
- Des tests automatisés sont demandés pour la découverte, la mémoire des bibliothèques, les fichiers illisibles et l'absence d'écriture. L'essai décrit dans le guide de validation reste nécessaire pour juger la fenêtre.
- Hors périmètre : tri conserver, rejeter ou à revoir ; étoiles ; collections ; mots-clés ; recherche ; personnes ; analyse ; connexion à MediaHub, à Timeline ou à digiKam ; comparaison ; distribution ; synchronisation.
- Slices suivantes, sans spécification dans ce document. L'ordre peut changer :
  1. décisions conserver, rejeter ou à revoir, et leur persistance ;
  2. lecture des mots-clés et recherche « Architecture » ;
  3. collections manuelles et intelligentes ;
  4. personnes issues des métadonnées disponibles ;
  5. intégrations MediaHub utiles et premier parcours d'analyse Facet.
