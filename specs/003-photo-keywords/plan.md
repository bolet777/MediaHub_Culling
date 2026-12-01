# Implementation Plan: Mots-clés des photos et filtre par mot-clé

**Branch**: `003-photo-keywords` | **Date**: 2026-12-01 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/003-photo-keywords/spec.md`

## Summary

L'utilisateur sélectionne une photo et lit ses mots-clés (image ou sidecar,
provenance visible) ; choisit un mot-clé dans la liste de la bibliothèque et
retrouve les photos correspondantes ; retire le filtre ; actualise après avoir
modifié des fichiers avec un autre outil. Rien n'est écrit dans les dossiers
de photos ; les décisions de tri ne sont jamais touchées.

**Règle de lecture (ajustée le 2026-12-01)** : les mots-clés de l'image et ceux
d'un sidecar valide sont **réunis**, avec leur provenance ; aucune source ne
masque l'autre. Un mot-clé plat n'est fusionné avec un chemin que si la
correspondance est non ambiguë. XMP et IPTC : avertissement, lecture complète différée (`research.md`, 1 ter)
([research.md](research.md), 1 bis).

Approche : une migration ajoute quatre tables `src_` au catalogue GRDB
([data-model.md](data-model.md)). Une **seconde phase de lecture**, après la
découverte et hors de l'acteur principal, lit les XMP intégrés, les mots-clés
IPTC en repli et les sidecars `.xmp` par ImageIO, valide les sidecars comme XML
bien formé, consolide les chemins par une fonction pure et écrit une photo par
transaction. Le modèle de l'application observe le catalogue ; la grille
affiche la liste filtrée. Les choix et leurs écarts avec l'étude sont dans
[research.md](research.md) ; ce qui est lu et comment, dans
[contracts/lecture-mots-cles.md](contracts/lecture-mots-cles.md).

Trois changements **ne portent pas** sur les mots-clés mais sont nécessaires au
parcours (`research.md`, section 3) : la découverte énumère aussi les sidecars ;
« Actualiser » conserve la grille et la sélection ; l'avance suit la grille
affichée. Aucun ne touche à l'identité, à `upsertPhotos`, à `removePhotos` ni à
`cull_decision`.

## Technical Context

**Language/Version**: Swift 5.9, macOS 14 (inchangé)

**Primary Dependencies**: SwiftUI, AppKit, ImageIO, Foundation (`XMLParser`), GRDB. **Aucune dépendance ajoutée** ; pas d'`exiftool`.

**Storage**: quatre tables `src_` du catalogue SQLite privé (`src_meta`, `src_sidecar`, `src_keyword`, `src_tag`), migration `v3-src-keywords`. Aucune préférence, aucun fichier ajouté. Le filtre actif vit en mémoire.

**Testing**: XCTest sur dossiers, fixtures et catalogues temporaires générés. Aucune touche système synthétique. Essai manuel par l'utilisateur dans [quickstart.md](quickstart.md).

**Target Platform**: macOS 14, application de bureau sandboxée (inchangé)

**Project Type**: desktop-app

**Performance Goals**: aucun objectif chiffré (limite héritée de la slice 001). Exigences de comportement : la grille apparaît avant la lecture ; une photo inchangée n'est pas relue ; une flèche agit pendant la lecture. Les durées à grande échelle ne sont pas mesurées.

**Constraints**: lecture seule sur les dossiers de photos, sidecars compris ; originaux et `.mediahub/` intacts ; aucune écriture de métadonnées ; tables `cull_` intactes ; pas de refonte de l'identité ni de rapprochement ; lecture hors thread principal avec progression et annulation ; tests sur données temporaires.

**Scale/Scope**: une personne, quelques centaines de photos de test, une bibliothèque affichée à la fois.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Avant recherche | Après conception |
|---|---|---|
| I. Trier et retrouver avant l'analyse | Passe. « Retrouver » par mot-clé de fichier, sans IA, essayable seul. | Passe. Aucune suggestion ni indicateur d'IA ; les origines futures ne sont pas créées. |
| II. Application native et autonome | Passe. ImageIO et Foundation seulement ; rien d'autre n'est requis. | Passe. Aucun exiftool, aucune application tierce. |
| III. Originaux intacts et collections virtuelles | Passe. Lecture seule ; aucune collection. | Passe. Le contrat interdit toute écriture, y compris dans les sidecars ; test d'empreinte du dossier (SC-006). Les sidecars sont lus, jamais créés. |
| IV. Catalogue propre et données non confondues | Passe. Tables `src_` seulement ; provenance par valeur (image, sidecar, champ). | Passe. Les tables référencent `src_asset` en CASCADE, `cull_decision` n'est pas touchée. Test « lignes `cull_` identiques après lecture, actualisation, reconstruction ». Les origines futures (`dk_`, `ai_`, `cull_tag`) ne sont pas créées. |
| V. Lectures externes et interface réactive | Passe. Lecture seule ; travail hors acteur principal prévu. | Passe. Seconde phase après la grille, progression « n sur N », annulation au changement de bibliothèque et à la fermeture (`WorkScope`). |
| VI. Essais proportionnés | Passe. Fixtures générées, jamais de photo réelle. | Passe. Matrice F01 à F22 liée à des risques précis ; l'essai manuel reste séparé ; une caractérisation (F22) n'est pas présentée comme une garantie. |
| Hypothèses ouvertes | La lecture ImageIO était une hypothèse. | **Levée en partie** par les sondes du 2026-12-01 (research, sections 1 et 1 bis). T002 est faite : ImageIO ne réunit pas XMP et IPTC : **avertissement** quand les deux existent, lecture complète différée (1 ter). Restent ouvertes : GIF/WebP réels, IPTC hors JPEG, fichiers réellement écrits par digiKam. |
| Contraintes acquises | Passe. macOS 14, SQLite, sandbox, maquette 2. | Passe. La sandbox donne la lecture des sidecars du dossier choisi, comme celle des photos : à confirmer par l'essai de l'utilisateur sur la copie isolée (T047). |

Aucune violation. Les écarts avec l'étude et avec les slices précédentes sont des
reports de slice, écrits plus bas et dans [research.md](research.md), sections 3 et 5.

## Project Structure

### Documentation (this feature)

```text
specs/003-photo-keywords/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── analysis.md
├── checklists/
│   └── requirements.md
├── contracts/
│   ├── lecture-mots-cles.md
│   └── filtre-mots-cles.md
└── tasks.md
```

### Source Code (repository root)

```text
Sources/CullingCore/Keyword.swift                  (nouveau : chemin, normalisation, consolidation, sources, états : fonctions pures)
Sources/CullingCore/Catalog.swift                  (migration v3 ; écriture d'une photo lue ; listes, filtre, états ; observation)
Sources/CullingMedia/MetadataReader.swift          (nouveau : XMP intégré, IPTC tel qu'ImageIO l'expose, sidecar validé en XML ; renvoie des valeurs brutes)
Sources/CullingMedia/SidecarMatching.swift         (nouveau : rattachement des sidecars aux photos, fonction pure)
Sources/CullingMedia/Discovery.swift               (énumère aussi les `.xmp` et les rattache ; n'en fait pas des photos)
Sources/CullingMedia/KeywordIndexer.swift          (nouveau : seconde phase, incrémentale, annulable, progression)
Sources/MediaHubCulling/KeywordPanel.swift         (nouveau : bloc « Mots-clés » de la photo)
Sources/MediaHubCulling/KeywordFilterBar.swift     (nouveau : barre de filtre, liste des mots-clés, champ de saisie)
Sources/MediaHubCulling/MediaHubCullingApp.swift   (AppModel : états de lecture, filtre, `displayedPhotos`, avance dans la grille affichée, « Actualiser » ⌘R)
Sources/MediaHubCulling/LibraryWindow.swift        (barre de filtre, progression)
Sources/MediaHubCulling/PhotoGrid.swift            (reçoit la liste affichée)
Sources/MediaHubCulling/PhotoPreview.swift         (intègre le bloc)
Tests/Support/KeywordFixtures.swift                (nouveau : fabrique de fixtures F01 à F22, sidecars, fichiers abîmés)
Tests/CullingCoreTests/KeywordNormalizationTests.swift   (nouveau)
Tests/CullingCoreTests/KeywordCatalogTests.swift         (nouveau)
Tests/CullingCoreTests/RelaunchTests.swift               (liste des tables : + quatre)
Tests/CullingMediaTests/MetadataReaderTests.swift        (nouveau)
Tests/CullingMediaTests/SidecarMatchingTests.swift       (nouveau)
Tests/CullingMediaTests/KeywordIndexingTests.swift       (nouveau : incrémental, annulation, identité, dossier intact)
Tests/MediaHubCullingTests/KeywordPanelTests.swift       (nouveau)
Tests/MediaHubCullingTests/KeywordFilterTests.swift      (nouveau)
Tests/CullingMediaTests/KeywordFixtureExportTests.swift  (à la place d'un script : export et modification des fixtures dans un dossier choisi, sur demande par variable d'environnement)
Tests/README.md
```

**Structure Decision**: aucune nouvelle cible, aucune nouvelle dépendance.
`CullingCore` porte les valeurs, la consolidation (fonctions pures, testables
sans fichier) et le catalogue ; `CullingMedia` porte l'accès aux fichiers
(ImageIO, XML) et la phase de lecture ; l'application porte l'interaction. Le
seul fichier existant de `CullingMedia` modifié est `Discovery.swift`, pour
énumérer les sidecars sans changer ce qu'est une photo (`SupportedFormats`
inchangé).

## Fixtures

Générées par `Tests/Support/KeywordFixtures.swift` dans un dossier temporaire
supprimé à la fin du test. Les XMP sont écrits d'après le format des champs de
digiKam ; les images sont produites par ImageIO ; les fichiers abîmés et
l'IPTC seul sont assemblés octet par octet (`research.md`, section 1). La
première ligne de chaque cas est la photo ; `*.xmp` désigne un sidecar.

| # | Fixture | Contenu | Résultat attendu (source effective) |
|---|---|---|---|
| F01 | `archi-champs-multiples.jpg` | « Architecture » écrit dans `digiKam:TagsList`, `lr:hierarchicalSubject`, `MicrosoftPhoto:LastKeywordXMP` (`Lieux/Architecture`) et `dc:subject` (`Architecture`) | **un** mot-clé `Lieux › Architecture` (source image) |
| F02 | `archi-racine.jpg` | `dc:subject` : `Architecture` | un mot-clé racine `Architecture` |
| F03 | `sans-mot-cle.jpg` | aucun mot-clé, aucun XMP | lue, « Aucun mot-clé » |
| F04 | `casse.jpg` | `dc:subject` : `architecture`, `ARCHITECTURE` | un mot-clé, même clé que F02 |
| F05 | `eglise-formes.heic` | `dc:subject` : « Église » composée et décomposée | un mot-clé |
| F05b | `eglise-sans-accent.jpg` | `dc:subject` : `Eglise` | un **autre** mot-clé que F05 |
| F06 | `gothique.tiff` | `digiKam:TagsList` : `Lieux/Architecture/Gothique` | chemin et ancêtres `Lieux`, `Lieux › Architecture` ; le filtre `Lieux › Architecture` la trouve avec F01 |
| F07 | `plat-avec-slash.png` | `dc:subject` : `Lieux/Architecture` | un mot-clé racine dont le **nom** contient `/` ; ne correspond pas à `Lieux › Architecture` |
| F08 | `iptc-seul.jpg` | mots-clés IPTC `Architecture`, `Paris`, aucun XMP | deux mots-clés, champ `iptc:Keywords` |
| F09 | `xmp-et-iptc.jpg` | XMP `Architecture`, IPTC `Paris` (segments assemblés à la main) | `Architecture` seulement : ImageIO ne rend pas `Paris` (T002, `research.md`, 1 bis). **Caractérisation d'une limite connue**, pas une garantie : `hasXMP` et `hasIIM` sont tous deux vrais, donc l'avertissement « Lecture potentiellement incomplète » est levé (seule photo de la matrice concernée) |
| F10 | `sidecar-seul.jpg` + `sidecar-seul.jpg.xmp` | image sans mot-clé ; sidecar `Lieux/Architecture` | `Lieux › Architecture`, source sidecar |
| F11 | `image-et-sidecar.jpg` + `.jpg.xmp` | image `Architecture` ; sidecar `Paris` | **deux** mots-clés réunis : `Architecture` (image) et `Paris` (sidecar) ; dans le filtre `Architecture` |
| F11b | `reunion-commune.jpg` + `.jpg.xmp` | image `Architecture` et `Paris` ; sidecar `Paris` et `Lieux/Architecture` (`digiKam:TagsList`) | `Paris` (image et sidecar), `Lieux › Architecture` (sidecar **et image** : le mot-clé plat `Architecture` de l'image est absorbé, ce chemin étant le seul) |
| F11c | `architecture-ambigue.jpg` | `dc:subject` : `Architecture` ; `digiKam:TagsList` : `Lieux/Architecture` et `Styles/Architecture` | **trois** mots-clés : `Architecture` (premier niveau, non absorbé), `Lieux › Architecture`, `Styles › Architecture` |
| F12 | `sidecar-sans-mot-cle.jpg` + `.jpg.xmp` | image `Lieux/Architecture` ; sidecar avec `xmp:Rating` seul | mots-clés de l'image (le sidecar n'enlève rien) |
| F13 | `nom.jpg` + `nom.xmp` ; `ambigu.jpg`, `ambigu.heic`, `ambigu.xmp` | sidecars de nom de base | `nom.xmp` rattaché à `nom.jpg` ; `ambigu.xmp` rattaché à aucune, les deux photos « ambigu » |
| F14 | `deux-sidecars.jpg` + `.jpg.xmp` (ancien, `Paris`) + `deux-sidecars.xmp` (récent, `Lieux/Architecture`) | deux sidecars | le récent retenu, l'autre `superseded` |
| F15 | `sidecar-illisible.jpg` + `.jpg.xmp` tronqué | image `Paris` | `Paris` (image) ; sidecar signalé illisible ; **aucune** valeur du sidecar tronqué |
| F16 | `illisible.jpg` | JPEG tronqué **dans l'en-tête** (T002 : tronqué après l'en-tête, il reste lisible), aucun sidecar | « Mots-clés non lus », **jamais** « Aucun mot-clé » |
| F17 | `illisible-sidecar-ok.jpg` + `.jpg.xmp` valide `Paris` | image tronquée | `Paris` (sidecar) |
| F18 | `hierarchie-vide.jpg` | `Lieux||Architecture`, `\|`, une valeur d'espaces, et `Paris` | `Paris` seul ; trois anomalies comptées |
| F19 | `doublons.jpg` | `dc:subject` : `Paris`, `Paris`, ` Paris ` ; `digiKam:TagsList` : `Paris` | un mot-clé |
| F20 | `branche-a.jpg`, `branche-b.jpg` | `Lieux/Architecture` ; `Styles/Architecture` | deux mots-clés distincts ; chacun trouve sa photo seule |
| F21 | `animation.gif`, `image.webp` + un sidecar de l'un | format non pris en charge pour l'intégré | `unsupported` ; le sidecar est lu |
| F22 | `xmp-abime.jpg` | un élément du XMP abîmé | **caractérisation** : on enregistre ce que le système rend, sans en faire une garantie |

**Comptes de référence** (à vérifier par `KeywordFixtures`) : la bibliothèque complète compte **29 photos** (F13 en compte trois, F20 deux, F21 deux, F11b et F11c une chacune, ajoutées le 2026-12-01 pour la réunion et la correspondance ambiguë). Le filtre `Lieux › Architecture` en montre **8** : F01, F06, F10, F11b, F11c (elle porte `Lieux/Architecture`), F12, F14 et `branche-a` de F20. `Architecture` (racine) en montre **six** : F02, F04, F08 (IPTC), F09 (XMP), F11 (image, le sidecar ne la masque plus) et F11c (mot-clé plat non absorbé). `Styles › Architecture` en montre **deux** (`branche-b` et F11c). **Confirmés le 2026-12-01** par `KeywordIndexingTests` : 29 photos, 8, 6 et 2.

## Stratégie de tests

Tous les tests utilisent `TemporaryLibrary`, `TestCatalog` et
`KeywordFixtures`. Ils ne lisent aucune bibliothèque, image, sidecar ou catalogue
réels et n'émettent aucune touche système : les touches sont livrées à un
premier répondeur d'une fenêtre hors écran. Chaque test prouve un comportement
attendu ou un risque identifié.

| Besoin | Fichier | Ce que le test prouve |
|---|---|---|
| Normalisation et consolidation | `KeywordNormalizationTests` | sur des valeurs brutes, sans fichier : doublons entre champs, casse, formes Unicode, accents conservés, séparateurs `/` et `\|`, plat avec `/`, composante vide, absorption par la dernière composante **si un seul chemin finit par ce nom** (et non par une composante intermédiaire, ni quand il y en a deux), deux branches de même nom, **réunion de l'image et du sidecar avec provenance** (un mot-clé des deux sources, un mot-clé de chacune, un mot-clé plat de l'image absorbé par un chemin du sidecar) ; clé stable et orthographe affichée (F01, F02, F04, F05, F07, F11, F11b, F11c, F18, F19, F20) |
| Migration et cascade | `KeywordCatalogTests`, `RelaunchTests` | les quatre tables existent ; `cull_decision` n'a pas changé ; retirer une photo supprime ses lignes `src_` et **laisse** sa décision ; photo supprimée jamais réattribuée ; ouverture répétée sans effet ; ancêtres dans `src_tag` |
| Écriture d'une photo | `KeywordCatalogTests` | une photo lue = une transaction ; remplacement complet à la relecture ; aucune écriture dans `src_asset` ni `cull_decision` (comparaison octet par octet) ; reconstruction de l'index (tout effacer puis relire) redonne les mêmes lignes |
| Liste et filtre | `KeywordCatalogTests` | comptes avec descendants ; filtre par chemin trouve les descendants ; `Lieux › Architecture` ≠ `Architecture` ≠ `Styles › Architecture` ; orthographe la plus fréquente ; ordre alphabétique |
| Lecture des fichiers | `MetadataReaderTests` | F01 à F22 par le vrai lecteur, y compris sidecar tronqué jamais lu à moitié (F15), image illisible jamais « aucun mot-clé » (F16), IPTC seul et XMP prioritaire (F08, F09), non pris en charge (F21), caractérisation F22 |
| Rattachement des sidecars | `SidecarMatchingTests` | `nom.ext.xmp` exact ; `nom.xmp` unique ; ambigu ; deux sidecars (plus récent, égalité) ; sidecar sans photo ignoré ; casse et forme Unicode du nom ; sidecar caché ignoré (F10, F13, F14) |
| Lecture incrémentale | `KeywordIndexingTests` | relancement sans modification : 0 fichier relu ; une image modifiée : une seule relue ; un sidecar modifié, ajouté, supprimé : la photo seule relue ; relecture à une taille et une date inchangées : non faite (limite) ; fichier illisible : les autres sont lus |
| Annulation et reprise | `KeywordIndexingTests` | annuler en cours : aucune photo à moitié lue ; reprendre : les photos restantes seulement ; changer de bibliothèque arrête la lecture |
| **Identité et métadonnées** | `KeywordIndexingTests` | mot-clé ajouté dans l'image, sidecar seul, sidecar supprimé, image remplacée sur place : même `Photo.id`, **décision identique à l'octet près** (SC-005) ; fichier **vu absent** (découverte complète), puis recréé : **nouvelle** photo sans décision, ancienne décision inerte, documenté comme limite ; renommé ou déplacé avec son sidecar : nouvelle photo ; sidecar déplacé seul : mots-clés changent, photo inchangée |
| Dossier de photos intact | `KeywordIndexingTests` | empreinte (nom, taille, date, contenu) identique avant et après lecture, filtre, actualisation, sidecars compris ; aucun fichier nouveau, aucun sidecar créé |
| États présentés | `KeywordPanelTests` | pour chaque photo F01 à F22, le modèle expose l'état attendu (avec mots-clés, sans mot-clé, non lue, à venir, écart, sidecar illisible, ambigu, écarté, non pris en charge) ; « Aucun mot-clé » n'est jamais produit pour une photo non lue ; provenance « image » ou « sidecar » |
| Filtre dans le modèle | `KeywordFilterTests` | `displayedPhotos` : photos du chemin et de ses descendants ; sélection vidée si elle sort ; conservée au retrait ; filtre retiré au changement de bibliothèque ; filtre qui ne trouve plus rien reste actif avec message ; résultat partiel pendant la lecture |
| Interaction avec la slice 002 | `KeywordFilterTests`, `DecisionGridTests` existants | l'avance suit la grille affichée (vingt décisions, avance activée, filtre actif : jamais une photo masquée ; fin de grille : reste en place) ; pastilles inchangées par le filtre ; décisions écrites pendant la lecture ni retardées ni modifiées ; pendant une lecture suspendue, la grille est affichée et une flèche et un raccourci agissent ; flèches et raccourcis agissent après tout choix de filtre (jeton de focus) ; saisie dans le champ de la liste : aucun raccourci de décision |
| Actualisation et échecs | `KeywordFilterTests`, `KeywordIndexingTests` | « Actualiser » ne vide ni la grille ni la sélection ; sélection et filtre conservés si la photo existe encore ; échec d'écriture du catalogue pendant la lecture : bannière non modale, rien d'autre ne change |

**Non couvert par ces tests, donc à voir à la main par l'utilisateur** (voir
[quickstart.md](quickstart.md)) : le rendu du bloc, de la liste et de la barre
dans la vraie fenêtre ; VoiceOver ; ⌘R par le vrai clavier ; la sandbox sur un
dossier choisi (lecture des sidecars) ; la lecture de fichiers écrits par un
vrai digiKam ; le comportement d'un outil externe qui réécrit un fichier
pendant une actualisation. Les limites non vérifiées de la slice 001
(performances, volumes externes, vraies photos HEIC et WebP, EXIF, orientation)
et celles de la slice 002 (rendu de la bannière d'erreur, VoiceOver, identité
durable) restent ouvertes.

## Ordre de réalisation

1. Socle : fixtures, fonctions pures, migration et catalogue (T001 à T010).
2. US1 : lecteur, rattachement des sidecars, seconde phase, bloc de la photo (T011 à T022).
3. US2 : filtre, liste, barre, avance dans la grille affichée (T023 à T033).
4. US3 : « Actualiser », sélection et filtre conservés, identité (T034 à T041).
5. Clôture : README des tests, passe complète, vérification, copie isolée (T043 à T046, T048 à T050). Le script de fixtures (T042) est remplacé par les commandes d'export ; l'essai manuel de l'utilisateur (T047) n'a pas été exécuté.

## Complexity Tracking

Aucune violation de la constitution à justifier. Complexité réelle à surveiller :
quatre tables pour un seul usage visible. Justification : provenance par champ
(principe IV) et consolidation recalculable ; elle est la moins coûteuse qui
respecte `docs/02-architecture.md`, section 6. Si la revue juge `src_keyword`
superflue pour la première version, la retirer **n'affecte aucune autre table** ;
la provenance par champ serait perdue, ce qui est le compromis.

## Écarts signalés

- **Étude, section 6, priorité image ou sidecar** : l'étude propose « le sidecar l'emporte champ par champ, réglable par bibliothèque ». Cette slice (décision du 2026-12-01) **réunit** les mots-clés de l'image et du sidecar valide, avec leur provenance : aucune source ne masque l'autre. Raison : ne rien masquer silencieusement. **Prix assumé** : un mot-clé retiré d'une source mais resté dans l'autre reste visible ; la synchronisation entre sources n'est pas résolue. Résolution proposée : une règle de précédence, réglable ou non, avec une slice ultérieure ; les valeurs brutes et leur provenance sont conservées, donc sans relire les fichiers.
- **Étude, section 6, doublons, règle 2** : « un mot-clé à plat égal à un segment d'un chemin est absorbé ». Cette slice absorbe seulement sur la **dernière** composante, **et seulement si un seul chemin de la photo finit par ce nom** (toutes sources réunies). Raison : aucun mot-clé tapé ne disparaît ni ne se trompe de branche. Résolution proposée : à reconsidérer sur des fichiers réellement écrits par digiKam (vérification représentative, `docs/03-plan.md`, section 5).
- **Étude, section 6, IPTC** : « IPTC seulement s'il est seul ». ImageIO ne rend pas un IPTC différent du XMP (T002). **Décidé le 2026-12-01** : signalement (`src_meta.iptc_unread`), lecture directe du segment IPTC différée (`research.md`, 1 ter).
- **Étude, `src_meta`** : table créée avec les seules colonnes utilisées ici. Les colonnes de prise de vue, appareil, note viendront par migration.
- **Étude, `written_by`** : le marqueur de Facet n'est pas lu. Un mot-clé écrit par Facet se lit comme un mot-clé de fichier. Résolution proposée : ajouter la colonne avec la slice Facet.
- **Étude, navigateur de mots-clés en arbre** : liste indentée sans arbre pliable. Choix d'interface, pas d'architecture.
- **Slice 001, contrat de découverte** : la découverte n'énumérait que les photos. Elle énumère aussi les sidecars, en lecture seule, sans les compter comme photos ni changer le retrait des photos disparues.
- **Slice 002** : l'avance suit la grille affichée au lieu de `photos`. Le comportement sans filtre est identique ; les tests existants le vérifient.
- **Identité** : cette slice ne résout pas l'identité durable ; voir `research.md`, section 3, et `specs/README.md`, « Suivi des chantiers ». Aucune décision n'est bloquante pour elle.
