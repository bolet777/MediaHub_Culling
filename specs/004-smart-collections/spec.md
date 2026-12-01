# Feature Specification: Collections intelligentes par mot-clé

**Feature Branch**: `004-smart-collections`

**Created**: 2026-12-01

**Status**: **Close le 2026-12-01.** Implémentée et vérifiée par 397 tests automatisés ; **cinq contrôles manuels réalisés et réussis par l'utilisateur le 2026-12-01** (ajout du dossier de démonstration, création à 8 photos, réouverture avec navigation et `P`, relance, renommage puis suppression sans perte), distincts des tests ; l'essai facultatif d'actualisation 8 → 7 **n'a pas été fait à la main**. Commit local dédié. Voir [`verification.md`](verification.md).

**Input**: User description: « Je peux créer des collections virtuelles pour organiser et retrouver mes photos sans déplacer ni dupliquer les originaux. » Périmètre demandé : collections manuelles (créer, renommer, ajouter ou retirer des photos) et collection intelligente simple (un filtre par mot-clé enregistré, par exemple « Architecture »), limitées à une bibliothèque, dans la barre latérale avec type et compteur, conservées au relancement, supprimables sans toucher aux photos ni aux décisions. **Découpage retenu** : cet ensemble est livré en **deux slices**. Celle-ci (004) est la **première** : les collections **intelligentes** par mot-clé, avec la collection « Architecture » comme cas d'usage. Les collections **manuelles** forment la slice suivante (`research.md`, section 1).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Enregistrer « Architecture » comme collection et la retrouver (Priority: P1)

L'utilisateur a filtré sa bibliothèque par un mot-clé (slice 003), par exemple
« Lieux › Architecture ». Un bouton de la barre de filtre, « Enregistrer comme
collection… », lui propose un nom (ici « Architecture »), qu'il peut modifier.
Une fois confirmé, une ligne apparaît dans la barre latérale, section
« Collections intelligentes » : le nom, la règle en clair (« Mot-clé : Lieux ›
Architecture ») et le nombre de photos. Cliquer cette ligne, à tout moment, montre
dans la grille les photos de la collection. La collection est là au relancement.

**Why this priority**: c'est l'objectif de la slice : retrouver Architecture en
un clic, sans refaire le filtre. Elle est essayable seule : elle ne demande ni
renommage ni suppression.

**Independent Test**: dans une bibliothèque temporaire de fixtures, filtrer
« Lieux › Architecture » (8 photos sur 29), enregistrer la collection sous le nom
proposé, retirer le filtre, cliquer la collection : la grille montre les mêmes
8 photos que le filtre ; relancer l'application (nouveau modèle sur le même
catalogue) : la collection est toujours là avec le même nombre.

**Acceptance Scenarios**:

1. **Given** un filtre actif « Lieux › Architecture » (8 photos), **When** l'utilisateur choisit « Enregistrer comme collection… », **Then** une feuille propose le nom « Architecture » (modifiable) et rappelle la règle ; la confirmer crée la collection.
2. **Given** la collection créée, **When** elle apparaît dans la barre latérale, **Then** la ligne montre son nom, « Mot-clé : Lieux › Architecture » et « 8 », sous le titre « Collections intelligentes » ; la grille montre la collection (elle est active) et la barre au-dessus de la grille dit « Collection : Architecture · 8 photos sur 29 » avec un bouton « Quitter la collection ».
3. **Given** aucun filtre actif, **When** l'utilisateur cherche à enregistrer une collection, **Then** la commande n'est pas offerte : on ne crée jamais une collection sans règle.
4. **Given** une collection existante et aucun filtre, **When** l'utilisateur clique sa ligne dans la barre latérale, **Then** la grille montre **exactement** les photos que le filtre de la même règle montrerait (mêmes photos, même ordre), le clavier revient à la grille.
5. **Given** une collection active, **When** l'utilisateur choisit « Quitter la collection » ou clique la bibliothèque dans la barre latérale, **Then** toute la bibliothèque revient ; la sélection est conservée si sa photo y est.
6. **Given** une collection active, **When** l'utilisateur choisit un autre mot-clé dans la liste, **Then** ce mot-clé devient un filtre ordinaire, la collection n'est plus active et **n'est pas modifiée**.
7. **Given** des collections enregistrées, **When** l'application est relancée, **Then** elles sont présentes avec leur nom et leur règle, leurs nombres reviennent sans relecture des fichiers.
8. **Given** un nom déjà pris dans la bibliothèque (casse ignorée) ou vide, **When** l'utilisateur confirme, **Then** rien n'est créé, un message non modal explique pourquoi et la feuille reste ouverte.
9. **Given** la feuille ouverte, **When** l'utilisateur annule, **Then** rien n'est créé et le filtre reste tel quel.
10. **Given** des collections dans la bibliothèque A, **When** l'utilisateur affiche la bibliothèque B, **Then** elles ne sont pas montrées (une collection appartient à une seule bibliothèque) ; elles reviennent avec A.

---

### User Story 2 - La collection suit les fichiers et l'actualisation (Priority: P2)

Quand les mots-clés changent dans les fichiers, ou quand l'indexation avance,
la collection et son nombre suivent d'eux-mêmes : une photo qui reçoit le
mot-clé y entre, une photo qui le perd en sort, sans autre geste que
« Actualiser » (⌘R, slice 003).

**Why this priority**: c'est la différence entre une collection intelligente et
une liste enregistrée (`docs/02-architecture.md`, « Collections et règles »).
Elle suppose la story 1.

**Independent Test**: collection « Architecture » créée (8 photos) ; appliquer
`KeywordFixtures.mutateForRefresh` au dossier temporaire puis actualiser : le
nombre passe à 7 et la collection montre les 7 photos attendues, sans autre
action ; les décisions sont inchangées.

**Acceptance Scenarios**:

1. **Given** une collection « Architecture » (8), **When** un mot-clé est ajouté à une photo (image ou sidecar) puis l'utilisateur actualise, **Then** la photo apparaît dans la collection et le nombre augmente, sans autre action.
2. **Given** la même collection, **When** le mot-clé est retiré d'une photo puis l'utilisateur actualise, **Then** la photo en sort et le nombre diminue ; si la collection est active et que la photo sélectionnée en sort, la sélection et l'aperçu sont vidés sans en choisir une autre (comme le filtre).
3. **Given** une lecture ou une actualisation en cours, **When** les nombres de la barre latérale changent, **Then** ils sont signalés **provisoires** (« … ») jusqu'à la fin, puis définitifs.
4. **Given** une collection dont plus aucune photo ne porte le mot-clé, **When** l'actualisation se termine, **Then** la collection **reste**, son nombre est 0, et la grille (si elle est active) dit « Aucune photo ne porte plus ce mot-clé. » : rien ne se supprime en silence.
5. **Given** une bibliothèque dont le dossier est introuvable, **When** elle est affichée, **Then** ses collections et leurs nombres viennent du catalogue, sans erreur propre aux collections.
6. **Given** une règle sur « Lieux », **When** une photo porte « Lieux › Architecture », **Then** elle est dans la collection (les descendants comptent, comme pour le filtre).
7. **Given** la limite IPTC de la slice 003 (images portant XMP et IPTC), **When** une collection est active, **Then** la barre dit « Résultat potentiellement incomplet… » comme le filtre.
8. **Given** une collection active, **When** les mots-clés changent, **Then** les pastilles de décision, la sélection et le clavier se comportent comme avec le filtre.

---

### User Story 3 - Renommer et supprimer une collection sans toucher aux photos (Priority: P3)

L'utilisateur renomme une collection ou la supprime, depuis le menu contextuel
de sa ligne dans la barre latérale. Supprimer une collection ne supprime aucune
photo, ne modifie aucune décision, aucun mot-clé et aucun fichier.

**Why this priority**: gérer ses collections est nécessaire, mais la création
et le suivi (P1, P2) donnent déjà la valeur.

**Independent Test**: sur les fixtures, avec des décisions enregistrées,
renommer puis supprimer la collection : les 29 photos sont là, les lignes de
décision sont identiques à l'octet près, l'empreinte du dossier est inchangée.

**Acceptance Scenarios**:

1. **Given** une collection, **When** l'utilisateur choisit « Renommer… » dans son menu contextuel et valide un nouveau nom, **Then** seule son étiquette change ; sa règle, ses photos et son nombre restent ; le nouveau nom survit au relancement.
2. **Given** un nom déjà pris ou vide, **When** l'utilisateur valide, **Then** le renommage est refusé avec un message non modal et l'ancien nom reste. Ne changer que la casse de son propre nom est permis.
3. **Given** une collection, **When** l'utilisateur choisit « Supprimer… », **Then** une confirmation dit que les photos, leurs décisions et leurs mots-clés ne sont pas touchés ; confirmée, la collection disparaît de la barre latérale et du catalogue.
4. **Given** la collection supprimée était active, **When** la suppression est confirmée, **Then** toute la bibliothèque revient, la sélection est conservée si sa photo y est.
5. **Given** une suppression confirmée, **When** on compare avant et après, **Then** les photos de la bibliothèque, les lignes de décision, les mots-clés lus et les fichiers du dossier sont identiques.
6. **Given** une confirmation de suppression, **When** l'utilisateur annule, **Then** rien ne change.
7. **Given** une collection supprimée, **When** l'utilisateur recrée le même filtre, **Then** le résultat est identique (la collection ne contenait rien d'autre que sa règle).

---

### Edge Cases

- **Règle non reconnue** (version de règle inconnue, ou forme que cette version ne sait pas évaluer) : la ligne reste, dit « Règle non reconnue », n'a pas de nombre ; elle n'est ni évaluée, ni supprimée, ni réécrite ; elle peut être renommée et supprimée.
- **Nom** : espaces au début ou à la fin retirés ; 1 à 80 caractères ; formes Unicode composées et décomposées considérées identiques ; unicité par bibliothèque, casse ignorée, accents conservés.
- **Deux collections de même règle** et de noms différents : permis.
- **Trois « Architecture » distincts** (`Architecture`, `Lieux › Architecture`, `Styles › Architecture`, slice 003) : le nom proposé est le dernier composant ; la ligne de règle les distingue.
- **Échec d'écriture dans le catalogue** (création, renommage, suppression) : message non modal, rien de fait à moitié, la grille et les décisions inchangées.
- **Actualisation ou lecture en cours pendant la création** : permis ; la règle est un chemin de mot-clé, indépendant de l'état de la lecture.
- **Changement de bibliothèque pendant que la feuille est ouverte** : la feuille est fermée sans rien créer.
- **Collection active et bibliothèque relancée** (« Réessayer », nouvelle découverte) : la collection reste active, comme le filtre dans la slice 003.
- **Nombre de collections élevé** : la liste défile ; l'ordre est alphabétique, casse ignorée. Performances non mesurées.
- **Mot-clé absent du catalogue** (jamais lu, ou supprimé des fichiers) : la collection reste à 0 photo.
- **Photo disparue** : retirée par la découverte comme avant ; elle quitte les résultats ; sa décision reste inerte (slice 002, inchangée).

## Requirements *(mandatory)*

### Functional Requirements

**Création et règle**

- **FR-001**: Quand un filtre par mot-clé est actif, l'application DOIT offrir « Enregistrer comme collection… » dans la barre de filtre. Sans filtre actif, ou quand la vue est déjà une collection, la commande n'est pas offerte.
- **FR-002**: La feuille de création DOIT proposer un nom (le dernier composant du chemin du mot-clé), modifiable, et rappeler la règle. Elle DOIT pouvoir être annulée sans effet.
- **FR-003**: Une collection intelligente DOIT enregistrer **une seule règle** : le chemin d'un mot-clé de la bibliothèque, descendants compris (la règle du filtre de la slice 003). L'application NE DOIT PAS proposer de composer d'autres règles dans cette slice.
- **FR-004**: Le nom DOIT être unique dans la bibliothèque (casse ignorée, accents conservés, formes Unicode équivalentes), de 1 à 80 caractères après retrait des espaces de bord. Un nom refusé DOIT l'être par un message non modal ; rien n'est créé ni renommé.
- **FR-005**: Une collection DOIT appartenir à **une** bibliothèque et n'apparaître que quand celle-ci est affichée.

**Barre latérale et affichage**

- **FR-006**: La barre latérale DOIT montrer, sous la liste des bibliothèques, une section « Collections intelligentes » avec les collections de la bibliothèque affichée, triées par nom (casse ignorée). Chaque ligne DOIT montrer son nom, sa règle en clair (« Mot-clé : … ») et son nombre de photos, et avoir un libellé d'accessibilité complet. Le **type** est lisible (titre de section et ligne de règle), jamais porté par la couleur ou l'icône seules.
- **FR-007**: Sans collection, la section DOIT dire comment en créer une.
- **FR-008**: Cliquer une collection DOIT montrer, dans la grille, **exactement** les photos du filtre de sa règle, dans le même ordre, avec la même sélection, les mêmes pastilles et le même clavier que pour le filtre. La barre au-dessus de la grille DOIT dire « Collection : nom · n photos sur N » et proposer « Quitter la collection ».
- **FR-009**: « Quitter la collection », un clic sur la bibliothèque dans la barre latérale, le retrait du filtre et la suppression de la collection active DOIVENT rendre toute la bibliothèque, en conservant la sélection si sa photo est visible. Choisir un autre mot-clé DOIT remplacer la collection active par un filtre ordinaire, sans modifier la collection.
- **FR-010**: Le nombre d'une collection DOIT être celui du filtre de sa règle (mêmes photos), suivre les changements de mots-clés sans autre action, et être signalé **provisoire** pendant une découverte ou une lecture.
- **FR-011**: Une collection sans photo DOIT rester, avec 0 ; la grille d'une collection active vide DOIT le dire sans la supprimer.

**Persistance, modification, suppression**

- **FR-012**: Les collections DOIVENT survivre au relancement, avec leur nom et leur règle. Leur nombre se recalcule depuis le catalogue sans relire un fichier.
- **FR-013**: Renommer DOIT ne changer que le nom. Supprimer DOIT demander une confirmation qui dit que photos, décisions et mots-clés ne sont pas touchés.
- **FR-014**: Créer, renommer, supprimer ou afficher une collection NE DOIT jamais modifier, supprimer ni réattribuer une décision de tri, ni une photo, ni un mot-clé lu ; les tables `cull_decision` et `src_` sont identiques avant et après.
- **FR-015**: Une règle non reconnue DOIT être conservée et signalée « Règle non reconnue » ; elle n'est jamais évaluée, réécrite ni supprimée par l'application.

**Fichiers, erreurs, accessibilité**

- **FR-016**: L'application NE DOIT écrire **aucun** fichier dans un dossier de photos (ni sidecar, ni mot-clé, ni fichier annexe) ; une collection ne copie ni ne déplace aucune photo.
- **FR-017**: Un échec du catalogue pendant la création, le renommage ou la suppression DOIT être signalé par un message non modal et ne rien laisser à moitié fait ; la grille et les décisions restent inchangées.
- **FR-018**: Les commandes DOIVENT être utilisables au clavier et à VoiceOver (feuille, menu contextuel avec actions d'accessibilité équivalentes, confirmation), et le clavier de la grille DOIT être rendu à la grille après chaque commande qui ne laisse pas une feuille ouverte.
- **FR-019**: L'ajout de cette fonction NE DOIT PAS changer la taille minimale de la fenêtre ni les trois colonnes (régression de disposition de la slice 003).

### Key Entities *(include if feature involves data)*

- **Collection intelligente** : un nom, une bibliothèque, un type (« intelligente »), une règle. Elle ne contient aucune photo : ses photos sont celles que la règle trouve à chaque instant.
- **Règle** : le chemin d'un mot-clé de la bibliothèque, descendants compris, avec un numéro de version. C'est la règle du filtre de la slice 003.
- **Nombre de la collection** : le nombre de photos de la bibliothèque que la règle trouve ; provisoire pendant une lecture.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur les 29 photos de fixtures, depuis le filtre « Lieux › Architecture », l'utilisateur crée la collection « Architecture » en **2 gestes** (« Enregistrer comme collection… », puis « Créer » avec le nom proposé) ; la barre latérale montre « Architecture », « Mot-clé : Lieux › Architecture » et « 8 ».
- **SC-002**: Cliquer la collection (filtre retiré) donne la **même liste de photos, dans le même ordre**, que le filtre de la même règle, et le même nombre de la barre et de la barre latérale.
- **SC-003**: Après relancement (nouveau modèle sur le même catalogue), les collections et leurs nombres sont présents, et **0 fichier** est relu.
- **SC-004**: Après `mutateForRefresh` et une actualisation, la collection « Architecture » passe de **8 à 7** photos, avec les photos attendues, sans autre action ; ses décisions sont identiques à l'octet près.
- **SC-005**: Après suppression d'une collection (et renommage), `cull_decision`, `src_asset` et les tables de mots-clés sont **identiques à l'octet près**, les 29 photos sont présentes, et l'empreinte du dossier de test est identique.
- **SC-006**: Une seule table est ajoutée au catalogue (`cull_collection`) ; aucune table existante n'est modifiée ; aucune table ne contient une photo de collection intelligente.
- **SC-007**: Une règle non reconnue est conservée, signalée et sans nombre ; une collection dont le mot-clé a disparu reste à 0.
- **SC-008**: La taille minimale de la fenêtre (640 pt) et les trois colonnes sont inchangées avec une section de collections garnie, des noms et des règles très longs, et la feuille ouverte.
- **SC-009**: La procédure manuelle de l'utilisateur tient en **moins de 10 gestes** sur un dossier de démonstration préparé par **une** commande (`quickstart.md`).

## Assumptions

- Les mots-clés sont ceux de la slice 003 (union image et sidecar, provenance, limite IPTC) ; cette slice n'y touche pas.
- Une collection n'a pas de hiérarchie, d'icône, de couleur ni d'ordre manuel.
- Le nom proposé est le dernier composant du chemin ; l'utilisateur peut le changer.
- La confirmation de suppression remplace une annulation : une collection intelligente se recrée en quelques gestes.
- L'identité des photos reste le chemin (slices 001 à 003) ; cette slice ne la touche pas. Les collections manuelles de la slice suivante devront en tenir compte.
- Une bibliothèque ne peut pas être retirée de l'application aujourd'hui ; le sort des collections à ce retrait se décidera avec cette fonction.
- Aucune mesure de performance n'a été faite sur de grandes bibliothèques ; aucun seuil n'est promis.

## Hors périmètre

Collections **manuelles** (créer, ajouter ou retirer des photos : slice suivante, voir `research.md`, section 1) ; constructeur de règles, règles combinées ou sur d'autres champs (décisions, dates, fichiers) ; collections couvrant plusieurs bibliothèques ; collections imbriquées ; modification de la règle d'une collection existante (supprimer et recréer) ; personnes, IA, Facet ; annulation d'une suppression ; export ; écriture de métadonnées ; lien avec MediaHub.
