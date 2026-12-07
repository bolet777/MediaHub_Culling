# Feature Specification: Section Note compacte

**Feature Branch**: `037-section-note-compacte` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-07

**Status**: Draft

**Input**: Compacter la section Note de l’inspecteur (panneau d’aperçu d’une photo sélectionnée), simplifier les textes, harmoniser les étoiles avec les vignettes, conserver toutes les fonctions d’écriture et de synchronisation existantes. **Référence visuelle** : [`Maquette/droite-compact.png`](../../Maquette/droite-compact.png) — deux états alternatifs sur une même planche (jamais affichés ensemble dans l’app) ; palette et inspecteur général : `Maquette/maquette2.png` ; état actuel non compact : `Maquette/droite.png`.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Noter en un coup d’œil (Priority: P1)

Une photo sélectionnée, la personne lit « Note », voit cinq étoiles cliquables et choisit une note sans chercher un compteur « N / 5 » ni un encadré volumineux.

**Why this priority**: C’est le geste le plus fréquent. La place gagnée ne doit pas cacher la note ni la rendre plus difficile à modifier.

**Independent Test**: Une photo sans note : cliquer la 3ᵉ étoile affiche trois étoiles pleines et un statut cohérent avec Culling seul ou avec l’écriture activée. Aucun libellé « 3 / 5 » n’apparaît.

**Acceptance Scenarios**:

1. **Given** une seule photo sélectionnée, **When** la personne regarde le panneau d’aperçu sous « Votre décision », **Then** la zone Note montre sur une ligne : le titre « Note », cinq étoiles, et à droite un menu « … » (trois points). Pas de fraction « N / 5 ».
2. **Given** une note affichée de 1 à 5, **When** la personne clique l’étoile correspondant au rang choisi, **Then** la note enregistrée dans Culling change comme aujourd’hui (persistance, file d’écriture, raccourcis 1–5 inchangés dans leur effet).
3. **Given** la note affichée vaut exactement 1, **When** la personne reclique la première étoile, **Then** la note devient « sans note » (effacement explicite), comme sur une vignette — jamais « rejeté ».
4. **Given** une note supérieure à 1, **When** la personne clique la première étoile, **Then** la note devient 1 ; un nouveau clic sur la première étoile retire la note.
5. **Given** aucune photo sélectionnée, **When** la zone Note est visible, **Then** les étoiles sont inactives et le statut indique l’absence de sélection sans suggérer une réussite d’écriture.

---

### User Story 2 - Comprendre où en est la synchronisation (Priority: P1)

La personne lit sous les étoiles une courte ligne de statut avec icône. Elle distingue Culling seul, attente, écriture en cours, succès vérifié, échec, conflit, format refusé, activation ou autorisation manquante, et lecture impossible — sans mélanger des causes différentes sous un même message.

**Why this priority**: Une note compacte qui ment sur l’état du fichier ferait perdre la confiance déjà construite par les slices d’écriture.

**Independent Test**: JPEG autorisé, écriture activée : après une écriture vérifiée et une relecture concordante, la ligne dit que la note est dans le fichier. PNG : message de format non pris en charge, distinct d’un échec d’écriture ou d’un dossier non autorisé.

**Acceptance Scenarios**:

1. **Given** une note vérifiée dans le fichier et une relecture qui concorde avec cette écriture, **When** la personne lit le statut, **Then** il annonce l’écriture confirmée (équivalent sémantique de « Note écrite dans le fichier » / « Écrite dans le fichier »), pas un simple journal d’une ancienne opération si un conflit présent n’est pas résolu.
2. **Given** une intention Culling sans écriture possible ou sans tentative, **When** le statut est affiché, **Then** il dit que la note est dans Culling uniquement, avec la raison accessible au détail (activation, autorisation, format).
3. **Given** une note en attente d’écriture alors que l’écriture est activée et le dossier autorisé, **When** le statut est affiché, **Then** il indique l’attente, pas un succès.
4. **Given** une écriture en cours sur cette photo, **When** le statut est affiché, **Then** il indique le travail en cours sans fermer les actions utiles.
5. **Given** un échec d’écriture, **When** le statut est affiché, **Then** le message court reflète l’échec et une action de nouvelle tentative reste atteignable sans infobulle seule.
6. **Given** un conflit entre note locale et fichier (ou image vs sidecar), **When** le statut est affiché, **Then** le statut principal décrit la situation actuelle ; la résolution reste possible sans la carte cuivre actuelle pleine largeur.
7. **Given** un format non pris en charge par l’écriture des notes, **When** le statut est affiché, **Then** le texte dit explicitement que Culling ne prend pas encore en charge l’écriture des notes dans ce format — distinct de l’autorisation manquante ou d’une erreur d’écriture sur un format pris en charge.
8. **Given** une note « à vérifier » (rejet XMP, invalide, contradictoire, illisible, non lue intégrée), **When** le statut est affiché, **Then** il reprend la distinction déjà faite par le filtre « À vérifier », sans la confondre avec « sans note ».

---

### User Story 3 - Actions secondaires dans le menu (Priority: P1)

La personne ouvre « Options de la note » (menu « … ») pour écrire, réessayer, annuler une écriture, autoriser le dossier, activer l’écriture des notes, reprendre la note du fichier, ou désactiver l’écriture — selon les règles de disponibilité actuelles, avec les mêmes confirmations.

**Why this priority**: La compacité déplace des boutons ; si une action disparaît ou change de règle, on perd une fonction livrée.

**Independent Test**: Après une écriture vérifiée avec sauvegarde, « Annuler l’écriture » n’est disponible que quand `canRestoreSelectedFile` l’est aujourd’hui ; il reste dans le menu, pas sous les étoiles.

**Acceptance Scenarios**:

1. **Given** les conditions actuelles d’affichage du bouton « Écrire dans le fichier », **When** la personne ouvre le menu, **Then** cette entrée apparaît avec la même disponibilité et le même effet.
2. **Given** les conditions actuelles de « Réessayer l’écriture », **When** le menu est ouvert, **Then** l’entrée de nouvelle tentative suit `FileWriteCopy.retries` comme aujourd’hui.
3. **Given** une écriture annulable ou en cours, **When** « Annuler l’écriture » est choisi, **Then** le comportement est celui de `restoreSelectedFileRating()` (restauration ou retrait de file), y compris confirmation implicite déjà en place s’il y en a une.
4. **Given** un dossier sans signet d’écriture utilisable, **When** le menu propose l’accès au dossier, **Then** c’est l’équivalent de « Choisir le dossier pour autoriser… » avec la même modale macOS.
5. **Given** un dossier autorisé mais écriture des notes non activée, **When** le menu propose l’activation, **Then** c’est l’équivalent du bouton et de la modale existants ; désactiver reste dans le menu application comme aujourd’hui, ou une entrée miroir si le produit le regroupe ici sans retirer le menu principal.
6. **Given** une différence Culling / fichier sans conflit de synchronisation bloquant, **When** « Reprendre la note du fichier » est pertinent, **Then** l’entrée reste disponible comme `releaseNote()` aujourd’hui.
7. **Given** une différence nécessitant résolution, **When** la personne doit choisir d’écrire Culling ou de reprendre le fichier, **Then** ces deux choix restent accessibles (menu de résolution ou entrées équivalentes au menu « Résoudre » actuel), avec les bonnes sources « Fichier » / « Sidecar » / « Image ».
8. **Given** une sélection multiple (deux photos ou plus), **When** le panneau groupe remplace le panneau d’une photo, **Then** les étoiles groupées gardent leur comportement ; les actions d’écriture fichier restent absentes du groupe comme aujourd’hui.

---

### User Story 4 - Détail et accessibilité (Priority: P2)

La personne active un bouton ⓘ (clic et clavier) pour lire l’explication longue : provenance, écart avec le fichier, détail d’échec, sidecar non modifié, fichier périmé depuis l’écriture, etc. Les infobulles au survol ne sont pas le seul moyen d’accès.

**Why this priority**: Les textes courts tiennent dans un panneau étroit ; le détail doit rester découvrable pour VoiceOver et clavier.

**Independent Test**: Tabulation atteint ⓘ ; Entrée ouvre un panneau ou une feuille ; Échap ferme et rend le focus au bouton ⓘ. Le menu « … » a un nom accessible explicite (« Options de la note »).

**Acceptance Scenarios**:

1. **Given** un statut avec texte détaillé déjà produit par `selectedFileWriteCaption` ou équivalent, **When** la personne active ⓘ, **Then** elle voit ce détail (ou sa forme lisible structurée), pas seulement la ligne courte.
2. **Given** ⓘ ouvert, **When** la personne appuie sur Échap, **Then** le panneau se ferme et le focus revient au déclencheur.
3. **Given** le menu « … », **When** un lecteur d’écran lit le contrôle, **Then** le libellé est « Options de la note » (ou équivalent validé dans les contrats).
4. **Given** chaque étoile, **When** elle reçoit le focus ou VoiceOver, **Then** le libellé indique la valeur et, pour la première étoile quand la note vaut 1, mentionne l’action de retrait de note.
5. **Given** un panneau d’aperçu à largeur minimale (colonne ~340 pt), **When** les libellés sont longs, **Then** la ligne de titre ne chevauche pas les étoiles ni le menu ; le statut peut passer sur plusieurs lignes sans masquer les étoiles.

---

### User Story 5 - Essais et captures des états (Priority: P2)

Les tests automatisés couvrent la parité des étoiles, les statuts et le menu. Des captures documentent les principaux états visuels.

**Why this priority**: La refonte est fragile sur la synchronisation ; la constitution demande des essais proportionnés et une distinction claire auto / manuel / non vérifié.

**Independent Test**: Suite ciblée verte sur la logique de statut et les clics d’étoiles ; captures générées seulement avec la variable d’environnement dédiée, comme la slice 035.

**Acceptance Scenarios**:

1. **Given** les scénarios 0→1→sans note et 3→1→sans note, **When** les tests s’exécutent, **Then** ils passent sur des données temporaires.
2. **Given** une intention « sans note », **When** l’écriture est déclenchée, **Then** les tests vérifient l’absence d’écriture de rejet (−1).
3. **Given** les cas de conflit et sidecar, **When** les tests de présentation s’exécutent, **Then** les libellés de résolution nomment la bonne source.

---

### Edge Cases

- Sélection multiple avec notes mélangées : étoiles en état « mixte », pas de fraction, pas d’écriture fichier dans ce panneau.
- Comparaison ou vue agrandie : les règles actuelles de qui reçoit la note (photo sélectionnée / active) restent.
- Écriture en vol sur la photo : menu et statut ne promettent pas un succès ; annulation reste proposée quand c’est sûr aujourd’hui.
- Journal d’écriture vérifiée alors qu’un conflit de synchronisation est actif : le statut principal reste « conflit » ou « différent », pas « écrit dans le fichier ».
- Sidecar qui contredit l’image : résolution nomme Image et Sidecar comme la carte actuelle.
- Messages liés à la décision digiKam (`PickNoticeView`) : ils restent sous la zone décision, pas dans la section Note.
- Les grandes légendes de la maquette (« ÉCRITURE CONFIRMÉE », flèche « 2e clic ») sont des annotations : elles ne figurent pas dans l’application.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: La section Note DOIT afficher une ligne d’en-tête : titre « Note », cinq étoiles cliquables, menu « … » aligné à droite.
- **FR-002**: La fraction textuelle « N / 5 » NE DOIT PLUS apparaître dans l’inspecteur (aperçu une photo et panneau groupe pour les étoiles).
- **FR-003**: Sous les étoiles, une ligne de statut courte DOIT inclure une icône et un libellé principal dérivé de la table des contrats `contracts/statuts.md`.
- **FR-004**: Un bouton ⓘ DOIT ouvrir le détail (clic et clavier) ; le détail NE DOIT PAS reposer uniquement sur le survol.
- **FR-005**: Les actions secondaires listées dans `contracts/actions.md` DOIVENT être dans le menu « Options de la note », avec les mêmes conditions de disponibilité qu’aujourd’hui pour les boutons et menus équivalents.
- **FR-006**: Les étoiles de l’inspecteur DOIVENT appliquer les mêmes règles de bascule que les vignettes (`ThumbnailStarClick` : reclic sur 1 retire la note ; depuis une note > 1, clic sur 1 donne 1 puis reclic retire).
- **FR-007**: Retirer la note signifie « sans note » dans Culling ; l’écriture associée suit les chemins existants (effacement autorisé, pas de rejet).
- **FR-008**: Les accords d’écriture, formats pris en charge, déduplication, détection de changement externe, restauration et file d’écriture NE DOIVENT PAS changer de sémantique.
- **FR-009**: La résolution de conflit de note DOIT conserver les deux voies : écrire la note Culling dans le fichier, reprendre la note du fichier ou du sidecar, avec libellés adaptés à la source.
- **FR-010**: Les raccourcis clavier 0–5 et le menu global d’activation d’écriture des notes DOIVENT rester fonctionnels.
- **FR-011**: Le style DOIT rester cohérent avec l’inspecteur : fond sombre chaud, texte ivoire, étoiles cuivre/pêche, séparateurs discrets, zones cliquables confortables (minimum ~28 pt pour menu et ⓘ).
- **FR-012**: Échap DOIT fermer le menu contextuel ouvert, le panneau ⓘ, et ramener le focus au déclencheur.
- **FR-013**: Les tests listés dans `quickstart.md` et les contrats DOIVENT être planifiés ; captures hors écran uniquement sur opt-in, comme la slice 035.

### Key Entities

- **Note affichée (`DisplayedNote`)**: étoiles 1–5, sans note, ou à vérifier ; provenance Culling, fichier ou sidecar ; drapeau « diffère du fichier ».
- **État d’écriture fichier (`FileWriteRecord` / `FileWriteKind`)**: local, pending, verified, failed, avec raison d’échec éventuelle.
- **Synchronisation (`RatingSyncState` / `RatingRelation`)**: synced, needsWrite, conflict, unreadable, unsupported.
- **Ligne de statut compacte**: couple icône + libellé court + référence vers détail long.
- **Menu options**: entrées miroir des actions aujourd’hui sur `FileWriteRow`, carte de différence et commandes de résolution.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: En essai manuel sur une photo JPEG autorisée, une personne peut noter, voir l’attente puis le succès vérifié, et annuler l’écriture, sans plus d’étapes qu’avant la refonte.
- **SC-002**: Les parcours 0→1→sans note et 3→1→sans note passent en tests automatisés sur données synthétiques.
- **SC-003**: Aucun des sept types d’état de la table `contracts/statuts.md` ne partage un libellé trompeur avec un autre type (revue de libellés dans la checklist).
- **SC-004**: Sur largeur minimale de la colonne d’aperçu, aucun chevauchement des étoiles et du menu dans les tests de disposition.
- **SC-005**: VoiceOver peut atteindre étoiles, menu et ⓘ sans piège de focus (vérifié au quickstart, distinct des tests auto).

## Assumptions

- La refonte ne déplace pas le bloc « Votre décision » ni les sections compactes de la slice 035.
- Le panneau groupe conserve les étoiles sans bande d’écriture fichier ; seul le mode compact une photo reçoit statut, ⓘ et menu complets.
- Les textes courts peuvent condenser mais doivent rester en français, alignés sémantiquement sur `DecisionRatingCopy`, `FileWriteCopy` et `NoteFilterText`.
- [`Maquette/droite-compact.png`](../../Maquette/droite-compact.png) prime pour la disposition de la section Note ; elle montre deux états alternatifs (écriture confirmée vs format non pris en charge), pas deux blocs simultanés.
- Aucune nouvelle capacité d’écriture (formats, sidecar, export) n’est introduite.

## Périmètre exclu

- Modifier les règles de synchronisation dans `CullingCore` ou les accords constitutionnels d’écriture.
- Changer le comportement des étoiles des vignettes (déjà livré).
- Ajouter des annotations de maquette dans l’UI (légendes « ÉCRITURE CONFIRMÉE », flèche « 2e clic »).
- Implémenter dans cette commande : seulement spécification, plan, tâches et contrats.