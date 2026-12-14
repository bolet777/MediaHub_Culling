# Feature Specification: traduction anglaise du catalogue

**Feature Branch**: `054-traduction-anglaise` (proposée, indépendante du nom de branche git)

**Created**: 2026-12-13

**Status**: Draft

**Input**: User description: "Slice 054 — traduction anglaise (en-US) du catalogue et livraison de l'anglais. Remplacer les valeurs d'essai par une vraie traduction américaine, livrer l'anglais à côté du français inchangé, glossaire figé."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Un Mac en anglais affiche l'application en anglais (Priority: P1)

Une personne dont le Mac est en anglais (États-Unis ou une autre variante de l'anglais) ouvre Culling et lit toute l'interface en anglais américain : boutons, filtres, inspecteur, messages, pluriels et nombres. Le français qu'elle n'a pas choisi n'apparaît pas, et aucun texte d'essai ne reste visible.

**Why this priority**: sans cette livraison, un Mac en anglais reste en français. C'est le résultat que la personne voit.

**Independent Test**: lancer l'application avec la langue anglaise du système et parcourir chaque écran. Les libellés sont en anglais, les comptes « 0 / 1 / 2 photos » sont justes, et aucun préfixe d'essai n'apparaît.

**Acceptance Scenarios**:

1. **Given** un Mac qui préfère l'anglais des États-Unis, **When** la personne ouvre l'application, **Then** l'interface est en anglais américain.
2. **Given** un Mac qui préfère l'anglais britannique, **When** la personne ouvre l'application, **Then** l'interface est le même anglais livré (américain).
3. **Given** l'anglais livré, **When** la personne lit Conserver, À revoir, Rejeter et l'état sans décision, **Then** elle lit Keep, To review, Reject et Undecided, avec les raccourcis P, R, X et U inchangés.
4. **Given** zéro, une, deux, cinq ou mille photos, **When** un compte s'affiche, **Then** le singulier et le pluriel anglais sont justes, et mille s'écrit avec une virgule de milliers.

---

### User Story 2 - Un Mac en français ne change pas (Priority: P1)

Une personne dont le Mac est en français, y compris le français du Canada, retrouve exactement les mêmes phrases qu'avant cette slice. Aucun libellé français n'est reformulé.

**Why this priority**: le français est la langue déjà utilisée. Le livrer à côté de l'anglais ne doit rien y changer.

**Independent Test**: comparer chaque phrase française du catalogue à celle d'avant la slice, et ouvrir l'application sur un Mac en français.

**Acceptance Scenarios**:

1. **Given** un Mac en français ou en français du Canada, **When** la personne ouvre l'application, **Then** l'interface est en français, identique à avant.
2. **Given** le catalogue après traduction, **When** on compare les phrases françaises à la version précédente, **Then** aucune phrase française n'a changé.

---

### User Story 3 - Une autre langue retombe sur le français (Priority: P2)

Une personne dont le Mac n'est ni en français ni en anglais voit le français. Si elle classe le français avant l'anglais dans ses préférences, elle voit le français. Si elle classe l'anglais avant le français, elle voit l'anglais.

**Why this priority**: le choix doit suivre l'ordre des langues du Mac parmi les deux langues livrées, avec le français comme repli.

**Independent Test**: régler les préférences de langue et observer la langue affichée.

**Acceptance Scenarios**:

1. **Given** seulement l'allemand, **When** l'application choisit sa langue, **Then** elle affiche le français.
2. **Given** l'anglais puis le français, **When** l'application choisit sa langue, **Then** elle affiche l'anglais.
3. **Given** le français puis l'anglais, **When** l'application choisit sa langue, **Then** elle affiche le français.

---

### User Story 4 - Les noms du produit restent ceux du glossaire (Priority: P2)

Les mots que Cyril a figés se lisent partout de la même façon : Library, Collection, Keywords, People, Filters, Sort, View, Settings, Re-linking, set-aside photos, Fit, 100%, Shot, Sidecar, Only in Culling, Search by content, Technical indicators, Missing photo.

**Why this priority**: des synonymes (« matching » au lieu de Re-linking, « best » pour une photo) casseraient le vocabulaire et introduiraient un jugement.

**Independent Test**: relire le glossaire de la slice et chercher ces mots dans l'interface anglaise.

**Acceptance Scenarios**:

1. **Given** l'anglais affiché, **When** la personne ouvre les réglages, les filtres, le tri et l'affichage, **Then** elle lit Settings, Filters, Sort et View.
2. **Given** une photo mise à part, **When** le rapprochement en parle, **Then** l'anglais dit set-aside photo et Re-linking.
3. **Given** n'importe quel écran, **When** on cherche un jugement de qualité (best, worst, bad, blurry, et leurs équivalents), **Then** il n'y en a pas.

---

### Edge Cases

- Zéro photo utilise la forme du pluriel anglais (« 0 photos »), pas le singulier.
- Mille et au-delà affichent le séparateur de milliers anglais.
- Une phrase anglaise qui doit rester identique au français (OK, un sigle, un nom de format, un jeton de format) est acceptée seulement si elle est justifiée. Toute autre identité est un oubli de traduction.
- L'ordre des mots anglais peut différer du français : les données insérées (noms, nombres) restent les bonnes.
- Les noms JPEG, HEIC, RAW, XMP, IPTC, EXIF, les champs digiKam et les raccourcis ne sont pas traduits.
- Aucun droit système (caméra, fichiers, etc.) n'est ajouté. S'il n'y en a pas, rien n'est inventé. S'il y en a, le texte du système suit la langue affichée.
- Il n'y a pas de réglage de langue dans l'application : la langue vient du Mac, parmi le français et l'anglais livrés.
- Les messages des scripts d'assemblage restent hors de cette traduction.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: L'application livrée propose le français et l'anglais. Le français reste la langue de repli et la langue de développement.
- **FR-002**: Chaque phrase visible déjà présente en français a une phrase anglaise américaine, non vide, sans texte d'essai.
- **FR-003**: Aucune phrase française ne change.
- **FR-004**: Les termes du glossaire de la slice sont utilisés tels quels partout où le français correspondant apparaît.
- **FR-005**: L'anglais est en casse de phrase, comme le français actuel, sans ton plus long ni plus familier.
- **FR-006**: L'anglais n'emploie pas de jugement de qualité (best, worst, bad, good, blurry, et la liste tenue avec les tests).
- **FR-007**: Chaque compte déjà accordé en français a les formes one et other en anglais, justes pour 0, 1, 2, 5 et 1 000.
- **FR-008**: Les trous prévus pour un nom ou un nombre sont les mêmes qu'en français, y compris leur nombre. Si l'ordre des mots change, l'ordre des données insérées reste le bon.
- **FR-009**: La ponctuation anglaise n'a pas d'espace avant deux-points, point d'interrogation ni point d'exclamation. Les guillemets sont des guillemets anglais, pas des guillemets français. Les points de suspension n'apparaissent que si le français en a.
- **FR-010**: Les séparateurs visuels (deux-points de libellé, point médian, tiret long, chevron de hiérarchie) sont revus pour l'anglais. Le deux-points anglais n'a pas d'espace avant lui.
- **FR-011**: Un Mac en en-US ou en-GB affiche l'anglais. Un Mac en fr-CA affiche le français. Un Mac en allemand affiche le français. L'ordre des préférences « anglais puis français » donne l'anglais ; « français puis anglais » donne le français.
- **FR-012**: Les nombres, les tailles (Mo / MB, Go / GB), les noms de mois et les dates affichées suivent la langue affichée. Le tri des personnes en anglais suit l'ordre de l'anglais ; le tri français des personnes reste celui d'aujourd'hui.
- **FR-013**: Le nom de l'application présenté au système est disponible en français et en anglais. Aucun nouveau droit n'est demandé.
- **FR-014**: Il n'existe pas de commande dans l'application pour choisir la langue.
- **FR-015**: Aucune autre langue que le français et l'anglais n'est livrée.

### Key Entities

- **Catalogue de phrases**: l'ensemble des phrases visibles, en français (source, inchangée) et en anglais (livrée).
- **Glossaire**: la liste figée des équivalences, plus les termes récurrents ajoutés pendant la traduction et signalés en fin de lot.
- **Langues livrées**: français et anglais. Le français est le repli.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Zéro phrase d'essai reste visible en anglais. Une recherche du marqueur d'essai dans le catalogue retourne zéro.
- **SC-002**: 100 % des phrases françaises ont une phrase anglaise non vide, avec les mêmes trous pour les noms et les nombres, et les mêmes formes de pluriel.
- **SC-003**: 100 % des phrases françaises sont identiques à celles d'avant la slice.
- **SC-004**: Les quatre états de décision se lisent Keep, To review, Reject et Undecided, raccourcis P, R, X, U inchangés.
- **SC-005**: Les comptes de photos 0, 1, 2, 5 et 1 000 sont grammaticalement justes en anglais, et 1 000 affiche une virgule de milliers.
- **SC-006**: Les tailles s'affichent en MB et GB en anglais, et restent en Mo en français.
- **SC-007**: Les douze mois s'affichent en anglais quand la langue est l'anglais, et en français quand la langue est le français.
- **SC-008**: Une préférence anglais-britannique, anglais-américain, français-canadien, allemand, et les deux ordres français/anglais, donnent la langue décrite dans FR-011.
- **SC-009**: Aucune phrase anglaise identique au français n'existe sans une justification (nom propre, format, OK, jeton de format).
- **SC-010**: Les essais français déjà en place restent en français et ne sont pas assouplis.

## Assumptions

- « Sans décision » est le libellé catalogue de l'état que le glossaire appelle « Non décidé ». L'anglais de cet état est Undecided, pas « No decision ».
- « Écarter » n'est pas un libellé de décision dans le catalogue. Rejeter se traduit Reject. Un sidecar non retenu parce qu'un plus récent est lu se dit skipped.
- « Mise à part » désigne les photos mises de côté du glossaire : set-aside photo.
- Les dates affichées sont des dates de fichier (jour, mois abrégé, année), pas des durées « il y a trois jours ». Elles suivent la langue. Les durées d'analyse restent des heures et des minutes compactes.
- Aucune description de droit système n'existe aujourd'hui. Cette slice n'en crée pas. Elle embarque les textes de nom déjà préparés, en français et en anglais.
- La constitution, principe VII, couvre déjà cette livraison. Aucun amendement n'est attendu.
- Pas de réglage de langue dans l'application, pas d'autre langue, pas de traduction des messages de scripts, pas de changement de comportement hors la langue affichée.
