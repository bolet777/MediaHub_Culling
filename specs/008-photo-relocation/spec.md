# Feature Specification: Retrouver une photo renommée ou déplacée

**Feature Branch**: `008-photo-relocation`

**Created**: 2026-12-02

**Status**: **Livraison 1 (US1, US2, US3) implémentée et validée manuellement par l'utilisateur le 2026-12-02. Livraison 2 (US4 : propositions, confirmation, refus mémorisé, rattachement à la main) implémentée le 2026-12-02 et validée manuellement par l'utilisateur le 2026-12-02 (quatre contrôles). Slice close, commit local unique.** Les décisions de produit sont validées par l'utilisateur : feuille « Rapprochements », livraison 1 bornée, rapprochement automatique seulement sous des conditions vérifiées, historique compréhensible, annulation sans déplacer de fichier ni écraser un changement fait depuis. Le périmètre automatique est **APFS seulement, après vérification sur des fichiers temporaires** ; HFS+ et les autres systèmes de fichiers ne sont **pas** pris en charge automatiquement. Ce qui est vérifié et ce qui ne l'est pas : [verification.md](verification.md).

**Input**: Objectif donné par l'utilisateur : « Conserver les décisions et appartenances aux collections lorsqu'une photo est renommée ou déplacée, tout en évitant de les attribuer à une autre image après remplacement ou copie ambiguë. »

Cette slice suit la **007** (vue exclusive, période de dossier), la **005** (membres introuvables), la **002** (décisions orphelines) et la **001** (découverte). **Elle ne refond pas l'identité des photos** : elle livre un **premier périmètre borné** (deux livraisons, section « Périmètre ») et laisse le reste du chantier d'identité (`specs/README.md`, « chantiers ouverts ») à des slices suivantes. Elle s'appuie sur `docs/02-architecture.md`, section 6, **sans supposer que la distinction « photo / fichier / image » soit déjà une solution** : `research.md`, section 1, dit ce qui manque.

## Vocabulaire (à tenir dans les textes, le code et les tests)

- **Photo** : l'objet qui porte les décisions et les appartenances (l'identifiant interne de la ligne de catalogue). **Ce n'est ni un chemin ni un fichier.**
- **Emplacement** : le dossier de la bibliothèque et le chemin relatif où le fichier d'une photo est **vu** à un instant.
- **Observation** : ce que la découverte a **mesuré** du fichier (identifiant du volume, taille, date exacte), à un instant. Recalculable.
- **Départ** : une photo qui porte une décision ou une appartenance et dont le fichier n'a **pas** été revu à son emplacement par une découverte **complète**.
- **Rapprochement** : la décision, **automatique** (preuve forte ; livraison 1) ou **confirmée** par l'utilisateur (livraison 2, y compris le rattachement à la main), que le fichier trouvé ailleurs est la photo partie. Elle est **journalisée, expliquée et défaisable**.
- **Preuve forte** : identifiant de fichier **utilisable** (système de fichiers APFS, identité de volume connue, fichier régulier du même appareil que la racine, **un seul lien** `st_nlink == 1` aux deux observations) **et** même volume **et** taille **et** date en nanosecondes égaux, un contre un, la photo n'ayant de donnée que **postérieure** à sa première observation. **Ce n'est pas une preuve d'identité de contenu** : `contracts/rapprochement-regles.md`, section 0, liste ce qu'elle ne couvre pas (réutilisation d'identifiant, contenu modifié, liens durs). **Ni un chemin, ni un nom, ni une taille seule, ni une date seule.**
- **Proposition** : un rapprochement **plausible, non prouvé** ; jamais appliqué sans geste ; **n'est pas une preuve d'identité** : elle est présentée avec ses raisons, ses limites et ses conséquences. **Livraison 2 : implémentée** (calculée à la demande, jamais stockée).
- **Mise à part** (livraison 1) : rien n'est attribué ; la photo partie garde ses décisions et appartenances, **conservées à part** et affichées dans « Rapprochements ». Elles ne sont appliquées à aucun fichier sans preuve.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Mes décisions et mes collections suivent une photo renommée ou déplacée (Priority: P1)

J'ai trié des photos (décisions, collections). Je réorganise mes dossiers dans le Finder (je renomme `IMG_1042.jpg` en `Mariage-église.jpg`, je range un dossier dans `2024/03/Mariage`). J'actualise la bibliothèque. Les photos réapparaissent **à leur nouvel emplacement avec leurs décisions et leurs collections**, sans que je refasse rien.

**Why this priority**: c'est le trou le plus coûteux de l'identité par chemin (`specs/README.md`, chantiers ouverts) : aujourd'hui une réorganisation transforme chaque photo en nouvelle photo sans décision et laisse des décisions que personne ne voit. C'est aussi le seul cas où un signal **sans lecture du contenu** est une preuve.

**Independent Test**: bibliothèque temporaire de photos synthétiques, décisions et appartenances posées ; renommer, déplacer, ranger un dossier ; découverte complète ; vérifier que chaque photo a le même identifiant, le nouveau chemin, la même décision et les mêmes collections, et qu'**aucune** autre photo n'a hérité de quoi que ce soit.

**Acceptance Scenarios**:

1. **Given** une photo décidée « Conserver » et rangée dans la collection « À imprimer », **When** son fichier est renommé et qu'une actualisation complète a lieu, **Then** la photo est à son nouveau nom avec « Conserver » et dans « À imprimer » ; le nombre de photos de la bibliothèque et de la collection n'a pas changé ; la collection n'a **aucun** membre introuvable.
2. **Given** un dossier de 100 photos dont 30 sont décidées, **When** il est renommé et déplacé dans un autre dossier, **Then** les 30 décisions suivent, les 70 autres photos sont à leur nouvel emplacement comme de nouvelles photos sans donnée, et rien n'est perdu.
3. **Given** deux photos décidées **dont les noms sont échangés** (`a.jpg` ↔ `b.jpg`), **When** une actualisation complète a lieu, **Then** chaque décision suit **son** fichier (pas son nom).
4. **Given** une photo déplacée puis renommée (chaîne `A → B`, puis `B → C`) **entre deux actualisations**, **When** l'actualisation a lieu, **Then** elle est reconnue (l'identité du fichier traverse la chaîne).
5. **Given** une photo **sans** décision ni collection renommée, **When** l'actualisation a lieu, **Then** elle est une nouvelle photo, comme aujourd'hui (rien à conserver).
6. **Given** une période affichée (007) ou un filtre actif, **When** une photo suivie change de mois par déplacement, **Then** l'arbre des périodes, le filtre et les collections intelligentes reflètent son **nouvel** emplacement, sans résidu de l'ancien.

---

### User Story 2 - Je comprends ce qui a été rapproché et je peux le défaire (Priority: P2)

Après l'actualisation, un avis me dit « 5 photos retrouvées après déplacement ; décisions et collections conservées » avec un bouton « Voir ». La feuille « Rapprochements » liste chaque photo : ancien et nouveau chemin, **pourquoi** l'application l'a reconnue (en clair, sans jargon), et un bouton **Défaire**.

**Why this priority**: un rapprochement automatique n'est acceptable que s'il est **visible, expliqué et réversible** (constitution, principe IV ; brief : « permettre de corriger une erreur »).

**Independent Test**: appliquer un rapprochement automatique sur des fichiers temporaires, lire l'explication, défaire, constater l'état final.

**Acceptance Scenarios**:

1. **Given** un rapprochement automatique, **When** j'ouvre la feuille, **Then** je vois l'ancien chemin, le nouveau, la date et l'heure, et une explication du type « Même fichier du disque : même identifiant, même taille et même date de modification » (jamais « reconnue par IA », jamais « identique » sans dire sur quoi).
2. **Given** un rapprochement dont l'observation de départ est une **référence prise à la mise à jour** (`baseline`), **When** je lis l'explication, **Then** elle le dit : « référence prise le … ; le contenu au moment de votre décision n'est pas vérifiable ».
3. **Given** un rapprochement appliqué, **When** je clique **Défaire**, **Then** le fichier à son nouvel emplacement redevient une photo **sans** donnée de l'ancienne, la photo partie redevient **mise à part** avec ses décisions et appartenances, la paire n'est **plus jamais** rapprochée tant que le candidat reste tel quel. **Défaire ne restaure que ce que le rapprochement a fait** : si une décision a été modifiée ou une photo ajoutée à une collection **depuis**, l'annulation est **refusée et expliquée**, sans rien écrire, plutôt que d'écraser votre changement.
4. **Given** un rapprochement défait, **When** une actualisation a lieu, **Then** il n'est pas recréé.

---

### User Story 3 - Rien n'est perdu ni attribué à tort quand le dossier, le volume ou la découverte sont douteux (Priority: P3)

Je débranche mon disque, je renomme le dossier de la bibliothèque, je lance puis j'interromps une actualisation, un autre disque est monté au même endroit, ou le dossier est resté vide : **aucune photo n'est retirée, aucune décision ne change d'attribution, aucun rapprochement définitif n'a lieu.** L'application me le dit.

**Why this priority**: ces situations sont fréquentes avec des disques externes et c'est là qu'un rapprochement ou une suppression se tromperait **en silence**. Trois gardes existent ; deux sont à ajouter (`research.md`, section 8).

**Independent Test**: pour chacun des cas (dossier absent, inaccessible, sous-dossier illisible, annulation, volume différent, dossier vide ou presque vidé), comparer le catalogue **avant** et **après** : identique, hors lignes déjà écrites par lots.

**Acceptance Scenarios**:

1. **Given** une bibliothèque sur un volume absent, **When** une actualisation est tentée, **Then** les photos restent, `unavailable`, sans départ ni rapprochement (comportement actuel conservé).
2. **Given** une découverte annulée ou qui rencontre un sous-dossier illisible, **When** elle se termine, **Then** aucune ligne n'est supprimée, aucun départ n'est créé, aucun rapprochement n'est appliqué.
3. **Given** un **autre** volume monté au même chemin (identité du volume différente de celle enregistrée), **When** une actualisation a lieu, **Then** rien n'est retiré ni rapproché, un avis l'explique, et un geste explicite « Utiliser ce volume » est proposé.
4. **Given** un dossier présent mais **vide** (ou dont la découverte revoit moins de la moitié des photos connues, pour au moins vingt photos connues), **When** une actualisation a lieu, **Then** rien n'est retiré ni rapproché, les données sont conservées ; un avis dit « Le dossier semble vide ou très différent… Rien n'a été retiré ni rapproché » ; l'utilisateur vérifie le dossier puis actualise (l'avis revient tant que le dossier reste ainsi), ou choisit « Retirer quand même » après confirmation. **Cette heuristique n'est pas une garantie** : elle s'ajoute aux contrôles de découverte complète, d'accès, d'annulation et de volume, sans jamais les remplacer ; une réorganisation de masse (tous les fichiers revus) ne la déclenche pas.
5. **Given** une interruption **pendant** l'écriture finale (échec simulé), **When** l'application redémarre, **Then** le catalogue est celui d'**avant** (ni départ à moitié écrit, ni photo à moitié déplacée).

---

### User Story 4 - Les cas plausibles me sont proposés, jamais appliqués seuls (Priority: P4, livraison 2, **implémentée et validée par l'utilisateur le 2026-12-02**)

Mon disque est en exFAT, ou j'ai copié un fichier en conservant ses dates puis supprimé l'original, ou un fichier est revenu au même chemin après avoir disparu : aucune preuve forte n'existe. L'application **n'attribue rien** mais me **propose** : « Cette photo a peut-être été déplacée vers … ». Je confirme, je refuse, ou je choisis entre plusieurs candidats.

**Why this priority**: sans elle, la livraison 1 laisse les volumes sans identifiant fiable à l'ancien comportement. Elle demande une interface de confirmation et de conflit : plus lourde, donc **après** un point d'arrêt (livraison 1 validée).

**Independent Test**: fichiers temporaires + observateur de test sans identifiant : chaque situation produit une proposition et **aucune** écriture tant que l'utilisateur n'a rien confirmé.

**Acceptance Scenarios**:

1. **Given** un départ et **un** candidat de même taille et de même date exacte, mais **sans** identifiant de fichier utilisable, **When** j'ouvre la feuille, **Then** je vois la proposition avec ses raisons et ses limites (« taille et date identiques ; non prouvé ») ; **rien n'a été appliqué**.
2. **Given** une proposition, **When** je clique **Confirmer**, **Then** le rapprochement est appliqué comme en US1 (journal, annulation possible) avec la mention « confirmé par vous ».
3. **Given** une proposition, **When** je clique **Ce n'est pas la même**, **Then** la paire n'est plus jamais proposée tant que le candidat reste identique, et le départ reste non résolu.
4. **Given** **plusieurs** candidats pour un départ (ou plusieurs départs pour un candidat), **When** j'ouvre la feuille, **Then** **tous** sont listés et je choisis **un** ou **aucun** ; rien n'est choisi pour moi.
5. **Given** un candidat qui a **déjà** une décision différente de celle du départ, **When** je confirme, **Then** je choisis explicitement laquelle garder ; **aucune n'est écrasée sans mon choix**, les deux sont gardées dans le journal et **Défaire** restitue l'autre.
6. **Given** une photo supprimée puis recréée **au même chemin** (autre contenu, autre date), **When** l'actualisation a lieu, **Then** elle **n'hérite de rien** ; au plus, une proposition « un fichier est revenu au même chemin ; contenu non vérifié » apparaît.
7. **Given** une copie identique conservée à deux endroits (aucun départ), **Then** aucune proposition n'existe et aucune décision n'est copiée. **Given** l'original supprimé ensuite, **Then** la copie est **proposée**, jamais appliquée seule.
8. **Given** une photo mise à part sans proposition (rien en commun avec aucun fichier), **When** je choisis « Rattacher à une photo… », cherche un fichier de la bibliothèque et le choisis, **Then** je vois les deux côtés, ce qu'il en résulterait et qu'**aucun signal commun** n'a été relevé ; rien n'est écrit avant mon geste « Rattacher » ; le rapprochement est journalisé « rattaché à la main » et se défait comme les autres.

---

### Edge Cases

- **Remplacement au même chemin** (identifiant de fichier **différent** sur le même volume, photo qui porte des données) : les décisions et appartenances sont **mises à part** (cause « remplacé »), une **nouvelle** photo est créée pour le nouveau fichier et **n'hérite de rien** ; si l'ancien fichier se retrouve ailleurs (échange de noms, fichier déplacé par-dessus), il est rapproché par ailleurs. **Limite assumée** : une réécriture atomique (un éditeur écrit un temporaire puis renomme par-dessus) change l'identifiant ; elle est **indistinguable** d'un remplacement et met les décisions à part (elles ne sont pas perdues ; la livraison 2 pourra les reproposer). Un même identifiant au même chemin n'est jamais un départ.
- **Lien dur** (deux chemins, un fichier) : `st_nlink > 1` rend l'identifiant **inutilisable** (aux deux observations) ; aucun rapprochement automatique. Un chemin unique parmi les chemins découverts ne prouve **pas** l'absence d'un lien (un lien peut être hors de la bibliothèque) : seul `st_nlink` le dit.
- **Même identifiant de fichier, contenu modifié sur place** : **limite déclarée, non détectable sans stratégie supplémentaire** (hachage ou empreinte : slices suivantes). La photo reste la même, garde ses décisions, et l'observation est remise à zéro (une décision antérieure n'est alors plus rapprochée toute seule : prudence).
- **Métadonnées modifiées seules** (même chemin) : même photo, comme aujourd'hui. **Renommée et modifiée** : la taille ou la date diffère, aucun rapprochement ; la photo est mise à part (livraison 1).
- **Déplacement entre deux bibliothèques** : non résolu dans la 008 (les collections sont par bibliothèque ; politique à décider). La photo partie reste en attente ; rien n'est copié.
- **Photo qui sort de la bibliothèque puis revient** : même traitement qu'un départ suivi d'un candidat (preuve forte en livraison 1 ; sinon mise à part).
- **Dossier renommé** (100 fichiers) : un seul passage, une seule transaction, des rapprochements un à un ; ceux qui n'ont pas de preuve forte sont mis à part, **sans bloquer** les autres.
- **Échange de noms**, **chaîne de renommages** : traités par l'identifiant du fichier, pas par le nom (US1).
- **Majuscules / minuscules, formes Unicode du nom** : les chemins sont stockés en forme NFC ; un renommage qui ne change que cela garde son chemin NFC, donc aucun départ.
- **Sidecar `.xmp`** : il suit le fichier par son nom ; sa relecture est déclenchée par le changement de chemin (comportement existant des mots-clés) ; il n'est **jamais** une preuve d'identité.
- **Services de synchronisation (iCloud Drive, Dropbox, etc.) qui évincent ou réécrivent des fichiers** : **non vérifié**. Aucune hypothèse ; un fichier qui disparaît puis revient suit les règles des départs (aucune perte, jamais d'attribution à tort).
- **Photo disparue qui porte une décision et dont un membre de collection est « oublié »** (005) : **l'oubli de l'appartenance d'une photo mise à part en attente de rapprochement est refusé** (FR-026) : « Oublier » est indisponible pour elle, l'interface dit pourquoi, et la photo reste rattachable avec ses collections. (Ce point avait d'abord été laissé tel quel en livraison 2, avec une invite enrichie prévue puis non réalisée ; il a été corrigé avant l'essai final, voir `verification.md`, section 15.)
- **Données antérieures à la 008** : une photo déjà connue reçoit une **référence** (`baseline`) à la première découverte complète suivante ; ses décisions **plus anciennes** que cette référence ne sont **jamais** rapprochées toutes seules (pas de certification rétroactive) ; les décisions et appartenances **déjà orphelines** ne sont ni lues ni modifiées. Une décision prise **après** la référence est rapprochée, et la preuve affichée dit « référence prise le … ; le contenu au moment de votre décision n'est pas vérifiable ».
- **Nombre de photos suivies très grand** (tout décidé) : le coût est borné par le nombre de photos **qui portent des données** et par des recherches indexées ; **mesure** à T009 de `tasks.md`, non promise.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Après une découverte **complète** d'une bibliothèque, une photo qui porte une décision ou une appartenance et dont le fichier a changé d'emplacement **dans la même bibliothèque** est rapprochée **automatiquement** **si et seulement si** la preuve forte est établie et unique (`contracts/rapprochement-regles.md`, R1 et R2). Elle garde son **identifiant**, ses décisions et ses appartenances.
- **FR-002** : Un chemin, un nom de fichier, une taille seule, une date seule, une empreinte périmée ou la proximité de noms **ne sont jamais** une preuve suffisante. Aucune attribution n'a lieu sur ces seuls signaux (R4).
- **FR-003** : Une photo **sans** donnée de l'utilisateur n'est pas suivie : elle disparaît et réapparaît comme aujourd'hui (R0).
- **FR-004** : Quand la preuve n'est pas forte, le cas est **mis à part** (livraison 1 ; **proposé** en livraison 2, avec confirmation, refus mémorisé ou rattachement à la main). Rien n'est jamais fusionné en silence.
- **FR-005** : Plusieurs candidats, plusieurs départs pour un candidat, un candidat qui porte déjà des données (conflit), ou un lien dur : **aucun automatisme**, rien n'est écrasé ; en livraison 2 **tous** les candidats sont montrés (20 au plus par photo, le reste annoncé) et l'utilisateur en choisit un ou aucun ; la concurrence entre départs est dite.
- **FR-006** : Aucun départ, aucune suppression de ligne, aucun rapprochement après une découverte non complète (annulée, partielle, dossier absent ou inaccessible, volume différent, dossier suspect).
- **FR-007** : Les départs, rapprochements, suppressions et le journal s'écrivent en **une seule transaction** : ensemble ou rien.
- **FR-008** : Chaque rapprochement enregistre les **signaux** qui l'ont décidé (avec valeurs), le mode (automatique ou confirmé), la base de l'observation (`observed` ou `baseline`) et l'heure ; l'explication affichée en est **calculée**.
- **FR-009** : Un rapprochement se **défait** en une action **avec confirmation** ; l'état final est exactement celui décrit en US2 ; la paire est mise au **veto** ; aucun fichier n'est touché. L'annulation est **refusée et expliquée**, sans écriture, si ce n'est plus le rapprochement le plus récent de la photo, si la photo a bougé ou le fichier changé, si la décision a été modifiée ou une appartenance ajoutée depuis, ou si un départ est ouvert.
- **FR-010** : Un conflit (candidat qui porte déjà une décision ou une appartenance) n'écrase rien : en livraison 1 le rapprochement automatique est **refusé** et les deux sont conservés ; en livraison 2, quand les deux côtés portent deux décisions **différentes**, la confirmation **exige un choix explicite** (rien n'est préselectionné), la décision écartée est **enregistrée dans le relevé** et « Défaire » la restitue ; les collections sont **réunies sans doublon**, rien n'est retiré en silence.
- **FR-011** : Un avis informe après chaque actualisation qui a rapproché ou mis à part des photos, ou qui n'a rien retiré ni rapproché (et pourquoi) ; il ne bloque rien et se ferme.
- **FR-012** : Une photo rapprochée reste cohérente dans **toutes** les vues existantes (bibliothèque, période, filtre, collection intelligente, collection manuelle, personne) : même identifiant, nouvel emplacement, aucune ligne en double.
- **FR-013** : Les photos déjà connues à la mise à jour reçoivent une observation `baseline` à la première découverte qui les revoit ; une décision ou appartenance **antérieure** à l'observation n'est jamais rapprochée ; les décisions et membres **déjà orphelins** ne sont **ni lus ni modifiés** par la 008.
- **FR-014** : La découverte ne lit **que** `stat` et ne modifie, ne crée, ne supprime rien dans les dossiers de photos, sidecars ou `.mediahub/` (constitution, principe III).
- **FR-015** : Le travail reste hors du thread d'interface, annulable ; **aucun hachage de contenu** n'est fait dans la 008 (livraisons 1 et 2).
- **FR-016** : Une migration `v7-relocation` ajoute trois tables et **ne modifie aucune table existante** ; elle est atomique (échec : tout est annulé) ; la version précédente de l'application **ouvre et utilise** un catalogue migré (GRDB ignore une migration appliquée qu'il ne connaît pas ; les suppressions de photos emportent l'observation par `ON DELETE CASCADE`) ; tout cela est **testé sur des catalogues temporaires**.
- **FR-017** : Les tests existants passent, **sauf la liste fermée** de onze tests évolués (six de schéma, cinq de comportement) décrite dans `verification.md`, section « Tests existants évolués » ; aucune assertion de comportement n'a été supprimée : les cinq tests de comportement décrivent désormais un volume sans identifiant de fichier, et un test frère décrit APFS.
- **FR-018** : Les textes disent « photo », « emplacement », « retrouvée », « mise à part » ; jamais « identique » sans le critère, jamais « reconnue » pour une IA, jamais « fusionnée » (testé).
- **FR-019** : Accessibilité et disposition : libellés lisibles par VoiceOver (textes testés, écoute **non** vérifiée), feuille utilisable à la taille minimale de la fenêtre, aucun `.fixedSize(horizontal: false, vertical: true)`.
- **FR-020** : Une bibliothèque dont le volume est connu et **différent** de celui enregistré n'est **jamais** vidée ni rapprochée ; l'utilisateur peut accepter le nouveau volume par un geste explicite.
- **FR-021** (livraison 2) : Une **proposition** est calculée à la demande (jamais stockée) à partir de faits relevés : (a) même taille et même date à la nanoseconde, avec un identifiant de fichier égal, différent ou indisponible, **ou** (b) même chemin. Un nom, une taille seule ou une date seule n'en produisent jamais. Elle est présentée avec ses raisons, la mention « ce n'est pas une preuve », et ce qui arriverait aux décisions, aux collections et aux fichiers **avant** toute confirmation. **Aucun fichier n'est déplacé, renommé ni modifié.**
- **FR-022** (livraison 2) : **Confirmer** est un geste explicite (bouton par défaut : « Annuler ») ; les données affichées sont **revérifiées** dans la transaction d'écriture (sinon refus « données changées depuis l'affichage », rien d'écrit, écran relu, choix à refaire). La photo mise à part garde son identifiant ; l'ancienne photo du fichier retrouvé cesse d'être une photo distincte.
- **FR-023** (livraison 2) : **Ce n'est pas la même** mémorise un refus pour ce fichier **tel qu'il est** (chemin, taille, date) ; il n'est plus proposé tant que ces trois valeurs sont inchangées ; il le redevient si le fichier change ; le **rattachement à la main** reste possible.
- **FR-024** (livraison 2) : **Rattacher à une photo…** permet de chercher un fichier de la **même** bibliothèque et de passer par le même écran de confirmation (aucun signal commun dit comme tel). Entre bibliothèques : refus.
- **FR-025** (livraison 2) : « Défaire » une confirmation qui a réuni des données ne s'applique que si ces données sont **exactement** dans l'état laissé par la confirmation ; sinon refus expliqué (« données changées depuis »), sans écriture.
- **FR-026** (livraison 2, correction) : « Oublier les photos introuvables » (005) **ne supprime jamais** l'appartenance à une collection d'une photo mise à part en attente de rapprochement (départ ouvert), **quelle que soit la commande appelée et même si une confirmation d'oubli était déjà ouverte** ; l'interface rend l'action indisponible quand rien n'est oubliable, **dit pourquoi**, et, quand une partie seulement l'est, dit que « Oublier » ne retire que les autres. L'oubli reste possible pour les photos introuvables qui n'attendent aucun rapprochement.
- **FR-027** (livraison 2, correction) : **aucun compteur plafonné n'est présenté comme un total exact** : les totaux (historique, photos mises à part, propositions, résultats de recherche) viennent du catalogue, et toute liste partielle dit « n affichés sur N » et propose « Afficher davantage » (par pages de 50 entrées, 20 groupes de propositions, 20 candidats par photo, 40 résultats de recherche) ; **aucune entrée ne reste inaccessible à cause d'un plafond** (la page ne fait que croître jusqu'au total).

### Key Entities *(include if feature involves data)*

- **Observation** (`src_file_obs`, recalculable) : pour une photo présente, identifiant de fichier utilisable (ou absent), identité et type du volume, taille, date exacte, instant, base `observed` ou `baseline`.
- **Rapprochement / départ** (`cull_relocation`, données de l'utilisateur) : un départ non résolu, ou un rapprochement appliqué (mode, signaux, nouvel emplacement, de quoi défaire).
- **Veto** (`cull_relocation_veto`) : une paire départ / candidat refusée.
- **Candidat** : une photo présente de la même bibliothèque, vue par la découverte, évaluée contre un départ (valeur en mémoire, pas stockée).
- Détail et contraintes : `data-model.md`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Sur la matrice de fichiers temporaires, **100 %** des renommages, déplacements, rangements de dossier, échanges de noms et chaînes **à preuve forte** conservent identifiant, décision et appartenances après **une** actualisation.
- **SC-002** : Sur la **même** matrice, **0** décision ou appartenance attribuée à une autre image, **0** fusion silencieuse (cas : remplacement après absence, copie identique, copie puis suppression, lien dur, réécriture atomique, ambiguïtés).
- **SC-003** : Chaque rapprochement appliqué a une explication lisible et se défait en **une** action, état final vérifié (US2).
- **SC-004** : Pour chaque garde (dossier absent, inaccessible, sous-dossier illisible, annulation, volume différent, dossier vide ou presque vidé, échec dans la transaction), le catalogue après la découverte est **identique** à celui d'avant, hors lignes écrites par lots (comparaison de tables).
- **SC-005** : Tous les tests existants passent, **sauf** la liste fermée de `verification.md` (qui passent après leur évolution documentée).
- **SC-006** : Après passage d'un catalogue de la version précédente à la v7 puis retour de la version précédente, `cull_decision`, `cull_member` et `src_asset` sont **identiques** ligne à ligne, aucun objet de v1 à v6 n'a changé, et un échec de migration annule tout (catalogues temporaires).
- **SC-007** : **Mesure** (non asserée, conditions consignées, **pas** une validation de la performance de l'application) : surcoût des observations à la découverte de 50 000 photos, et durée du rapprochement pour 1 000 départs parmi 50 000 photos.
- **SC-008** : Les contrôles manuels de `quickstart.md` sont **faits par l'utilisateur** et consignés à part des tests. **Livraison 1 : validée par l'utilisateur le 2026-12-02 (sans détail des scénarios). Livraison 2 : validée par l'utilisateur le 2026-12-02 (quatre contrôles : proposition après copie sans choix présélectionné et « Oublier » protégé ; refus mémorisé et conflit résolu explicitement ; annulation qui restitue décisions et appartenances ; retouche mise à part sans rapprochement automatique).**

## Assumptions

- **Périmètre** : une bibliothèque à la fois ; **APFS seulement** pour l'automatique (HFS+, exFAT, réseau : aucun rapprochement automatique, comportement de la 002 conservé) ; sur les autres volumes (HFS+, exFAT, réseau), la livraison 2 **propose** (identifiant « indisponible », taille et date égales) sans jamais appliquer seule ; **non vérifié sur un tel disque réel** (seuls des tests simulant l'absence d'identifiant existent). Les limites de la section « Edge Cases » sont **déclarées**, pas masquées.
- **Aucun hachage de contenu** dans la 008 : empreinte du fichier, empreinte de l'image, index MediaHub sont des slices suivantes (`research.md`, section 7).
- **Aucune lecture ni écriture de fichiers** autre que `stat` ; l'ouverture déjà faite par la découverte (lisibilité) est inchangée.
- **Les photos déjà orphelines** avant la 008 restent telles quelles : aucune identité certaine n'est imposée à des fichiers déjà disparus, aucune empreinte calculée aujourd'hui n'est présentée comme celle d'une ancienne décision.
- **Constat de système** de `research.md`, section 3 : fait sur **une** machine, **un** système de fichiers (APFS). HFS+, exFAT, réseau, volumes restaurés, services de synchronisation : **non vérifiés**.
- **Les collections sont par bibliothèque** (`research.md`, section 1) ; le déplacement entre bibliothèques n'est donc pas traité ici.
- Aucune bibliothèque réelle, aucun fichier de l'utilisateur n'est utilisé pour les tests ni pour la démonstration (fichiers synthétiques dans des dossiers temporaires).
