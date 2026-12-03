# Feature Specification: Indicateurs techniques des photos HEIC

**Feature Branch**: `014-heic-indicators`

**Created**: 2026-12-03

**Status**: Close le 2026-12-03. Validation manuelle de l'utilisateur le même jour : la lecture des indicateurs HEIC fonctionne après `./Scripts/run-app.sh`. Ce retour ne couvre pas toutes les variantes HEIC, le HDR, ni les profondeurs indéterminées. Réserves dans [verification.md](verification.md). La slice 015 n'est pas commencée.

**Input**: User description: "Étendre la lecture technique déjà livrée (slice 013) aux photos HEIC, en distinguant HEIC, HEIF et les variantes réellement vérifiées, et sans traiter une grande profondeur ou un HDR comme un JPEG sRGB."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Lire une photo HEIC ordinaire (Priority: P1)

La personne sélectionne une photo HEIC déjà visible dans la grille, demande « Lire les indicateurs », et voit les quatre lignes déjà connues : netteté, luminance moyenne, tons sombres, tons clairs. Les formules ne changent pas. Les détails, fermés par défaut, disent que l'image a été amenée au format d'analyse et que ce n'est pas un JPEG.

**Why this priority**: Sans cette lecture, une photo d'iPhone courante reste refusée alors que la grille la montre déjà.

**Independent Test**: Une photo HEIC synthétique, 8 bits, sans HDR, produit quatre lignes et un identifiant de conditions différent de celui d'un JPEG. Une décision Conserver posée avant reste identique.

**Acceptance Scenarios**:

1. **Given** une photo HEIC ordinaire sans lecture, **When** la personne demande la lecture, **Then** les quatre indicateurs s'affichent, sans mot de jugement et sans note sur 10.
2. **Given** la même photo déjà lue et le fichier inchangé, **When** elle la revoit, **Then** les nombres enregistrés restent, et rien n'est recalculé tout seul (cette slice ne déclenche rien à la sélection).
3. **Given** une décision déjà posée, **When** la lecture se termine, **Then** la décision et les appartenances sont inchangées.

---

### User Story 2 - Voir la limite des photos profondes ou HDR (Priority: P1)

Une photo à grande profondeur ou HDR n'est pas présentée comme équivalente à un JPEG sRGB. La personne voit une limite explicite, sans nombre.

**Why this priority**: Un chiffre calculé après une conversion non définie serait lu comme la même mesure que sur un JPEG.

**Independent Test**: Une photo classée profonde ou HDR par la règle de cette slice n'écrit aucun nombre et affiche la limite sans ouvrir les détails.

**Acceptance Scenarios**:

1. **Given** une photo dont la profondeur annoncée dépasse 8 bits, ou qui porte une carte de gain HDR, **When** la personne demande la lecture, **Then** aucun indicateur chiffré n'apparaît et le texte dit que la photo dépasse le format d'analyse.
2. **Given** cette limite, **When** la personne compare cette photo à un JPEG déjà lu, **Then** aucune comparaison chiffrée n'est proposée.

---

### User Story 3 - Distinguer ce qui a été vérifié (Priority: P2)

HEIC, HEIF et les variantes non vérifiées ne sont pas présentés comme une seule chose prouvée.

**Why this priority**: Un fichier synthétique ou un conteneur adapté ne prouve pas un fichier d'iPhone ou d'appareil.

**Independent Test**: Les textes et le rapport de fixtures séparent le HEIC synthétique, le HEIF réellement produit par l'encodeur, le conteneur seulement adapté, et les fichiers réels d'appareil (non utilisés par les tests).

**Acceptance Scenarios**:

1. **Given** un HEIC synthétique produit pour le test, **When** on lit le compte rendu, **Then** il est marqué temporaire et distinct d'un fichier d'iPhone ou d'appareil photo.
2. **Given** un HEIF qui n'est qu'un HEIC dont la marque de conteneur a été changée, **When** on décrit l'essai, **Then** il n'est pas présenté comme un HEIF vérifié.
3. **Given** une séquence d'images ou un type hors HEIC/HEIF, **When** la personne demande la lecture, **Then** le refus déjà connu s'affiche, sans nombre.

---

### Edge Cases

- Orientation 5 à 8 : les dimensions affichées sont celles de la photo redressée, et le redressement est indiqué dans les détails. Le calcul ne redresse pas une seconde fois.
- Fichier HEIC plus grand que le plafond déjà utilisé pour la vue agrandie : refus « trop grande », sans décodage des pixels.
- Fichier disparu, illisible, ou dont l'en-tête ne donne pas de dimensions : mêmes erreurs que la slice 013, sans nombre.
- HEIC ou HEIF dont `kCGImagePropertyDepth` est absente ou illisible : état indéterminé, visible sans les détails, aucun nombre. La clé absente n'est pas lue comme 8 bits. Aucun analyseur de conteneur ne supplée ImageIO. Une valeur supérieure à 8 reste la limite de profondeur, sans nombre.
- Fichier remplacé après une lecture : les nombres cessent d'être montrés comme actuels, comme aujourd'hui. Cette invalidation reste un test automatisé tant qu'elle n'a pas été faite à la main.
- Deux photos aux conditions différentes (HEIC converti et JPEG) : l'avertissement déjà livré « Conditions de calcul différentes » s'affiche. Pas de fusion des nombres.
- Couleur large amenée au format d'analyse : les nombres existent, les détails disent que ce n'est pas un JPEG sRGB, et ils ne se comparent pas à un JPEG.
- Cette slice ne calcule rien toute seule à la sélection. Le bouton explicite reste le seul déclencheur.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Une photo HEIC ordinaire (image fixe, profondeur annoncée de 8 bits, sans carte de gain HDR) DOIT pouvoir recevoir les quatre indicateurs déjà livrés, par le bouton explicite.
- **FR-002**: Les formules (netteté, luminance moyenne, deux proportions de tons, seuils 29 et 225) DOIVENT rester celles de la slice 013. Aucune note sur 10, aucun mot de jugement.
- **FR-003**: Les conditions de calcul d'une photo HEIC ou HEIF DOIVENT porter un identifiant de paramètres nouveau. Les nombres ne DOIVENT PAS être présentés comme comparables à ceux d'un JPEG ou d'un PNG.
- **FR-004**: Une photo à profondeur annoncée supérieure à 8 bits, ou portant une carte de gain HDR, DOIT montrer une limite visible et n'écrire aucun nombre. Aucune conversion silencieuse vers un JPEG sRGB.
- **FR-005**: Une séquence, un type qui n'est pas une image fixe HEIC ou HEIF, et les formats déjà refusés DOIVENT rester sans nombre.
- **FR-006**: L'orientation et les dimensions DOIVENT suivre l'en-tête déjà lu pour les autres photos : dimensions stockées, dimensions après orientation, taille réellement analysée.
- **FR-007**: Le profil de couleur source DOIT être ramené au format d'analyse déjà utilisé (sRGB 8 bits, fond blanc) pour les seules photos admises par FR-001. Les détails DOIVENT dire que ce n'est pas un JPEG sRGB.
- **FR-008**: Les décisions, appartenances, mots-clés et personnes NE DOIVENT PAS être modifiés.
- **FR-009**: Les essais automatisés DOIVENT utiliser des fichiers temporaires. Un fichier réel d'iPhone ou d'appareil photo n'est pas une preuve de cette slice. Un conteneur seulement adapté n'est pas un HEIF vérifié.
- **FR-010**: Si l'encodeur du système ne peut pas fabriquer la fixture, le test correspondant est ignoré par conception et le compte rendu le dit. Aucun téléchargement pour compenser.

### Key Entities

- **Lecture technique** : la même ligne qu'aujourd'hui, une par photo, remplaçable, sans historique. L'identifiant de formule ne change pas. L'identifiant de paramètres change pour HEIC et HEIF admis.
- **Limite de profondeur ou HDR** : pas une lecture chiffrée. Un état visible, sans nombre, distinct de « format non pris en charge » et de « fichier illisible ».
- **Fixture** : fichier temporaire créé pour un test. Trois statuts : HEIC synthétique, HEIF produit par l'encodeur, conteneur adapté. Aucun de ces statuts n'est un fichier d'appareil.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur une photo HEIC ordinaire de test, la personne obtient les quatre lignes en une demande explicite, et la décision posée avant est encore là après.
- **SC-002**: Une photo profonde ou HDR de test n'affiche aucun des quatre nombres.
- **SC-003**: Comparer un HEIC lu et un JPEG lu montre l'avertissement de conditions différentes, pas une mise en regard des chiffres.
- **SC-004**: Le compte rendu des fixtures nomme ce qui a été produit par l'encodeur et ce qui ne l'a pas été. Aucun fichier personnel n'est ouvert.

## Assumptions

- La grille affiche déjà les extensions `heic` et `heif`. Cette slice ne change pas la découverte.
- Le bouton, le plafond d'une à douze photos, l'annulation et l'invalidation par taille ou date restent ceux de la slice 013.
- Le calcul automatique à la sélection est la slice 015, hors de celle-ci.
- RAW, TIFF, GIF, WebP et AVIF restent hors lecture technique.
- La couleur à l'écran, VoiceOver et une photothèque réelle restent non vérifiés.
- Défaut retenu pour la profondeur et le HDR : limite visible, pas de conversion chiffrée. Une conversion explicite et nommée serait une slice ultérieure, avec son propre identifiant de paramètres.
