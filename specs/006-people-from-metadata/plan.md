# Implementation Plan: Personnes issues des métadonnées

**Branch**: `006-people-from-metadata` | **Date**: 2026-12-01 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification de `specs/006-people-from-metadata/spec.md`

**Statut (2026-12-02)** : **clôturée** (T001 à T040). Implémentée, vérifiée par des tests automatisés, puis validée à la main par l'utilisateur sur cinq contrôles le même jour ; commit local dédié. L'inconnue technique (lecture ImageIO des structures imbriquées) a été tranchée par l'essai T001 à T004 : **issue B**, périmètre confirmé (`research.md`, 3.3). Décisions du 2026-12-02 : **aucune géométrie persistée**, limitation MWG signalée (« Lecture des noms de personnes potentiellement incomplète »), libellé « Aucune personne lue » validé avec cet avertissement, HEIF non présenté comme vérifié, GIF et WebP : sidecars seuls.

## Summary

Permettre de **retrouver des photos par les noms de personnes que leurs fichiers contiennent** : lire, dans le
même passage que les mots-clés, les noms (et zones de visage) de trois formats XMP explicites, dans l'image
et dans le sidecar ; les ranger avec leur provenance dans deux tables `src_` (migration `v6`) ; montrer une
section « PERSONNES » dans la barre latérale, une vue exclusive par personne et un bloc « Personnes » dans le
panneau de la photo ; distinguer **absence**, **lecture impossible**, **non prise en charge** et
**non interprétée**.

Approche : (1) un **extracteur pur** `paquet XMP → noms et zones`, indépendant d'ImageIO, lu **par URI
d'espace de noms** ; (2) une **source de paquet** par conteneur (sidecar : octets déjà validés ; image : voie
décidée par l'essai T002) ; (3) le **même passage de lecture** et la **même transaction** que les mots-clés,
avec une relecture unique des photos déjà lues ; (4) une consolidation pure (nom nettoyé, forme de comparaison,
zone jugée valide ou non **sans conserver la géométrie**, états) ; (5) côté interface, un troisième état de portée exclusif à côté du filtre et de la
collection manuelle. **Aucune reconnaissance, aucune écriture de fichier, aucune refonte d'identité.**

## Technical Context

**Language/Version**: Swift 5.9, paquet SwiftPM existant, macOS 14

**Primary Dependencies**: aucune nouvelle (GRDB, ImageIO, Foundation `XMLParser` déjà présents). `XMLParser` est utilisé **sans** traitement d'espaces de noms (`shouldProcessNamespaces = false` : l'URI d'un attribut n'est pas fourni autrement, `research.md`, 3.2), avec une table préfixe → URI à portée imbriquée tenue par l'extracteur, et **sans** résolution d'entités externes

**Storage**: catalogue SQLite privé existant ; migration `v6-src-person` (deux tables `src_`)

**Testing**: XCTest, dossiers, catalogues et préférences temporaires ; fixtures synthétiques de personnes
(`research.md`, section 8), bâties sur celles de la 003 (JPEG assemblé octet par octet, sidecars texte)

**Target Platform**: macOS 14+, application sandboxée

**Project Type**: application macOS native (SwiftUI + AppKit pour la grille)

**Performance Goals**: aucun seuil promis ; interface réactive ; une observation pour la section, une pour la
vue active, une pour le bloc de la photo ; lecture hors du thread principal (même `KeywordIndexer`)

**Constraints**: ne rien écrire dans un dossier de photos ; ne toucher ni `cull_*`, ni `src_asset`, ni les
tables de mots-clés ; deux tables ajoutées et pas une de plus ; disposition inchangée (taille minimale,
trois colonnes) ; aucune refonte d'identité ; **aucune capacité présentée comme acquise sans fixture qui la lit**

**Scale/Scope**: quelques dizaines à centaines de noms par bibliothèque ; **relecture unique** de toute la
bibliothèque à la première mise à jour (proportionnelle à sa taille, **non mesurée**)

**À vérifier au début du code** (aucun n'est une question à l'utilisateur, sauf l'issue C de T004) :

- **T001** : URI d'espaces de noms et noms de champs vérifiés **par niveaux** (normatif, confirmé par outil, observé : `research.md`, 2 bis) ; paquets de référence écrits.
- **T002** : ce qu'ImageIO expose des structures imbriquées, **par format et par voie** (`CopyTags`, chemin, re-sérialisation). Aucune ligne de code de production.
- **T003** : l'extracteur XML par URI (sans traitement d'espaces de noms, préfixes résolus par l'extracteur) lit les quatre sérialisations RDF, un autre préfixe, et ne produit rien d'un paquet mal formé.
- **T004** : issue A, B ou C ; liste des formats embarqués tenus pour acquis ; **point d'arrêt**.

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | Passe. Retrouver par des noms **déjà écrits** ; aucune IA, aucune reconnaissance. |
| II. Application native et autonome | Passe. Aucune dépendance, aucune intégration ; le sidecar se lit sans ImageIO. |
| III. Originaux intacts et collections virtuelles | Passe. Lecture seule ; aucun fichier créé ni modifié (SC-005, empreinte du dossier). Une personne n'est pas une collection. |
| IV. Catalogue propre et données non confondues | Passe. Deux tables `src_` **recalculables** ; la provenance (conteneur, schéma, nature) est conservée ; mot-clé et personne **restent distincts** ; aucune décision, collection ni appartenance touchée. `src_person` est la table prévue par l'étude (`docs/02`, section 6), **réduite** et complétée de `src_person_read` (écart consigné, `research.md`, section 11). Elle ne crée **que** ce qu'elle utilise : **aucune géométrie n'est persistée** (décision du 2026-12-02). |
| V. Lectures externes et interface réactive | Passe. Lecture hors du thread principal par l'indexeur existant, progression et annulation déjà là ; sidecars bornés en taille. |
| VI. Essais proportionnés sur données temporaires | Passe. Fixtures synthétiques ; **l'essai ImageIO est un premier lot borné, sur dossier temporaire**, et distingué de la validation manuelle. Les tests n'ouvrent aucune bibliothèque, image ni sidecar réels. |

Aucune violation à justifier. Constitution, « Contraintes » : « Formats des métadonnées de personnes » et
« Lecture ImageIO des structures XMP imbriquées » sont des **hypothèses ouvertes** : cette slice les **traite
comme telles** (essai T001 à T004) et ne les transforme en décisions qu'après constat.

Complexité réelle à surveiller :

- **H1 (ImageIO)** : si l'essai donne l'issue C, une part de la valeur disparaît ou demande un lecteur binaire (décision de l'utilisateur) ;
- la **sérialisation RDF** : quatre formes, par URI : le risque est une lecture « vide » **silencieuse** (traité par `regions_not_interpreted`, qui produit la limitation « potentiellement incomplète ») ;
- la **relecture unique** et le **couplage** à `writeKeywordRead` : les tests existants qui appellent `writeKeywordRead` puis attendent « plus rien à lire » ;
- la **vue exclusive** : un troisième état à côté de `keywordFilter` et `memberPhotoIDs`, avec le piège de `clearKeywordFilter()` (retour anticipé) ;
- l'**honnêteté des textes** : ne jamais conclure « aucune personne » d'une lecture qui a échoué ni parler d'identité ;
- la **disposition** : une section de plus, un bloc de plus, des noms longs, 41 personnes.

## Project Structure

### Documentation (cette slice)

```text
specs/006-people-from-metadata/
├── spec.md
├── plan.md                     (ce fichier)
├── research.md                 (vérifié / hypothétique ; essai T001-T004 ; décisions)
├── data-model.md               (src_person, src_person_read, invariants D1 à D12)
├── contracts/
│   ├── lecture-personnes.md    (formats, extracteur pur, consolidation, états, écriture, relecture)
│   └── personnes-affichage.md  (section, vue, bloc, textes, actualisation)
├── quickstart.md
├── tasks.md
├── analysis.md
└── checklists/requirements.md
```

### Source Code (prévu)

```text
Sources/CullingCore/
├── Person.swift                    (nouveau : PersonSchema, PersonContainer, RawPerson, RawRegion, PeopleConsolidator,
│                                    PhotoPeopleInfo + resolve, PeopleReadLimits, LibraryPerson)
├── CatalogPeople.swift             (nouveau : tables v6, écriture, requêtes, observations)
├── Catalog.swift                   (modifié : migration v6 enregistrée)
├── CatalogKeywords.swift           (modifié : writeKeywordRead, clearKeywordIndex, photosNeedingKeywordRead)
└── KeywordReading.swift            (modifié : PhotoKeywordRead.people)

Sources/CullingMedia/
├── PeopleXMPExtractor.swift        (nouveau : paquet XMP → noms et zones, par URI)
├── PeopleImagePacket.swift         (nouveau, selon T004 : paquet XMP d'une image)
├── MetadataReader.swift            (modifié : lecture combinée image / sidecar)
└── KeywordIndexer.swift            (modifié : readPhoto range aussi les personnes)

Sources/MediaHubCulling/
├── PeopleSection.swift             (nouveau : textes, section, lignes, états)
├── PersonPanel.swift               (nouveau : bloc « Personnes » de la photo)
├── KeywordFilterBar.swift          (modifié : barre de la vue personne)
├── LibraryWindow.swift             (modifié : ordre de la barre latérale, bloc, barre)
└── MediaHubCullingApp.swift        (modifié : état, observations, selectPerson, leaveActiveScope, recompute)

Scripts/demo-library.sh             (modifié : --people, --people-refresh)

Tests/Support/PeopleFixtures.swift  (nouveau)
Tests/CullingMediaTests/            PeopleImageIOProbeTests (T002), PeopleXMPExtractorTests, PeopleIndexerTests,
                                    PeopleFixtureExportTests (génération du dossier de démonstration)
Tests/CullingCoreTests/             PeopleCatalogTests, PeopleStateTests
Tests/MediaHubCullingTests/         PeopleModelTests, PeopleGridTests, PeopleLayoutTests
```

## Conception

### Catalogue (`CullingCore`)

- Migration `v6-src-person` : `src_person_read`, `src_person`, index `src_person_by_key` (`data-model.md`). `v1` à `v5` **intacts** (invariant D1).
- `Person.swift` (pur) : `PeopleConsolidator.consolidate([RawPerson], …)` (nettoyage, `name_key`, validité de la zone, **géométrie jamais conservée**), `PhotoPeopleInfo.resolve(…)` (états et avertissements), `LibraryPerson` (forme de comparaison, orthographe affichée la plus fréquente, nombre), `PeopleReadLimits` (photos non lues pour de vraies raisons ; photos à lecture potentiellement incomplète).
- `writeKeywordRead` : après les tables de mots-clés, **dans la même transaction**, remplace les lignes de la photo dans `src_person` et `src_person_read` quand `read.people != nil` (`nil` : rien écrit, la photo reste à lire). Refus et `stale` : voir `contracts/lecture-personnes.md`, section 6.
- `clearKeywordIndex` : efface aussi les deux tables. `photosNeedingKeywordRead` : une condition ajoutée (pas de ligne `src_person_read`).
- Lectures : `people(inLibrary:)` et `observePeople`, `photoIDs(inLibrary:, withPerson:)` et `observePhotoIDs(…)`, `personInfo(forPhoto:)` et `observePersonInfo`, `peopleReadLimits(inLibrary:)` et son observation. Le nombre et la grille passent par **la même requête** (D12).

### Lecture (`CullingMedia`)

- `PeopleXMPExtractor.extract(from:container:)` (pur ; `contracts/lecture-personnes.md`, section 3).
- `PeopleImagePacket` : la voie **décidée à T004** (re-sérialisation ImageIO, ou, si l'utilisateur l'accepte à l'issue C, extraction d'un segment APP1 JPEG). Le choix est **confiné** à ce fichier.
- `KeywordMetadataReading` (protocole) : **nouvelles exigences avec implémentation par défaut** (`readImageMetadata`, `readSidecarMetadata`) qui appellent les méthodes existantes et rendent « personnes non lues » (`people == nil`). Les doubles de test existants **continuent de compiler** et se comportent comme avant. `MetadataReader` les redéfinit : **une seule ouverture** d'image et **une seule lecture** de sidecar rendent mots-clés **et** paquet.
- `KeywordIndexer.readPhoto` : range `people` dans `PhotoKeywordRead` ; une image non lue ou un format sans XMP lu ne produit **aucun** nom d'`image`.

### Modèle (`AppModel`)

- État : `people: [LibraryPerson]`, `peopleReadLimits`, `isPeopleListExpanded`, `activePersonKey: String?`, `personPhotoIDs: Set<Int64>?` (non nil **seulement** si une personne est active), `selectedPhotoPeople: PhotoPeopleInfo`.
- **Invariant de portée** : au plus **un** parmi {filtre par mot-clé (avec ou sans collection intelligente), collection manuelle (`memberPhotoIDs`), personne (`personPhotoIDs`)}. Tous les points d'entrée (`applyFilter`, `selectManualCollection`, `selectPerson`, `leaveActiveScope`, `clearKeywordFilter`, changement de bibliothèque) passent par **une** routine de remise à zéro ; un test parcourt **toutes les transitions** (SC-008).
- **Un état séparé** (`personPhotoIDs`) plutôt que le réemploi de `memberPhotoIDs` : ce dernier signifie « collection manuelle » dans plusieurs gardes de la 005 (`activeManualCollection`, retrait, sélection voisine). Le réutiliser en changerait le sens et le comportement **vérifié** ; deux ensembles coûtent une branche de plus dans `recomputeDisplayedPhotos`.
- `selectPerson(key:)` : lit les identifiants, remplace la portée, souscrit à l'observation de la vue, recalcule la grille **en une fois**, rend le clavier. Échec du catalogue : message non modal (`keywordError`), grille inchangée.
- `clearKeywordFilter()` : le retour anticipé sans filtre **doit** tenir compte de la personne (piège de la 005).
- Provisoire : la même condition que le nombre des collections intelligentes (découverte ou lecture en cours).
- Changement de bibliothèque : vue personne fermée, liste vidée puis relue.
- **Pas de nouvelle feuille ni confirmation** : `requestGridFocus` n'a pas de nouveau garde.

### Interface (`MediaHubCulling`)

- `PeopleSection.swift` : textes **purs** (`PeopleText`, testables sans fenêtre), section (en-tête, 8 lignes, dépliant, états, limite), ligne (avatar neutre, nom, nombre, étiquette VoiceOver). Aucun menu contextuel.
- `KeywordFilterBar.swift` : barre « Personne : … » (même gabarit que la barre des collections).
- `PersonPanel.swift` : bloc après « Mots-clés » ; noms-boutons ; états ; avertissements. Aucun `.fixedSize(horizontal: false, …)` sur un texte flexible (règle de la 003) ; tests de disposition sur la vraie `LibraryWindow`.
- `LibraryWindow.swift` : ordre de la barre latérale (Bibliothèques, Collections, Collections intelligentes, **Personnes**) ; bloc ; barre.
- Aucune autre apparence : avatar de couleur neutre, pas de photo, pas d'initiale (`research.md`, section 10).

### Données de démonstration

`Scripts/demo-library.sh --people [dossier]` (et `--people-refresh`, une fois) : mêmes garde-fous que la 004 et la 005 (`research.md`, section 13). Les fixtures sont **générées par le même code** que les tests (`PeopleFixtureExportTests` activé par variable d'environnement, jamais dans `swift test`). **Aucune photo ni aucun sidecar réel.**

## Matrice de tests (tout est temporaire)

| Risque | Test | Suite |
|---|---|---|
| **H1** : structures non exposées par ImageIO | tableau format × voie sur JPEG, TIFF, HEIC, PNG ; consigné, jamais supposé ; puis voie de production, format par format (JPEG, TIFF, PNG : MWG, Microsoft, IPTC ; HEIC : Microsoft, IPTC, limite MWG ; GIF, WebP) | `PeopleImageIOProbeTests` (T002), `PeopleEmbeddedFormatsTests` |
| Lecture « vide » silencieuse | P17 : régions présentes non interprétables → « Aucune personne lue » + « Lecture … potentiellement incomplète », **jamais** « aucune personne inscrite » ni visages sans nom ; HEIC et HEIF (P26 à P28) : mêmes garanties, noms des autres structures conservés | `PeopleXMPExtractorTests`, `PeopleStateTests`, `PeopleIndexerTests` |
| Sérialisation RDF | quatre formes, autre préfixe (P23), **préfixe redéfini dans un élément imbriqué**, **entité externe non résolue**, paquet mal formé : rien d'inventé | `PeopleXMPExtractorTests` |
| Mot-clé pris pour personne | P09 : « Camille » et « People/Thomas » en mots-clés : aucune ligne ; mots-clés intacts | `PeopleStateTests`, `PeopleCatalogTests` |
| Types de région | `Pet`, `Focus`, `BarCode`, inconnu : ignorés ; `Face` sans nom : visage sans nom ; noms vides (P10, P11, P22) | `PeopleXMPExtractorTests` |
| Nom : casse, espaces, accents, variantes | P12, P13, « Éloïse » ≠ « Eloise » ; pas de découpage sur `/` ; 200 caractères | `PeopleStateTests` |
| Doublons | P06, P24, image et sidecar (P08) : une photo, une fois par nom ; provenance complète conservée | `PeopleCatalogTests` |
| Géométrie | valide, invalide (P16), centre ou coin, orientation 6 et 8 (P14, P15) : jugée valide ou non, **jamais convertie ni stockée** (aucune colonne de géométrie), nom conservé | `PeopleStateTests`, `PeopleCatalogTests` |
| Migration cassant l'existant | deux tables et un index ajoutés ; SQL de `v1` à `v5` identique ; idempotente ; cascade | `PeopleCatalogTests`, `RelaunchTests` |
| Demi-lecture | échec simulé (déclencheur SQLite) : ni mots-clés sans personnes ni l'inverse | `PeopleCatalogTests` |
| Lecture ancienne | `stale` vaut pour les personnes | `PeopleCatalogTests` |
| **Relecture unique** | catalogue de la 005 : toutes les photos à lire ; après lecture : aucune ; photo inchangée : non relue ; modification du sidecar : relue | `PeopleCatalogTests`, `PeopleIndexerTests` |
| Tests existants cassés par le couplage | audit : chaque appelant de `writeKeywordRead` suivi d'une attente « plus rien à lire » est repéré et mis à jour **avec une raison** | T008 |
| Sidecar illisible, image illisible, GIF, WebP | `unread` avec la bonne raison ; noms de l'image conservés si le sidecar seul est illisible (P18, P19, P20, P25) ; GIF avec sidecar : personnes du sidecar lues (P29) | `PeopleStateTests`, `PeopleIndexerTests` |
| Fichier écrit | empreinte du dossier avant et après lecture, actualisation, reconstruction | `PeopleIndexerTests`, `PeopleModelTests` |
| Décisions et collections préservées | `cull_decision`, `cull_collection`, `cull_member` identiques (octets) | `PeopleCatalogTests` |
| Nombre ≠ grille | nombre == nombre d'identifiants de la vue == nombre de la barre, pour chaque personne | `PeopleCatalogTests`, `PeopleGridTests` |
| Persistance | nouveau modèle sur le même catalogue : mêmes lignes et nombres ; 0 fichier relu (lecteur espion) | `PeopleModelTests` |
| État de portée incohérent | **toutes** les transitions personne ↔ filtre ↔ collection intelligente ↔ collection manuelle ↔ bibliothèque : un seul état | `PeopleModelTests` |
| Quitter ne recalcule pas (piège) | quitter la vue personne rend toute la bibliothèque | `PeopleModelTests` |
| Personne qui disparaît | vue ouverte, dernier nom retiré, actualisation : la vue reste, message, 0 ; ligne retirée seulement après sortie | `PeopleModelTests` |
| Autre bibliothèque | noms séparés ; changement de bibliothèque ferme la vue | `PeopleModelTests` |
| Nombres provisoires | « … » pendant la lecture ; définitifs après | `PeopleModelTests` |
| Clavier | flèches et `P` actifs après un clic sur une ligne, un nom, « Quitter » ; aucun raccourci volé | `PeopleGridTests` |
| Textes honnêtes | aucun texte de la section, de la barre ni du bloc ne contient reconnaissance, identifiée, même personne ; mention « noms inscrits dans les fichiers » ; « GIF et WebP : seuls les sidecars sont lus » ; texte exact de la limitation | `PeopleModelTests` (textes purs) |
| Disposition cassée | vraie `LibraryWindow` : taille minimale, trois colonnes, 41 personnes de noms longs, photo à 41 noms, bloc dans une largeur étroite, dépliant ouvert | `PeopleLayoutTests` |
| Fixtures du script | `--people` crée le dossier attendu (29 photos), refuse un dossier non vide ou non temporaire ; `--people-refresh` fait deux changements nommés, une seule fois, refuse un dossier sans marqueur, un lien symbolique, un fichier manquant, et ne supprime rien (script sans `rm`/`mv`) | `PeopleFixtureExportTests` (génération, sautée sans variable), `PeopleDemoFixturesTests` (refus) |

**Ce que les tests ne prouvent pas** (reste à l'essai de l'utilisateur ou non vérifié) : le rendu de la
section, du bloc et de la barre ; VoiceOver ; **le comportement avec de vrais fichiers de vrais outils**
(digiKam, Lightroom, Apple Photos…, dont les sérialisations sont inconnues : **la compatibilité avec les fichiers réels de digiKam n'est pas acquise**) ; **un vrai fichier HEIF** (seule une fixture adaptée existe) ; la présence réelle de ces données
dans les photos de l'utilisateur ; la durée de la relecture unique sur une grande bibliothèque ; un XMP
embarqué corrompu ou étendu.

## Ordre de réalisation

1. **Essai borné** (T001 à T004) : fixtures XMP de référence, essai ImageIO, essai de l'extracteur par URI. **Point d'arrêt** : tableau et issue A, B ou C relus par l'utilisateur.
2. **Fondations** (T005 à T015) : fixtures complètes, extracteur pur, consolidation et états, migration, écriture couplée, relecture unique, observations. **Point d'arrêt** : suite complète verte, y compris les 486 tests existants.
3. **US1** (T016 à T022) : état de portée, section, barre, vue, clavier. **Point d'arrêt** : la section et la vue marchent sur les fixtures.
4. **US2** (T023 à T026) : bloc de la photo et états d'absence.
5. **US3** (T027 à T028) : textes de prudence, accessibilité.
6. **US4** (T029 à T032) : actualisation, bibliothèque, transitions de portée.
7. Clôture (T033 à T040) : script de démonstration, README des tests, mutation, passe complète, copie isolée (reconstruite, **non lancée**), vérification, statuts, checklist manuelle, commit **après** validation de l'utilisateur.

## Complexity Tracking

| Choix | Pourquoi | Alternative plus simple écartée |
|---|---|---|
| Extracteur pur par URI, source de paquet séparée | un seul chemin de code ; l'inconnue ImageIO est confinée ; sidecars indépendants d'ImageIO | parcourir les balises ImageIO (deux chemins, types dynamiques) |
| Même passage et même transaction que les mots-clés | un fichier ouvert une fois ; pas de photo à moitié lue ; pas de second indexeur | indexeur séparé (double ouverture, double `stale`) |
| Deux tables nouvelles | `v1` à `v5` intactes ; état par photo distinct des noms | colonnes sur `src_meta` ; un seul `src_person` sans état |
| Relecture unique à la mise à jour | sans elle, les photos déjà lues n'auraient jamais de personnes | ne relire que les photos modifiées |
| `personPhotoIDs` séparé de `memberPhotoIDs` | ne pas changer le sens d'un état vérifié en 005 | réemployer `memberPhotoIDs` |
| Section toujours présente | « rien d'inscrit » ≠ « lecture impossible » | section absente sans donnée (étude) |
| ~~Géométrie stockée sans usage~~ | **abandonné** (2026-12-02) : seule la validité de la zone est stockée | — |
