# Research: Mots-clés des photos et filtre par mot-clé

Décisions d'implémentation pour `specs/003-photo-keywords`. Les justifications
d'architecture restent dans `docs/` (`02-architecture.md`, section 6, « Mots-clés »).
Ceci ne les recopie pas : ce sont les constats nouveaux, les choix de cette
slice et les écarts signalés.

## 1. Ce qu'ImageIO lit réellement (sonde du 2026-12-01)

`docs/02-architecture.md` (section 5) et `docs/03-plan.md` (essai 0a) donnaient
la lecture des métadonnées par ImageIO comme **hypothèse à confirmer**. Elle a
été essayée, avec un programme jetable, sur des fichiers **synthétiques** écrits
dans un dossier temporaire (supprimé ensuite) : images de 64 × 48 pixels, XMP
écrits d'après le format des champs de digiKam. Aucune photo, aucun sidecar,
aucun catalogue réel n'a été ouvert. Le programme n'est pas conservé : les
fixtures de la slice sont reconstruites par les tests (`plan.md`).

| Essai | Résultat |
|---|---|
| JPEG, HEIC, TIFF, PNG avec XMP intégré contenant `dc:subject`, `lr:hierarchicalSubject`, `digiKam:TagsList`, `MicrosoftPhoto:LastKeywordXMP` | **Les quatre champs sont lus** pour les quatre formats (`CGImageSourceCopyMetadataAtIndex`), valeurs et types (`bag`, `seq`) intacts, accents compris |
| Sidecar XMP bien formé, lu par `CGImageMetadataCreateFromXMPData` | **Les quatre champs sont lus** |
| Sidecar sans champ de mot-clé (par exemple seulement `xmp:Rating`) | lisible, aucun mot-clé : il ne se confond pas avec un sidecar illisible |
| Sidecar **tronqué** à la moitié | **ImageIO renvoie un résultat partiel** : trois mots-clés sur quatre, le dernier coupé (« Église »). **Dangereux** : un sidecar mal formé ne doit jamais être lu à moitié |
| Sidecar vide, ou octets quelconques | `nil` : détectable |
| JPEG avec IPTC seul (segment XMP retiré à la main) | ImageIO expose les mots-clés IPTC **dans `dc:subject`**. Les drapeaux `iio:hasIIM` (présent) et `iio:hasXMP` (absent) distinguent l'origine |
| JPEG écrit avec un XMP seul | ImageIO **recopie `dc:subject` dans le dictionnaire IPTC** à l'écriture : pour fabriquer « XMP différent d'IPTC », il faut assembler les segments à la main |
| JPEG tronqué au tiers | aucune métadonnée, **aucune erreur** : ImageIO ne dit pas « tronqué » |
| JPEG dont un élément du XMP est abîmé | `dc:subject` lu quand même, ici par le détour de l'IPTC recopié : une métadonnée XMP abîmée n'est **pas détectable** par ImageIO seul. Revérifié le 2026-12-01 sur la fixture F22 (balise `</rdf:Bag>` supprimée) : le mot-clé « Zeta » est lu, sans signalement. Limite connue, non corrigée |
| « Église » en forme composée et décomposée | `==` de Swift les dit égales (équivalence canonique), mais leurs octets UTF-8 diffèrent (7 et 8) : SQLite les comparerait différentes |

**Conséquences, retenues dans le plan et les contrats**

- Un sidecar est d'abord **validé comme XML bien formé en entier** (`XMLParser`), puis lu. Sinon : illisible, aucun mot-clé retenu (FR-004).
- Les drapeaux `iio:hasXMP` et `iio:hasIIM` ne figurent **pas** dans la liste des balises (`CGImageMetadataCopyTags`) : ils ne se lisent que par leur chemin (`CGImageMetadataCopyStringValueWithPath`). Le premier code les cherchait dans la liste et ne les trouvait jamais ; `MetadataReaderTests` l'a révélé.
- L'origine IPTC se reconnaît à `iio:hasXMP` absent (**incomplet**, voir 1 bis et 1 ter : avec un XMP sans `dc:subject`, ImageIO rend l'IPTC dans `dc:subject` et `hasXMP` est vrai).
- Toute valeur est normalisée (NFC, espaces, casse) **avant** d'être stockée ou comparée.
- « Non lue » pour une image vient de la **lisibilité de l'image** (`ImageDecoder.isReadable`, déjà utilisée par la découverte) et des erreurs d'ouverture, pas d'un message d'ImageIO.

**Non vérifié, et donc non promis** : `mediapro:CatalogSets`, `acdsee:categories`, `Exif XPKeywords` (non lus par choix) ; XMP et IPTC différents dans une image **TIFF, HEIC ou PNG** (seul le JPEG a été assemblé) ; fichiers **réellement écrits par digiKam** (les fixtures décrivent le format de digiKam d'après l'étude, elles ne le prouvent pas : `docs/03-plan.md`, section 4, limite déjà posée).

### 1 bis. Résultats de T002 (2026-12-01, seconde sonde)

Même méthode : programme jetable hors du dépôt, fichiers synthétiques dans un
dossier temporaire supprimé ensuite, aucune photo, aucun sidecar ni catalogue
réel. Les JPEG « XMP et IPTC différents » sont assemblés octet par octet : un
segment APP1 (XMP, `dc:subject`) et un segment APP13 (Photoshop 8BIM `0x0404`,
jeu IPTC `2:25`). Résultats **sur JPEG seulement**.

**(a) XMP et IPTC différents : ImageIO ne montre que l'un des deux, jamais les deux.**

| Fichier assemblé | `dc:subject` rendu | Dictionnaire IPTC rendu | Drapeaux |
|---|---|---|---|
| XMP `Architecture` + IPTC `Paris` | `Architecture` | `Architecture` | `hasXMP`, `hasIIM` |
| XMP sans `dc:subject` (seulement `xmp:Rating`) + IPTC `Paris` | **`Paris`** | `Paris` | `hasXMP`, `hasIIM` |
| XMP `Architecture`, `Paris` + IPTC `Paris` | `Architecture`, `Paris` | idem | `hasXMP`, `hasIIM` |
| IPTC `Architecture`, `Paris` seul | `Architecture`, `Paris` | idem | `hasIIM` seul |
| IPTC `Architecture` puis XMP `Paris` (ordre inverse des segments) | `Paris` | `Paris` | `hasXMP`, `hasIIM` |
| XMP `Architecture` seul | `Architecture` | idem | `hasXMP` seul |

Constats :

1. **ImageIO ne réunit pas XMP et IPTC.** Quand le XMP porte `dc:subject`, il est rendu, **et le dictionnaire IPTC rend lui aussi les valeurs du XMP** : les mots-clés propres à l'IPTC (`Paris` dans la première ligne) **ne sont visibles par aucune API d'ImageIO**.
2. Quand le XMP n'a pas de `dc:subject`, ImageIO rend l'IPTC **dans `dc:subject`**. Dans ce cas, `hasXMP` est vrai : l'origine IPTC ne se reconnaît plus à `hasXMP` absent (la règle de la section 1 était incomplète). Le **champ** consigné pour ces valeurs serait donc `dc:subject` alors que l'octet vient de l'IPTC. Le mot-clé, lui, est bien lu et reste de l'image.
3. L'ordre des segments ne change rien : le XMP prévaut.
4. Seul `hasXMP` **et** `hasIIM` ensemble disent « un bloc IPTC existe qu'ImageIO a pu masquer ». Ils ne disent pas s'il porte d'autres mots-clés.

**Conséquence** : toute lecture qui ne s'appuie que sur ImageIO **perd** les mots-clés d'un bloc IPTC différent du XMP. Le choix a été fait le 2026-12-01 : **signaler, ne pas lire** (section 1 ter).

**(b) JPEG tronqué.**

| Troncature | `ImageDecoder.isReadable` | Mots-clés lus |
|---|---|---|
| dans les premiers octets, dans l'en-tête ou **dans le segment XMP** | **faux** | aucun |
| après l'en-tête, dans les données de pixels (1/3, 1/2, 10 derniers octets) | **vrai** (le décodage rend une image partielle) | ceux du XMP, intacts |

Donc : un fichier tronqué avant ses données de pixels est « illisible » (jamais « Aucun mot-clé »). Un fichier tronqué **après** son en-tête est considéré lisible et ses mots-clés, qui sont intacts, sont lus : l'image est abîmée, pas ses métadonnées. La fixture F16 doit donc être tronquée **dans l'en-tête** ; la troncature tardive est une caractérisation de `MetadataReaderTests`, pas une fixture de la matrice.

**(c) GIF et WebP.** ImageIO a relu l'XMP d'un GIF **qu'il avait écrit** et d'un WebP assemblé à la main (VP8X, VP8L, bloc `XMP `) : `dc:subject` et `hasXMP` rendus. Un GIF assemblé à la main à la façon de Photoshop (extension `XMP DataXMP`) **n'a pas été lu**, sans que l'on sache si c'est ImageIO ou l'assemblage. Preuve **partielle, sur fichiers synthétiques**. **Décision conservée** : GIF et WebP restent « mots-clés intégrés non lus » (FR-001), signalés comme tels ; leurs sidecars sont lus. Lever cette limite serait un changement de règle à décider, de coût faible, sur des fichiers réels.

### 1 ter. Décision du 2026-12-01 : IPTC avertissement, lecture complète différée

**Retenu** : quand une image porte un XMP **et** un bloc IPTC (`iio:hasXMP` et `iio:hasIIM` tous deux vrais, image lue), les mots-clés IPTC sont considérés **non lus** et la lecture **potentiellement incomplète**.

- Les mots-clés effectivement lus (ceux que rend ImageIO) sont **conservés**, avec leur provenance (`image` ou `sidecar`).
- L'avertissement est un **fait à part**, pas une provenance : « Lecture potentiellement incomplète : les mots-clés IPTC de cette image ne sont pas lus. » Il s'affiche sous les mots-clés du bloc, jamais sur une ligne de mot-clé.
- Si aucun mot-clé n'a été extrait dans ce cas, le bloc dit « **Aucun mot-clé lu** », pas « Aucun mot-clé » sans réserve (l'état reste « lue sans mot-clé », distinct de « non lus »).
- Stocké dans `src_meta.iptc_unread` (0 ou 1), recalculé à chaque lecture de l'image ; jamais vrai pour une image non lue ou non prise en charge. Aucune valeur IPTC n'est inventée ni rangée dans `src_keyword`.
- Le catalogue sait dire, par bibliothèque, combien de photos portent cette limite (`keywordReadLimits(inLibrary:)`, `KeywordReadLimits.isPotentiallyIncomplete`). Le futur filtre (story 2) doit s'en servir pour signaler que ses résultats sont potentiellement incomplets (`contracts/filtre-mots-cles.md`, section 3). Rien n'est encore branché à l'interface.

**Conséquences à connaître**

- L'avertissement est **prudent** : il est levé dès que les deux blocs existent, sans savoir si l'IPTC porte d'autres mots-clés. Il peut donc être **en trop** (même contenu dans les deux blocs, ou XMP sans `dc:subject` dont ImageIO a rendu l'IPTC : le mot-clé est alors lu). Il n'est jamais **en moins** pour les cas observés.
- Vérifié sur fichiers synthétiques : un TIFF écrit par ImageIO avec `dc:subject` reçoit un bloc IPTC recopié, donc l'avertissement ; un PNG et un HEIC écrits de même non. Des images passées par Lightroom, digiKam ou un outil qui écrit XMP **et** IPTC seront probablement souvent concernées : **non mesuré sur des photos réelles**.
- Le filtre ne retrouve pas une photo dont seul le bloc IPTC porte le mot-clé. L'avertissement le dit sur la photo ; il ne la retrouve pas.

**Différé** : la **lecture complète de l'IPTC** (lecture directe du segment APP13, ressource `0x0404`, jeu `2:25`, d'un JPEG, réunion avec le XMP, provenance `iptc:Keywords`) est une amélioration **différée**, non planifiée dans cette slice. Aucun lecteur binaire n'est écrit. Non démontrée pour TIFF, HEIC et PNG, dont le conteneur IPTC est autre. Elle ferait disparaître l'avertissement pour les cas qu'elle sait lire.

**Limite distincte, inchangée** : un élément du **XMP intégré corrompu** n'est pas détecté. ImageIO lit ce qu'il peut, sans le dire (fixture F22 : « Zeta » lu malgré un `</rdf:Bag>` supprimé). Sa détection **n'est pas acquise** ; elle n'est ni couverte par l'avertissement IPTC ni par aucun autre.

## 2. Tables du catalogue

- **Decision**: une migration ajoute quatre tables de la famille `src_`, toutes recalculables : `src_meta` (état de lecture d'une photo), `src_sidecar` (sidecars rattachés), `src_keyword` (valeurs brutes, avec provenance), `src_tag` (chemins consolidés, ancêtres compris). Détail dans [data-model.md](data-model.md).
- **Rationale**: `docs/02-architecture.md`, section 6, prévoit `src_sidecar`, `src_keyword` (« valeur telle qu'elle a été lue, champ par champ ») et `src_tag` (« vue consolidée, recalculable »). `src_meta` n'est créée qu'avec les colonnes utilisées ici (taille et date lues, état, date de lecture) : les colonnes de l'étude (date de prise de vue, appareil, note) ne sont pas ajoutées, principe IV (« ne créer que les tables et les colonnes qu'elle utilise »). Toutes référencent `src_asset(id)` avec `ON DELETE CASCADE` : ce sont des données dérivées d'un fichier, elles suivent la photo.
- **Alternatives considered**: ne stocker que `src_tag` (plus simple) — écarté : la provenance par champ et la relecture sans fichier (changer la règle de consolidation) en dépendent ; consolider à la volée à chaque filtre — écarté : coût proportionnel à la bibliothèque à chaque clic.
- **Ce qui ne bouge pas**: `cull_decision` n'a pas de clé étrangère (slice 002) et n'est ni lue ni écrite par la lecture des mots-clés. `src_asset` n'est modifiée que par les chemins existants (`upsertPhotos`, `removePhotos`) : **aucune colonne ajoutée**.

## 3. Effet d'une modification de métadonnées sur l'identité

Constat sur le code actuel (`Catalog.upsertPhotos`, `Catalog.removePhotos`,
`LibraryDiscovery`, migration `v2-cull-decision`) : l'identité d'une photo est
`Photo.id`, un entier `AUTOINCREMENT` attaché à (bibliothèque, chemin relatif).
`upsertPhotos` met à jour la ligne **par chemin** (`ON CONFLICT(root_id, rel_path)
DO UPDATE`) et conserve l'identifiant. `removePhotos` supprime une ligne dont le
chemin n'a pas été vu par une découverte **complète** ; l'identifiant n'est jamais
réattribué. `cull_decision` n'a pas de clé étrangère : la décision d'une photo
supprimée reste, inerte.

| Événement | Ce que la découverte voit | Photo | Décision | Mots-clés |
|---|---|---|---|---|
| Mot-clé ajouté ou retiré **dans l'image**, fichier réécrit sur place (même chemin, taille ou date différentes) | même chemin | **même `Photo.id`** | **conservée** (cas « modifié sur place » de `DecisionDiscoveryTests`, slice 002) | relus (taille ou date ont changé) |
| Mot-clé ajouté, retiré ou sidecar créé ou supprimé, **dans le sidecar seul** | l'image n'a pas changé ; le sidecar oui | même photo, ligne `src_asset` intacte | conservée | relus **seulement si le sidecar est suivi** (nouveau : `src_sidecar`) |
| Outil externe qui écrit un fichier temporaire puis le **renomme par-dessus** l'original | même chemin, jamais absent (le remplacement est atomique sur le disque) | même photo | conservée | relus |
| Outil externe qui **supprime puis réécrit**, ou renomme l'original avant d'écrire, pendant qu'**une découverte complète énumère** le dossier | chemin **absent** à cet instant | la ligne est **supprimée** ; le fichier recréé est une **nouvelle** photo | **non retrouvée** : l'ancienne décision reste inerte ; la nouvelle photo est « Sans décision » | relus pour la nouvelle photo |
| Image momentanément illisible (écriture en cours) | même chemin, état « illisible » | même photo | conservée | « non lus », relus à l'actualisation suivante |
| Fichier renommé ou déplacé, avec ou sans son sidecar | ancien chemin absent, nouveau chemin | **nouvelle** photo | non retrouvée (slice 002, inchangée) | lus à neuf ; un sidecar déplacé seul change les mots-clés effectifs |
| Même chemin, **autre image** | même chemin | même photo | **conservée**, même si l'image est tout autre (limite de la slice 002) | relus |
| Index des mots-clés supprimé, puis actualisation | inchangé | inchangée | inchangée | recréés (`FR-029`) |

**Ce que cette slice garantit**

- La lecture, l'actualisation et la reconstruction de l'index n'écrivent **jamais** dans `cull_decision` ni dans `src_asset` : leurs tables sont à part, et un test compare les lignes de décision octet par octet avant et après (SC-005).
- Une modification de **métadonnées** n'est pas un changement d'identité : tant que le chemin reste le même et que la découverte n'a pas vu le fichier absent, la photo, sa décision et sa pastille restent.

**Ce qu'elle ne garantit pas, et ne promet pas**

- La conservation d'une décision quand un outil externe fait **disparaître** le fichier de la vue d'une découverte, même un instant. Le danger **existait déjà** (slice 002, verification.md, section 6). Il devient **plus probable** avec cette slice, parce que son usage invite à modifier les mots-clés avec un autre outil puis à actualiser. L'application n'a aucun moyen de savoir si digiKam ou ExifTool remplacent un fichier de façon atomique ; ce n'est pas vérifié.
- Un rapprochement de fichiers renommés, déplacés ou recréés. Aucun n'est tenté.

**Ajustement minimal indispensable au parcours** (et rien d'autre) :

1. La **découverte énumère aussi les sidecars `.xmp`** pour les suivre (nom, taille, date). Ils ne deviennent pas des photos : `SupportedFormats` ne change pas, `src_asset` ne reçoit aucune ligne pour eux.
2. L'**actualisation** (⌘R) ne vide pas la grille ni la sélection (`AppModel.select(libraryID:restart:)` les remet à zéro aujourd'hui).
3. L'**avance après décision** suit l'ordre de la grille affichée, filtre compris (`AppModel.selectPhoto(after:)` utilise aujourd'hui `photos`).

**Aucune décision réellement bloquante.** Recommandation, à trancher **plus tard** et séparément : resserrer le retrait des photos disparues (ne retirer qu'après deux découvertes complètes qui ne la voient pas, ou garder la photo décidée « absente ») avant de trier beaucoup de photos réelles. C'est le chantier « Resserrer le retrait des photos disparues » déjà suivi dans `specs/README.md` ; il n'est pas ouvert ici.

## 4. Lecture, changement et reprise

- **Decision**: une seconde phase, après la découverte et **hors de l'acteur principal**, lit par lots de 20 photos. Une photo est lue quand elle n'a pas de ligne `src_meta`, ou quand la taille ou la date de l'image diffèrent de celles **enregistrées dans `src_meta` à la dernière lecture**, ou quand son sidecar (présence, taille, date, nom) diffère de `src_sidecar`. Chaque photo est écrite **dans une transaction** (valeurs brutes, chemins, état) : un arrêt laisse des photos complètes ou non lues, jamais à moitié lues.
- **Rationale**: la découverte réécrit `src_asset.size` et `.mtime` à chaque passage ; la comparaison doit donc se faire contre ce qui a été **lu**, enregistré à part dans `src_meta`. La grille apparaît d'abord (constitution V : le travail lourd hors de l'interface, avec progression et annulation, `WorkScope` existant).
- **Fichier non lu** : la taille et la date sont relevées **avant** la lecture. Un fichier modifié pendant la lecture présente donc, à la passe suivante, une taille ou une date différentes et est relu de lui-même. Un fichier **inchangé** qui n'a pas pu être lu n'est relu que par « Actualiser » (US3), pas à l'ouverture ni au relancement : sinon SC-004 (« 0 fichier relu ») serait faux pour toute bibliothèque contenant un fichier illisible. FR-008 et SC-004 sont précisés dans ce sens.
- **Limite acceptée**: une modification qui conserve la **taille** et la **date** n'est pas vue. Aucune empreinte n'est calculée (l'empreinte d'image est un chantier de l'étude, hors slice).
- **Alternatives considered**: lire pendant la découverte — écarté : retarde l'apparition de la grille et mêle deux erreurs ; relire tout à chaque fois — écarté : ne respecte pas FR-023 et SC-004.

## 5. Consolidation et fusion

Fixée par [contracts/lecture-mots-cles.md](contracts/lecture-mots-cles.md). Résumé et **écarts avec `docs/02-architecture.md`** :

| Point | Étude (section 6) | Cette slice | Raison |
|---|---|---|---|
| Source retenue | le sidecar l'emporte **champ par champ** s'il contient le champ ; réglable par bibliothèque | **aucune ne l'emporte** : les mots-clés de l'image et ceux d'un sidecar valide sont **réunis**, chacun gardant sa provenance (`image`, `sidecar` ou `image et sidecar`). Règle fixe | décision du 2026-12-01 : un sidecar ne masque jamais silencieusement les mots-clés intégrés à l'image. Une priorité (même réglable) fait disparaître une information que la personne ne voit plus ; la réunion ne perd rien et laisse l'origine visible. Le prix est écrit ci-dessous |
| Mot-clé à plat absorbé | égal à **un segment** d'un chemin de la photo | égal à la **dernière composante d'un seul chemin** de la photo, toutes sources réunies ; s'il y a **deux chemins ou plus** qui finissent par ce nom, il n'est pas absorbé et les distinctions sont conservées | un mot-clé tapé « Paris » ne doit pas disparaître parce que `Lieux/Paris/Gare` existe, ni être attribué au hasard à `Lieux › Architecture` plutôt qu'à `Styles › Architecture`. Moins d'absorption, aucun mot-clé perdu ni mal rattaché |
| IPTC | utilisé « seulement s'il est seul » | **décidé le 2026-12-01 (1 ter)** : le lecteur rend ce qu'ImageIO rend ; si XMP **et** IPTC existent, l'IPTC est déclaré **non lu** et la lecture **potentiellement incomplète**, signalée à la photo (`src_meta.iptc_unread`) et à la bibliothèque. Lecture complète de l'IPTC différée | ImageIO ne réunit pas XMP et IPTC ; l'avertissement évite la perte **silencieuse**, il ne retrouve pas les mots-clés |
| Table de lecture | `src_meta` avec date, appareil, note… | `src_meta` réduite à ce qui sert | principe IV |
| Facet | `written_by` classe les mots-clés | non lu : un mot-clé écrit par Facet se lit comme un mot-clé de fichier | hors périmètre ; la colonne pourra être ajoutée sans réécrire l'index |

**Conséquence de la réunion, à connaître** : un mot-clé retiré dans une source mais encore présent dans l'autre **reste visible**, avec la provenance de la source qui le porte (par exemple « image » seulement après qu'on l'a retiré du sidecar). Cette slice **ne résout pas la synchronisation entre sources** : elle ne sait pas dire quelle source a raison, et ne l'écrit nulle part. C'est ce que la provenance affichée rend visible, et ce que le filtre ne cache pas. Un mot-clé retiré partout disparaît à l'actualisation suivante. Une règle de précédence (sidecar plus récent, champ par champ, réglable) reste un report, à décider sur des fichiers réellement écrits par digiKam.

**Fusion d'un mot-clé plat et d'un chemin** : une seule photo, toutes sources réunies. Le mot-clé plat `Architecture` est absorbé par `Lieux › Architecture` **si ce chemin est le seul** de la photo dont la dernière composante est `Architecture` (comparaison de la clé : casse, Unicode, accents conservés). Si `Lieux › Architecture` **et** `Styles › Architecture` sont présents, le mot-clé plat reste un mot-clé de premier niveau : on ne choisit pas. Si un chemin d'une seule composante `Architecture` existe (champ hiérarchique), il s'identifie au mot-clé plat par sa clé, ce n'est pas une absorption. Un mot-clé plat qui contient `/` ou `|` n'est jamais découpé, ni fusionné par son contenu (aucune hiérarchie déduite d'un séparateur dans un champ plat).

Casse et Unicode : forme NFC, `lowercased()` (pas de pliage de casse complet : « ß » et « SS » restent distincts, limite acceptée), espaces extérieurs retirés et espaces internes réduits à un. **Accents conservés**, comme l'étude le demande.

## 6. Liste, filtre et ancêtres

- **Decision**: `src_tag` contient, par photo, une ligne par chemin retenu **et une par ancêtre** (colonne `assigned` : 1 pour un chemin lu, 0 pour un ancêtre). Le filtre est une égalité sur `path_key` ; le compte d'un mot-clé est un `COUNT(*)` groupé ; les descendants sont inclus sans requête récursive.
- **Rationale**: la règle « descendants inclus » (étude, section 6) devient une égalité indexée. Coût : quelques lignes de plus par photo ; données recalculables.
- **Alternatives considered**: comparaison de préfixe (`LIKE 'Lieux\u1F%'`) — écartée : échappement et index ; table de fermeture séparée — écartée : une seule table suffit.
- **Affichage**: « Lieux › Architecture » (composantes séparées par ›). Un mot-clé plat contenant `/` s'affiche tel quel, sur une seule composante.
- **Comportement du filtre** : un mot-clé à la fois ; choisir un chemin montre aussi ses descendants ; rien n'est persistant (FR-019).

## 7. Interface et interactions

- **Emplacement**: bloc « Mots-clés » dans la zone d'aperçu, sous « Votre décision » ; liste des mots-clés dans un panneau accessible depuis une barre de filtres au-dessus de la grille (l'étude : « navigateur de mots-clés, ouvert depuis la barre de filtres », section 5). Style de `Maquette/maquette2.png`. Le placement exact n'est pas une exigence (spec, Assumptions).
- **Clavier**: toute action de la liste, de la barre ou du bloc rend le clavier à la grille (jeton `requestGridFocus`, déjà utilisé par la slice 002). La saisie dans le champ de recherche de la liste est une saisie de texte : la garde de la slice 002 n'y déclenche aucun raccourci de décision.
- **Avance après décision**: calculée dans la **liste affichée** (`displayedPhotos`), plus dans `photos`. Rien d'autre ne change dans `decide`.
- **Actualiser**: commande de menu ⌘R, qui relance la découverte et la lecture sans vider la grille ni la sélection (section 3).
- **Message d'erreur du catalogue**: la bannière non modale de la slice 002 (`DecisionErrorBanner`) sert aussi aux échecs de lecture (FR-030) ; aucune alerte modale.

## 8. Reports volontaires

Hors périmètre, notés pour mémoire (spec, « Hors périmètre ») : filtres combinés, filtre « sans mot-clé », recherche libre par nom, règle de priorité réglable, champs `mediapro` / `acdsee` / `XPKeywords`, marqueur de Facet, empreintes de fichier, arbre pliable de mots-clés, collections. Chacun s'ajoute sans changer les tables ci-dessus, sauf le marqueur de Facet (une colonne).

**Différé** : lecture complète de l'IPTC (segment APP13 d'un JPEG, puis les autres formats) ; détection d'un XMP intégré corrompu (aucune piste : ImageIO ne le dit pas) ; mesure de la fréquence de l'avertissement IPTC sur des photos réelles.
