# Feature Specification: Indicateurs techniques des HEIC 10 bits et HDR

**Feature Branch**: `016-heic-hdr-indicators`

**Created**: 2026-12-03

**Status**: Close le 2026-12-03. Validation manuelle de l'utilisateur le même jour : les trois contrôles passent, et les HEIC auparavant refusés affichent les indicateurs. Ce retour est distinct des tests. Il ne donne pas un nombre de fichiers ni de variantes. Les résultats décrivent un rendu SDR d'analyse. Ils ne prouvent pas si une carte de gain a participé. Les bitmaps inéligibles et les conteneurs à plusieurs images restent refusés. La voie est limitée à macOS 26.7.3. Avant diffusion ou mise à niveau du système, une politique d'extension de cette version exacte reste à écrire. Ce chantier n'est pas commencé. Réserves dans [verification.md](verification.md). Commit local, aucun push.

**Input**: User description: "Obtenir les indicateurs sur davantage de mes HEIC, grâce à une conversion d'analyse explicitement définie, sans modifier les originaux ni présenter des conditions différentes comme équivalentes."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Lire une profondeur supérieure à 8 bits (Priority: P1)

Une photo HEIC dont la profondeur annoncée dépasse 8 bits peut recevoir les quatre indicateurs déjà connus, si une conversion d'analyse nommée a abouti. Cette profondeur n'est pas présentée comme du HDR. L'original n'est pas modifié.

**Why this priority**: C'est le trou le plus simple entre les HEIC déjà lus et ceux que la lecture actuelle refuse seulement parce qu'ils dépassent 8 bits.

**Independent Test**: Une image fixe synthétique dont la profondeur annoncée dépasse 8 bits, sans signal HDR, donne soit les quatre lignes sous une condition nouvelle, soit un message qui nomme cette profondeur et aucun nombre. Un JPEG voisin garde ses lignes actuelles.

**Acceptance Scenarios**:

1. **Given** une image fixe dont la profondeur annoncée dépasse 8 bits et dont aucun signal HDR n'est établi, **When** la conversion d'analyse retenue aboutit, **Then** les quatre indicateurs s'affichent et le détail dit que la profondeur, à elle seule, n'est pas du HDR.
2. **Given** la même image, **When** la conversion n'aboutit pas, **Then** aucun nombre n'est calculé et le message nomme la profondeur annoncée.
3. **Given** cette lecture, **When** on compare le fichier avant et après, **Then** ses octets n'ont pas changé.

---

### User Story 2 - Séparer l'image HDR et la carte de gain (Priority: P1)

Une carte de gain, une profondeur et un conteneur à plusieurs images sont des faits distincts. La présence d'une carte ne suffit pas à interdire les indicateurs. Les nombres, lorsqu'ils existent, décrivent l'image d'analyse SDR sRGB en 8 bits. Ils ne certifient pas que le décodeur a ignoré la carte, ni qu'il l'a utilisée.

**Why this priority**: Confondre la carte, la profondeur et le nombre d'images rend le message faux, et présenter les nombres comme une scène HDR les rend trompeurs.

**Independent Test**: Trois fiches séparées : carte de gain présente, profondeur supérieure à 8 bits, conteneur à plusieurs images. Chaque fiche a son propre libellé. Aucune n'emprunte le libellé d'une autre.

**Acceptance Scenarios**:

1. **Given** une carte de gain présente, **When** le rendu d'analyse SDR sRGB en 8 bits aboutit, **Then** les nombres s'affichent, le détail dit qu'une carte est présente et qu'ils décrivent cette image d'analyse, et il ne dit pas que la carte a été ignorée.
2. **Given** une image en plage HDR sans carte de gain lisible, **When** aucune conversion n'est retenue pour elle, **Then** aucun nombre n'est calculé et le message parle de plage HDR, pas de profondeur.
3. **Given** une profondeur supérieure à 8 bits sans carte de gain et sans plage HDR, **When** on lit le message ou le détail, **Then** la photo n'est pas appelée HDR pour cette seule raison.

---

### User Story 3 - Dire ce qui manque, sans juger la photo (Priority: P1)

Quand la profondeur, le type ou la carte de gain manque ou ne peut pas être lu, la personne voit la raison précise. Le message ne laisse pas croire que la photo est mauvaise, floue ou mal exposée.

**Why this priority**: Le message actuel réunit ces cas dans une formule qui semble qualifier la photo. L'information absente et l'information HDR ne sont pas la même chose.

**Independent Test**: Chaque cause a une phrase distincte. Aucune de ces phrases ne contient un verdict de tri.

**Acceptance Scenarios**:

1. **Given** une profondeur non indiquée, **When** la lecture est demandée, **Then** le message dit que la profondeur n'est pas indiquée et qu'aucun nombre n'est calculé.
2. **Given** une carte de gain illisible, **When** la lecture est demandée, **Then** le message dit qu'elle n'a pas pu être lue et que cela ne prouve pas son absence.
3. **Given** un type d'image indéterminé, **When** la lecture est demandée, **Then** le message dit que le type n'a pas pu être déterminé.
4. **Given** l'un de ces messages, **When** on le lit, **Then** il ne qualifie pas la photo de ratée, floue ou mal exposée.

---

### User Story 4 - Ne pas mélanger les conditions déjà livrées (Priority: P2)

Les JPEG, les PNG et les HEIC 8 bits déjà admis gardent leurs indicateurs et leurs conditions. Deux lectures obtenues sous des conditions différentes restent signalées comme non comparables. Une ancienne limite enregistrée ne repart pas toute seule en boucle.

**Why this priority**: Élargir la lecture ne doit pas déplacer les résultats déjà validés, ni présenter un HEIC converti comme équivalent à un JPEG.

**Independent Test**: Un JPEG, un PNG et un HEIC 8 bits déjà admis sont relus après l'ajout de la conversion. Leurs conditions restent les leurs. Une paire mixte affiche l'avertissement déjà connu.

**Acceptance Scenarios**:

1. **Given** un JPEG ou un PNG déjà lu, **When** la nouvelle conversion existe, **Then** ses quatre lignes et sa condition restent celles d'avant.
2. **Given** un HEIC 8 bits déjà admis, sans carte de gain rapportée, **When** on le relit, **Then** il reste sur sa condition actuelle, pas sur la condition nouvelle.
3. **Given** deux photos dont les conditions diffèrent, **When** on les compare, **Then** l'avertissement de conditions différentes s'affiche.
4. **Given** une limite déjà enregistrée pour un fichier inchangé, **When** la photo reste principale, **Then** aucun nouvel essai automatique ne part. Le bouton explicite peut encore relire.

### Edge Cases

- Profondeur supérieure à 8 bits et carte de gain absente des faits rapportés : la profondeur est dite, l'absence de HDR n'est pas affirmée pour un fichier d'appareil.
- Profondeur supérieure à 8 bits et carte de gain présente : les deux faits sont dits. Si le rendu n'aboutit pas, le refus nomme l'image obtenue, et la carte n'en est pas la seule phrase.
- Carte de gain présente et profondeur de 8 bits : la carte est dite. Elle n'interdit pas le rendu à elle seule.
- Plage HDR sans carte de gain : le message parle de la plage, pas de la profondeur.
- Profondeur, type ou carte de gain absent ou illisible : aucun nombre, phrase dédiée, pas de valeur inventée.
- Plusieurs images dans le fichier : aucun nombre. Le message parle du conteneur, pas d'un format inconnu et pas d'une séquence, sauf si un fait de groupe établit la séquence.
- Orientation qui échange les côtés : un seul redressement, comme aujourd'hui.
- Fichier devenu trop grand pour le plafond déjà utilisé : aucun nombre.
- Fichier changé après la lecture : les anciens nombres ne sont plus présentés comme actuels.
- HEIC d'appareil, HEIF d'encodeur, conteneur adapté : seuls les cas réellement vérifiés peuvent être appelés ainsi. Un essai synthétique ne prouve pas les autres.
- La conversion retenue ne produit pas l'image d'analyse attendue : aucun nombre, plutôt qu'un calcul sur une image dont la plage n'est pas celle des formules.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Une profondeur annoncée supérieure à 8 bits DOIT être distinguée d'une image HDR et d'une carte de gain.
- **FR-002**: Les indicateurs NE DOIVENT être calculés pour ces photos que par une conversion d'analyse nommée, qui ne modifie pas l'original.
- **FR-003**: La présence d'une carte de gain NE DOIT PAS, à elle seule, interdire le calcul. Le rendu retenu produit une image d'analyse SDR sRGB en 8 bits, ou il échoue sans nombre. Le détail NE DOIT PAS affirmer que la carte a été utilisée, ni qu'elle ne l'a pas été, tant que cette utilisation n'est pas observée. Les nombres décrivent l'image d'analyse, pas une scène HDR.
- **FR-004**: Les formules déjà livrées DOIVENT rester celles des quatre indicateurs. Elles s'appliquent à l'image d'analyse déjà définie, en 8 bits. Si la conversion ne fournit pas cette image, aucun nombre n'est calculé.
- **FR-005**: Les parts de tons sombres et clairs DOIVENT être présentées comme celles de cette image d'analyse, pas comme celles d'une scène HDR.
- **FR-006**: Une lecture obtenue par la conversion nouvelle DOIT porter une condition distincte des conditions JPEG, PNG et HEIC 8 bits déjà admises. Des conditions différentes DOIVENT garder l'avertissement déjà livré.
- **FR-007**: Un JPEG, un PNG ou un HEIC 8 bits déjà admis NE DOIT PAS changer de condition ni de formule à cause de cette slice.
- **FR-008**: Une information absente ou illisible DOIT produire un message qui nomme cette information. Elle NE DOIT PAS être remplacée par une valeur par défaut, ni présentée comme un défaut de la photo.
- **FR-009**: Les messages de limite DOIVENT remplacer la formule qui présente la photo comme dépassant « le 8 bits sRGB », lorsque cette formule confond profondeur, HDR et information manquante.
- **FR-010**: Une limite déjà enregistrée pour un fichier inchangé NE DOIT PAS être relancée automatiquement. Une demande explicite DOIT pouvoir relire.
- **FR-011**: Plusieurs images dans un conteneur NE DOIVENT PAS être appelées une séquence sans un fait qui l'établit. Cette livraison ne calcule pas leurs indicateurs. Une séquence établie NE DOIT PAS être résumée par sa première image.
- **FR-012**: Les décisions, les collections, les mots-clés et les personnes NE DOIVENT PAS être modifiés.
- **FR-013**: Un essai synthétique NE DOIT PAS être présenté comme la preuve qu'un HEIC ou un HEIF d'appareil fonctionne. Cette preuve reste une validation ultérieure, sur des copies que la personne choisit explicitement.
- **FR-014**: Le rendu r2 est ouvert seulement pour une image HEIC ou HEIF fixe dont l'en-tête et le bitmap obtenu remplissent les conditions, et seulement sur une version de système déjà essayée. Une autre version refuse, sans annoncer une compatibilité. Les autres fichiers du dossier observé ne sont pas validés par une seule copie.

### Key Entities

- **Fait de profondeur** : absente, illisible, ou un nombre de bits. Un nombre supérieur à 8 n'est pas un fait HDR.
- **Fait de carte de gain** : présente, non rapportée, ou indéterminée. « Non rapportée » ne prouve pas l'absence sur un fichier d'appareil.
- **Fait de plage** : standard, HDR, ou indéterminé. Le HDR vient d'une carte de gain ou d'une plage HDR reconnue, pas de la profondeur seule.
- **Conversion d'analyse** : procédé nommé qui produit l'image d'analyse en 8 bits, ou échoue sans nombre. Elle n'est pas une décision de tri.
- **Condition de calcul** : identité de la conversion et de la formule. Deux conditions différentes ne sont pas équivalentes.
- **Message de limite** : une cause précise, sans verdict sur la photo.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur une image fixe de test dont la profondeur dépasse 8 bits et dont le HDR n'est pas établi, la personne voit soit les quatre indicateurs, soit un seul message qui cite cette profondeur, jamais les deux à la fois.
- **SC-002**: Sur une image avec carte de gain dont le rendu aboutit, le texte contient « carte de gain », dit que les nombres décrivent l'image d'analyse SDR sRGB en 8 bits, et ne contient pas « non appliquée ». Si le rendu échoue, le message ne se limite pas à la carte lorsque la cause est la profondeur ou le nombre d'images.
- **SC-003**: Les quatre causes « profondeur absente », « profondeur illisible », « carte de gain illisible » et « type indéterminé » ont quatre messages différents. Aucun ne contient « ratée », « floue » ou « mal exposée ».
- **SC-004**: Un JPEG, un PNG et un HEIC 8 bits déjà admis conservent chacun leur condition d'avant cette slice.
- **SC-005**: Deux lectures de conditions différentes affichent l'avertissement déjà connu. Deux lectures de la même condition nouvelle ne l'affichent pas pour cette seule raison.
- **SC-006**: Après une lecture, les octets du fichier testé sont identiques.
- **SC-007**: Une limite enregistrée et un fichier inchangé ne produisent aucun second calcul automatique. Une demande explicite reste possible.
- **SC-008**: Le compte rendu d'un essai synthétique ne contient pas la mention « HEIC d'appareil vérifié » ni « HEIF d'appareil vérifié ».

## Assumptions

- La conversion retenue prépare l'image d'analyse SDR sRGB en 8 bits déjà utilisée par les formules actuelles. Elle ne change pas ces formules. Elle ne modifie pas l'original. Elle n'affirme pas l'absence d'usage interne d'une carte de gain.
- Les seuils de tons sombres et clairs restent ceux déjà livrés, parce qu'ils décrivent cette image en 8 bits. Ils ne sont pas réinterprétés sur une plage HDR.
- Un HEIC 8 bits déjà admis, sans carte de gain rapportée, reste sur sa condition actuelle.
- Une ancienne limite enregistrée pour le même fichier n'est remplacée que par une relecture explicite, ou lorsque le fichier a changé. L'automatisme déjà livré ne boucle pas.
- L'expérimentation bornée vient avant tout changement d'écran et avant toute migration. Les fixtures synthétiques n'autorisent pas, à elles seules, à traiter les HEIC d'appareil comme vérifiés.
- La validation sur des copies d'appareil vient ensuite, dans un dossier séparé que la personne désigne. Elle n'est pas lancée avec ces documents.
- Le seul lancement habituel de l'application reste `./Scripts/run-app.sh`, le jour où une version à essayer existera. Ces documents n'en produisent pas.
- Aucune note de qualité globale et aucune décision automatique ne sont ajoutées.
