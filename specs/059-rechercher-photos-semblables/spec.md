# Feature Specification: Rechercher des photos semblables

**Feature Branch**: `059-rechercher-photos-semblables` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-14

**Status**: Spécifiée, planifiée et tâches écrites le 2026-12-14 ; aucune implémentation.

**Input**: Depuis le menu contextuel d’une vignette, utiliser cette photo comme référence et afficher jusqu’à 30 entrées analysées classées par proximité visuelle, dans le périmètre et avec les filtres courants.

**Références**: [039-couples-dng-jpeg](../039-couples-dng-jpeg/spec.md), [041-indexation sémantique](../041-indexation-semantique-locale-persistante/spec.md), [042-recherche par contenu](../042-recherche-par-contenu/spec.md), [043-recette image v2](../043-recette-image-v2/spec.md), [046-rien ne ressort](../046-rien-ne-ressort/spec.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Partir d’une vignette et voir les prises les plus proches (Priority: P1)

La personne ouvre le menu contextuel d’une vignette et choisit « Rechercher des photos semblables ». La photo cliquée devient la référence, même si plusieurs photos sont sélectionnées. La galerie montre jusqu’à 30 autres entrées analysées, de la plus proche à la moins proche. Parcourir, sélectionner ou agir sur les résultats ne change jamais la référence.

**Why this priority**: C’est le parcours demandé et le plus petit résultat utile : retrouver rapidement les variantes d’une scène sans formuler une description.

**Independent Test**: Avec des vecteurs synthétiques de directions connues, cliquer une photo appartenant à une sélection multiple et vérifier que son seul vecteur détermine l’ordre exact des autres entrées, que la référence est exclue et que la limite est 30.

**Acceptance Scenarios**:

1. **Given** une vignette analysée au sein d’une sélection multiple, **When** la personne choisit « Rechercher des photos semblables » sur cette vignette, **Then** cette vignette seule devient la référence et les autres éléments sélectionnés n’influencent pas le classement.
2. **Given** plus de 30 candidates analysées, **When** le classement termine, **Then** la galerie montre exactement les 30 entrées admissibles les plus proches, par proximité décroissante, sans la référence.
3. **Given** un résultat affiché, **When** la personne sélectionne plusieurs résultats, les parcourt au clavier, les note ou les décide, **Then** la référence reste la photo cliquée au déclenchement.
4. **Given** moins de 30 candidates admissibles, **When** le classement termine, **Then** toutes les candidates admissibles sont montrées, sans compléter avec des entrées non analysées.

---

### User Story 2 - Respecter la vue et les filtres, sans cumuler les recherches (Priority: P1)

La recherche porte sur toute la vue courante et ses filtres actifs avant le classement. Elle n’est pas limitée à la page ni aux résultats d’une recherche texte précédente. En V1, recherche par photo et recherche texte se remplacent au lieu de se cumuler. Une pastille « Semblables à : [nom] » permet de revenir à la vue filtrée sans perdre la vue ni les autres filtres.

**Why this priority**: Un classement limité au résultat texte visible ou qui efface les filtres donnerait un corpus inattendu et rendrait la commande peu fiable.

**Independent Test**: Partir d’une recherche texte paginée, avec une collection et deux filtres actifs. Lancer la commande depuis une vignette, puis vérifier que des candidates absentes de la page texte peuvent apparaître, mais qu’aucune candidate hors collection ou filtres ne revient. Retirer la pastille et vérifier la vue et les filtres.

**Acceptance Scenarios**:

1. **Given** une collection courante avec des filtres de décision et de format, **When** la recherche par photo est lancée, **Then** seules les entrées de cette collection qui satisfont les filtres sont candidates, avant le classement.
2. **Given** une recherche texte active et paginée, **When** la commande est lancée depuis l’une de ses vignettes, **Then** la recherche texte prend fin et le corpus candidat redevient toute la vue courante soumise aux autres filtres, pas seulement la page ni le résultat texte précédent.
3. **Given** une recherche par photo active, **When** la personne lance une recherche texte, **Then** la recherche par photo prend fin ; les deux classements ne se cumulent jamais.
4. **Given** la pastille « Semblables à : IMG_1234.JPG », **When** la personne la retire, **Then** le résultat par photo prend fin, la même vue et les autres filtres restent actifs, et leur ordre normal revient.
5. **Given** une recherche par photo active, **When** un filtre courant change, **Then** les candidates sont recalculées avec le même vecteur de référence ; la référence ne change pas.

---

### User Story 3 - Expliquer une couverture partielle ou une référence indisponible (Priority: P1)

Si une partie seulement du périmètre a été analysée, l’interface précise que la comparaison porte uniquement sur les candidates déjà analysées. Si le vecteur valide de la référence manque, la recherche ne démarre pas : le message l’explique et mène vers l’analyse de contenu existante, sans lancer d’analyse en masse.

**Why this priority**: Sans cette distinction, une liste courte peut être prise à tort pour une comparaison complète, et une commande pourrait déclencher un travail coûteux inattendu.

**Independent Test**: Utiliser un corpus où la référence n’a pas de vecteur, puis un corpus où elle en a un mais seulement 7 candidates sur 20 sont analysées. Vérifier respectivement le renvoi vers l’analyse sans démarrage et le message de couverture partielle.

**Acceptance Scenarios**:

1. **Given** une référence sans vecteur valide dans l’espace actif, **When** la commande est choisie, **Then** aucun classement ne démarre, un message indique que la photo doit d’abord être analysée et une action mène vers le parcours d’analyse existant.
2. **Given** ce message, **When** la personne ne demande aucune analyse dans le parcours existant, **Then** aucune analyse individuelle ou en masse n’a démarré.
3. **Given** 7 candidates analysées sur 20 dans le périmètre filtré, **When** le résultat est affiché, **Then** les 7 seules candidates analysées peuvent être classées et l’interface indique explicitement que la comparaison est limitée aux candidates déjà analysées.
4. **Given** aucune candidate analysée autre que la référence, **When** la commande est choisie, **Then** l’interface explique qu’aucune autre entrée déjà analysée ne peut être comparée ; elle ne montre pas une galerie vide silencieuse.

---

### User Story 4 - Ne servir que le bon espace et le bon fichier d’une prise (Priority: P1)

Le classement réutilise le vecteur d’image valide de l’espace mSigLIP actif, le corpus existant et le classement exact déjà livrés. Il n’encode aucun texte. Un couple JPEG+DNG utilise le vecteur du JPEG selon la règle existante. Les vecteurs périmés et ceux d’un autre espace ne participent jamais.

**Why this priority**: Mélanger les espaces ou servir une représentation périmée produit un ordre mathématiquement incohérent et difficile à détecter visuellement.

**Independent Test**: Construire un index temporaire mêlant espace actif, ancien espace, vecteur périmé, couple groupé et couple séparé. Vérifier que seuls les vecteurs servis par les règles existantes entrent dans le classement et que le JPEG représente le couple.

**Acceptance Scenarios**:

1. **Given** une référence avec un ancien vecteur et un vecteur valide dans l’espace actif, **When** la recherche est lancée, **Then** seul le vecteur valide de l’espace actif sert de requête.
2. **Given** des candidates ayant seulement un vecteur d’un autre espace ou devenu périmé, **When** le classement est calculé, **Then** elles sont exclues et comptées comme non analysées pour cette comparaison.
3. **Given** une entrée groupée JPEG+DNG, **When** elle est référence ou candidate, **Then** le vecteur du JPEG sert au classement et l’entrée compte une seule fois.
4. **Given** la recherche par photo, **Then** aucun encodeur de texte n’est chargé ou appelé.

---

### User Story 5 - Garder l’interface réactive et ignorer les résultats périmés (Priority: P2)

Le classement se déroule sans bloquer l’interface. Si une nouvelle recherche est lancée ou si la bibliothèque change avant sa fin, l’ancien résultat n’est jamais publié.

**Why this priority**: Un résultat tardif ne doit ni figer la galerie ni remplacer le contexte plus récent de la personne.

**Independent Test**: Suspendre artificiellement deux classements, terminer l’ancien après le nouveau, puis changer de bibliothèque pendant un troisième. Seul le résultat le plus récent dans la bibliothèque courante peut être affiché.

**Acceptance Scenarios**:

1. **Given** un classement en cours, **When** la personne continue à parcourir l’interface, **Then** les interactions restent disponibles pendant le calcul.
2. **Given** une première recherche lente puis une seconde recherche, **When** la première termine après la seconde, **Then** son résultat est ignoré et ne remplace jamais le second.
3. **Given** un classement en cours, **When** la bibliothèque change, **Then** le travail est annulé ou son résultat ignoré, la pastille n’apparaît pas dans la nouvelle bibliothèque et aucune entrée de l’ancienne n’est publiée.

### Edge Cases

- La référence satisfait la vue au déclenchement puis un filtre l’exclut : elle reste la référence fixe, mais ne redevient jamais une candidate ni une entrée du résultat.
- Une candidate possède exactement la même proximité qu’une autre : le départage stable existant du classement exact s’applique.
- La référence est une entrée JPEG+DNG groupée ou un membre JPEG affiché seul : son vecteur JPEG valide sert ; un DNG seul sans vecteur JPEG ne peut pas devenir référence.
- Le fichier de référence ou une candidate devient périmé pendant le calcul : la publication ne doit pas servir son ancien vecteur.
- Le nom de référence est long ou dupliqué dans un autre dossier : la pastille montre le nom de fichier de la référence déclenchée ; l’identité interne, pas le nom, maintient la référence.
- Le résultat contient moins de 30 entrées à cause des filtres ou de l’index partiel : aucune candidate extérieure n’est ajoutée pour atteindre 30.
- Retirer « Semblables à » pendant le calcul empêche toute publication tardive.
- Une commande est lancée dans une bibliothèque hors ligne avec un vecteur encore valide selon les règles de service : la comparaison peut utiliser les entrées servies ; aucune nouvelle analyse n’est tentée.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Le menu contextuel de chaque vignette DOIT proposer « Rechercher des photos semblables ».
- **FR-002**: La référence DOIT être la vignette sur laquelle le menu contextuel a été ouvert, indépendamment de la sélection simple ou multiple.
- **FR-003**: L’identité et le vecteur de référence DOIVENT rester fixes pendant toute la session de résultats, y compris quand la sélection ou les filtres changent.
- **FR-004**: Les candidates DOIVENT être déterminées en appliquant d’abord le périmètre de la vue courante et tous les filtres courants, puis classées.
- **FR-005**: Une recherche texte active DOIT être remplacée par la recherche par photo avant de déterminer les candidates. Sa page et son résultat NE DOIVENT PAS borner le corpus. Lancer une recherche texte DOIT réciproquement mettre fin à la recherche par photo.
- **FR-006**: Le classement DOIT réutiliser le corpus sémantique existant et le classement exact déjà livré, avec le vecteur d’image valide de la référence dans l’espace mSigLIP actif.
- **FR-007**: Seuls les vecteurs servis comme valides dans l’espace actif DOIVENT participer. Les vecteurs d’un autre espace, anciens, périmés, invalides, masqués ou non concordants DOIVENT être exclus.
- **FR-008**: Pour une entrée groupée JPEG+DNG, le JPEG DOIT fournir le vecteur de référence ou de candidate selon la règle existante, et l’entrée DOIT compter une seule fois. Un DNG seul sans vecteur JPEG valide n’est pas éligible.
- **FR-009**: La recherche par photo NE DOIT PAS appeler ni charger l’encodeur de texte.
- **FR-010**: La galerie DOIT montrer au plus 30 entrées admissibles, par proximité décroissante, hors entrée de référence. À égalité, le départage stable du classement exact existant DOIT être conservé.
- **FR-011**: Aucun score, pourcentage ou nombre de similarité NE DOIT être affiché.
- **FR-012**: La politique de correspondances faibles et les seuils de la recherche texte NE DOIVENT PAS être appliqués à la recherche par photo.
- **FR-013**: Une pastille retirable « Semblables à : [nom] » DOIT identifier le mode et la référence. La retirer DOIT restituer la même vue et conserver tous les autres filtres.
- **FR-014**: Si toutes les candidates du périmètre ne disposent pas d’un vecteur valide, l’interface DOIT indiquer que seules les candidates déjà analysées sont comparées.
- **FR-015**: Si la référence n’a pas de vecteur valide dans l’espace actif, aucun classement NE DOIT démarrer. L’interface DOIT l’indiquer et proposer d’ouvrir le parcours d’analyse existant, sans déclencher automatiquement d’analyse individuelle ou en masse.
- **FR-016**: Le classement DOIT s’exécuter hors du fil principal. Sa publication DOIT être protégée contre une recherche plus récente, le retrait de la pastille et un changement de bibliothèque.
- **FR-017**: Les actions existantes de galerie (sélection, décisions, notes, navigation, aperçu, comparaison) DOIVENT continuer à fonctionner sur le résultat sans changer la référence.
- **FR-018**: La fonction NE DOIT ajouter ni index, ni dépendance, ni migration. Elle NE DOIT écrire ni vecteur, ni original, ni sidecar, ni donnée métier.
- **FR-019**: Tous les nouveaux textes visibles DOIVENT être fournis en français et en anglais par le catalogue de localisation existant.
- **FR-020**: Le classement et ses exclusions DOIVENT être validés automatiquement sur des vecteurs synthétiques, sans modèle réel ni bibliothèque personnelle.

### Key Entities

- **Référence visuelle**: entrée cliquée au déclenchement, identité fixe et vecteur d’image valide de l’espace actif.
- **Session de recherche par photo**: référence, bibliothèque, périmètre, filtres courants et génération qui empêchent la publication d’un travail périmé.
- **Candidate admissible**: entrée de la vue filtrée qui possède un vecteur valide servi dans l’espace actif et qui n’est pas la référence.
- **Résultat semblable**: candidate admissible avec son rang interne, sans score présenté.
- **Couverture de comparaison**: nombre d’entrées du périmètre filtré et nombre de candidates déjà analysées pouvant être comparées.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur des jeux de vecteurs synthétiques à ordre connu, 100 % des résultats suivent l’ordre exact attendu, excluent la référence et s’arrêtent à 30.
- **SC-002**: Sur un jeu mêlant vecteurs actifs, anciens, périmés et invalides, 0 vecteur non servi ne participe au résultat.
- **SC-003**: Pour une sélection multiple, 100 % des essais utilisent la vignette cliquée comme référence, jamais le reste de la sélection.
- **SC-004**: Une recherche lancée depuis une page de recherche texte peut faire apparaître une candidate admissible absente de cette page, tandis que 0 entrée exclue par la vue ou les autres filtres réapparaît.
- **SC-005**: Retirer la pastille conserve la vue et tous les autres filtres dans 100 % des scénarios automatisés de combinaison couverts.
- **SC-006**: Sur un index partiel, le nombre d’entrées classées égale le nombre de candidates admissibles déjà analysées, plafonné à 30, et le message de couverture partielle est présent.
- **SC-007**: Une référence sans vecteur valide produit 0 classement et 0 démarrage d’analyse automatique, avec un accès visible au parcours d’analyse existant.
- **SC-008**: Dans les scénarios de deux recherches terminées dans le désordre, de retrait de pastille et de changement de bibliothèque, 0 résultat périmé est publié.
- **SC-009**: L’essai court de [quickstart.md](quickstart.md), sur plusieurs variantes d’une même scène et quelques sujets différents, permet à la personne d’évaluer les premiers rangs sans score ni réglage préalable.

## Assumptions

- L’espace actif est l’espace d’image mSigLIP déjà configuré par l’application ; cette slice ne choisit pas un nouvel espace et ne change pas la recette d’image.
- « Périmètre courant » désigne la vue courante (bibliothèque, collection, personne, période ou autre vue déjà livrée) ; « filtres courants » désigne les filtres combinables autres que les recherches texte ou par photo.
- Une modification de filtre recalcule les candidates avec la référence fixe. Un changement de bibliothèque termine la session.
- Le classement exact existant fournit déjà un ordre stable et le service des vecteurs fournit déjà les garanties d’espace, de péremption et de couple nécessaires.
- La limite de 30 est une coupe d’affichage et de résultat V1, sans pagination « Afficher davantage ».

## Hors périmètre

- Nouvel index, index approché, nouvelle table, migration ou dépendance.
- Encodage de texte, combinaison d’une description et d’une photo, ou cumul avec une recherche texte.
- Analyse automatique de la référence, analyse en masse implicite ou réanalyse automatique des candidates.
- Score, pourcentage, seuil de correspondance faible, atténuation ou message « rien ne ressort » repris de la recherche texte.
- Réglage de la limite, du seuil, des pondérations ou de la notion de proximité.
- Enregistrement comme collection intelligente ou persistance de la session au relancement.
