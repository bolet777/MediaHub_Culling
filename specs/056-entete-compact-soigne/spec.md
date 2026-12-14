# Feature Specification: En-tête compact et plus soigné

**Feature Branch**: `056-entete-compact-soigne` (répertoire de la spécification ; cette commande n'a pas créé de branche git)

**Created**: 2026-12-14

**Status**: Draft

**Input**: Slice 056 — resserrer et soigner l'en-tête de la colonne centrale (rangée sous la recherche par contenu, bandeau « aucune correspondance nette », bandes de vue) d'après `Maquette/filtragecompact2.png`, sans changer aucun texte visible.

**Périmètre** : la présentation des quatre éléments ci-dessous, en français et en anglais. La maquette fixe la disposition et le relief ; elle ne remplace aucun libellé. Les phrases déjà au catalogue restent mot pour mot, y compris « Aucune photo ne ressort nettement pour cette requête. », « Période (dossiers) : … · … sur … » et « Toute la bibliothèque ».

**Constat** (capture actuelle, recherche « eau », période octobre 2026) : « Tout effacer » apparaît deux fois sur la même rangée (un exemplaire orange lié à la recherche par contenu, un exemplaire gris global). « Détails » flotte au milieu de cette rangée. Le bandeau « aucune correspondance » est du texte orange sur plusieurs lignes, sans carte. La bande de période est un bloc brun, sans icône, et son bouton de sortie porte une croix. Un grand vide sépare le champ de recherche de la rangée de pastille.

**Hors périmètre** : la logique de la recherche par contenu, des filtres, des périodes et de la sélection ; les textes du catalogue (aucune clé nouvelle, aucune modification du français ni de l'anglais) ; la barre latérale ; la grille ; l'inspecteur ; la largeur minimale de la fenêtre.

**Lien** : en-tête compact de la [026](../026-compact-filter-header/spec.md) ; ligne d'état de la recherche de la [047](../047-ux-zone-etat-recherche/spec.md) ; bandeau « rien ne ressort » de la [046](../046-rien-ne-ressort/spec.md). La référence visuelle générale reste `Maquette/maquette2.png` ; la cible de cette slice est `Maquette/filtragecompact2.png`. Constitution, principe VII : aucun texte visible nouveau.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une seule action « Tout effacer », rangée alignée (Priority: P1)

Une personne a lancé une recherche par contenu (par exemple « eau ») et voit la pastille, l'état de l'analyse, « Détails » et « Tout effacer ». La pastille reste à gauche, avec sa croix pour retirer seulement cette recherche. Une coche discrète précède « Analyse terminée » lorsque cet état est affiché. À droite, sur la même ligne, « Détails » (accent pêche) est séparé par un filet vertical fin de l'unique « Tout effacer » (gris). Le second « Tout effacer » orange a disparu de cette rangée.

« Tout effacer » retire les filtres, y compris la recherche par contenu, et laisse la vue en cours (période, collection, personne, note ou mot-clé). La croix de la pastille retire seulement ce critère.

Si la recherche échoue, le bandeau d'erreur garde son action pour effacer la recherche par contenu : ce bandeau n'est pas la rangée nominale, et ce bouton y a encore un rôle.

**Why this priority** : le double bouton et « Détails » mal placé sont le défaut le plus visible de la capture.

**Independent Test** : recherche par contenu active, analyse terminée, au moins la pastille de contenu ; compter les boutons « Tout effacer » visibles sur la rangée ; provoquer un échec de recherche et vérifier que l'action d'effacement de la recherche reste dans ce bandeau d'erreur.

**Acceptance Scenarios**:

1. **Given** une recherche par contenu active et l'analyse terminée, **When** la personne regarde la rangée sous le champ, **Then** elle voit une seule fois « Tout effacer », à droite, en gris, séparé de « Détails » (pêche) par un filet vertical, et une coche discrète devant « Analyse terminée ».
2. **Given** cette même rangée, **When** la personne clique la croix de la pastille « Contenu : … », **Then** seule cette recherche est retirée ; les autres filtres et la vue restent.
3. **Given** des filtres et une vue (période, collection ou autre), **When** la personne clique l'unique « Tout effacer », **Then** les filtres partent, y compris la recherche par contenu, et la vue reste.
4. **Given** une recherche qui a échoué, **When** le bandeau d'erreur s'affiche, **Then** l'action d'effacement propre à cette recherche y est encore présente, distincte du bouton global de la rangée nominale.
5. **Given** la langue anglaise, **When** la même rangée s'affiche (« Details », « Clear all », « Analysis finished »), **Then** ces libellés tiennent sur la ligne sans déborder hors de l'en-tête.

---

### User Story 2 - Bandeau « aucune correspondance » en carte (Priority: P1)

Lorsque aucune photo ne ressort nettement, la personne voit une carte arrondie, au fond de carte et au bord fin, sous la rangée. À gauche, une loupe en accent pêche, puis un filet vertical. Le titre existant est en gras ; le sous-titre existant est en gris. À droite, « Afficher quand même » est une pastille bordée. Sur une largeur étroite, le bouton passe sous le texte au lieu de sortir de la carte. Aucune phrase n'est réécrite : le titre reste « Aucune photo ne ressort nettement pour cette requête. » (et son équivalent anglais déjà au catalogue).

**Why this priority** : le bandeau actuel est un bloc de texte orange difficile à lire ; la maquette en fait la seconde bande de l'en-tête.

**Independent Test** : forcer l'état « correspondance faible » ; vérifier titre, sous-titre et bouton ; réduire la largeur jusqu'à ce que le bouton passe dessous ; vérifier l'absence de débordement en français et en anglais (« Show anyway »).

**Acceptance Scenarios**:

1. **Given** une recherche dont aucune photo ne ressort nettement, **When** le bandeau s'affiche, **Then** c'est une carte arrondie avec loupe, titre gras, sous-titre gris et bouton « Afficher quand même » en pastille bordée à droite.
2. **Given** ce bandeau, **When** la personne clique « Afficher quand même », **Then** le comportement actuel est conservé (les photos les plus proches restent proposées selon la règle déjà livrée).
3. **Given** une largeur étroite de la colonne centrale, **When** la pastille ne tient plus à côté du texte, **Then** elle passe sous le texte, le texte reste lisible, et rien ne dépasse de la carte.
4. **Given** l'anglais, **When** le même bandeau s'affiche, **Then** « Show anyway » et les phrases anglaises déjà au catalogue tiennent dans la carte, sur une ligne large comme sous le texte en largeur étroite.

---

### User Story 3 - Bandes de vue en cartes, avec flèche (Priority: P1)

Une personne consulte une période, une collection, une collection manuelle, une personne, une note ou un mot-clé. La bande qui nomme cette vue a le même style : fond carte arrondi, une icône à gauche (dossier pour une période, icône adaptée au type de vue pour les autres), le texte déjà affiché sur une seule ligne, tronqué au milieu, avec l'infobulle déjà prévue. À droite, le bouton pour revenir à toute la bibliothèque — ou pour quitter la vue — est une pastille bordée avec une flèche, à la place de la croix. Le libellé du bouton ne change pas (« Toute la bibliothèque », « Quitter … », « Retirer le filtre », selon la vue).

Sur une collection manuelle, l'action distincte qui retire la photo sélectionnée de la collection reste à côté ; seule l'action de sortie de la vue prend la pastille à flèche.

De 340 à 1 000 pt de largeur, en français et en anglais (« Whole library » et les libellés de sortie déjà traduits), le texte et le bouton restent dans la bande.

**Why this priority** : la bande de période de la capture est le troisième bloc de la maquette, et les autres vues partagent aujourd'hui la même disposition brune.

**Independent Test** : ouvrir chaque type de vue ; comparer le texte affiché à l'actuel ; vérifier la flèche, l'absence de croix sur le bouton de sortie, l'infobulle, et l'absence de débordement de 340 à 1 000 pt en français puis en anglais.

**Acceptance Scenarios**:

1. **Given** une période affichée, **When** la bande apparaît, **Then** le texte reste celui du catalogue (par exemple « Période (dossiers) : octobre 2026 · 96 photos sur 12 329 »), sur une ligne, et « Toute la bibliothèque » est une pastille bordée précédée d'une flèche.
2. **Given** une collection, une collection manuelle, une personne, une note ou un mot-clé, **When** leur bande s'affiche, **Then** elle reprend le même style de carte, avec une icône adaptée, et le bouton de sortie porte une flèche au lieu d'une croix.
3. **Given** un nom de vue très long, **When** la largeur ne suffit pas, **Then** le texte est tronqué au milieu, l'infobulle existante donne le texte complet, et le bouton de sortie reste entier.
4. **Given** une collection manuelle et une photo sélectionnée, **When** la bande s'affiche, **Then** retirer la photo de la collection reste possible, en plus du bouton pour quitter la vue.
5. **Given** l'anglais et une largeur entre 340 et 1 000 pt, **When** la bande de période s'affiche, **Then** « Whole library » ne déborde pas.

---

### User Story 4 - En-tête plus court, sans vide inutile (Priority: P2)

Entre le champ de recherche et la rangée de pastille, il n'y a plus de bande vide. L'espacement vertical entre les lignes de cet en-tête est de 8 pt. Dans le cas de la capture (recherche par contenu, bandeau « aucune correspondance », bande de période), la hauteur totale de cet ensemble est strictement inférieure à celle d'avant cette slice. Les deux hauteurs sont mesurées et notées.

**Why this priority** : le vide et la hauteur sont le motif de la maquette, une fois les trois blocs relus.

**Independent Test** : mesurer la hauteur de l'ensemble (recherche + bandeau + bande de période) avant et après, sur la même scène ; l'après est strictement plus petit ; l'écart entre le champ et la pastille n'est plus un grand vide.

**Acceptance Scenarios**:

1. **Given** la scène de la capture, **When** on compare la hauteur de l'en-tête avant et après, **Then** la hauteur après est strictement inférieure, et les deux valeurs sont consignées.
2. **Given** une recherche par contenu active, **When** la rangée de pastille est visible, **Then** elle suit le champ de recherche sans bande vide intermédiaire.
3. **Given** la fenêtre à sa largeur minimale actuelle, **When** ces présentations s'affichent, **Then** la largeur minimale de la fenêtre n'augmente pas.

---

### Edge Cases

- Recherche par contenu sans bandeau « aucune correspondance » (analyse en cours, résultat net, partage faible) : la rangée reste alignée (pastille, état, « Détails », un seul « Tout effacer ») ; le bandeau carte n'apparaît que dans l'état déjà prévu.
- Plusieurs pastilles de filtres en plus de la recherche par contenu : elles restent à gauche ; « Détails » et « Tout effacer » restent groupés à droite. Si les pastilles passent à la ligne, le groupe de droite ne se duplique pas.
- Bandeau d'erreur (recherche échouée) et bandeau « modèle indisponible » : ils gardent leurs actions actuelles, y compris l'effacement de la recherche en cas d'échec. Ils ne gagnent pas un second « Tout effacer » global en plus de celui de la rangée, si la rangée est absente dans ces états comme aujourd'hui.
- Vue sans filtre : pas de rangée « Tout effacer » tant qu'aucun filtre ni recherche par contenu n'est actif, comme aujourd'hui.
- Collection manuelle avec photos introuvables : le message déjà prévu sous la barre reste ; seule la barre change de présentation.
- Largeur 340 pt, libellés anglais les plus longs de ces trois zones (« Show anyway », « Whole library », « Clear all ») : pas de débordement hors du conteneur.
- Les icônes (coche, loupe, dossier ou icône de vue, flèche, filets) ne sont pas lues par le lecteur d'écran ; les libellés d'accessibilité existants ne changent pas.
- La croix de la pastille de filtre reste ; elle n'est pas remplacée par une flèche.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Aucun texte visible nouveau. Aucune clé de catalogue ajoutée. Le français et l'anglais déjà livrés restent inchangés, y compris « Aucune photo ne ressort nettement pour cette requête. », le sous-titre du bandeau, « Afficher quand même », « Période (dossiers) : … », « Toute la bibliothèque », « Détails », « Tout effacer », « Analyse terminée », et leurs équivalents anglais.
- **FR-002** : Sous le champ de recherche, quand des filtres ou une recherche par contenu sont actifs, les pastilles sont à gauche. L'état nominal de la recherche (par exemple « Analyse terminée ») suit les pastilles. Une coche discrète précède « Analyse terminée ». Cette coche n'est pas annoncée par le lecteur d'écran.
- **FR-003** : À droite de cette rangée, « Détails » (accent pêche) et « Tout effacer » (gris) sont alignés, séparés par un filet vertical d'un point. Un seul « Tout effacer » est visible sur cette rangée.
- **FR-004** : Le bouton global « Tout effacer » retire tous les filtres, y compris la recherche par contenu, et ne quitte pas la vue (période, collection, collection manuelle, personne, note, mot-clé). La croix d'une pastille retire seulement ce critère.
- **FR-005** : L'action d'effacement propre à la recherche par contenu n'apparaît plus sur la rangée nominale lorsque le bouton global est déjà affiché. Elle reste dans le bandeau d'échec de recherche, avec l'action de réessai déjà livrée.
- **FR-006** : Le bandeau « aucune correspondance nette » est une carte arrondie (fond carte, bord fin). À gauche : une loupe en accent pêche, puis un filet vertical. Titre existant en gras, sous-titre existant en gris. « Afficher quand même » est une pastille bordée à droite. Le clic conserve l'effet actuel.
- **FR-007** : Si la largeur ne permet pas de placer cette pastille à côté du texte, elle passe en dessous. Le texte passe à la ligne dans la carte. La disposition ne force pas une largeur minimale de fenêtre plus grande qu'aujourd'hui.
- **FR-008** : Les bandes de vue (période, collection, collection manuelle, personne, note, mot-clé) partagent un même style : fond carte arrondi, icône à gauche (dossier pour la période, icône adaptée pour les autres vues), texte existant sur une ligne tronquée au milieu, infobulle existante conservée, bouton de sortie en pastille bordée avec une flèche à la place de la croix.
- **FR-009** : Les libellés d'accessibilité de ces bandes, de la rangée et du bandeau restent ceux d'aujourd'hui. Les icônes décoratives ne sont pas exposées au lecteur d'écran. Les repères de mise en page existants (mêmes noms) restent présents pour les contrôles automatiques.
- **FR-010** : L'espacement vertical entre les lignes de l'en-tête de la colonne centrale est de 8 pt. Il n'y a pas de vide entre le champ de recherche et la rangée de pastille. Dans la scène recherche par contenu + bandeau « aucune correspondance » + bande de période, la hauteur totale est strictement inférieure à celle d'avant, et les deux mesures sont consignées.
- **FR-011** : De 340 à 1 000 pt, en français et en anglais, « Show anyway », « Whole library » et « Clear all » (et les libellés français correspondants) ne débordent pas de leur carte, rangée ou bande.
- **FR-012** : Sur une collection manuelle, l'action qui retire la photo sélectionnée reste disponible en plus du bouton de sortie.

### Key Entities

- **Rangée de filtres** : pastilles actives, état de la recherche par contenu, « Détails », un « Tout effacer » global.
- **Bandeau de correspondance faible** : titre, sous-titre et action « Afficher quand même » déjà définis ; seule la carte change.
- **Bande de vue** : texte de portée déjà défini (période, collection, collection manuelle, personne, note, mot-clé) et bouton pour quitter cette vue sans effacer la bibliothèque.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Sur une recherche par contenu active, une personne compte exactement un bouton « Tout effacer » sur la rangée des pastilles, et le bandeau d'échec de recherche montre encore son action d'effacement.
- **SC-002** : Le bandeau « aucune correspondance » montre le titre, le sous-titre et le bouton existants ; à largeur étroite le bouton est sous le texte et aucun élément ne sort de la carte.
- **SC-003** : La bande de période garde son texte actuel, son bouton porte une flèche, et ni le texte ni « Toute la bibliothèque » / « Whole library » ne sortent de la bande entre 340 et 1 000 pt, en français et en anglais.
- **SC-004** : La hauteur de l'ensemble en-tête de la scène de la capture (recherche, bandeau, bande de période) est strictement plus petite qu'avant cette slice ; les deux hauteurs sont écrites dans le compte rendu de vérification.
- **SC-005** : Les contrôles de mise en page déjà en place pour l'en-tête, les filtres, la recherche par contenu, les périodes, les collections, les personnes, les mots-clés, les collections manuelles, la note et l'instantané d'en-tête restent verts. Si une position attendue change à cause du nouveau style, l'assertion est adaptée en gardant son intention, et le changement est consigné. Aucune assertion n'est retirée pour faire passer un test.
- **SC-006** : Aucune chaîne française ou anglaise du catalogue n'est ajoutée ni modifiée par cette slice. La largeur minimale de la fenêtre n'augmente pas.

## Assumptions

- La maquette `Maquette/filtragecompact2.png` est une cible de présentation. Ses libellés plus courts (« Aucune correspondance nette », « Octobre 2026 | 96 photos sur 12 329 ») ne sont pas adoptés : le catalogue actuel fait foi.
- « Analyse terminée » est l'état illustré par la coche. Les autres états nominaux de la même rangée (en cours, en pause, etc.) gardent leurs textes et leurs actions déjà livrés ; seule la coche est propre à l'état terminé. Le bouton global « Tout effacer » reste le seul effacement de cette rangée dès qu'il est affiché, y compris pendant ces autres états.
- Le bouton « Détails » ouvre le même détail qu'aujourd'hui. Il n'est pas transformé en pastille.
- L'icône de la période est un dossier. Les autres vues utilisent une icône du même registre, adaptée au type (personne, collection, note, mot-clé), sans texte supplémentaire.
- La bande de note et la bande de mot-clé, aujourd'hui de la même famille visuelle que la période, entrent dans le style commun même si leur bouton dit « Retirer le filtre » plutôt que « Toute la bibliothèque ».
- Le filet vertical et les icônes sont décoratifs. Les noms d'accessibilité existants ne sont pas réécrits.
- La mesure de hauteur compare la même scène synthétique avant et après, en incluant le champ de recherche, le bandeau de correspondance faible et la bande de période. Elle est consignée dans `verification.md` de cette slice.
- Les contrôles automatiques concernés sont ceux déjà nommés pour ces zones : mise en page de la recherche par contenu, de sa ligne d'état, de l'en-tête, des filtres, des périodes, des collections, des personnes, des mots-clés, des collections manuelles, de la note compacte, et l'instantané d'en-tête. Un passage en anglais force la langue d'affichage pour la carte, la rangée et la bande de période.
- Aucune mutation de protection critique : la slice ne touche ni aux décisions, ni aux originaux, ni aux transactions.
