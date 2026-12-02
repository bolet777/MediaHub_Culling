# Feature Specification: Comparer deux prises

**Feature Branch**: `010-photo-comparison`

**Created**: 2026-12-02

**Status**: **Close le 2026-12-02** : implémentée et testée automatiquement ; **cinq contrôles manuels réalisés et réussis par l'utilisateur le même jour**, sans détail communiqué et distincts des tests ; commit local dédié, aucun push ([verification](verification.md)). Slice qui suit la **009** (vue agrandie, close le 2026-12-02), dont elle **réutilise** le décodage, la géométrie, le dessin à 100 % et les états d'échec. Le cadrage de départ est dans `specs/009-photo-viewer/research.md`, section 10 ; **cette spécification le remplace** là où elle diffère (`research.md` de la 010, section 1).

**Input**: User description : « Je peux afficher deux prises côte à côte, examiner leurs détails et décider lesquelles conserver. » Périmètre : choisir **explicitement** deux photos de la vue courante, les afficher côte à côte avec une photo **active**, les examiner ajustées ou à 100 % avec déplacement (comme la vue agrandie), décider **sur la photo active uniquement**, remplacer simplement l'une des deux, revenir à la grille avec une sélection cohérente. **Hors périmètre** : sélection multiple générale, trois photos ou plus, détection de prises proches ou regroupement automatique, mesure de netteté, IA, retouche, recadrage, écriture de métadonnées, nouveaux formats, zoom synchronisé (**reporté**, `research.md`, section 8).

Cette slice suit la **009** (vue agrandie), la **002** (décisions `P` `R` `X` `U`, avance automatique, garde de focus) et la **001** (états illisible, indisponible, disparue) dont elle **ne change aucune règle**, sauf **une** : l'avance automatique est **inactive pendant la comparaison** (FR-016). Elle n'ajoute **ni table, ni migration, ni préférence, ni écriture sur un fichier** : le catalogue reste en `v7`.

## Vocabulaire (à tenir dans les textes, le code et les tests)

Les termes **vignette**, **aperçu**, **image ajustée**, **pleine résolution** et **100 %** gardent le sens de `specs/009-photo-viewer/spec.md`. En plus :

- **Marque « À comparer »** : la **première** photo choisie, en attente d'une seconde. **Une seule** marque à la fois, **en mémoire seulement**, jamais enregistrée, jamais confondue avec une décision, une collection ou une sélection.
- **Comparaison** : l'écran central qui montre **deux volets** côte à côte, à la place de la grille ou de la vue agrandie. Le panneau de droite et la barre latérale restent.
- **Volet gauche / volet droit** : la photo **marquée** est à gauche, la photo **choisie en second** à droite. Les volets **ne s'échangent pas** ; remplacer une photo garde son volet.
- **Photo active** : celle des deux qui reçoit le clavier, les décisions et le zoom. **C'est aussi la photo sélectionnée** de l'application : le panneau de droite la montre. Elle est signalée par un **cadre épais et l'étiquette « Active »** (jamais par la couleur seule).
- **Photo inactive** : l'autre. Aucune touche de décision, aucune flèche, aucun `Z` ne la touche.
- **Budget partagé** : la quantité de pixels (pondérée par la profondeur de couleur) que les **deux** pleines résolutions peuvent occuper **ensemble** (`research.md`, section 3).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Choisir deux photos, les voir côte à côte, revenir à la grille (Priority: P1)

Dans la grille, l'utilisateur sélectionne une photo et appuie sur **`C`** : elle est **marquée « À comparer »** (un bandeau au-dessus de la grille le dit : « Photo à comparer : nom. Sélectionnez-en une autre et appuyez sur C. Échap annule. »). Il sélectionne une **autre** photo et appuie sur **`C`** : la **comparaison** s'ouvre au centre, la marquée à gauche, l'autre à droite ; **la photo de droite est active**. Le panneau de droite montre la photo active. Chaque volet affiche son nom, sa position (« 12 sur 240 » dans la grille affichée), sa décision et ce qu'il montre (« Ajusté : 38 % »). **Échap**, **Espace** ou « Retour à la grille » ramènent à la grille : **la photo active est sélectionnée et visible**, le clavier est à la grille, la marque a disparu.

Le même geste marche depuis la **vue agrandie** de la 009 : `C` y marque la photo affichée (la vue reste ouverte), les flèches vont à une autre photo, `C` ouvre la comparaison.

**Why this priority** : c'est le socle de la demande ; sans lui rien d'autre n'a de support. Essayable seul.

**Independent Test** : sur la démonstration de `quickstart.md`, marquer une photo, en choisir une autre, vérifier les deux volets et la photo active, revenir : la grille montre la photo active sélectionnée, aucune décision ni aucun fichier n'a changé.

**Acceptance Scenarios** :

1. **Given** une photo sélectionnée dans la grille et aucune marque, **When** l'utilisateur appuie sur `C`, **Then** elle est marquée, le bandeau le dit, **rien d'autre ne s'ouvre** et la sélection ne change pas.
2. **Given** une photo A marquée et une autre photo B sélectionnée, **When** l'utilisateur appuie sur `C`, **Then** la comparaison s'ouvre avec A à gauche et B à droite, **B est active et sélectionnée**, la marque est consommée.
3. **Given** la photo A marquée et sélectionnée, **When** l'utilisateur appuie sur `C`, **Then** la marque est retirée et rien ne s'ouvre (on **ne compare jamais une photo avec elle-même**). **Échap** dans la grille retire aussi la marque.
4. **Given** la vue agrandie sur A, **When** l'utilisateur appuie sur `C`, puis navigue jusqu'à B et appuie sur `C`, **Then** la comparaison s'ouvre (A à gauche, B à droite), la vue agrandie est fermée et ses images libérées.
5. **Given** la comparaison ouverte, **When** l'utilisateur appuie sur Échap, Espace ou clique « Retour à la grille », **Then** la grille revient, **la photo active est sélectionnée et défilée dans la zone visible**, le clavier est à la grille (flèches et `P` `R` `X` `U` agissent), plus aucune image de comparaison n'est retenue.
6. **Given** un champ de saisie actif, une feuille ou un panneau modal ouverts, une répétition de touche, ou aucune photo sélectionnée, **When** l'utilisateur appuie sur `C`, **Then** rien ne se passe (même garde que les décisions).
7. **Given** une marque posée, **When** l'utilisateur change de bibliothèque, de période, de collection, de personne ou de filtre, **Then** la marque est **effacée** (comme toute comparaison ouverte est fermée) ; la sélection suit les règles existantes de ce changement de vue.
8. **Given** une marque posée, **When** une actualisation retire la photo marquée de la grille affichée, **Then** la marque est effacée et le bandeau disparaît.
9. **Given** la comparaison ouverte, **When** l'utilisateur appuie sur `C`, **Then** rien ne se passe (la sortie est Échap, Espace ou le bouton).

---

### User Story 2 - Examiner les détails : ajusté, 100 %, déplacement, par volet (Priority: P2)

À l'ouverture, **chaque volet** montre sa photo **ajustée** à la taille du volet, avec son propre pourcentage (« Ajusté : 31 % » et « Ajusté : 46 % » si les tailles diffèrent : **les deux pourcentages sont dits**, jamais supposés égaux). **`Z`** (ou le double-clic sur un volet) passe **la photo active** de « Ajusté » à « 100 % » (un pixel d'image = un pixel physique, pleine résolution, comme la 009), puis revient. Pour comparer les détails des deux prises à 100 %, l'utilisateur appuie sur `Z`, **Tab**, `Z`. L'image d'un volet à 100 % se déplace au glisser, au défilement et à **Maj + flèches** (la photo active seulement au clavier). Chaque volet **garde son propre niveau et sa propre position**.

**Tab** (ou **Maj + Tab**), ou un **clic sur un volet**, change la photo active. **Le clic qui active un volet ne fait rien d'autre** (ni glisser, ni zoom).

**Why this priority** : c'est l'examen des détails demandé ; il dépend de la comparaison ouverte.

**Independent Test** : avec les deux prises de `quickstart.md` (même scène, nette et adoucie, tailles différentes) : `Z`, Tab, `Z` ; les deux sont à 100 %, la différence de détail se voit dans chaque volet ; une troisième paire trop grande montre un refus chiffré **sur un seul volet**.

**Acceptance Scenarios** :

1. **Given** deux photos de tailles différentes, **When** la comparaison s'ouvre, **Then** chaque volet montre sa photo ajustée avec **son** pourcentage réel et ses dimensions orientées.
2. **Given** le volet actif en mode ajusté, **When** l'utilisateur appuie sur `Z`, **Then** **seul** ce volet passe en « Chargement de la pleine résolution… » puis « 100 % » ; l'autre volet **ne change pas** (mode, position, image).
3. **Given** les deux volets à 100 % (budget suffisant), **When** l'utilisateur appuie sur Tab, **Then** l'étiquette « Active » et le cadre passent à l'autre volet, la sélection et le panneau de droite suivent, **aucune image ne bouge**.
4. **Given** un volet à 100 % plus grand que sa zone, **When** l'utilisateur le fait glisser ou défile **dans ce volet**, **Then** l'image s'arrête aux bords ; Maj + flèches déplacent **la photo active** seulement.
5. **Given** un volet **inactif**, **When** l'utilisateur clique dedans, **Then** il devient actif et **rien d'autre** ne se passe (pas de déplacement, pas de zoom, aucune décision) ; un **double-clic** sur un volet l'active puis bascule **son** zoom (le second clic tombe sur un volet déjà actif).
6. **Given** deux pleines résolutions dont les poids **dépassent ensemble** le budget partagé, **When** l'utilisateur demande le 100 % du second, **Then** **ce volet** dit pourquoi il est refusé, chiffres à l'appui, **sans décoder**, **sans présenter l'image ajustée ou une vignette comme du 100 %** ; le premier volet reste à 100 % ; le refus indique comment l'obtenir (repasser l'autre photo en ajusté).
7. **Given** une photo seule plus grande que le plafond d'une photo (009), **When** `Z` est demandé, **Then** le refus de la 009 s'affiche dans **son** volet.
8. **Given** la fenêtre redimensionnée ou déplacée sur un autre écran, **When** elle change, **Then** chaque volet recalcule sa zone ; un volet à 100 % garde son point visible et reste à 100 % de **cet** écran.
9. **Given** un volet à 100 %, **When** l'utilisateur remplace sa photo (US3), **Then** le volet repart **ajusté** ; l'autre volet **n'est pas touché**.

---

### User Story 3 - Décider sur la photo active, remplacer l'une des deux (Priority: P3)

`P`, `R`, `X`, `U` (et les boutons du panneau de droite) posent la décision **sur la photo active uniquement** : l'identifiant est **capturé au geste**. Les **deux** volets affichent la décision de leur photo en direct. **Aucune avance automatique** : une décision ne déplace aucune photo ; l'option « Passer à la photo suivante après une décision » est **grisée avec une explication** pendant la comparaison et **retrouve son état** (non modifié) au retour. **← / →** **remplacent la photo active** par la précédente ou la suivante **de la grille affichée**, en **sautant** la photo de l'autre volet (jamais la même photo deux fois) ; elles s'arrêtent aux extrémités. La photo inactive n'est **jamais** touchée par ces gestes. La photo qui arrive s'ouvre **ajustée**.

**Why this priority** : c'est « décider lesquelles conserver » ; il réutilise l'écriture de la 002 sans la changer.

**Independent Test** : poser `X`, Tab, `P`, flèche droite, `U` ; chaque décision se retrouve sur la photo qui était active à la frappe, la photo de l'autre volet n'a **jamais** changé de décision par un geste fait sur la première.

**Acceptance Scenarios** :

1. **Given** B active et A inactive, **When** l'utilisateur appuie sur `X`, **Then** B est rejetée, **A garde exactement sa décision**, les deux volets affichent l'état à jour, rien ne bouge, même si l'option d'avance est active.
2. **Given** l'option d'avance **activée**, **When** la comparaison s'ouvre, **Then** la case est grisée avec « Inactif pendant la comparaison » ; **la valeur enregistrée n'a pas changé** ; au retour à la grille, l'option agit comme avant.
3. **Given** B active (à droite) et la grille « … A, C, D, B, E … », **When** l'utilisateur appuie sur →, **Then** B est remplacée par E (suivante dans l'ordre de la grille affichée), la sélection devient E, A reste intact ; si la suivante est la photo de l'autre volet, elle est **sautée** ; sur la dernière photo possible, rien ne se passe.
4. **Given** deux touches enchaînées plus vite que l'écriture (`X`, →, `P`), **When** les écritures aboutissent, **Then** chaque décision est sur **sa** photo (celle qui était active à la frappe).
5. **Given** la photo active illisible, indisponible ou disparue, **When** l'utilisateur appuie sur `P`, **Then** la décision est posée comme dans la grille.
6. **Given** une erreur d'écriture, **When** l'utilisateur décide, **Then** le message de la grille s'affiche, aucune photo ne change.
7. **Given** la photo active, **When** l'utilisateur utilise le panneau de droite (collections, mots-clés lus), **Then** il agit sur la photo active, comme dans la grille.
8. **Given** un champ de saisie actif ou une feuille ouverte, **When** l'utilisateur tape `P`, `Z`, Tab ou une flèche, **Then** rien n'est fait (garde étendue).

---

### User Story 4 - Rester juste quand une photo manque, échoue ou change vite (Priority: P4)

Une photo **illisible**, **indisponible** ou **disparue** montre son état **dans son volet**, sans alerte ni écriture ; **l'autre volet reste pleinement utilisable** (zoom, déplacement, décisions s'il est actif). Un remplacement rapide ne montre **jamais** l'image d'une autre photo, ni **d'un autre volet**, sous un nom. Les décodages devenus inutiles sont **annulés** ; à la sortie **aucune image n'est retenue**. Les **deux** pleines résolutions ne dépassent jamais le **budget partagé** et **un seul** gros décodage tourne à la fois.

**Why this priority** : c'est la fiabilité du jugement et de la mémoire (la 009 a mesuré une crête proche de 1,1 Go pour un seul décodage de 100 millions de pixels).

**Independent Test** : fixtures d'échec et de grandes images de `quickstart.md` ; tests avec décodages retardés dans le désordre et compteurs de décodeur.

**Acceptance Scenarios** :

1. **Given** la photo de gauche illisible, **When** la comparaison est ouverte, **Then** le volet gauche dit « Image illisible » (texte de la 009), `Z` y est inactif **et le dit**, le volet droit se comporte normalement ; l'utilisateur peut rendre le gauche actif (Tab) pour décider ou le remplacer (←, →).
2. **Given** les **deux** photos illisibles, **When** l'utilisateur appuie sur flèche, `P` ou Échap, **Then** il peut remplacer, décider et sortir.
3. **Given** une photo indisponible (volume absent), **When** son volet s'affiche, **Then** la vignette en cache, si elle existe, est montrée **atténuée** et marquée indisponible, **jamais l'original**.
4. **Given** la photo inactive retirée de la liste par une actualisation, **When** la comparaison reste ouverte, **Then** son volet dit qu'elle n'est plus dans la liste (`Tab` et le clic ne l'activent pas), l'autre volet **continue** ; si c'est la photo **active** qui disparaît, la comparaison se **ferme** (règle de sélection vidée de la 009).
5. **Given** vingt remplacements rapides du volet gauche avec décodages qui finissent dans le désordre, **When** l'utilisateur s'arrête, **Then** le volet gauche montre la **dernière** photo, **aucun instant** n'a montré une image d'une autre photo sous le nom courant, et le volet droit n'a **jamais** changé.
6. **Given** la comparaison fermée, **When** on regarde la mémoire, **Then** aucune image de comparaison (ajustée ni pleine résolution) n'est retenue, les demandes sont annulées, **aucune réservation de budget** ne reste.
7. **Given** deux demandes de pleine résolution presque simultanées, **When** elles s'exécutent, **Then** **un seul** décodage de pleine résolution est en cours à la fois (la seconde attend ; la limite d'ImageIO qui ne s'interrompt pas est **dite**, 009 `research.md`, section 5).

---

### Edge Cases

- **Même photo deux fois** : impossible (marque sur la marquée = retrait ; flèches sautent l'autre photo).
- **Une seule photo affichée** (grille d'une photo) : `C` marque, aucune seconde photo à choisir ; le bandeau reste jusqu'à Échap ou changement de vue.
- **Deux photos affichées seulement** : la comparaison s'ouvre ; les flèches ne peuvent rien remplacer (aucune troisième photo) et le disent par leur absence d'effet.
- **Photos aux orientations et tailles différentes** : dimensions annoncées **orientées** pour chaque volet ; pourcentages ajustés indépendants.
- **Fenêtre à sa taille minimale** (1 020 × 640 points) : chaque volet mesure environ **215 points** de large ; l'usage est **possible mais étroit** (déclaré) ; les en-têtes se tronquent au milieu, jamais ne se chevauchent.
- **Panorama et portrait** : déplacement sur un seul axe, par volet (009).
- **Profondeur 16 bits** : compte double dans le budget (009).
- **Plein écran macOS, échelle non entière, couleur, VoiceOver** : limites déclarées, comme la 009.
- **Rafraîchissement ou changement d'état d'une bibliothèque pendant la comparaison** : une bibliothèque qui passe hors ligne rend les photos **indisponibles** (vignette atténuée), sans fermer la comparaison ; une sélection vidée la ferme.
- **Deux fenêtres** : une seule (comportement actuel).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : **`C`** sur la photo sélectionnée de la grille la **marque** « À comparer » s'il n'y a pas de marque, **retire** la marque si elle est sur cette photo, et **ouvre la comparaison** si la marque est sur une **autre** photo ; sous la **garde des raccourcis** (la vue qui porte le clavier est le premier répondeur, fenêtre principale active, aucune feuille ni panneau modal, une photo sélectionnée, pas de répétition) ; sans cela, aucun effet. **Échap** dans la grille retire la marque.
- **FR-002** : `C` dans la **vue agrandie** (009) a le même effet sur la photo **affichée** ; la vue agrandie reste ouverte pour marquer, se ferme à l'ouverture de la comparaison.
- **FR-003** : Il n'y a **qu'une** marque ; elle est **en mémoire**, **visible** (bandeau avec le nom de la photo, texte et symbole), **effacée** par tout changement de bibliothèque, période, collection, personne ou filtre, par le retrait de la photo de la grille affichée, par l'ouverture de la comparaison et à la fermeture de l'application. **Aucune sélection multiple générale** n'existe.
- **FR-004** : La comparaison **remplace** la zone centrale (grille ou vue agrandie) ; le panneau de droite, la barre latérale et leurs états **restent** ; la vue de portée (`ViewScope`) **ne change pas**. La photo marquée est à **gauche**, la seconde à **droite** ; **la seconde est active** à l'ouverture.
- **FR-005** : La **photo active est la photo sélectionnée** de l'application (une seule source de vérité) ; le panneau de droite, les décisions et le catalogue la voient comme la photo sélectionnée. La photo inactive n'est ni sélectionnée ni lue par le panneau.
- **FR-006** : Chaque volet affiche : nom (tronqué au milieu), position dans la grille affichée (« n sur N »), décision (symbole et texte), niveau (« Ajusté : n % », « 100 % », « Chargement de la pleine résolution… », refus, échec) et dimensions orientées. La photo active porte **un cadre épais et l'étiquette « Active »** ; l'état actif est lisible **sans la couleur seule**.
- **FR-007** : **Tab** et **Maj + Tab** donnent l'activité à l'autre volet ; un **clic** sur un volet inactif l'**active et ne fait rien d'autre** ; un double-clic sur un volet l'active puis bascule son zoom. Activer un volet **ne modifie aucune image, aucun niveau, aucune position**.
- **FR-008** : **← / →** **remplacent la photo active** par la précédente ou la suivante de la grille **affichée**, en **sautant** la photo de l'autre volet ; elles s'arrêtent aux extrémités ; la sélection suit ; la photo inactive, son niveau et sa position **ne changent pas** ; la nouvelle photo s'ouvre **ajustée**. **↑ / ↓** sont sans effet.
- **FR-009** : **Échap**, **Espace** et « Retour à la grille » ferment la comparaison : **la photo active est sélectionnée et visible** dans la grille, le clavier est **rendu à la grille** (`requestGridFocus`), les images sont libérées, les demandes annulées, la marque est absente. `C` n'a **aucun effet** dans la comparaison.
- **FR-010** : Tout changement de bibliothèque, de période, de collection, de personne ou de filtre, toute sélection vidée (y compris la disparition de la photo **active**) **ferme** la comparaison ; la sélection suit les règles existantes. La disparition de la photo **inactive** laisse la comparaison ouverte, son volet le dit (US4-4).
- **FR-011** : Le chargement est **progressif** et **hors du thread d'interface** : vignette en mémoire (provisoire), puis **image ajustée** par volet, puis, **à la demande seulement**, **pleine résolution** ; rien n'est préchargé pour les voisines. Le 100 % et l'image ajustée suivent **les définitions de la 009** (image ajustée annoncée réduite avec son pourcentage ; « 100 % » **seulement** pour la pleine résolution à l'échelle 1 pixel pour 1 pixel physique ; aucun aperçu ni vignette agrandi présenté comme du 100 %).
- **FR-012** : **`Z`** et le double-clic basculent **le volet actif** entre « Ajusté » et « 100 % » ; le glisser, la molette, le trackpad et Maj + flèches déplacent **le volet actif seulement** (état d'affichage seulement ; **un volet inactif ne change jamais en silence** : son premier clic l'active, sans rien déplacer ni zoomer, double-clic compris — décision de l'utilisateur à la validation du périmètre, qui remplace le « volet sous le pointeur » de la première rédaction) ; chaque volet a **son** niveau et **sa** position, jamais partagés. **Aucun zoom synchronisé** (reporté).
- **FR-013** : **Budget mémoire partagé** : les pleines résolutions **vivantes ou en cours de décodage** des deux volets pèsent **ensemble au plus 100 millions de pixels pondérés** (la constante de la 009, `ViewerImageLoader.defaultPixelLimit`) ; le plafond d'**une** photo reste celui de la 009. Une demande qui ferait dépasser ce budget est **refusée avant tout décodage**, avec un texte chiffré et l'action possible ; **elle n'évince jamais** silencieusement la pleine résolution de l'autre volet. Détail et justification : `research.md`, section 3.
- **FR-014** : **Au plus un** décodage de pleine résolution à la fois (les deux volets partagent le limiteur) ; **au plus une** demande d'image ajustée et **une** de pleine résolution **par volet** ; une demande nouvelle **annule** la précédente de **son volet et de sa voie** sans toucher l'autre volet ; chaque résultat porte **le volet, l'identifiant de photo et la génération** et est **ignoré** si l'un des trois n'est plus courant ; la **réservation de budget** d'un décodage annulé n'est rendue qu'**à la fin réelle** de ce décodage (ImageIO ne s'interrompt pas) ; la fermeture annule tout et libère tout.
- **FR-015** : Les décisions `P` `R` `X` `U` agissent sur la **photo active**, identifiant **capturé au geste**, avec les **mêmes** écritures, garde et gestion d'erreur que la grille (002) ; **aucune règle de décision n'est modifiée** ; la photo inactive **n'est jamais** écrite par un geste fait sur l'active.
- **FR-016** : **Pendant la comparaison, l'avance automatique est inactive** : une décision ne déplace aucune photo ; l'option « Passer à la photo suivante après une décision » est **grisée avec l'explication « Inactif pendant la comparaison »**, **sa valeur enregistrée n'est pas modifiée** et agit de nouveau au retour. C'est la **seule** règle de la 002 que la slice change, et elle est **testée comme telle**.
- **FR-017** : Une photo **illisible**, **indisponible** ou **disparue** montre l'état de la 009 **dans son volet**, **sans alerte et sans écriture** ; `Z` y est inactif **et le dit** ; l'**autre volet reste utilisable** ; l'activer, la remplacer et décider dessus restent possibles ; une photo indisponible montre la vignette en cache **atténuée**, **jamais l'original**.
- **FR-018** : La comparaison **n'écrit** ni dans le catalogue (hors décisions existantes), ni dans les dossiers de photos, ni dans des sidecars ; elle ne crée **aucun** fichier ; **aucun nouveau cache disque**.
- **FR-019** : Les textes disent « photo », « prise », « active », « image ajustée », « pleine résolution », « 100 % » ; **jamais** « meilleure », « gagnante », « net », « flou », « netteté vérifiée », « qualité », « HD » : la slice **permet de regarder**, elle **ne juge pas** et **ne recommande pas** une photo.
- **FR-020** : Accessibilité et disposition : libellés lisibles par VoiceOver (textes testés, écoute **non** vérifiée) ; la fenêtre garde sa **taille minimale** avec la comparaison ouverte (volets étroits mais lisibles) ; photo active, état et niveau lisibles **sans la couleur seule**.
- **FR-021** : Aucun regroupement automatique, aucune détection de prises proches, aucune similarité, aucune mesure de netteté, aucune IA, aucune retouche, aucun recadrage, aucune écriture de métadonnées, aucun nouveau format.
- **FR-022** : Aucune migration ; le catalogue reste en `v7` ; aucune préférence nouvelle ; **rien n'est restauré au relancement** (un relancement revient à la grille, sans marque).
- **FR-023** : Les points d'entrée existants (`decide`, `selectPhoto(after:)`, `requestGridFocus`, `DecisionShortcut`, `ViewerController`) **gardent leur nom, leur signature et leur comportement** hors de la seule règle de FR-016 ; aucun test existant n'est affaibli.

### Key Entities *(include if feature involves data)*

- **Marque « À comparer »** : un identifiant de photo **en mémoire**, ou rien. Rien n'est stocké.
- **Comparaison** : un état **en mémoire** : deux identifiants distincts (gauche, droite), le côté actif, et pour chaque volet son niveau demandé (« ajusté » ou « 100 % »), son point visé et sa génération. Rien n'est stocké.
- **Volet** : une photo, un état affiché (même modèle que la vue agrandie de la 009), ses images décodées (au plus une ajustée, une pleine résolution), liées à l'identifiant **et au volet**.
- **Budget partagé** : un registre en mémoire des pixels pondérés réservés par chaque volet. Modèle précis : `data-model.md`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : `C` sur A puis `C` sur B ouvre la comparaison (A à gauche, B à droite active) ; la sortie ramène la sélection sur **la photo active**, visible, avec le clavier à la grille, **sans changer** une décision, une collection ni un fichier (empreinte du dossier identique) : test sur dossier temporaire.
- **SC-002** : Sur toute séquence de gestes de décision, de flèches, de `Z`, de Tab et de clics d'un test, **la photo inactive ne change jamais** de décision, de collection, d'image ni de niveau **par un geste fait sur l'autre** (compteurs d'écritures du catalogue et journal de publication).
- **SC-003** : Pendant la comparaison, **zéro** photo ne change de place après une décision, quelle que soit l'option d'avance (test avec l'option active) ; au retour, l'option **a la même valeur** qu'avant.
- **SC-004** : Sur vingt remplacements rapides avec décodages retardés dans le désordre, **zéro** image d'une autre photo ni d'un autre volet n'est exposée et le volet non remplacé n'a **aucune** nouvelle publication (journal de ce qui est publié).
- **SC-005** : **Au plus un** décodage de pleine résolution simultané ; la somme des poids **réservés** ne dépasse **jamais** le budget (compteur et journal du registre) ; une demande refusée **ne décode rien** ; la réservation d'un décodage annulé n'est rendue qu'à sa fin réelle.
- **SC-006** : Après sortie, **aucune** image (ajustée ni pleine résolution) n'est retenue (références faibles) et le registre du budget est **vide**.
- **SC-007** : Une photo illisible, indisponible ou disparue dans un volet laisse l'autre volet **intégralement** utilisable (zoom, déplacement, décisions) dans le test.
- **SC-008** : **Aucun** fichier n'est créé, modifié ou supprimé dans le dossier de photos pendant tout le parcours (empreinte avant / après).
- **SC-009** : Les tests existants (944 à la clôture de la 009) **passent sans qu'une assertion soit modifiée**, hors celle(s) que FR-016 change explicitement et qui sont **consignées** ; à défaut, aucune modification.
- **SC-010** : Les cinq contrôles manuels de `quickstart.md` sont **faits par l'utilisateur** et consignés **à part** des tests.
- **SC-011** : Le catalogue reste en `v7`, aucune table ni préférence n'est ajoutée.

## Assumptions

- Une seule fenêtre ; les deux volets se partagent la zone centrale (la barre latérale et le panneau de droite restent) ; au minimum de la fenêtre, chaque volet mesure environ 215 points.
- Les photos, vignettes et états sont ceux des slices précédentes ; la vignette provisoire n'est lue que si elle est **déjà en mémoire**.
- Le **budget partagé de 100 millions de pixels pondérés** est une **hypothèse justifiée par le calcul** de `research.md`, section 3 (la crête de deux volets ne dépasse pas celle d'un seul décodage maximal de la 009) **à confirmer par une mesure sur demande (T004)** avant l'implémentation de l'US2 ; si elle est contredite, le budget baisse **ou on arrête** et l'on informe l'utilisateur.
- Le **zoom synchronisé**, la molette qui agit sur les deux volets, l'échange des volets, le plein écran dédié et l'ouverture d'un volet seul en vue agrandie sont **reportés** (`research.md`, section 8).
- Les écrans « à échelle non entière » ne sont pas garantis (limite de la 009).
- La comparaison ne persiste rien : un relancement revient à la grille.
