# Feature Specification: Autorisation d'écriture dès l'ajout, sans fenêtre au clic

**Feature Branch**: `091-autorisation-ecriture` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-18

**Status**: Spécification validée le 2026-12-18 (Q1 : un type par avis ; Q2 : textes validés ; bouton « Pas maintenant » existant)

**Input**: analyse validée par l'auteur le 2026-12-18. Au premier clic sur une étoile, ou à un autre geste qui écrit dans les fichiers, un sélecteur de dossier s'ouvre. Il est placé *dans* la bibliothèque, sans sélection visible, et il est suivi d'une seconde fenêtre qui repose la même question. Choix de l'auteur : case décochée par défaut à l'ajout, aucun amendement de « originaux immuables par défaut », une seule slice.

**Constat avant** (2026-12-18) :

- Depuis la slice 028, `LibraryAccess.add(folder:)` prend déjà un signet d'écriture au même choix (`makeInitialWriteGrant`). Ce qui manque à l'ajout, c'est l'**accord** de la personne, pas l'accès macOS.
- Le sélecteur au clic n'apparaît que si le signet d'écriture est absent (bibliothèque ajoutée avant 028) ou s'il ne s'ouvre plus (`writeGrantInvalid`, marqueur `unusableWriteGrant`).
- Gestes qui demandent aujourd'hui : note (`prepareWriteAccess`), décision (`schedulePickWrites(askForGrant: true)`), mot-clé (`considerKeywordWrite`), menus d'activation des notes et des décisions, « Réessayer » (`retryPendingFileWrites`).
- Fenêtres : 1) `FolderPicker.chooseWriteFolder`, intitulé « Enregistrer les étoiles dans vos photos ? », même pour un mot-clé ou une décision ; 2) `NotesWriteAlert`, `DecisionsWriteAlert` ou `KeywordsWriteAlert`, qui redemande l'accord du type concerné.
- Un refus n'est retenu que pour la session (`writeGrantDeclined`) : il revient au relancement.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Choisir l'écriture en ajoutant la bibliothèque (Priority: P1)

En ajoutant un dossier, la personne voit sous la liste une case décochée « Enregistrer mes notes, décisions et mots-clés dans les photos », avec son explication. Cochée, la case active les trois écritures de cette bibliothèque. Décochée, aucune écriture n'est activée et aucun fichier n'est touché.

**Independent Test**: `LibraryAddWriteChoiceTests` (modèle, sélecteur injecté qui rend un dossier et l'état de la case) ; contrôle manuel du sélecteur.

**Acceptance Scenarios**:

1. **Given** un dossier nouveau, **When** on l'ajoute sans cocher la case, **Then** les deux signets sont enregistrés, les trois réglages restent non activés, et aucun fichier n'est modifié.
2. **Given** un dossier nouveau, **When** on l'ajoute avec la case cochée, **Then** notes, décisions et mots-clés sont activés, chacun dans sa propre colonne, et un clic sur une étoile écrit le fichier sans aucune fenêtre.
3. **Given** une bibliothèque déjà connue dont les notes sont activées, **When** on rajoute le même dossier sans cocher la case, **Then** les réglages existants ne changent pas : décocher la case ne désactive rien.
4. **Given** la case cochée, **When** le signet d'écriture ne peut pas être créé, **Then** la bibliothèque est ajoutée en lecture, les réglages ne sont pas activés, et l'avis de l'US2 s'affiche au premier geste.

### User Story 2 - Aucune fenêtre au clic (Priority: P1)

Un geste qui écrirait dans un fichier non autorisé n'ouvre plus aucune fenêtre. La valeur est gardée dans Culling. L'inspecteur affiche un avis avec un bouton « Autoriser… », seulement si l'écriture de ce type n'a jamais été accordée (`NULL`) ou si le signet est absent ou invalide. Un type que la personne a désactivé par son menu (`false`) ne produit aucun avis.

**Independent Test**: `WriteAuthorizationNoticeTests` (sélecteur et alertes injectés, tous deux comptent leurs appels : zéro attendu).

**Acceptance Scenarios**:

1. **Given** une bibliothèque sans écriture activée, **When** on clique sur une étoile, **Then** aucune fenêtre ne s'ouvre, la note est enregistrée dans Culling, l'avis « Note gardée dans Culling… » apparaît et le fichier n'est pas modifié.
2. **Given** la même bibliothèque, **When** on pose une décision, ou qu'on ajoute un mot-clé, **Then** même comportement, avec l'avis propre à la décision ou au mot-clé.
3. **Given** un signet d'écriture qui ne s'ouvre plus, **When** on clique sur une étoile alors que les notes sont activées, **Then** aucune fenêtre ne s'ouvre, la note est gardée et l'avis s'affiche.
4. **Given** l'avis affiché, **When** on clique sur « Autoriser… », **Then** le parcours de l'US4 démarre pour le type de l'avis.
5. **Given** les décisions désactivées par leur menu (`false`), **When** on pose une décision, **Then** aucune fenêtre, la décision est gardée dans Culling, et **aucun avis** ne s'affiche. Les notes, si elles n'ont jamais été accordées, gardent leur avis.

### User Story 3 - Autoriser depuis les réglages de la bibliothèque (Priority: P2)

Le menu contextuel d'une bibliothèque dans la barre latérale propose « Autoriser l'écriture dans les fichiers… ». La même entrée répare un signet devenu invalide.

**Independent Test**: test de l'action du menu sur le modèle ; contrôle manuel du menu contextuel.

**Acceptance Scenarios**:

1. **Given** une bibliothèque dont les types n'ont jamais été accordés, **When** on choisit l'entrée, **Then** le parcours de l'US4 démarre pour cette bibliothèque, même si elle n'est pas sélectionnée, et active les types encore `NULL`.
2. **Given** un type désactivé par son menu (`false`), **When** on choisit l'entrée, **Then** ce type reste désactivé.
3. **Given** un signet valide et aucun type à `NULL`, **Then** l'entrée n'est pas proposée.

### User Story 4 - Parcours d'autorisation (Priority: P1)

Portée : depuis l'avis, le **seul type de l'avis** (note, décision ou mot-clé). Depuis le menu contextuel, les types encore `NULL`. Un type à `false` n'est jamais activé par ce parcours, seulement par son menu propre. Un type déjà à `true` reste à `true` ; seul le signet est réparé.

- **Signet utilisable** : « Autoriser… » active directement le type. Ce clic est le geste explicite ; aucune autre fenêtre ne s'ouvre.
- **Signet absent ou invalide** : un message préalable explique ce que macOS va demander. Puis le sélecteur s'ouvre sur le **dossier parent**, la bibliothèque visible et seule sélectionnable. Un clic sur « Autoriser l'écriture » crée le signet et active le type. Il n'y a pas de seconde fenêtre.
- Les valeurs gardées dans Culling du ou des types activés sont alors écrites, comme à l'activation actuelle (`resumePendingFileWrites`, `resumePendingPickWrites`, `resumePending` des mots-clés). Les autres types ne bougent pas.

**Independent Test**: `WriteAuthorizationFlowTests` (message et sélecteur injectés) ; contrôle manuel sur la machine pour le placement du sélecteur.

**Acceptance Scenarios**:

1. **Given** un signet absent, **When** on choisit « Autoriser… » puis « Continuer », et qu'on désigne la bibliothèque, **Then** le signet est enregistré, les notes sont activées, les notes en attente sont écrites, décisions et mots-clés restent `NULL`, et aucune alerte d'activation ne s'est ouverte.
2. **Given** le message préalable, **When** on choisit « Plus tard », **Then** rien ne change et l'avis reste.
3. **Given** le sélecteur, **When** on annule, **Then** rien ne change et l'avis reste.
4. **Given** le sélecteur, **When** on désigne un autre dossier, **Then** l'autorisation est refusée avec le texte existant `FileWriteCopy.grantMismatch`, et aucun signet n'est enregistré.
5. **Given** un signet utilisable et les mots-clés jamais accordés, **When** on choisit « Autoriser… » sur l'avis d'un mot-clé, **Then** ni message ni sélecteur : seuls les mots-clés sont activés.
6. **Given** la bibliothèque sur un volume externe (`/Volumes/Photos/...`), **Then** le sélecteur s'ouvre sur le parent et la bibliothèque y est visible et sélectionnable *(contrôle manuel obligatoire)*.

### User Story 5 - Les menus par type restent (Priority: P2)

Les menus existants « Activer / Désactiver l'écriture des notes » et « … des décisions » gardent leur effet par type. Désactiver un type ne touche pas les deux autres. Désactiver n'efface rien de ce qui est déjà écrit.

**Independent Test**: tests existants `testLaterThenRestartThenActivateThenDisable`, `testDisablingNotesStopsTheWriteHeldBeforeReplace`, `testDisablingDecisionsStopsTheQueuedWrite`, `KeywordWriteGrantTests`.

**Acceptance Scenarios**:

1. **Given** les trois écritures activées par la case, **When** on désactive les décisions par le menu, **Then** notes et mots-clés restent activés.
2. **Given** les notes désactivées par le menu, **When** on clique sur une étoile, **Then** aucune fenêtre, la note est gardée, et aucun avis d'autorisation ne s'affiche (la légende garde le texte actuel des notes désactivées).

### Edge Cases

- **Réglage à « non » (`false`)** : posé par le menu du type, c'est un choix de la personne. Aucun avis, aucun bouton « Autoriser… » pour ce type, même si le signet est invalide. Seul son menu le réactive.
- **Signet invalide, type à `true`** : avis et bouton « Autoriser… » (réparation) ; le réglage reste `true`.
- **`false` hérité de l'ancienne alerte** (« Pas maintenant » avant 091) : traité comme un choix de la personne ; pas d'avis. Aucune migration.
- **Ancienne bibliothèque sans signet d'écriture** (avant 028) : US2 puis US4.
- **Plusieurs photos sélectionnées** : un seul avis, aucune fenêtre.
- **Format refusé** (GIF, etc.) : pas d'avis d'autorisation, le texte actuel sur le format reste.
- **Bibliothèque hors ligne** : l'entrée de menu est désactivée et le bouton « Autoriser… » n'est pas proposé.
- **Sélecteur sans dossier mis en surbrillance** : s'ouvrir sur le parent rend la bibliothèque visible. Le délégué du panneau limite la sélection à la bibliothèque (voir FR-008).

## Requirements *(mandatory)*

### Ajout

- **FR-001** : le sélecteur d'ajout (`FolderPicker.chooseFolder`) porte une vue accessoire (`NSOpenPanel.accessoryView`, affichée d'office) avec la case et son explication. La case est **décochée** à chaque ouverture ; son état n'est pas mémorisé.
- **FR-002** : `chooseFolder` rend le dossier et l'état de la case. L'injection actuelle (`chooseFolder: () -> URL?`) devient `() -> FolderChoice?`, où `FolderChoice` est le couple URL + `enablesWrites`.
- **FR-003** : case cochée et signet d'écriture créé → le catalogue pose à `true` `notes_write_enabled`, `decisions_write_enabled` et `keywords_write_enabled`, en une seule transaction. Case décochée → les colonnes ne sont pas touchées : une nouvelle bibliothèque reste à `NULL`, une bibliothèque connue garde ses choix.
- **FR-004** : cocher la case n'est accepté que si le signet d'écriture a été créé. Sinon aucune colonne n'est activée.

### Aucune fenêtre au clic

- **FR-005** : les gestes (note, décision, mot-clé, « Réessayer ») n'appellent plus `chooseWriteFolder`, ni `NotesWriteAlert`, `DecisionsWriteAlert` ou `KeywordsWriteAlert`. Les paramètres `ask` et `askForGrant`, ainsi que `writeGrantDeclined`, disparaissent du chemin des gestes.
- **FR-006** : quand l'écriture n'est pas possible, la valeur reste en attente dans Culling, comme aujourd'hui au refus. L'inspecteur affiche l'avis du type concerné (`WriteNoticeView`, sous le panneau de décision), avec le bouton « Autoriser… », si et seulement si le réglage du type n'est pas `false` et que (réglage `NULL`) ou (signet absent ou invalide). Réglage `false` : aucun avis d'autorisation. La légende de la note reprend le texte de l'avis (`needsWriteGrant`) ; des notes désactivées par le menu gardent `FileWriteCopy.notesLater`. Un signet qui ne s'ouvre plus pendant l'écriture (`unusableWriteGrant`) n'est plus un échec : la note repasse en attente et l'avis s'affiche.
- **FR-007** : `NotesWriteAlert`, `DecisionsWriteAlert`, `KeywordsWriteAlert` et leurs injections (`chooseNotesActivation`, `chooseDecisionsActivation`, `chooseKeywordsActivation`) sont retirés, ainsi que les textes devenus inutilisés.

### Parcours d'autorisation

- **FR-008** : un seul point d'entrée `AppModel.authorizeWrites(libraryID:kinds:)`, où `kinds` est un ensemble de types (note, décision, mot-clé). Le bouton de l'avis passe le type de l'avis ; le menu contextuel passe les types encore `NULL`. Un type à `false` est retiré de l'ensemble.
  1. Si le signet d'écriture s'ouvre (`writeBookmarkOpens`), les types demandés sont activés et leurs écritures en attente reprennent. Pas de fenêtre.
  2. Sinon, le message préalable s'ouvre (`WriteAuthorizationAlert`, injecté). « Plus tard » arrête le parcours.
  3. Puis le sélecteur d'autorisation s'ouvre, avec `directoryURL` = dossier parent de `lastPath`. Un délégué `NSOpenSavePanelDelegate` n'active (`panel(_:shouldEnable:)`) que la bibliothèque et ses dossiers parents, pour la navigation. Si le parent n'existe pas, `directoryURL` n'est pas posé.
  4. Le dossier désigné passe par `LibraryAccess.grantWrite(for:folder:)`, inchangé : un autre chemin est refusé (`writeGrantMismatch`).
  5. Succès → les types demandés sont activés et leurs écritures en attente reprennent. Les types déjà à `true` reprennent aussi leurs écritures (réparation du signet). Il n'y a pas de seconde fenêtre.
- **FR-009** : le menu contextuel de la bibliothèque (`LibraryWindow`, à côté de « Retirer ») gagne « Autoriser l'écriture dans les fichiers… ». L'entrée est visible quand l'un des trois types est `NULL`, ou quand le signet est absent ou invalide alors qu'un type est `true`. Elle est désactivée hors ligne.
- **FR-010** : `chooseWriteFolder: () -> URL?` reste injecté pour les tests, sans changer de signature : 28 fichiers de tests l'injectent. Le contexte (nom, dossier) passe toujours par `FolderPicker.grantContext`, posé par `WriteAuthorizationFlow` juste avant l'appel. Le message préalable est injecté à part (`confirmWriteAuthorization`). *Écart avec la version validée, qui retirait `grantContext`.*

### Constitution et documents

- **FR-011** : amendement MINOR de la constitution, version 3.2.0. Les passages des principes III et V (« activer l'une n'active pas les autres », « distincte de celle des notes… ») et la contrainte technique sur le bac à sable (ligne « Une bibliothèque qui n'a que le signet de lecture… redemande le dossier une fois ») sont précisés ainsi :
  > Les trois choix (notes, décisions, mots-clés) restent mémorisés à part et se désactivent séparément. La case cochée à l'ajout de la bibliothèque les active ensemble ; c'est le seul geste qui en active plusieurs d'un coup, hors la commande « Autoriser l'écriture dans les fichiers », qui n'active que ceux jamais accordés. Activer un type par son menu ou par l'avis de ce type n'active pas les autres. Aucun geste de notation, de décision ou de mot-clé n'ouvre de demande d'accès : l'accès manquant est signalé, sauf pour un type que la personne a désactivé, et la personne l'accorde quand elle le choisit.

  « Originaux immuables par défaut » ne change pas : la case est décochée.
- **FR-012** : `docs/02-architecture.md` §4 décrit le nouveau parcours. Le commentaire des droits dans `Config/MediaHubCulling.entitlements` est mis à jour.

### Textes (fr + en, via `Localizable.xcstrings`)

| Clé (proposée) | fr | en |
|---|---|---|
| `AppShellText.chooseFolderMessage` (modifiée) | Choisissez le dossier de photos à ajouter. | Choose the photo folder to add. |
| `WriteAuthorization.addCheckbox` | Enregistrer mes notes, décisions et mots-clés dans les photos | Save my ratings, decisions and keywords in the photos |
| `WriteAuthorization.addExplanation` | Seules les métadonnées changent, jamais l'image. Aucun fichier n'est créé à côté des photos. Vous pourrez changer ce choix dans les réglages de la bibliothèque. | Only the metadata changes, never the image. No file is created next to the photos. You can change this later in the library settings. |
| `AppShellText.chooseFolderPanelPrompt` (inchangée) | Ajouter | Add |
| `WriteAuthorization.alertTitle` | Autoriser Culling à écrire dans « %@ » ? | Allow Culling to write to “%@”? |
| `WriteAuthorization.alertText` | Pour écrire vos notes dans les photos, macOS demande de confirmer le dossier. La fenêtre suivante affichera « %@ » : sélectionnez-le, puis cliquez sur « Autoriser l'écriture ». | To save your ratings in the photos, macOS asks you to confirm the folder. The next window will show “%@”: select it, then click “Allow writing”. |
| `WriteAuthorization.continueButton` | Continuer | Continue |
| `AppShellText.notNowButton` (existante, inchangée) | Pas maintenant | Not now |
| `WriteAuthorization.panelTitle` | Confirmer le dossier « %@ » | Confirm the folder “%@” |
| `WriteAuthorization.panelMessage` | Sélectionnez « %@ », puis cliquez sur « Autoriser l'écriture ». | Select “%@”, then click “Allow writing”. |
| `AppShellText.authorizeWritePrompt` (existante, inchangée) | Autoriser l'écriture | Allow writing |
| `WriteAuthorization.noteNotice` | Note gardée dans Culling. L'écriture dans le fichier n'est pas encore autorisée. | Rating kept in Culling. Writing to the file isn't allowed yet. |
| `WriteAuthorization.decisionNotice` | Décision gardée dans Culling. L'écriture dans le fichier n'est pas encore autorisée. | Decision kept in Culling. Writing to the file isn't allowed yet. |
| `WriteAuthorization.keywordNotice` | Mot-clé gardé dans Culling. L'écriture dans le fichier n'est pas encore autorisée. | Keyword kept in Culling. Writing to the file isn't allowed yet. |
| `WriteAuthorization.noticeButton` | Autoriser… | Allow… |
| `WriteAuthorization.libraryMenu` | Autoriser l'écriture dans les fichiers… | Allow Writing to Files… |

Textes validés par l'auteur le 2026-12-18. Le second bouton du message réutilise « Pas maintenant ». Le refus du panneau (validation d'un autre dossier) réutilise `WriteAuthorization.panelMessage` : aucun texte nouveau. Clés retirées, devenues inutiles : `FileWriteCopy.notesTitle`, `notesPrompt`, `activateButton`, `decisionsTitle`, `decisionsPrompt`, `activateDecisionsButton`, `grantPanel`, `needGrant` ; `AppShellText.chooseWriteFolderTitle`, `keywordsWriteTitle`, `keywordsWritePrompt`, `activateWriteButton`, `keywordSavedWriteNotAllowed`, `keywordSavedWriteNotEnabled`.

## Success Criteria *(mandatory)*

- **SC-001** : aucun geste (étoile, touche 0-5, décision, mot-clé, « Réessayer ») n'ouvre de fenêtre. Les tests comptent zéro appel au sélecteur et aux alertes injectés.
- **SC-002** : avec la case cochée, le premier clic sur une étoile écrit le fichier sans fenêtre.
- **SC-003** : avec la case décochée, aucun fichier n'est modifié, quels que soient les gestes.
- **SC-004** : le parcours d'autorisation compte au plus deux fenêtres (message, sélecteur), aucune quand le signet est utilisable. Il n'active que le type de l'avis.
- **SC-004b** : un type désactivé par son menu ne produit jamais d'avis ni de fenêtre.
- **SC-005** : contrôle manuel : sur `/Volumes/Photos/Photos/Librairie`, le sélecteur s'ouvre sur `/Volumes/Photos/Photos`, la bibliothèque y est visible et seule sélectionnable.
- **SC-006** : la caractérisation (phase 1 de [tasks.md](tasks.md)) est verte avant et après.
- **SC-007** : `AppModel.swift` ne grossit pas. Le parcours d'autorisation et l'état de l'avis vont dans un composant à part (`WriteAuthorizationCoordinator` ou équivalent), puisque `AppModel` n'accueille pas de nouvelle responsabilité.
- **SC-008** : fr + en complets ; aucune chaîne en dur ; passe `./Scripts/test.sh full` verte.

## Hors périmètre

- Activer l'écriture d'office (case cochée par défaut) : écarté par l'auteur.
- Sortir du bac à sable.
- Changer les formats écrits, la vérification après écriture ou les copies de sauvegarde.
- Un panneau de réglages de bibliothèque complet : seul le menu contextuel est ajouté.
- Migrer les réglages déjà en base : les bibliothèques existantes gardent leurs valeurs.

## Décisions de validation (2026-12-18)

1. « Autoriser… » n'active que le type de l'avis. La case à l'ajout règle les trois types. Aucun avis pour un type désactivé par son menu.
2. Avis de décision et de mot-clé validés, sur le modèle de la note.
3. Le message préalable réutilise « Pas maintenant » (`AppShellText.notNowButton`).
4. Menu contextuel : il répare le signet et active les types encore `NULL`, jamais un type à `false`. Confirmé par l'auteur le 2026-12-18.
