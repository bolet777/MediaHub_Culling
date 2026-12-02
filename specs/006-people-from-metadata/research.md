# Research: Personnes issues des métadonnées

**Date**: 2026-12-01 | **Spec**: [spec.md](spec.md) | **Plan**: [plan.md](plan.md)

> **Mise à jour du 2026-12-02 (après T005–T036)** : ce document a été écrit avant l'implémentation ; les sections 2 bis, 3.3, 4, 5, 6, 8, 11, 12 et 13 ont été alignées sur ce qui est construit (décisions de l'utilisateur du 2026-12-02 : périmètre embarqué confirmé, **aucune géométrie de visage persistée**, limitation MWG signalée par « Lecture des noms de personnes potentiellement incomplète »). Les tableaux H1–H7 gardent leur forme d'origine, avec leur issue.

Ce document réutilise l'étude (`docs/01-etude-existant.md` section 4, `docs/02-architecture.md` sections 5 et 6, `docs/03-plan.md` étape 3 et section 5) et le code des slices 003 à 005. **Rien n'a été exécuté pour l'écrire** : aucun essai ImageIO, aucun fichier lu hors du dépôt, aucune bibliothèque réelle ouverte. Il sépare ce qui est **vérifié** de ce qui est **hypothétique** (section 2) et déclare ce que l'essai T001 à T004 doit trancher.

## 1. Périmètre : ce qui est dedans, ce qui reste dehors

**Dedans** (premier usage utile, un seul tenant) :

- lire des **noms** de personnes et, quand elles existent, des **zones de visage** dans trois formats XMP explicitement listés (section 2) ;
- dans l'**image** et dans le **sidecar** `.xmp` (règles de rattachement de la 003, inchangées) ;
- ranger le résultat dans le catalogue avec sa provenance, **dans le même passage de lecture que les mots-clés** (section 7) ;
- une section « PERSONNES » de la barre latérale, une vue « personne » exclusive, un bloc « Personnes » dans le panneau de la photo ;
- états de lecture honnêtes : absence, lecture impossible, non prise en charge, non interprétée (section 6).

**Dehors** (hors périmètre, avec la raison) :

| Écarté | Pourquoi |
|---|---|
| Reconnaissance, détection, regroupement automatique | Constitution I : l'IA est une aide ultérieure ; demande explicite de l'utilisateur. |
| Renommer, fusionner, créer, supprimer une personne ; association de noms | Aucun état de l'utilisateur à stocker : les personnes sont recalculées d'après les fichiers. L'étude prévoit la fusion « stockée côté Culling » : **plus tard**, avec sa propre table `cull_`. |
| Branche de mots-clés « personnes » (`People/Camille`) | Demande explicite : un mot-clé ne devient jamais une personne. L'étude (étape 3) la prévoit **facultative** : renvoyée à une slice ultérieure si l'usage la demande. |
| Rapprochement MWG et Microsoft par recouvrement de rectangles | Inutile pour **retrouver** des photos : on compte par nom, une fois par photo. Il ne servirait qu'à dessiner ou compter des visages. |
| Dessin des zones, portraits, conversion d'orientation | Demande explicite (avatar neutre) ; élargit la slice (décodage, repère). **Aucune géométrie n'est conservée** : elle est lue seulement pour décider « valide ou invalide » (section 5). |
| Catalogue digiKam (`dk_`), instantané, lecture du vrai catalogue | Demande explicite. L'étude le conditionne à l'absence de données dans les fichiers. |
| Règle de collection intelligente « personne » | Combine deux slices ; la navigation reste simple (section 9). Une slice ultérieure ajoutera une règle `person` à `cull_collection.rule_json` (version de règle). |
| Recherche dans les personnes | Section bornée à 8 lignes + liste dépliable ; une recherche élargit l'interface (la liste des mots-clés en a une, pas celle-ci). |
| Lecture binaire d'un XMP qu'ImageIO n'exposerait pas | Conditionnel à l'essai (section 3) : **seule décision potentiellement bloquante**. |

**Découpage prévu si le périmètre se révèle trop large** (aucun n'est une promesse ; chacun est un point de coupe sans effet sur les autres) :

1. couper « Toutes les personnes (N) » (garder 8 lignes) ;
2. couper le nom cliquable du bloc (garder la barre latérale) ;
3. ~~couper la conservation de la géométrie~~ **appliquée** (décision du 2026-12-02) : le catalogue garde seulement « zone valide / invalide / nom seul » ;
4. couper `PersonInImage` (garder MWG et Microsoft) ;
5. si l'essai T002 donne la branche C (section 3) : livrer **006a = sidecars** seuls, 006b = embarqué.

## 2. Ce qui est vérifié, ce qui est hypothétique

### Vérifié (dans ce dépôt, par code lu ou par un essai déjà consigné)

| # | Fait | Source |
|---|---|---|
| V1 | ImageIO rend, par `CGImageSourceCopyMetadataAtIndex` et `CGImageMetadataCopyTags`, des balises **à plat** (valeur simple, `bag`, `seq`) pour quatre champs de mots-clés dans JPEG, HEIC, TIFF et PNG. Vérifié sur fixtures **synthétiques**. | `specs/003-photo-keywords/research.md` (section 1, tableau) |
| V2 | `CGImageMetadataCreateFromXMPData` lit un sidecar ; sur un sidecar **tronqué** il rend un résultat **partiel** sans erreur : le XML est donc validé **en entier** d'abord par `XMLParser` (déjà fait par `MetadataReader.readSidecar`). | 003, section 1 ; `Sources/CullingMedia/MetadataReader.swift` |
| V3 | Un élément corrompu d'un XMP **embarqué** n'est **pas détecté** par ImageIO (F22 : un `</rdf:Bag>` supprimé, « Zeta » lu quand même). Limite déclarée, non levée. | 003, section 1 ter, « Limite distincte » |
| V4 | Une image JPEG avec un paquet XMP **arbitraire** peut être assemblée octet par octet (segment APP1) : les fixtures n'ont donc pas besoin qu'ImageIO sache **écrire** une structure imbriquée pour un JPEG. | `Tests/Support/KeywordFixtures.swift` (`segment`, `app1XMP`) |
| V5 | Les RAW ne sont pas découverts ; formats pris en charge : `jpg jpeg heic heif png tif tiff gif webp`. GIF et WebP : XMP embarqué non lu (décision 003) ; leurs sidecars sont lus. | `SupportedFormats` ; `MetadataReader.readImage` |
| V6 | Image et sidecar : les valeurs sont **réunies** avec provenance, aucune source ne prime. | `KeywordIndexer.readPhoto` |
| V7 | Une photo est relue quand sa taille ou sa date (image ou sidecar), ou le rattachement d'un sidecar, changent, ou qu'elle n'a jamais été lue ; une écriture plus ancienne que celle du catalogue est refusée (`stale`) ; tout est rangé en une transaction. | `Catalog.photosNeedingKeywordRead`, `writeKeywordRead` |
| V8 | La forme de comparaison d'un nom (NFC, minuscules, accents conservés), le nettoyage des caractères de contrôle et le choix de l'orthographe affichée existent. | `KeywordNormalization`, `KeywordConsolidator.preferred` |

### Rapporté par l'étude (lu dans le code de digiKam et de Facet par la première étude ; **non revérifié** ici, **non vérifié sur des fichiers réels**)

| # | Fait | Source |
|---|---|---|
| E1 | digiKam n'écrit tags et visages dans les fichiers que si les options correspondantes sont cochées ; **elles ne le sont pas par défaut** ; mode d'écriture par défaut « image seule » (donc **embarqué**). | `docs/01`, section 4 |
| E2 | Avec « Face Tags », deux structures : `Xmp.mwg-rs.Regions` (par visage `Name`, `Type = Face`, `Area` avec `x`, `y` **centre**, `w`, `h`, `unit = normalized` ; `AppliedToDimensions`) et `Xmp.MP.RegionInfo` (`PersonDisplayName`, `Rectangle` « x, y, l, h », coin supérieur gauche, 0 à 1). | `docs/01`, section 4 |
| E3 | Seuls les visages **confirmés** sont écrits ; un tag de personne **sans zone** est écrit dans la seule structure Microsoft, nom seul. | `docs/01`, section 4 |
| E4 | digiKam exprime les zones dans le repère de l'image **telle que stockée** (avant orientation EXIF) ; d'anciennes versions et d'autres logiciels peuvent différer. | `docs/01`, section 4 |
| E5 | Facet **écrit** des régions MWG (zone centrée normalisée) à l'export, **ne les relit jamais**. | `docs/01`, section 3 |

### Hypothétique (ni vérifié ici, ni promis)

| # | Hypothèse | Levée par |
|---|---|---|
| H1 | **ImageIO expose les structures imbriquées d'un XMP embarqué** (`mwg-rs:Regions` : liste de structures contenant elles-mêmes une structure `Area`) : par `CGImageMetadataCopyTags` ? par chemin ? par re-sérialisation (`CGImageMetadataCreateXMPData`) ? **Pour JPEG, TIFF, HEIC, PNG séparément.** Le traitement d'un espace de noms qu'ImageIO ne connaît pas est inconnu. | **Levée à T002 (2026-12-02)** : voir 3.1. Oui pour JPEG, TIFF, PNG ; HEIC : structures vues, **mais le `Name` MWG est perdu** ; l'essai porte sur des fichiers synthétiques, pas sur des fichiers d'outils réels. |
| H2 | Les URI des espaces de noms et les noms de champs (MWG, `stArea`, Microsoft, IPTC Extension). | **Levée à T001 et révisée le 2026-12-02** : voir la section 2 bis, qui distingue ce qui est **normatif**, ce qui est **confirmé par ExifTool ou Exiv2** et ce qui est **observé** sur nos fixtures. |
| H3 | Les **sérialisations RDF** qu'écrivent de vrais outils : élément simple, attributs sur `rdf:Description`, `rdf:parseType="Resource"`, `rdf:Description` imbriqué dans un `rdf:li`. L'extracteur doit les accepter toutes ; on ne sait pas laquelle écrit chaque logiciel. | **T003 : lues**, sur des paquets écrits par nous, jamais sur la sortie d'un vrai logiciel ; la liste des formes reste celle à laquelle on a pensé (3.2) |
| H4 | Un autre préfixe pour le même espace de noms (`mwg-rs` n'est pas garanti) : la lecture doit se faire **par URI**, jamais par préfixe. | **T003 : lu par URI** ; autre préfixe lu ; **attention** : l'URI d'un ATTRIBUT n'est pas fourni par `XMLParser` (3.2) |
| H5 | Un XMP **étendu** (JPEG, plus de 64 Ko, plusieurs segments) : ignoré par une lecture simple ; jamais vu dans les fixtures. Limite déclarée. | non levée (déclarée) |
| H6 | Les photos réelles de l'utilisateur contiennent ces données. | **non levée par cette slice** ; mesurable à la première actualisation (comptage « photos avec personnes ») |
| H7 | L'IPTC-IIM (bloc binaire) ne porte pas de champ « personne représentée » (à notre connaissance : le champ est dans l'IPTC **Extension**, en XMP). Donc l'avertissement « IPTC non lu » de la 003 ne concerne pas les personnes. | non vérifié ; sans conséquence tant que le texte ne l'affirme pas |

**Règle appliquée à toute la slice** : un format n'est « pris en charge » que si une fixture le lit **et** si cette ligne du tableau passe de H à V dans `verification.md`. Tant qu'elle est H, l'interface, les textes et le README ne la présentent pas comme acquise (SC-011).

### 2 bis. Éléments normatifs, confirmations et observations (relevé du 2026-12-02)

Trois niveaux, **jamais mélangés** : **N** = lu dans la source d'origine accessible (le texte de l'organisme qui définit l'élément) ; **C** = confirmé par un outil de référence qui n'est pas la source (ExifTool : tables et code de `XMP.pm` ; Exiv2 : tables de référence ; code de digiKam, lu et non exécuté) ; **O** = observé sur nos fixtures synthétiques, sur ce système. Tout ce qui n'a ni N ni C est dit « non confirmé ». **Aucun fichier réel d'un logiciel n'a été ouvert.**

| Élément utilisé par le lecteur | Niveau | Source relevée | Réserve |
|---|---|---|---|
| IPTC Extension : URI `http://iptc.org/std/Iptc4xmpExt/2008-02-29/`, préfixe préféré `Iptc4xmpExt`, propriété `PersonInImage` (**Bag** de textes) | **N** | IPTC Photo Metadata Standard (page de la spécification sur iptc.org : tableau des espaces de noms et fiche de `PersonInImage`) | `PersonInImageWDetails` (structures) n'est **pas** lu |
| Microsoft : préfixes préférés `MP`, `MPRI`, `MPReg` | **N** (préfixes) | Microsoft Learn, « Native Image Format Metadata Queries » (section XMP). La page « People Tagging Overview » vers laquelle elle renvoie n'a pas été obtenue (404) | La page écrit **tous** ses URI en `https://`, y compris ceux d'Adobe que l'on sait en `http://` : ce schéma est un artefact de la page, **non retenu comme preuve** |
| Microsoft : URI `http://ns.microsoft.com/photo/1.2/`, `…/t/RegionInfo#`, `…/t/Region#` (schéma `http`) | **C** | ExifTool, `XMP.pm` (table des espaces de noms) | absent du texte de Microsoft retenu ci-dessus |
| Microsoft : structure `RegionInfo` > `Regions` (liste) > `PersonDisplayName` (texte), `Rectangle` (texte « x, y, w, h ») | **C** | ExifTool, table « Microsoft Tags » | Les noms de champs ne viennent pas d'un texte de Microsoft. **Le sens de `Rectangle` (coin supérieur gauche, 0 à 1) n'est que rapporté** par l'étude (E2), non confirmé ici ; sans effet sur la lecture d'un nom |
| MWG Regions : URI `http://www.metadataworkinggroup.com/schemas/regions/`, préfixe préféré `mwg-rs`, propriétés `Regions`, `AppliedToDimensions`, `RegionList`, `Area`, `Type` (`Face`, `Pet`, `Focus`, `BarCode`), `Name` | **C** | Exiv2, table « Metadata Working Group Regions schema » ; ExifTool, table « MWG Regions Tags » (concordantes) | **La spécification MWG elle-même (PDF « Guidelines for Handling Image Metadata ») n'a pas pu être obtenue** : copie d'archive absente, refus du serveur. Aucun élément MWG n'est donc **N** |
| `stArea` : URI `http://ns.adobe.com/xmp/sType/Area#`, champs `x`, `y`, `w`, `h`, `unit` | **C** | ExifTool, `XMP.pm` (URI) ; code de digiKam (`dmetadata_faces.cpp`) qui **écrit** `stArea:x,y,w,h` et `stArea:unit = normalized` | Le repère (centre) est celui que dit l'étude (E2) ; sans effet sur la lecture d'un nom. Lu dans le **code** de digiKam, **pas** dans des fichiers qu'il a produits |
| `rdf:li` dans `RegionList`, `Regions`, `PersonInImage` ; quatre sérialisations RDF (propriétés, attributs, `parseType="Resource"`, `rdf:Description` imbriqué) | **O** | `PeopleXMPExtractorTests` sur des paquets écrits par nous | Les sérialisations sont celles auxquelles on a pensé ; un outil réel peut en écrire une autre. Garde-fou : `regionsNotInterpreted` |
| ImageIO rend les noms MWG, Microsoft et IPTC de JPEG, TIFF, PNG ; **HEIC perd `mwg-rs:Name`** | **O** | `PeopleImageIOProbeTests`, `PeopleEmbeddedFormatsTests` | Version de système unique (macOS 26.7.3) ; cause non établie |
| XML : une redéclaration de préfixe dans un élément imbriqué s'applique à cet élément et à ses descendants ; le préfixe d'un attribut se résout comme celui d'un élément | règle de « Namespaces in XML 1.0 » (portée des déclarations), **connue, non retéléchargée ce jour : non revérifiée à la source** | — | Le **comportement de l'extracteur** est, lui, **O** (`PeopleXMPExtractorTests`, redéfinition imbriquée) |
| `XMLParser` : pas d'URI d'attribut avec `shouldProcessNamespaces = true`, pas d'appel `didStartMappingPrefix` | **O** | petit programme jetable, non conservé (3.2) | constat de ce système, pas une propriété garantie de Foundation |

Conséquence pour la rédaction : les textes ne disent jamais « conforme à MWG ». Ils disent « lit les régions MWG, Microsoft et IPTC PersonInImage **telles que nos fixtures les écrivent** ». La compatibilité avec les fichiers réels de digiKam **n'est pas acquise** (H6).

## 3. L'essai ImageIO (T001 à T004) : protocole et trois issues

L'essai se fait sur **données temporaires** (dossier créé par le test, supprimé ensuite), dans un test jetable ou durable de `CullingMediaTests`, sans bibliothèque, image ni sidecar réels.

1. **T001** : écrire, **sous forme de textes** XMP, les paquets de référence (voir section 8) : MWG complet (deux visages, `AppliedToDimensions`, `Area` en centre), MWG sans nom, MWG de type animal, Microsoft avec et sans rectangle, `PersonInImage`, mélange, noms accentués, un autre préfixe, les **quatre sérialisations RDF** (H3). Relire les URI d'espaces de noms dans les spécifications publiques et les figer dans `contracts/lecture-personnes.md`.
2. **T002** : pour **chaque format** (JPEG assemblé, TIFF, HEIC, PNG), (a) l'image avec XMP s'écrit-elle (JPEG : octets ; autres : `CGImageDestinationAddImageAndMetadata` depuis `CGImageMetadataCreateFromXMPData`) ? (b) `CGImageMetadataCopyTags` rend-il les structures ? (c) un accès **par chemin** les rend-il ? (d) `CGImageMetadataCreateXMPData` **conserve-t-il** les régions dans le paquet re-sérialisé ? Un tableau **format × voie** est consigné dans cette section, avec « non essayé » là où l'essai n'a pas eu lieu.
3. **T003** : l'extracteur XML pur lit-il les quatre sérialisations, un autre préfixe, des paquets mal formés (aucune région inventée) ? Valable **pour les sidecars**, sans ImageIO.
4. **T004 : point d'arrêt.** Tableau relu par l'utilisateur, périmètre embarqué décidé selon l'issue ci-dessous.

| Issue | Constat de T002 | Périmètre embarqué retenu | Décision de l'utilisateur ? |
|---|---|---|---|
| **A** | (d) vrai pour les quatre formats : le paquet re-sérialisé contient les régions | Les quatre formats ; **un seul chemin de code** : paquet XMP → extracteur pur (le même que pour les sidecars). | Non |
| **B** | (d) vrai pour certains formats seulement | Seuls ces formats ; les autres : zones **non lues**, état « format non pris en charge pour les zones » (jamais « aucune personne ») ; les noms sidecar restent lus. | Non (la liste est consignée) |
| **C** | aucune voie n'expose les structures | **Défaut : sidecars seuls** (006a). Alternative : lire à la main le segment APP1 d'un JPEG (XMP standard ≤ 64 Ko, pas d'XMP étendu), JPEG seulement. | **Oui, seule décision potentiellement bloquante** (voir section 12). |

Pourquoi la voie C compte : d'après l'étude, digiKam écrit **par défaut dans l'image** quand il écrit ; en sidecars seuls, la slice servirait peu à un utilisateur de digiKam aux réglages par défaut. Mais c'est une capacité **binaire** que la 003 a refusée pour l'IPTC : la décision est celle de l'utilisateur, **avec les chiffres de T002 sous les yeux**, pas avant.

`PersonInImage` est un `bag` de chaînes **à plat** : il est probablement lisible par la voie plate de V1 même dans l'issue C (hypothèse, T002 la teste aussi). S'il l'est, il entre dans le périmètre embarqué quelle que soit l'issue.

### 3.1. Résultats de l'essai ImageIO (T002, relevés le 2026-12-02 sur macOS 26.7.3)

**Ce que l'essai est** : `Tests/CullingMediaTests/PeopleImageIOProbeTests.swift`, données **synthétiques temporaires** (paquets XMP écrits par nous, images 64 × 48 fabriquées, dossier supprimé ensuite). Chaque ligne est un constat de ce système, jamais d'un fichier d'outil réel. **Ce que l'essai n'est pas** : ni les chiffres d'un bilan externe (aucun bilan « cloud » n'a été reçu ni repris), ni une lecture de fichiers de digiKam, Lightroom ou autre.

Deux voies d'obtention du fichier, pour séparer une perte **à l'écriture** d'une perte **à la lecture** :
- « écrit » : le paquet est passé par ImageIO (`CGImageDestinationAddImageAndMetadata`) ; JPEG : octets assemblés (donc étranger à ImageIO) ;
- « étranger » (TIFF, HEIC, PNG) : fichier écrit par ImageIO avec un paquet-réservation, puis **ses octets XMP remplacés sur place** par notre paquet (remplissage d'espaces, somme de contrôle PNG recalculée) : ImageIO ne l'a **jamais re-sérialisé** avant la lecture.

Les voies de lecture : (b) `CGImageMetadataCopyTags` + valeur de la balise ; (b') énumération **récursive** ; (c) **chemin** (`mwg-rs:Regions.RegionList[0].Name`) ; (d) **re-sérialisation** `CGImageMetadataCreateXMPData`. Un « nom retrouvé » veut dire que « Camille » ressort de la voie.

| Contenu | JPEG | TIFF | PNG | HEIC |
|---|---|---|---|---|
| MWG, 4 sérialisations RDF : (b), (b'), (c), (d) | nom retrouvé par les quatre voies | idem, **écrit et étranger** | idem, **écrit et étranger** | **`Name` perdu** par les quatre voies, **écrit et étranger**, les 4 sérialisations ; `Type`, `Area`, `AppliedToDimensions` conservés |
| Microsoft `RegionInfo` (nom + rectangle) | retrouvé (b), (b'), (c), (d) | idem | idem | **retrouvé**, écrit et étranger |
| IPTC `PersonInImage` (chaînes à plat) | retrouvé (b), (b'), (c), (d) | idem | idem | **retrouvé**, écrit et étranger |
| Voie re-sérialisée (d) relue par le même extracteur XML (essai T004) | noms lus | noms lus | noms lus | MP et `PersonInImage` : noms lus ; MWG : élément `Regions` vu, **aucun nom** |

Observations, **sans cause établie** :
- Le HEIC perd le seul champ `Name` des régions MWG, **que la lecture par ImageIO** y parvienne par voie récursive, par chemin ou par re-sérialisation. Le fichier « étranger » donne le même résultat que le fichier « écrit » ; la perte n'est donc **pas** due à l'écriture par ImageIO. Si elle vient de la lecture ImageIO ou de l'espace de noms MWG dans un HEIC, l'essai ne le dit pas. Le même HEIC rend sans problème les noms Microsoft et `PersonInImage`.
- Conséquence dangereuse : un HEIC avec des visages MWG nommés ressortirait comme des **visages sans nom** (Type Face, Area présents, nom absent). C'est la **fausse conclusion silencieuse** que le contrat interdit. Elle doit être traitée comme « zones non lues », jamais comme « sans nom ».
- Les valeurs réelles ressortent **re-formatées** par ImageIO (`0.4000` devient `0.40000000000000002`) et les dimensions de la zone gardent leurs champs. Sans conséquence : la géométrie n'est jamais conservée (seule sa validité est jugée).
- Le **chemin** d'ImageIO s'écrit avec des points (`Regions.RegionList[0].Name`), pas avec des barres obliques ; le préfixe d'ImageIO pour Microsoft est `MP`, pour IPTC `Iptc4xmpExt` : ce sont **ceux qu'on a écrits dans nos paquets**, pas une preuve d'ImageIO.
- **Non essayé** : GIF et WebP embarqués (hors périmètre, 003) ; XMP **étendu** (H5) ; fichiers réels d'outils ; HEIC de l'appareil photo ou d'iOS ; orientation EXIF avec zones (E4) ; un paquet corrompu à l'intérieur d'une image (F22 déjà connu) ; plusieurs paquets dans un même JPEG ; limite de taille ; JPEG « étranger » par une autre voie que les octets assemblés.

### 3.2. Résultats de l'essai XML (T003) : lecture par URI d'un paquet

L'essai **jetable** (le prototype `ProbeParser` du même fichier ; l'extracteur de production sera écrit à T011) lit les paquets de T001 :

| Cas | Résultat |
|---|---|
| MWG, quatre sérialisations RDF | noms, types et zones lus, identiques dans les quatre |
| Microsoft, quatre sérialisations | noms et rectangle lus ; un nom sans rectangle reste un nom |
| `PersonInImage` | chaînes lues ; un mot-clé `dc:subject` n'est jamais une personne |
| Autre préfixe pour le même espace (`regions`, `area`, `dim`) | lu, quatre sérialisations |
| XML tronqué | refusé par l'analyseur (`parse()` faux) ; rien d'inventé |
| `RegionList` vide | élément `Regions` vu, aucune région : distingué d'un échec |
| Région sans nom ; région `Pet` | lues ; le type est rendu, c'est à la consolidation d'ignorer |

**Constat qui contredit le plan** : sur ce système, `XMLParser` avec `shouldProcessNamespaces = true` **ne rend pas l'URI des attributs** (clés = noms qualifiés `m:Name`) et **n'appelle pas** `didStartMappingPrefix` (contrôle par un petit programme jetable, non conservé : constat de ce système, pas une propriété garantie de Foundation). Or l'une des quatre sérialisations met `Name`, `Type`, `x`… **en attributs**. Le prototype lit donc **sans** traitement d'espaces de noms (`shouldProcessNamespaces = false`) et **tient lui-même** la table préfixe → URI à partir des attributs `xmlns` ; la lecture reste par URI, jamais par préfixe. Le plan, les tâches et le contrat sont corrigés en ce sens.

### 3.3. Issue (T004)

**Issue B** : la re-sérialisation conserve les régions pour **JPEG, TIFF et PNG** sans perte ; pour **HEIC**, elle les conserve **sans le nom MWG**. Aucune voie ImageIO ne manque (pas d'issue C) : **aucune décision bloquante**. Périmètre embarqué **confirmé par l'utilisateur le 2026-12-02** :

| Format | MWG (Face + nom) | Microsoft | `PersonInImage` |
|---|---|---|---|
| JPEG, TIFF, PNG | lu | lu | lu |
| HEIC | **noms MWG non pris en charge** (signalé) | lu | lu |
| HEIF | **comme HEIC, sous réserve** (ci-dessous) | lu | lu |
| GIF, WebP | non lu (XMP embarqué non lu, 003) ; **personnes des sidecars lues** | idem | idem |

**Limitation signalée, jamais une conclusion** : quand les régions MWG d'une image HEIC ou HEIF sont présentes sans que leur nom soit rendu, ou quand l'élément des régions n'a pas pu être interprété, les noms correctement lus dans les autres structures **et dans le sidecar sont conservés**, et la photo porte l'avertissement « **Lecture des noms de personnes potentiellement incomplète** ». Elle n'est **jamais** déclarée « aucune personne inscrite » ni « N visages sans nom » (le nom manque peut-être à cause de la limite : le compte de visages sans nom est alors forcé à 0 et n'est pas affiché).

**HEIF** : aucun encodeur HEIF indépendant n'est disponible ici. Le seul essai est une **fixture adaptée** (P28) : un HEIC dont la marque `ftyp` est remplacée par `mif1`, avec l'extension `.heif`. Elle se comporte comme le HEIC (le nom MWG n'est pas rendu). **Cela ne prouve pas** ce que ferait un vrai fichier HEIF produit par un appareil ou un logiciel : HEIF **n'est pas présenté comme vérifié**, et la réserve est conservée dans les textes et dans `verification.md`.

Une seule voie de code : paquet XMP **re-sérialisé par ImageIO** → même extracteur que le sidecar.


## 4. Forme de lecture : un extracteur pur, une source de paquet

**Décision** : séparer **ce qu'on lit** (un paquet XMP : du XML) de **d'où il vient** :

- `PeopleXMPExtractor` (dans `CullingMedia`) : fonction **pure** `Data` (paquet XMP) → `PeopleExtraction` (noms bruts, zones, visages sans nom, régions non interprétées). Pas d'ImageIO, pas de fichier ; testable sur des textes. Lecture **par URI d'espace de noms**, jamais par préfixe (H4) ; `XMLParser` **sans** traitement d'espaces de noms (`shouldProcessNamespaces = false`), **entités externes jamais résolues** (`shouldResolveExternalEntities = false`), table préfixe → URI tenue par l'extracteur et **redéfinissable dans les éléments imbriqués** (3.2, car l'URI d'un attribut n'est pas fourni), tolérante aux quatre sérialisations RDF (H3), qui n'invente rien d'un paquet mal formé.
- **Source sidecar** : les octets du fichier, déjà lus et validés par `XMLParser` (V2). Aucun ImageIO.
- **Source image** : issue **B** (3.3) : paquet re-sérialisé par `CGImageMetadataCreateXMPData` ; pour HEIC/HEIF, le nom MWG n'étant pas rendu, les zones MWG sont déclarées non lues.

**Pourquoi** : un seul chemin de code à tester, indépendant d'ImageIO pour les sidecars ; l'inconnue (H1) est **confinée** à « comment obtenir le paquet d'une image », pas à « comment l'interpréter ». Si T002 donne A, il n'y a presque rien à ajouter.

**Alternatives écartées** : parcourir les balises ImageIO structure par structure (couplé à ses types dynamiques, deux chemins de code, essai plus coûteux) ; une bibliothèque XMP tierce ou `exiftool` (constitution II et `docs/02` : aucune dépendance externe prévue) ; deviner le format selon le préfixe (H4).

## 5. Noms, zones et règle d'affichage prudente

**Décision** : une « personne » affichée est une **forme de comparaison de nom** dans une bibliothèque. Ce n'est **pas une identité**.

- Forme de comparaison = celle des mots-clés (V8) : NFC, minuscules, **accents conservés** : « Éloïse » ≠ « Eloise ». Une orthographe affichée par forme : la plus fréquente, puis l'ordre alphabétique (V8).
- **Pas de découpage** : « Camille/Durand » est un nom (pas une hiérarchie) ; « Camille » et « Camille Durand » sont deux lignes (aucune inclusion).
- **Identiques ≠ même individu** : deux Camille différentes sont réunies sous « Camille ». La slice **ne le résout pas** et le dit : « Noms inscrits dans les fichiers. Des personnes de même nom y sont réunies. » (section, barre et infobulle ; FR-019). Il n'y a aucun vocabulaire de reconnaissance (« identifiée », « même personne »).
- **Pas d'inférence** : un mot-clé ne devient jamais une personne ; aucune branche n'est désignée (FR-002). Quand un fichier porte le même nom en mot-clé **et** en personne (digiKam fait les deux), les deux informations restent **distinctes** : la photo est dans les deux vues, sans lien ni déduplication.
- Limite : 200 caractères après nettoyage ; au-delà, ignoré (anomalie comptée, comme un mot-clé invalide).
- **Types de région** : seul `Face` donne une personne ; `Pet`, `Focus`, `BarCode` et tout type inconnu sont **ignorés** (jamais comptés ni signalés). Une région `Face` sans nom : « visage sans nom » (compté par photo, affiché dans le bloc).
- **Géométrie** : lue **seulement pour décider** si la zone est valide ; **jamais persistée** (décision du 2026-12-02 : première coupe appliquée). Valide = quatre nombres finis, `0 ≤ x, y ≤ 1`, `w, h > 0`, `x ± w/2` (MWG, centre) ou `x + w` (Microsoft, coin) dans 0 à 1 avec une tolérance déclarée (`contracts/lecture-personnes.md`) ; unité MWG autre que `normalized` : invalide. Le catalogue garde seulement `region` : `valid`, `invalid` ou `none`. Invalide → **le nom reste**.
- **Orientation** : les fixtures 6 et 8 prouvent que le **nom** est trouvé quel que soit l'EXIF ; aucune géométrie n'est convertie ni conservée (le repère « tel que stocké » de l'étude, E4, reste non vérifié et sans usage).

**Alternatives écartées** :

| Alternative | Pourquoi pas |
|---|---|
| Fusion des variantes proches (« Camille » + « Camille D. ») | Affirmerait une identité ; aucune règle sûre. Les réunir est un geste de l'utilisateur (étude), **plus tard**. |
| Afficher « Camille (2) » pour deux personnes de même nom | Impossible à décider d'après les fichiers. |
| Désigner `People/` comme branche | Écartée par la demande ; l'étude la rend facultative. |
| Réunir MWG et MP par rectangles | Voir section 1. |
| Conserver la géométrie « pour plus tard » | **Retenu le contraire** (2026-12-02) : aucune colonne `x`, `y`, `w`, `h` ; une slice qui dessinera les zones relira les fichiers. |

## 6. États de lecture et absence

Quatre états par photo (FR-007), calculés par une **fonction pure** comme `PhotoKeywordInfo.resolve` (003, V6) :

| État | Quand | Texte du bloc |
|---|---|---|
| `pending` | aucune ligne `src_person_read` | « Personnes pas encore lues » (ou « …en cours ») |
| `withPeople` | au moins un nom retenu | la liste |
| `noPerson` | lue en entier, sans nom | « Aucune personne inscrite » |
| `noPerson` **avec limitation** | lue, sans nom retenu, mais la lecture est **potentiellement incomplète** (noms MWG d'un HEIC ou HEIF non pris en charge, ou régions présentes non interprétées) | « Aucune personne lue » + « Lecture des noms de personnes potentiellement incomplète » ; **jamais** « Aucune personne inscrite », **jamais** « visages sans nom » |
| `unread` | image illisible ; format sans XMP embarqué lu (GIF, WebP) **et** aucun nom de sidecar ; sidecar illisible **et** aucun autre nom | « Personnes non lues » + la raison |

Avertissements (« notices »), jamais des provenances : `sidecarUnreadable(nom)`, `imageUnreadable`, `imageFormatUnsupported`, `namesPotentiallyIncomplete(regionsNotInterpreted | mwgNamesUnsupported)` ; les visages sans nom et les zones invalides sont des **compteurs** de la photo (`unnamedFaces`, `invalidRegions`).

**Pourquoi `regionsNotInterpreted` est une limitation et non une absence** : l'hypothèse H1 est la plus fragile de la slice. Si un outil écrit une sérialisation que l'extracteur ne comprend pas, conclure « Aucune personne inscrite » serait **faux et silencieux** (la même classe d'erreur que F22 de la 003). La détection est **prudente** : « le paquet contient l'élément `Regions` (par URI) mais aucune région n'en est sortie ». Elle peut être **en trop** (région vide) ; elle n'est jamais **en moins** pour ce motif.

**Limite connue, non levée** : un XMP embarqué corrompu (V3) et un XMP étendu (H5) ne sont pas détectés. Le bloc ne peut pas les signaler.

**Limites de bibliothèque** : le catalogue compte les photos `unread` pour une **vraie** raison (image illisible, sidecar illisible) : « N photos : personnes non lues » ; et, **à part**, les photos dont la lecture est **potentiellement incomplète** : « Lecture des noms de personnes potentiellement incomplète (N photos). ». **GIF et WebP sans nom de sidecar** ne sont pas comptés (limite connue, dite dans l'infobulle : « seuls les sidecars sont lus »).

## 7. Un passage de lecture, une transaction

**Décision** : lire les personnes **dans le même passage** que les mots-clés, **dans la même transaction**.

- `KeywordIndexer.readPhoto` ouvre déjà l'image (`readImage`) et chaque sidecar retenu ; il y ajoute l'extraction des personnes **sur les mêmes octets / le même paquet**, sans rouvrir le fichier. `PhotoKeywordRead` gagne un champ facultatif `people` (V7).
- `Catalog.writeKeywordRead` écrit `src_person` et `src_person_read` **dans sa transaction** : jamais une photo avec ses mots-clés lus et ses personnes à moitié. `stale` et `photoNotFound` s'appliquent aux deux.
- `clearKeywordIndex` efface aussi les deux nouvelles tables (reconstruction).
- **Quand relire** : `photosNeedingKeywordRead` gagne **une** condition : pas de ligne `src_person_read` pour la photo. Les autres conditions (taille, date, sidecar, `retryUnreadable`) valent pour les deux.

**Conséquence à annoncer** : au premier démarrage après la mise à jour, **chaque photo déjà lue pour ses mots-clés est relue une fois** (une ouverture par fichier, comme la première lecture de la 003) ; la progression existante l'affiche ; la fois suivante, plus rien (SC-007). Pour une grande bibliothèque, ce passage est **proportionnel à la bibliothèque et non mesuré**. Il ne touche ni décisions ni collections.

**Alternatives écartées** : un second indexeur indépendant (ouvre chaque fichier **deux fois**, deux progressions, deux états `stale`) ; modifier `src_meta` (colonnes ajoutées : la migration changerait une table de la 003 ; une table nouvelle laisse `v1` à `v5` intactes comme en 005) ; ne relire que les photos modifiées (les personnes n'existeraient jamais pour les photos anciennes).

**Risque identifié** : des tests existants appellent `writeKeywordRead` puis attendent « plus rien à lire ». Avec un champ `people` **absent (nil)**, rien n'est écrit pour les personnes et la photo reste « à lire » : ces tests sont repérés et mis à jour **à la tâche T008**, pas ajustés après coup pour passer.

## 8. Fixtures (tout est synthétique et temporaire)

`Tests/Support/PeopleFixtures.swift`, bâti sur `KeywordFixtures` (JPEG assemblé avec un paquet XMP arbitraire, V4 ; sidecars texte ; formats ImageIO selon T002). **Les noms sont inventés** (Camille, Thomas, Sophie, Éloïse…) ; aucune vraie photo.

| ID | Fichier(s) | Contenu | Attendu |
|---|---|---|---|
| P01 | `portrait-camille.jpg` | MWG, un visage nommé « Camille », zone valide | Camille ; zone ; `mwg` ; image |
| P02 | `groupe-trois.jpg` | MWG, trois visages : Camille, Thomas, Sophie | trois personnes |
| P03 | `thomas-microsoft.jpg` | Microsoft, « Thomas » avec rectangle | Thomas ; zone ; `mp` |
| P04 | `sophie-nom-seul.jpg` | Microsoft, « Sophie » sans rectangle | Sophie ; nom seul |
| P05 | `personnes-iptc.jpg` | `PersonInImage` : Thomas, Éloïse | deux noms seuls ; `iptc` |
| P06 | `meme-visage-deux-structures.jpg` | MWG **et** Microsoft : « Camille » | Camille **une** fois ; deux schémas en provenance |
| P07 | `sidecar-seul.tiff` + `.xmp` | sidecar MWG : Sophie | Sophie ; sidecar |
| P08 | `image-et-sidecar.jpg` + `.xmp` | image : Camille ; sidecar : Camille, Thomas | Camille (image et sidecar) ; Thomas (sidecar) |
| P09 | `mot-cle-prenom.jpg` | mot-clés « Camille » et « People/Thomas », aucune région | **aucune personne** ; état `noPerson` ; mots-clés intacts |
| P10 | `zone-sans-nom.jpg` | MWG, `Face` sans `Name` | aucune personne ; 1 visage sans nom |
| P11 | `animal.jpg` | MWG, `Type = Pet`, nom « Rex » | aucune personne |
| P12 | `casse-et-espaces.jpg` | Microsoft : « ␣camille␣ » | réuni à Camille (forme commune) |
| P13 | `nom-complet.jpg` | MWG : « Camille Durand » | **autre** ligne |
| P14 | `orientation-6.jpg` | EXIF 6 + MWG : Thomas, avec dimensions de référence | Thomas ; géométrie **non convertie** |
| P15 | `orientation-8.jpg` | EXIF 8, idem | idem |
| P16 | `geometrie-invalide.jpg` | MWG : Sophie, `x = 1,7`, `w = −0,2` | Sophie ; zone invalide |
| P17 | `regions-non-interpretables.jpg` | élément `Regions` présent, sans `RegionList` exploitable | état `unread`, avertissement ; **pas** « aucune personne » |
| P18 | `sidecar-tronque.jpg` + `.xmp` tronqué | image : Thomas | Thomas ; avertissement sidecar illisible |
| P19 | `jpeg-tronque.jpg` | fichier tronqué dans son en-tête | `unread` : image illisible |
| P20 | `animation.gif` | GIF | `unread` : format non pris en charge (non compté dans la limite) |
| P21 | `sans-metadonnees.jpg` | aucune métadonnée | `noPerson` |
| P22 | `noms-vides.jpg` | MWG : `Name` vide et d'espaces | aucune personne ; deux visages sans nom |
| P23 | `autre-prefixe.tiff` + `.xmp` | sidecar, même URI, autre préfixe, sérialisation par attributs | Sophie (lue par URI) |
| P24 | `deux-camille.jpg` | MWG : deux visages « Camille » | Camille, **une** photo |
| P25 | `sidecar-illisible.png` + `.xmp` vide | PNG sans nom | `unread` : sidecar illisible |
| P26 | `heic-mwg.heic` | HEIC, MWG : Camille et Thomas | aucune personne ; limitation « potentiellement incomplète » ; **ni** « aucune personne inscrite » **ni** visages sans nom |
| P27 | `heic-mwg-et-microsoft.heic` | HEIC, MWG : Sophie ; Microsoft : Thomas | Thomas (lu) ; limitation conservée ; Sophie **non** lue |
| P28 | `heif-adapte.heif` | **fixture adaptée** (HEIC dont la marque `ftyp` est `mif1`) : MWG et Microsoft « Camille » | Camille (Microsoft) ; limitation ; **ne prouve pas** un vrai HEIF |
| P29 | `animation-sidecar.gif` + `.xmp` | GIF, sidecar MWG : Éloïse | Éloïse (sidecar) ; avis « format non pris en charge » ; GIF lu **par son sidecar seul** |

Formats d'image des fixtures : JPEG partout où le paquet est assemblé à la main ; TIFF, HEIC et PNG **seulement** là où T002 a montré qu'ImageIO sait écrire **et** relire (sinon la ligne n'existe pas : jamais une fixture qui ne prouve rien).

**Nombres figés à T005** (mesurés sur les 29 fixtures, `PeopleLibraryFixtures.expectedPeople`) : **cinq lignes** : Thomas 8 (P02, P03, P05, P08, P14, P15, P18, P27), Camille 7 (P01, P02, P06, P08, P12, P24, P28), Sophie 5 (P02, P04, P07, P16, P23), Éloïse 2 (P05, P29), Camille Durand 1 (P13). Limites de bibliothèque : 3 photos « personnes non lues » (P19, P20, P25) ; 4 photos « lecture potentiellement incomplète » (P17, P26, P27, P28). Les fixtures prouvent **uniquement ces cas** : aucune n'est un fichier écrit par digiKam ou un autre outil.

## 9. Navigation : une seule portée, pas de combinaison

**Décision** : la vue personne est un **troisième état de portée exclusif**, à côté du filtre par mot-clé / collection intelligente et de la collection manuelle (état `memberPhotoIDs` de la 005 : même mécanisme, même `leaveActiveScope()`).

- Choisir une personne ferme la portée précédente ; choisir un mot-clé, une collection ou une bibliothèque ferme la vue personne. Le retour à la bibliothèque rend **toute** la bibliothèque (piège de `clearKeywordFilter()` de la 005 : il rend la main tôt sans filtre ; la vue personne doit y figurer).
- Pas de « personne ET mot-clé » : la combinaison appelle un modèle de critères que l'étude place plus tard (collections intelligentes à règles combinées). Une règle `person` pour les collections intelligentes est **une autre slice**.
- Le **changement de bibliothèque** ferme la vue (comme le filtre) ; le nombre est celui de la bibliothèque affichée.
- **Nombre** : `COUNT(DISTINCT asset_id)` de `src_person` pour la forme de comparaison dans la bibliothèque : **le même ensemble** que la grille (une requête, comme `photoIDs(inLibrary:, withKeyword:)`). **Provisoire** (« … ») pendant une découverte ou une lecture, comme la 004 (le nombre dépend d'une lecture de fichiers : contrairement à la 005).
- Une personne qui n'a plus de photo : la vue reste (FR-014), comme le filtre de la 003 (FR-022 de cette slice-là).
- **Non persistée** : comme le filtre et les collections ouvertes, la vue n'est pas restaurée au relancement ; les **données** le sont.

## 10. La section de la barre latérale

- **Emplacement** : après « Collections intelligentes », comme la maquette (`Maquette/maquette2.png` : Bibliothèques, Collections, Collections intelligentes, Personnes).
- **Ligne** : avatar neutre (cercle et pictogramme `person`), nom, nombre. **Le même pour tous** (FR-021). Aucune photo de visage, aucune initiale (une initiale suggérerait une identité).
- **Longueur** : 8 premières lignes (nombre de photos décroissant, puis nom, casse ignorée) ; « Toutes les personnes (N) ›» déplie **sur place** (la barre latérale défile déjà). Pas de recherche. **Section toujours présente** pour une bibliothèque affichée (écart avec l'étude, section 11).
- **États** : lecture en cours (« Lecture des fichiers… », nombres provisoires), aucune personne (« Aucune personne inscrite dans les fichiers. »), deux limites distinctes (« N photos : personnes non lues. » ; « Lecture des noms de personnes potentiellement incomplète (N photos). »).
- **Infobulle d'en-tête** (et texte d'aide) : « Noms inscrits dans les fichiers (zones de visage, personnes représentées). Des personnes de même nom y sont réunies. GIF et WebP : seuls les sidecars sont lus. » (FR-019).
- **Barre de la vue** : « Personne : Camille · 7 photos sur 29 » ; « Quitter la personne ». Même disposition que la barre des collections ; la phrase de prudence tient dans l'infobulle et le texte d'accessibilité, pas dans la barre étroite.

## 11. Écarts avec l'étude (`docs/02-architecture.md`), à signaler

| Étude | Cette slice | Raison |
|---|---|---|
| Section Personnes **absente** s'il n'y a pas de données | **Toujours présente**, avec état vide ou de lecture | Il faut distinguer « rien d'inscrit » de « lecture impossible » ; une section absente confond les deux et cache la fonction. |
| `src_person (asset_id, name, name_key, evidence[region\|name_only], schema, container, x, y, w, h, frame, applied_w, applied_h)` : une table | **Deux** tables : `src_person` (noms) et `src_person_read` (état par photo) ; `evidence` devient `region` (`valid`/`invalid`/`none`) ; `frame` omis | Un état par photo est nécessaire (absence ≠ non lue) ; `frame` n'a pas de valeur utile sans conversion. |
| Rapprochement MWG / MP par nom et recouvrement | Par **nom seul**, une fois par photo | Section 1. |
| Désignation d'une branche de personnes | Absente | Demande explicite. |
| Fusion des orthographes par l'utilisateur | Absente | Section 1. |
| `src_person (… x, y, w, h, frame, applied_w, applied_h)` : géométrie conservée | **Aucune géométrie persistée** ; validité seulement (`region`) | Demande du 2026-12-02 : rien d'inutilisé n'est stocké. |
| Contrôle de géométrie, « géométrie incertaine », portraits | Absents | Demande explicite. |

L'étude (`docs/01` et `docs/02`) **n'a pas été réécrite** ; ces écarts ont été consignés dans `docs/02-architecture.md` (« Réalisation (slice 006) ») à la clôture du 2026-12-02, après validation de l'utilisateur.

## 12. Décisions

**Seule décision potentiellement bloquante** (et **uniquement** si l'issue de T002 est **C**) : acceptera-t-on un **lecteur binaire d'APP1 JPEG** (JPEG seulement, XMP standard) pour lire les zones embarquées, ou limite-t-on la slice aux **sidecars** (006a) ? Défaut sans réponse : **sidecars seuls**. Elle ne se pose **pas** avant T004 ; l'issue A ou B ne demande aucune décision.

**Choix faits à la place de l'utilisateur** (non bloquants, valeur par défaut, renversables à la revue) :

1. Une personne = une forme de comparaison de nom ; aucune fusion, aucune identité (section 5).
2. Un mot-clé n'est jamais une personne ; aucune branche désignée.
3. Lecture dans le **même passage** que les mots-clés ; **relecture unique** de la bibliothèque à la première mise à jour (section 7).
4. Deux tables nouvelles, aucune table existante modifiée.
5. ~~Géométrie conservée~~ : **aucune géométrie persistée** (décision de l'utilisateur, 2026-12-02).
6. Section toujours présente ; 8 lignes + dépliant ; pas de recherche.
7. Vue personne exclusive ; aucune combinaison avec filtre ou collection ; non persistée.
8. Avatar neutre identique pour tous.
9. `PersonInImage` dans le périmètre **si** T002 le lit à plat (coupe 4).
10. Les noms ne sont pas cliquables ailleurs que dans le bloc de la photo (coupe 2).
11. Les personnes ne sont pas des membres de collection et ne peuvent pas être enregistrées (slice ultérieure).

## 13. Données de démonstration

`Scripts/demo-library.sh --people [dossier]` : crée un dossier **temporaire** (mêmes garde-fous que la 004/005 : sous `/tmp` ou `$TMPDIR`, jamais un dossier non vide, jamais un lien symbolique, marqueur `.culling-demo-fixtures`) contenant les fixtures P01 à P29 (29 photos) et affiche le chemin (**par défaut** `/tmp/culling-demo-people`). Aucune photo réelle. Option `--people-refresh` (**une fois**, sur un dossier créé par le script) : **réécrit** `nom-complet.jpg` sans personne (Camille Durand disparaît) et **ajoute** le sidecar `sans-metadonnees.jpg.xmp` nommant « Sophie » (deux changements nommés, rien n'est supprimé), pour voir les nombres suivre : Sophie 5 → 6, « Camille Durand » disparaît de la liste. Le script appelle le même code de fixtures que les tests (`PeopleFixtureExportTests`, activé par variable d'environnement, **jamais** actif dans `swift test`) ; `PeopleDemoFixturesTests` prouve les refus.

## 14. Ce que cette slice ne traite pas, et pourquoi

Voir « Hors périmètre » de la spec et la section 1. Plus : **performances** sur de grandes bibliothèques (non mesurées : la relecture unique est proportionnelle à la bibliothèque) ; **identité durable** des photos (les personnes sont recalculées, pas de choix de l'utilisateur à perdre) ; **VoiceOver** (étiquettes écrites, non essayées) ; **vrais fichiers** de vrais outils (digiKam, Lightroom, Apple Photos…) : non essayés, jamais ouverts.
