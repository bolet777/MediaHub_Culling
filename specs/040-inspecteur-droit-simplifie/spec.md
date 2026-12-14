# Feature Specification: Inspecteur droit simplifié

**Feature Branch**: `040-inspecteur-droit-simplifie` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-07

**Status**: Draft

**Input**: Réduire la hauteur, les répétitions et le bruit visuel du panneau droit, sans retirer aucune fonction des slices 035 à 039. Les gestes de tri restent immédiatement accessibles ; les détails et les réglages secondaires apparaissent à la demande. **Référence de disposition et de hiérarchie** : [`Maquette/decision.png`](../../Maquette/decision.png). **Palette et style** : [`Maquette/maquette2.png`](../../Maquette/maquette2.png), thème existant (`Theme.swift`), repères de la slice 038. Le fait que cette slice soit une **refonte de présentation** est une contrainte, pas un détail : aucune extension de format, aucune modification de métadonnées, aucune nouvelle règle de synchronisation.

**Correspondance des commandes** : chaque commande actuelle de l’inspecteur a sa destination dans [contracts/correspondance.md](contracts/correspondance.md). C’est le contrôle « aucune fonction ne disparaît ».

## Clarifications

### Session 2026-12-07

- Q: Le bouton d’agrandissement de la maquette est-il une nouvelle fonction ? → A: Non. Il présente la commande existante d’ouverture de la vue agrandie (Espace, double-clic dans la grille). Mêmes gardes, même effet, y compris la réduction à la photo principale quand plusieurs photos sont sélectionnées, qui est dite dans son aide. La vue agrandie continue de suivre le fichier consulté.
- Q: Où va « Ajouter la sélection à une collection… » du panneau de groupe, la section Collections n’existant pas en sélection multiple ? → A: Le « + » de la ligne Collections. En sélection multiple, la ligne est présente avec ce « + » (même menu, même effet) et sans compteur ; son contenu déplié reprend la phrase existante « Sélectionnez une seule photo pour la retirer d’une collection. ». Aucun retrait groupé n’est ajouté.
- Q: Les trois boutons de décision et les étoiles prennent-ils le focus de tabulation ? → A: **Oui (révisé le 2026-12-07, ajustement avant implémentation ; remplace la réponse « Non, comme aujourd’hui »).** Les raccourcis de la grille (P, R, X, U, 1–5, 0) restent inchangés et n’agissent que si la grille est le premier répondeur ; mais décisions, étoiles, gomme, menus et réglages sont aussi atteignables par Tab, par VoiceOver (un arrêt par étoile), avec un focus visible. Gestion du focus et retour à la grille : [contracts/focus.md](contracts/focus.md).
- Q: Que fait le menu « … » de l’en-tête quand une photo seule n’a aucune action secondaire ? → A: Il est absent. Aucun menu vide n’est affiché. Pour un couple, il porte « Afficher séparément » ou « Revenir au regroupement ». Les commandes « Voir le JPEG » et « Voir le DNG » sont le sélecteur, pas le menu.
- Q: « Une ancienne écriture ne doit pas produire un statut de réussite trompeur » : où est le risque dans l’existant ? → A: [research.md](research.md), section 5. Le libellé court « Écrite dans le fichier » est choisi dès que la relecture concorde avec la dernière écriture vérifiée, même quand le détail dit que le fichier a changé depuis ou que son état n’est pas confirmé. Le nouveau statut court ne dit « Écrite dans le fichier » que pour une écriture vérifiée **et** sur un fichier inchangé depuis.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Un en-tête qui dit qui est la photo, sans se répéter (Priority: P1)

Sélectionner une photo montre en tête son nom une seule fois, un aperçu plus bas qui la montre entière, et une ligne compacte de format, taille et date. Le panneau est nettement moins haut qu’avant.

**Why this priority**: C’est la plus grande part de la hauteur gagnée, et la première chose vue à chaque sélection.

**Independent Test**: Une photo JPEG seule, panneau à 340 pt : le nom n’apparaît qu’une fois, l’aperçu fait environ 184 pt de haut, la photo portrait comme paysage est entière, et la ligne « JPEG · 10,8 Mo · 7 déc. 2026 » est unique. Un fichier au nom très long reste sur deux lignes au plus.

**Acceptance Scenarios**:

1. **Given** une photo seule, **When** elle est sélectionnée, **Then** l’en-tête montre son nom de fichier une fois (deux lignes au plus, troncature au milieu, texte sélectionnable, nom complet en aide), et aucun autre endroit de l’état normal ne le répète.
2. **Given** une photo portrait ou paysage, **When** l’aperçu est chargé, **Then** la photo est entière, sans recadrage, dans une boîte de **proportion** 300 : 184 (ratio 0,61 de la maquette) et de largeur égale au contenu de la colonne (300 pt à 340 pt de panneau), centrée sur le fond carte. 300 × 184 pt est une **référence de disposition**, pas une largeur fixe : à un panneau plus étroit la boîte rétrécit avec la colonne en gardant sa proportion, sans débordement.
3. **Given** l’aperçu affiché, **When** la personne demande la vue agrandie (Espace, double-clic dans la grille, ou le bouton d’agrandissement), **Then** la vue agrandie s’ouvre comme aujourd’hui, sur le fichier consulté.
4. **Given** une photo seule, **When** la ligne compacte est lue, **Then** elle dit le format, la taille et la date de modification du fichier, sans le mot « présent » ni le nom.
5. **Given** une photo indisponible ou illisible, **When** elle est sélectionnée, **Then** l’état est dit explicitement (message existant, icône), l’en-tête et la décision restent présents, et rien d’autre n’est choisi à sa place.
6. **Given** aucune photo sélectionnée, **When** la fenêtre est affichée, **Then** la colonne droite est entièrement absente, sans espace réservé ni séparateur (règle de la slice 035 inchangée).

---

### User Story 2 - Un couple DNG+JPG, deux fichiers, un seul inspecteur (Priority: P1)

Pour un couple, l’en-tête montre le nom commun, le badge « DNG + JPG » et « 2 fichiers » dépliable. Sous l’aperçu, un sélecteur **JPEG / DNG** change le fichier consulté sans changer l’entrée sélectionnée ni la cible des actions. Les détails dépliés donnent les noms complets, formats, tailles, disponibilités et les commandes de séparation et de regroupement.

**Why this priority**: Le couple est la forme la plus verbeuse de l’inspecteur actuel (deux noms, deux formats, deux « présent », un libellé « Consulté », trois boutons). C’est là que la répétition est la plus coûteuse.

**Independent Test**: Un couple sélectionné : un seul nom commun, le badge, « 2 fichiers » replié. « DNG » dans le sélecteur ouvre l’image du DNG (ou son échec, jamais celle du JPEG) ; la sélection et la cible n’ont pas bougé ; aucun fichier n’a été écrit. Déplier « 2 fichiers » montre les deux noms complets, formats, tailles, disponibilités et « Afficher séparément ».

**Acceptance Scenarios**:

1. **Given** un couple groupé, **When** il est sélectionné, **Then** l’en-tête montre le nom commun (nom du JPEG sans extension), le badge « DNG + JPG » et « 2 fichiers » replié, et le sélecteur JPEG / DNG est sous l’aperçu avec JPEG sélectionné.
2. **Given** le sélecteur, **When** la personne choisit DNG, **Then** l’aperçu, la ligne compacte et la vue agrandie ouverte ou à ouvrir suivent le DNG ; l’entrée sélectionnée, la sélection et la cible des actions sont identiques avant et après ; la valeur lue par un lecteur d’écran est « Consulté : DNG ».
3. **Given** un DNG qui ne se décode pas, **When** DNG est consulté, **Then** l’aperçu dit l’échec de ce fichier (message existant), le JPEG n’est pas présenté comme son rendu, et choisir JPEG restaure l’image du JPEG.
4. **Given** « 2 fichiers » déplié, **When** il est lu, **Then** il liste pour chaque membre le nom complet, le format, la taille, la disponibilité (présent, illisible ou indisponible) et propose « Afficher séparément ».
5. **Given** un couple affiché séparément (deux entrées) dont les deux fichiers sont liés, **When** l’un est sélectionné, **Then** il est une photo seule, sans badge, avec « 2 fichiers · séparés » dépliable qui offre « Revenir au regroupement ».
6. **Given** un couple dont un membre manque ou est indisponible, **When** il est sélectionné, **Then** « DNG manquant », « JPEG manquant » ou la disponibilité est écrit sans qu’il faille déplier, et rien n’est transféré à l’autre membre.
7. **Given** un couple dont un membre a été écrit, **When** le bilan existe, **Then** il reste visible sous la zone Note, par fichier (« JPEG écrit · DNG : dans Culling uniquement »), jamais comme une réussite globale.
8. **Given** le menu « … » de l’en-tête, **When** il est ouvert sur un couple, **Then** il propose « Afficher séparément » (ou « Revenir au regroupement » en affichage séparé) ; l’ouvrir n’écrit rien.

---

### User Story 3 - Une décision compacte et lisible (Priority: P1)

Un titre « Décision » avec une gomme à droite, puis trois boutons bas sur une ligne (Conserver, À revoir, Rejeter) avec leurs symboles. Le bouton actif suffit à dire la décision. La ligne redondante « Conservée » disparaît.

**Why this priority**: C’est le geste de tri principal. Il doit rester immédiat, tenir sur une ligne et ne rien perdre en lisibilité.

**Independent Test**: Une photo « Conservée » : le bouton Conserver est actif, aucune ligne « Conservée » n’est affichée, la valeur accessible du groupe est « Conservée ». La gomme remet « Sans décision ». Sur un couple aux décisions différentes, aucun bouton n’est actif et la ligne « Décisions variées : … » reste.

**Acceptance Scenarios**:

1. **Given** une photo sans décision, **When** la zone Décision est lue, **Then** aucun bouton n’est actif, la gomme est inactive et sa valeur accessible est « Sans décision ».
2. **Given** une décision posée, **When** elle est lue, **Then** le bouton correspondant est actif (contour, graisse et marque active conformes à `DecisionChoiceStyle`, sans s’en remettre à la seule teinte) et aucune ligne textuelle ne répète la décision.
3. **Given** la gomme, **When** la personne l’active, **Then** la décision est retirée comme aujourd’hui (« Sans décision », raccourci U), et son nom accessible est « Retirer la décision ».
4. **Given** les trois boutons, **When** le panneau fait 340 pt, **Then** ils tiennent sur une ligne, à largeur égale, hauteur d’au moins 36 pt, avec symbole et libellé lisibles ; le raccourci n’est plus sur la face du bouton mais dans l’aide et le libellé accessible (« Conserver, raccourci P »).
5. **Given** une taille de texte ou une préférence d’accessibilité qui ne laisse pas assez de place, **When** les boutons sont rendus, **Then** ils passent à symbole au-dessus du libellé et grandissent en hauteur ; ils ne tronquent pas le libellé sous 85 % de sa taille.
6. **Given** une sélection multiple ou un couple dont les décisions diffèrent, **When** la zone est lue, **Then** aucun bouton n’est actif et la ligne « Décisions variées : conservées 1 · rejetées 1 » reste visible. Si elles sont toutes identiques, le bouton correspondant est actif et la ligne n’est pas répétée.
   *Amendement (correctif du 2026-12-14)* : pour une prise JPEG + DNG sélectionnée seule dont les deux fichiers n'ont pas la même décision, le bouton de la décision de la prise elle-même (celle du badge de la vignette, soit l'identité JPEG) reste actif et la ligne « Décisions variées » reste visible. Une sélection de plusieurs entrées garde la règle ci-dessus (aucun bouton actif). Si seul le DNG a une décision, aucun bouton n'est actif, comme la vignette.
7. **Given** un avertissement ou une action sur la décision écrite dans l’image (`PickNotice` : conflit, enregistrer, réessayer, illisible, invalide), **When** il existe, **Then** il reste affiché sous les boutons avec ses actions ; il n’est pas replié.
8. **Given** les raccourcis P, R, X, U, **When** ils sont utilisés, **Then** leur effet, leurs gardes et l’avance automatique sont inchangés.

---

### User Story 4 - Une note compacte, honnête sur l’état du fichier (Priority: P1)

La section Note garde son titre, ses cinq étoiles, son menu « … » et son statut court avec ⓘ. Le statut court ne dit plus « Écrite dans le fichier » pour une écriture ancienne que le fichier a dépassée.

**Why this priority**: La compacité ne doit pas faire perdre la confiance dans l’état d’écriture. Le risque de statut trompeur est identifié dans l’existant.

**Independent Test**: JPEG écrit et vérifié, relu concordant, fichier inchangé : « Écrite dans le fichier ». Même cas, fichier modifié depuis : un statut distinct, qui ne contient pas « Écrite dans le fichier », avec l’action utile dans le menu. Clic sur 1 étoile, puis reclic sur 1 : sans note. Aucun test n’écrit sur une simple ouverture de menu.

**Acceptance Scenarios**:

1. **Given** une photo seule, **When** la zone est lue, **Then** une ligne porte « Note », cinq étoiles cliquables et un menu « … » nommé « Options de la note » ; dessous, un statut court avec icône, et ⓘ quand un détail existe.
2. **Given** une note de 3, **When** la personne clique la première étoile, **Then** la note devient 1 ; un nouveau clic sur la première étoile retire la note (« Sans note », jamais un rejet). Un clic sur 1 depuis aucune note donne 1, puis reclic sur 1 donne aucune note.
3. **Given** l’état de la note, **When** le statut court est affiché, **Then** il suit la table de [contracts/note.md](contracts/note.md), qui reprend les statuts de la slice 037 et y ajoute l’état « fichier modifié depuis l’écriture ».
4. **Given** une écriture vérifiée sur un fichier que la bibliothèque voit modifié depuis, ou dont l’état n’est pas confirmé, **When** le statut est affiché, **Then** il ne dit pas « Écrite dans le fichier » ; il dit que le fichier a changé depuis l’écriture ou que son état n’est pas confirmé, et le détail ⓘ garde la phrase existante.
5. **Given** un conflit, une différence, un échec, une relecture différente, un sidecar qui garde une autre note, ou une note « à vérifier », **When** le statut est affiché, **Then** il est visible en permanence avec une icône et une teinte d’attention, et le menu « … » porte une marque d’attention ; la résolution reste dans le menu.
6. **Given** les actions de la slice 037 (écrire, réessayer, annuler l’écriture, choisir le dossier, activer, désactiver, reprendre la note du fichier, résoudre), **When** le menu est ouvert, **Then** elles y sont avec leurs conditions actuelles, leurs libellés actuels et les mêmes confirmations. Ouvrir le menu n’écrit rien.
7. **Given** une sélection multiple ou un couple, **When** la zone est lue, **Then** les étoiles gardent leur comportement (état mixte sans fraction, clic qui applique à la cible), le statut court est la phrase de groupe actuelle, le menu offre « Sans note » et « Reprendre la note du fichier » aux mêmes conditions, et aucune action d’écriture de fichier n’y figure.
8. **Given** un couple dont un membre a été écrit, **When** le bilan par fichier existe, **Then** il est affiché sous le statut et ne dit jamais que le DNG a été écrit ni que le couple l’est en entier.

---

### User Story 5 - Quatre sections compactes, dans l’ordre (Priority: P2)

Sous la note : **Mots-clés**, **Collections**, **Personnes**, **Détails techniques**, avec chevrons, résumés, pastilles, « +N », compteurs et « + » comme aujourd’hui. Plusieurs sections s’ouvrent à la fois et gardent leur état pendant la navigation.

**Why this priority**: La structure existe déjà (035, 036). Il faut la remettre dans l’ordre voulu et garder tous ses comportements.

**Independent Test**: Les quatre en-têtes sont dans l’ordre demandé. Ouvrir Mots-clés et Détails techniques ensemble, changer de photo trois fois : les deux restent ouvertes. Le « + » des mots-clés ouvre le sélecteur livré en 036 ; le « + » des collections ouvre le menu livré ; Personnes n’a pas de « + ».

**Acceptance Scenarios**:

1. **Given** une photo, **When** les sections sont lues, **Then** l’ordre est Mots-clés, Collections, Personnes, Détails techniques.
2. **Given** les sections fermées, **When** elles sont lues, **Then** les pastilles, « +N », compteurs (y compris 0 quand il est vrai), marques d’avertissement et phrases de lecture sont ceux déjà livrés ; un zéro n’est pas affiché quand la lecture est à venir, non lue ou incomplète.
3. **Given** le « + » des mots-clés, **When** il est activé, **Then** il ouvre le sélecteur d’association de la slice 036, avec consultation, ajout, création et écriture selon l’accord distinct ; il ne déplie ni ne replie la section.
4. **Given** le « + » des collections, **When** il est activé, **Then** il ouvre le menu des collections manuelles (déjà-membre inactif, « Nouvelle collection… ») ; il ne déplie rien.
5. **Given** la section Personnes, **When** elle est lue, **Then** elle n’a ni « + » ni fonction d’association de personnes.
6. **Given** Détails techniques ouverte, **When** elle est lue, **Then** elle contient, aux mêmes conditions, les mesures, la mention de portée, « Détails du calcul » (repliage intérieur mémorisé), l’action de lecture (« Lire les indicateurs » / « Recalculer les indicateurs » / « Lecture en cours… »), « Annuler la lecture », la progression et les refus ; sa cible reste la sélection entière.
7. **Given** plusieurs sections ouvertes, **When** la photo, la bibliothèque, le tri ou l’affichage changent, **Then** l’état de dépliage est conservé comme en slice 035 (mémoire de la fenêtre, perdue au relancement).
8. **Given** une sélection multiple, **When** la ligne Collections est lue, **Then** elle porte le « + » du menu « Ajouter la sélection à une collection… » sans compteur, avec la phrase existante dans son contenu déplié.

---

### User Story 6 - Avance automatique visible, réglages à la demande (Priority: P2)

« Avance automatique » est en pied de panneau, avec un interrupteur qui reprend exactement le comportement « Passer à la photo suivante après une décision ». « Calculer à la sélection » passe dans « Réglages », derrière une commande discrète.

**Why this priority**: L’avance automatique influence chaque décision ; le calcul automatique est un réglage rare. Les deux doivent garder leur valeur et leur règle.

**Independent Test**: Activer « Avance automatique », décider : la photo suivante est sélectionnée (jamais après « Sans décision »). Pendant une comparaison ou avec deux photos, l’interrupteur est inactif avec son explication. Ouvrir Réglages : « Calculer à la sélection » y est, avec sa valeur actuelle, et la changer persiste. Aucune préférence n’est réinitialisée.

**Acceptance Scenarios**:

1. **Given** une sélection, **When** le pied est lu, **Then** « Avance automatique » et son interrupteur sont visibles sans défilement, même sections ouvertes, séparés du contenu par un filet discret.
2. **Given** l’interrupteur, **When** il est basculé, **Then** la préférence existante (`advanceAfterDecision`) change, avec les mêmes effets, les mêmes inhibitions (comparaison, sélection multiple) et la même phrase d’aide complète (« Après « Conserver », « À revoir » ou « Rejeter », la photo suivante est sélectionnée… »).
3. **Given** « Réglages », **When** il est activé, **Then** une feuille légère s’ouvre avec « Calculer à la sélection », sa valeur actuelle, et son aide ; le basculer change la préférence existante, avec le comportement de la slice 015 ; Échap la ferme et rend le focus à la commande « Réglages de l’inspecteur ».
4. **Given** une valeur déjà choisie avant la mise à jour, **When** l’application est lancée, **Then** les deux préférences ont la valeur qu’elles avaient, sans migration.
5. **Given** l’interrupteur ou « Calculer à la sélection » inactif ou actif, **When** une sélection change ou une décision est prise, **Then** rien n’a changé par rapport à avant cette slice.

---

### User Story 7 - Tous les états, sans commande inaccessible (Priority: P2)

Photo seule, couple concordant ou divergent, sélection multiple, photo indisponible ou illisible, lecture en cours, erreur, conflit, écriture en attente, aucune sélection : chacun a une présentation définie. Le panneau défile sans masquer de commande, tient à 340 pt, et se commande au clavier.

**Why this priority**: Une refonte compacte échoue le plus souvent dans les états limites : noms longs, panneau étroit, textes d’accessibilité, focus perdu.

**Independent Test**: Pour chaque état de [contracts/etats.md](contracts/etats.md), une fenêtre hors écran à la largeur minimale montre toutes les commandes attendues, sans chevauchement, sans largeur qui déborde, et le pied reste visible.

**Acceptance Scenarios**:

1. **Given** l’un des états de [contracts/etats.md](contracts/etats.md), **When** le panneau est rendu à 340 pt, **Then** chaque commande attendue est présente, lisible et dans une zone d’au moins 28 × 28 pt ; aucune commande n’est tronquée au point d’être illisible.
2. **Given** un nom de fichier de 120 caractères ou un mot-clé très long, **When** le panneau est rendu, **Then** la largeur ne change pas et aucun contrôle n’est repoussé hors du panneau.
3. **Given** une fenêtre basse ou des sections ouvertes, **When** la personne défile, **Then** toutes les commandes sont atteignables et le pied « Avance automatique / Réglages » reste visible (il défile avec le contenu seulement si la fenêtre est trop basse pour lui laisser de la place).
4. **Given** le clavier, **When** la personne navigue, **Then** les commandes listées dans [contracts/accessibilite.md](contracts/accessibilite.md) sont atteignables avec un focus visible ; Échap ferme le menu ou la feuille ouverts le plus à l’intérieur et rend le focus à son déclencheur.
5. **Given** les icônes sans texte (gomme, « … » de l’en-tête, « … » de la note, ⓘ, agrandissement, Réglages, « + »), **When** un lecteur d’écran les lit, **Then** chacune a un libellé explicite : « Retirer la décision », « Options de la note », « Réglages de l’inspecteur », etc., listés dans le contrat.
6. **Given** une lecture en cours, un échec de lecture, un conflit ou une écriture en attente, **When** l’état est affiché, **Then** il est visible sans déplier, et sa présentation est celle du contrat des états.

---

### User Story 8 - Essais et captures des états (Priority: P3)

Des tests automatisés, des captures hors écran et un parcours réel sont définis séparément et ne se substituent pas les uns aux autres.

**Why this priority**: La constitution (principe VI) distingue tests, essais graphiques et limites non vérifiées. Une refonte d’interface expose à confondre « le test passe » avec « le panneau est utilisable ».

**Independent Test**: [tasks.md](tasks.md) liste les suites ciblées, la capture opt-in, le quickstart et la liste « non vérifié ». Aucun test n’ouvre une bibliothèque réelle.

**Acceptance Scenarios**:

1. **Given** les suites ciblées, **When** elles sont exécutées, **Then** elles couvrent chaque ligne de [contracts/correspondance.md](contracts/correspondance.md) par au moins une assertion de présence, de condition ou d’effet.
2. **Given** la capture opt-in (`CULLING_INSPECTOR_SNAPSHOT`), **When** elle est lancée, **Then** elle écrit des images hors écran des états du contrat sous `specs/040-inspecteur-droit-simplifie/captures/`, et elles ne sont pas présentées comme un essai réel.
3. **Given** une consultation, un changement de membre, l’ouverture d’un menu ou d’une feuille, **When** on compare le dossier de test et le catalogue, **Then** aucun fichier n’a changé et aucune écriture n’a été déclenchée.
4. **Given** le parcours de [quickstart.md](quickstart.md), **When** il est exécuté par une personne, **Then** il est consigné séparément dans `verification.md`, avec VoiceOver et les vrais DNG dans « non vérifié » tant qu’ils ne sont pas essayés.

---

### Edge Cases

- Nom de fichier très long, sans espace, avec caractères Unicode décomposés ; nom commun d’un couple très long.
- Photo portrait très haute, panorama très large, image minuscule : l’aperçu reste entier, sans agrandissement au-delà de la boîte.
- Couple dont le DNG est illisible, indisponible ou manquant ; couple dont le JPEG est illisible ; deux membres indisponibles.
- Couple aux décisions différentes, aux notes différentes, aux mots-clés différents ; couple dont une valeur est identique et l’autre non.
- Sélection de plusieurs couples et de fichiers seuls ; primaire = couple ; sélecteur JPEG / DNG qui n’agit que sur l’entrée principale.
- Fichier modifié depuis l’écriture ; écriture vérifiée alors qu’un conflit est actif ; sidecar qui contredit l’image ; échec non répétable (format refusé, structure, changement externe).
- Décision `PickNotice` simultanée à une note en conflit : les deux restent visibles chacun dans sa zone.
- Largeur de panneau minimale avec texte agrandi ou gras : trois boutons de décision qui passent en symbole sur libellé.
- Focus dans une feuille (ⓘ, Réglages, sélecteur de mots-clés) quand la sélection change : la feuille se ferme ou suit la règle déjà livrée, sans choisir une autre photo.
- Comparaison ouverte, vue agrandie ouverte : l’inspecteur garde l’interrupteur inactif en comparaison et suit le fichier consulté.
- Sélection qui devient vide pendant qu’une section est ouverte : la colonne disparaît sans espace réservé, les états de dépliage sont conservés.
- Fenêtre 1 020 × 640 (minimum) : tout est atteignable par défilement.

## Requirements *(mandatory)*

### Functional Requirements

**Périmètre et préservation**

- **FR-001**: Aucune commande, statut, avertissement ou information de l’inspecteur actuel NE DOIT disparaître. [contracts/correspondance.md](contracts/correspondance.md) donne la destination de chacun ; une ligne sans destination est un défaut de la spécification.
- **FR-002**: La slice NE DOIT PAS étendre un format, modifier une métadonnée, ajouter une écriture, changer une règle de synchronisation, de filtrage, de sélection, de cible, d’avance, de zoom ou de raccourci, ni modifier le catalogue, les préférences ou les scripts.
- **FR-003**: Les textes déjà livrés (`FileWriteCopy`, `DecisionRatingCopy`, `NoteFilterText`, `CapturePairText`, `GroupActionText`, `TechnicalCopy`, `PickSyncText`, `KeywordFilterText`, `PeopleText`) sont réutilisés. Les seuls textes nouveaux sont ceux de [contracts/correspondance.md](contracts/correspondance.md), section « Textes nouveaux ou modifiés ».

**Identité et aperçu**

- **FR-004**: L’en-tête DOIT montrer, pour une photo seule, le nom de fichier (une fois) ; pour un couple groupé, le nom commun, le badge « DNG + JPG » et « 2 fichiers » dépliable ; pour une entrée d’un couple affiché séparément, son nom et « 2 fichiers · séparés » dépliable.
- **FR-005**: Les détails dépliés DOIVENT donner, pour chaque membre, le nom complet, le format, la taille, la disponibilité, et les commandes « Afficher séparément » / « Revenir au regroupement ». Un membre manquant ou indisponible DOIT rester écrit hors des détails.
- **FR-006**: Le menu « … » de l’en-tête DOIT porter les actions secondaires existantes du fichier ou du couple et NE DOIT PAS exister sans action.
- **FR-007**: L’aperçu DOIT occuper une boîte de largeur égale à celle du contenu (300 pt à 340 pt de panneau, référence 300 × 184 pt) et de proportion 300 : 184 à toute largeur, sans largeur fixe ni débordement, montrer la photo entière sans recadrage, et conserver l’ouverture dans la vue agrandie (Espace, double-clic, bouton d’agrandissement), qui suit le fichier consulté.
- **FR-008**: Pour un couple groupé, un sélecteur JPEG / DNG DOIT utiliser les commandes de consultation existantes, dire le membre consulté (libellé accessible « Consulté : JPEG » ou « Consulté : DNG »), et NE DOIT PAS changer l’entrée sélectionnée ni la cible. Il NE DOIT PAS présenter le JPEG comme le rendu du DNG.
- **FR-009**: La ligne compacte DOIT donner le format, la taille et la date de modification du fichier consulté. Elle NE DOIT PAS répéter le nom, ni « présent ».
- **FR-010**: Les erreurs de décodage, les indisponibilités, et les protections contre les chargements périmés DOIVENT rester ce qu’elles sont : l’image affichée est celle du fichier consulté, jamais d’une sélection précédente.

**Décision**

- **FR-011**: La zone DOIT s’intituler « Décision », porter une gomme « Retirer la décision » à droite du titre, et trois boutons bas sur une ligne (symbole et libellé), d’au moins 36 pt de haut.
- **FR-012**: Le bouton actif DOIT suffire à dire la décision, sans autre ligne textuelle quand elle est uniforme. Les décisions divergentes DOIVENT rester dites par la phrase « Décisions variées : … » existante et NE DOIVENT activer aucun bouton.
- **FR-013**: Les raccourcis de la grille et leurs gardes DOIVENT être inchangés, **sans rendre les décisions, les étoiles, la gomme et les réglages inaccessibles au clavier ni à VoiceOver** : ces commandes DOIVENT être atteignables par Tab (un arrêt par étoile), activables par Espace ou Retour, avec un focus visible et un libellé accessible. La gestion du focus (clic de souris, activation au clavier ou par VoiceOver, ouverture et fermeture de menus et de feuilles, changement de photo) et son retour à la grille sont définis par [contracts/focus.md](contracts/focus.md). Les raccourcis DOIVENT être découvrables par l’aide au survol, le libellé accessible et le rappel de raccourcis de la fenêtre, déjà livré.
- **FR-014**: Les avertissements et actions de la décision écrite dans l’image DOIVENT rester affichés sous la zone, pas repliés.

**Note**

- **FR-015**: La zone DOIT être celle de la slice 037 : « Note », cinq étoiles, menu « Options de la note », statut court, ⓘ. La parité des clics avec les vignettes (`ThumbnailStarClick`) DOIT être conservée.
- **FR-016**: Le statut court NE DOIT PAS annoncer une écriture réussie quand l’écriture est ancienne : écriture vérifiée mais fichier modifié depuis, ou état du fichier non confirmé. Le statut « Écrite dans le fichier » exige une écriture vérifiée, une relecture concordante, l’absence de conflit ou de différence, et un fichier inchangé depuis l’écriture.
- **FR-017**: Les statuts qui exigent une intervention (conflit, différence, échec, relecture différente, sidecar divergent, note « à vérifier », fichier modifié depuis l’écriture) DOIVENT avoir une présentation d’attention visible sans ouvrir de menu.
- **FR-018**: Toutes les actions de [contracts/note.md](contracts/note.md) DOIVENT rester disponibles aux mêmes conditions. Aucune ne s’exécute à l’ouverture d’un menu.
- **FR-019**: Les états mixtes, les sources image/sidecar, la déduplication d’écriture et la détection de conflit NE DOIVENT PAS changer.

**Organisation, réglages et pied**

- **FR-020**: Les sections DOIVENT être, dans l’ordre : Mots-clés, Collections, Personnes, Détails techniques. Leurs comportements (chevrons, résumés, pastilles, « +N », compteurs, « + », lecture, détails du calcul) DOIVENT être ceux de 035 et 036.
- **FR-021**: Aucune fonction d’association de personnes NE DOIT être ajoutée.
- **FR-022**: Plusieurs sections DOIVENT pouvoir être ouvertes à la fois ; l’état de dépliage DOIT être conservé pendant la navigation (mémoire de la fenêtre). Le dépliage « 2 fichiers » DOIT suivre la même règle.
- **FR-023**: « Avance automatique » DOIT être visible en pied de panneau, avec un interrupteur qui reprend la préférence, les inhibitions, l’explication et l’effet de « Passer à la photo suivante après une décision ».
- **FR-024**: « Calculer à la sélection » DOIT être dans « Réglages de l’inspecteur », derrière une commande discrète, avec sa préférence, son aide et son effet inchangés.

**Contextes et accessibilité**

- **FR-025**: Chaque état de [contracts/etats.md](contracts/etats.md) DOIT avoir la présentation décrite. Sans sélection, la colonne DOIT rester entièrement masquée.
- **FR-026**: Le format consulté NE DOIT PAS changer la cible des actions. Les règles de sélection, de filtrage et de cible (`actionTargetPhotoIDs`) DOIVENT rester celles de 011 et 039.
- **FR-027**: Pour les couples et les groupes, les bilans d’écriture DOIVENT rester par fichier. Le DNG NE DOIT JAMAIS être annoncé écrit, ni le couple écrit en entier quand un seul membre l’est.
- **FR-028**: Le panneau DOIT rester utilisable à 340 pt, sans élargir la fenêtre, sans cible interactive inférieure à 28 × 28 pt, sans défilement qui masque une commande, avec un focus visible, Échap qui ferme l’élément ouvert le plus intérieur et rend le focus à son déclencheur.
- **FR-029**: Les icônes sans texte DOIVENT porter un libellé explicite, dont « Retirer la décision », « Options de la note » et « Réglages de l’inspecteur » ([contracts/accessibilite.md](contracts/accessibilite.md)).
- **FR-033**: Chaque rapport d’écriture DOIT rester associé à sa **catégorie** (note, décision, mots-clés) et à **chaque fichier** concerné. Le rapport d’écriture d’une note d’un couple n’est montré que sous la note ; une décision ou un geste sur les mots-clés ne produit jamais un rapport affiché comme statut de note, et un bilan de décision ou de mots-clés n’est jamais présenté comme le statut de la note. « JPEG écrit » exige une écriture vérifiée **et** un fichier inchangé depuis (FR-016).
- **FR-034**: Un menu qui n’a aucune action disponible et aucune information utile à montrer (menu « … » de l’en-tête, menu « Options de la note », « + » sans cible) NE DOIT PAS être affiché ; aucune entrée inactive « Aucune action disponible » ne remplace un menu absent. Un menu qui porte une action ou une alerte nécessaire reste visible.
- **FR-030**: Aucun geste de consultation, de changement de membre, de dépliage, ni aucune ouverture de menu ou de feuille NE DOIT écrire un fichier ni le catalogue de décisions, de notes ou de mots-clés.
- **FR-031**: Le style DOIT reprendre `Theme` : fond sombre chaud, texte ivoire, accent cuivre, séparateurs discrets, et le bronze des repères de la slice 038. Aucune couleur nouvelle hors de `Theme` et de `DecisionMarkStyle`.
- **FR-032**: Les essais DOIVENT distinguer tests automatisés, captures hors écran et parcours réel. Ils DOIVENT utiliser des fichiers et des catalogues temporaires. La compacité NE DOIT PAS être validée en réduisant une zone cliquable ou la lisibilité.

### Key Entities

- **Contexte d’inspecteur**: photo seule, couple groupé, membre d’un couple séparé, ou groupe (sélection multiple). Dérivé de la sélection, des entrées publiées et de la relation de couple. Il ne persiste pas.
- **En-tête**: titre (nom ou nom commun), badge, ligne « 2 fichiers », menu secondaire.
- **Aperçu compact et sélecteur de membre**: boîte d’aperçu, fichier consulté, ligne compacte, sélecteur JPEG / DNG, bouton d’agrandissement.
- **Décision compacte**: décision affichée (aucune, une, divergente), état de la gomme, avertissement de la décision écrite.
- **Note compacte**: étoiles, statut court, détail, menu d’options, repère d’attention. Réutilise `DisplayedNote`, `FileWriteRecord`, `RatingSyncState`.
- **Sections**: Mots-clés, Collections, Personnes, Détails techniques et leur dépliage (`EtatDepliage`, plus « 2 fichiers »).
- **Pied et réglages**: « Avance automatique » (préférence), « Réglages » (feuille qui porte « Calculer à la sélection »).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: La hauteur idéale de l’inspecteur (contenu et pied) est mesurée **à largeur, sélection, contenu et état de dépliage identiques** à la mesure de référence ([baseline.md](baseline.md), 749 pt pour une photo JPEG seule à 340 pt, sections fermées, sans décision, note vide) ; la cible est au plus 70 % de cette valeur (524 pt). Elle n’est **jamais** atteinte en masquant une alerte, un conflit, une erreur ou une action nécessaire, ni en réduisant une cible, une police ou la lisibilité. Si la cible n’est pas atteinte dans ces conditions, le résultat mesuré est consigné tel quel dans `verification.md`.
- **SC-002**: Dans l’état normal d’une photo seule, le nom de fichier apparaît une fois, le format une fois, et le mot « présent » zéro fois. Pour un couple replié, le nom commun apparaît une fois ; aucun nom de membre n’est visible avant le dépliage.
- **SC-003**: Les trois boutons de décision tiennent sur une ligne à 340 pt, au moins 36 pt de haut, 88 pt de large chacun, sont atteignables au clavier, et chacun a un libellé accessible qui contient son raccourci.
- **SC-004**: 100 % des lignes de [contracts/correspondance.md](contracts/correspondance.md) sont couvertes par une assertion automatisée de présence, de condition ou d’effet.
- **SC-005**: Pour chaque état de [contracts/etats.md](contracts/etats.md), le rendu hors écran à la largeur minimale n’a ni chevauchement, ni contrôle hors du panneau, ni variation de largeur de la fenêtre ou de la colonne.
- **SC-006**: Choisir JPEG puis DNG puis JPEG sur un couple laisse la même entrée sélectionnée, la même cible d’actions, aucun fichier modifié et aucune ligne écrite dans `cull_decision`, `cull_rating`, `cull_keyword`, `cull_file_write` ni `cull_capture_pair`.
- **SC-007**: Une écriture vérifiée suivie d’une modification du fichier n’affiche jamais le statut court « Écrite dans le fichier ».
- **SC-008**: Aucune cible interactive de l’inspecteur ne mesure moins de 28 × 28 pt, ni plus petite qu’avant la slice.
- **SC-009**: Les préférences `advanceAfterDecision` et celle du calcul automatique ont, après la mise à jour, la valeur qu’elles avaient, sans migration ; leur effet est celui des tests existants (015, 002).
- **SC-010**: Après vérification, les essais non faits (VoiceOver, vraies photos, parcours réel) sont écrits comme « non vérifié » dans `verification.md`, et non reportés comme faits.

## Assumptions

- **Panneau 340 pt, fenêtre minimale 1 020 × 640** : inchangés (035). La boîte d’aperçu de 300 × 184 pt vient du ratio de [`Maquette/decision.png`](../../Maquette/decision.png) (452 × 277 px) appliqué au contenu de 300 pt : c’est une **référence de disposition** ; la boîte garde sa proportion et suit la largeur du contenu (panneau étroit compris).
- **Date** : la date affichée est la date de modification du fichier, comme aujourd’hui, au format abrégé de la maquette (« 7 déc. 2026 »). Ce n’est pas une date de prise de vue.
- **Tabulation et focus** : voir Clarifications et [contracts/focus.md](contracts/focus.md). Décisions, étoiles, gomme, menus, interrupteur et réglages sont atteignables au clavier et à VoiceOver. Un clic de souris rend le clavier à la grille ; une activation au clavier ou par VoiceOver laisse le focus sur la commande, sauf si la commande disparaît (changement de photo), auquel cas la grille le reprend. Ce qui ne peut pas être établi hors d’un essai réel est consigné comme réserve.
- **Aucun accord d’écriture n’est modifié** : les accords de notes, de décisions et de mots-clés, leurs menus de la barre d’application et leurs modales restent ceux livrés.
- **Les captures d’écran sont hors écran** : elles ne prouvent ni le rendu réel d’une fenêtre ni VoiceOver.
- **Dépliage** : mémoire de la fenêtre, perdue au relancement, comme en 035. Aucune persistance nouvelle.
- **Tests existants** : ceux dont l’assertion porte sur une disposition qui change (ordre des sections, présence de « Options », libellé « Sans décision, raccourci U », ligne d’état) sont adaptés parce que la règle change, et chaque changement est consigné dans `verification.md`. Aucune assertion n’est affaiblie pour faciliter la livraison.

## Hors périmètre

- Étendre un format, écrire dans un DNG, créer un sidecar, modifier une métadonnée, ajouter une règle de synchronisation, de filtre ou de collection.
- Ajouter une association de personnes, un retrait groupé de collections, une suppression de fichier.
- Modifier la grille, les vignettes, la barre latérale, l’en-tête de grille, la vue agrandie, la comparaison (le bandeau technique de la comparaison garde sa ligne), `Theme.swift`, `FilterCriteria`, le catalogue, `Scripts/`.
- Persister le dépliage au relancement.
- Installer l’application, la lancer sur une bibliothèque personnelle, ou commiter. Aucun commit, aucun push, aucune installation dans `/Applications`.
