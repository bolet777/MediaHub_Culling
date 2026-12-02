# Bilan de vérification : 006-people-from-metadata (2026-12-02)

**Statut : close le 2026-12-02. Implémentée, vérifiée par des contrôles automatisés (section 2) et par mutation (section 3), puis validée à la main par l'utilisateur sur cinq contrôles le même jour (section 3 bis). Commit local dédié, aucun push. Réserves conservées : l'actualisation des personnes n'a pas été essayée à la main ; la compatibilité avec des fichiers digiKam réels n'est pas vérifiée ; HEIF n'est testé que par une fixture adaptée.**

Ce document distingue quatre choses, qu'il ne faut pas confondre :

1. ce qui est **implémenté** (tâches cochées dans `tasks.md`, section 1) ;
2. les **contrôles automatisés** exécutés par l'agent (`swift test`, compilation, contrôle par mutation, un essai du script dans un dossier jetable) ;
3. les **essais manuels réalisés par l'utilisateur** : **cinq contrôles, le 2026-12-02** (section 3 bis) ;
4. ce qui **n'est pas prouvé**, y compris par les tests (sections 5 et 6).

Une tâche cochée ne prouve pas qu'un critère est atteint. Un test automatisé ne remplace pas un essai manuel. **L'agent n'a émis aucune touche ni aucun clic système, n'a lancé aucune application, n'a rien installé dans `/Applications` et n'a ouvert aucune bibliothèque réelle, image, sidecar ou catalogue digiKam.** Les tests, le script et les mutations ont utilisé des dossiers, fixtures, catalogues et préférences temporaires. Les fixtures sont **synthétiques** : elles prouvent **uniquement les cas qu'elles contiennent**. **La compatibilité avec les fichiers réels de digiKam n'est pas acquise.**

## 1. Fonctionnalités implémentées

| Fonctionnalité | Où |
|---|---|
| Lecture des personnes dans le **même passage** et la **même transaction** que les mots-clés ; relecture unique des photos déjà lues par la 003 | `KeywordIndexer.readPhoto`, `Catalog.writeKeywordRead`, `photosNeedingKeywordRead` |
| Extracteur pur par **URI** d'espace de noms (MWG, Microsoft, IPTC `PersonInImage`), `XMLParser` sans traitement d'espaces de noms, **préfixes à portée imbriquée**, **entités externes non résolues**, bornes de taille et de profondeur | `PeopleXMPExtractor.swift` |
| Voie d'image : paquet re-sérialisé par ImageIO → même extracteur que le sidecar ; **HEIC et HEIF** : noms MWG non pris en charge, **signalé** ; **GIF et WebP** : sidecars seuls | `MetadataReader.readImageWithPeople` |
| Consolidation pure, états (`pending`, `withPeople`, `noPerson`, `unread`), **limitation « Lecture des noms de personnes potentiellement incomplète »** (jamais « aucune personne inscrite », jamais « visages sans nom ») ; noms lus ailleurs conservés | `Person.swift` |
| Migration `v6-src-person` : `src_person_read`, `src_person`, un index ; **aucune colonne de géométrie** (la zone est jugée valide ou non, puis oubliée) | `CatalogPeople.swift`, `Catalog.swift` |
| Section « PERSONNES » (8 lignes + « Toutes les personnes (N) »), deux lignes de limite distinctes, vue exclusive d'une personne, barre, bloc « Personnes » de la photo (provenance, visages sans nom, zones invalides, limitation), actualisation, persistance | `MediaHubCullingApp.swift`, `PeopleSection.swift`, `PersonPanel.swift`, `KeywordFilterBar.swift`, `LibraryWindow.swift`, `PhotoPreview.swift`, `KeywordRefresh.swift` |
| Démonstration : `Scripts/demo-library.sh --people [dossier]` et `--people-refresh [dossier]` (une fois) | `Scripts/demo-library.sh`, `PeopleFixtureExportTests`, `PeopleDemoFixturesTests` |

## 2. Contrôles automatisés exécutés par l'agent (2026-12-02)

- **`swift test` : 606 tests** (`MediaHubCullingTests` 273, `CullingMediaTests` 141, `CullingCoreTests` 192), **5 sautés par construction** (les 3 de la 005 et les 2 de `PeopleFixtureExportTests`, sans variables d'environnement), **0 échec**. La 006 en ajoute **120** ; les 486 existants sont inchangés en nombre (leurs modifications : section 4).
- **`swift build`** : réussi.
- **Copie isolée reconstruite** : `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` → `.build/app-test/MediaHubCulling.app`. **Ni lancée ni installée.**
- **Script de démonstration**, essayé par l'agent dans un dossier **jetable** (`/private/tmp/culling-demo-people-agent-try`, supprimé ensuite) : `--people` crée 37 fichiers (29 photos) ; `--people-refresh` fait les deux changements nommés ; un second `--people-refresh`, un `--people` sur un dossier non vide et un `--people` hors des répertoires temporaires sont **refusés** sans rien changer.
- **Pas de dossier de démonstration laissé** : c'est à vous de le créer (`Scripts/demo-library.sh --people`).

### Ce que prouvent les tests, famille par famille

| Famille | Preuve | Limite |
|---|---|---|
| Lecture par URI, quatre sérialisations RDF, autre préfixe (P23), **préfixe redéfini dans un élément imbriqué**, entité externe, XML mal formé, bornes | `PeopleXMPExtractorTests` (22) | paquets **écrits par nous** : un outil réel peut écrire une cinquième forme |
| JPEG, TIFF, PNG : MWG, Microsoft, `PersonInImage` ; HEIC : Microsoft, `PersonInImage`, limite MWG ; GIF, WebP | `PeopleEmbeddedFormatsTests` (3), sur images « écrites » et « étrangères » | un seul système (macOS 26.7.3) ; cause de la perte du nom MWG en HEIC non établie |
| 29 fixtures P01 à P29 : état, provenance, noms, avertissements, limites de bibliothèque (3 non lues, 4 potentiellement incomplètes), nombres Thomas 8, Camille 7, Sophie 5, Éloïse 2, Camille Durand 1 | `PeopleIndexerTests` (11), `PeopleModelTests` (22) | « 29 fixtures » = les cas auxquels on a pensé |
| Aucune géométrie persistée | `testNoGeometryColumnIsStored` (liste exacte des colonnes) | — |
| Transaction, `stale`, effacement, relecture unique, décisions et collections intouchées (octets) | `PeopleCatalogTests` (18), `PeopleIndexerTests`, `PeopleModelTests` | — |
| Portée exclusive, toutes les sorties, nombre == grille, clavier | `PeopleModelTests`, `PeopleGridTests` (6) | clavier simulé (pas d'événement système) |
| Disposition à la taille minimale, 41 personnes de noms longs | `PeopleLayoutTests` (6), fenêtre **hors écran** | **rien n'est vu** : mesures de hauteurs de défilement, pas un rendu |

## 3. Contrôle par mutation (T035)

Méthode : pour chaque mutation, copie de sauvegarde du fichier, une seule modification, `swift test` sur les suites de personnes et de mots-clés (extracteur, état, catalogue, indexeur, modèle, grille, disposition, formats embarqués, mots-clés), restauration, **vérification par empreinte SHA-256** de chacun des six fichiers modifiables. Le script de mutation est jetable et n'est **pas** dans le dépôt.

| # | Mutation | Verdict | Détectée par (extraits) |
|---|---|---|---|
| M01 | lecture par préfixe codé en dur, non par URI | **détectée** (25 tests) | `PeopleEmbeddedFormatsTests`, `PeopleGridTests`, `PeopleIndexerTests`… (mutation large : elle casse presque toute lecture) |
| M02 | redéfinition de préfixe imbriquée non restaurée | **détectée** (1) | `testAPrefixRedefinedInANestedElementNoLongerMeansMWGThereAndRecoversAfterwards` |
| M03 | entités externes résolues (réglage de l'analyseur à `true`) | **non détectée au premier passage, puis détectée** (1) | voir la note ci-dessous |
| M04 | un mot-clé (`dc:subject`) lu comme une personne | **détectée** (13) | `PeopleIndexerTests.testAKeywordRemainsAKeywordAndIsNotAPerson`, `PeopleEmbeddedFormatsTests` |
| M05 | régions non-visage comptées comme personnes | **détectée** (9) | `testEveryFixtureIsReadAsExpected`, `testTheSectionHasExactlyTheExpectedPeopleAndNothingMore` |
| M06 | régions non interprétées jamais signalées | **détectée** (5) | `testLibraryLimitsCountUnreadAndPotentiallyIncompletePhotos`, `PeopleModelTests` |
| M07 | limite MWG d'un HEIC ignorée (noms jugés fiables) | **détectée** (6) | `testHEICReadsMicrosoftAndPersonInImageButFlagsTheMWGLimitInsteadOfConcluding` |
| M08 | visages sans nom comptés malgré une lecture limitée | **détectée** (1) | `PeopleStateTests.testALimitedReadNeverConcludesUnnamedFaces` |
| M09 | avertissements « potentiellement incomplète » supprimés | **détectée** (5) | `testHEICAndHEIFNeverConclude…`, `testThePanelStatesForEveryFixtureNeverSayNoPerson…` |
| M10 | une photo comptée plusieurs fois pour un même nom | **détectée** (7) | `testLibraryListCountsEachPhotoOncePerNameAndCountEqualsFilter`, `testEveryPersonCountEqualsTheNumberOfPhotosOfItsView` |
| M11 | effacement de l'index sans les personnes | **détectée** (1) | `testClearingTheKeywordIndexClearsThePeopleOfThatLibraryOnly` |
| M12 | personnes écrites même si la lecture est périmée (`stale`) | **détectée** (1) | `testAnOlderReadNeverOverwritesANewerOneForPeopleEither` |
| M13 | personnes non remplacées à la relecture | **détectée** (22) | `KeywordCatalogTests`, `PeopleCatalogTests`, `PeopleIndexerTests`… |
| M14 | vue d'une personne non signalée « partielle » pendant la lecture | **non détectée au premier passage, puis détectée** (1) | voir la note ci-dessous |
| M15 | sortie de la personne oubliée dans `leaveCollection` | **détectée** (1) | `testEveryWayOutOfAPersonGivesBackTheWholeLibrary` |
| M16 | sortie de la personne oubliée dans `clearKeywordFilter` | **détectée** (1) | `testEveryWayOutOfAPersonGivesBackTheWholeLibrary` |

**Deux trous trouvés, deux tests ajoutés, mutation rejouée :**

- **M03** : sur ce système, **Foundation ne charge pas l'entité externe même quand `shouldResolveExternalEntities` vaut `true`** (sonde jetable, supprimée : texte lu vide dans les deux cas). Le test de comportement `testExternalEntitiesAreNeverResolved` **ne distingue donc pas** les deux réglages ; la protection est une ceinture de sécurité. Le réglage a été isolé dans `PeopleXMPExtractor.makeParser(for:)` et `testTheParserIsConfiguredWithoutNamespaceProcessingAndWithoutExternalEntities` le garde. **Ce que cela prouve : le réglage ; pas qu'une entité externe serait refusée sur un autre système.**
- **M14** : aucun test ne vérifiait que la vue d'une personne ouverte **pendant** la lecture est partielle (suffixe « résultat partiel, lecture en cours »). `testAPersonViewOpenedWhileReadingIsPartialUntilTheReadingEnds` a été ajouté.

**Incident de méthode, déclaré** : la première exécution du script de mutation a été interrompue en pleine mutation M01 (le processus lancé en arrière-plan a disparu) ; le fichier de l'extracteur est resté **muté** pendant quelques minutes, sans autre exécution. Il a été **restauré depuis la sauvegarde** et vérifié par empreinte avant tout autre travail. Une deuxième exécution a révélé que mon expression de détection était fausse (elle concluait « non détectée » pour des mutations qui échouaient) : corrigée, puis **toutes** les mutations ont été rejouées, les six fichiers vérifiés identiques à la fin.

## 3 bis. Validation manuelle réalisée par l'utilisateur (2026-12-02)

**Ces essais sont ceux de l'utilisateur, faits avec son propre clavier et sa propre souris sur la copie isolée et le dossier de démonstration synthétique ; l'agent n'a émis aucune touche ni aucun clic.** Ils sont distincts des tests automatisés de la section 2. L'utilisateur a déclaré, le 2026-12-02, que les **cinq contrôles manuels passent** :

1. section « Personnes » et compteurs ;
2. filtrage ;
3. provenance (image, sidecar) et distinction entre mots-clés et personnes ;
4. avertissements de lecture limitée ou impossible ;
5. navigation (retour à la bibliothèque, sélection, aperçu, clavier) et persistance après relance.

Aucun détail supplémentaire (valeurs observées, captures, durées) n'a été communiqué : aucun n'est consigné ici.

L'utilisateur a **validé le libellé « Aucune personne lue »** lorsqu'il est accompagné de l'avertissement « Lecture des noms de personnes potentiellement incomplète ».

**Non essayé à la main** : l'actualisation des personnes (⌘R après `--people-refresh`, geste facultatif de `quickstart.md`). Elle n'est couverte que par les tests automatisés (`PeopleModelTests`).

## 4. Tests existants modifiés, avec leur raison (T008)

| Fichier | Modification | Raison |
|---|---|---|
| `CollectionCatalogTests`, `KeywordCatalogTests`, `ManualCollectionCatalogTests`, `RelaunchTests` | listes de tables : ajout de `src_person` et `src_person_read` | la migration `v6` ajoute **exactement** ces deux tables (invariant D1) |
| `KeywordCatalogTests` (appels de `writeKeywordRead`) | `people: PeopleExtraction()` ajouté aux lectures de test | sans personnes (`nil`) une photo reste « à lire » (comportement voulu, `research.md` 7) ; ces tests attendent « plus rien à lire » |
| `KeywordIndexingTests` (`CancellingReader`) | transmet `readImageWithPeople` et `readSidecarWithPeople` | l'indexeur appelle désormais cette voie ; sans cela le double n'annulerait jamais |
| `KeywordRefreshModelTests` (deux chaînes) | « lecture des mots-clés » → « lecture des mots-clés et des personnes » | changement de texte **voulu** de la progression |
| `Tests/Support/KeywordFixtures.swift` | extraction de `requireDemoFolder` (garde-fous de `vanishForMembership`), quatre aides rendues non privées | réutilisation par `refreshForDemo` ; `VanishFixturesTests` (9) reste vert |

Aucun test existant n'a été assoupli, supprimé ni sauté.

## 5. Éléments normatifs, confirmations, observations (vérification demandée)

Détail dans `research.md`, section 2 bis. En résumé :

- **Normatif (source d'origine lue le 2026-12-02)** : IPTC Extension (URI `http://iptc.org/std/Iptc4xmpExt/2008-02-29/`, `PersonInImage` : Bag de textes) ; préfixes Microsoft `MP`, `MPRI`, `MPReg` (Microsoft Learn).
- **Confirmé par un outil, pas par la source** : URI Microsoft en `http://` (la page Microsoft les écrit en `https://`, **y compris ceux d'Adobe** : artefact, non retenu comme preuve), noms `PersonDisplayName` et `Rectangle` (ExifTool) ; URI et propriétés MWG, `Type` (`Face`, `Pet`, `Focus`, `BarCode`), `stArea` (Exiv2, ExifTool, code de digiKam qui **écrit** ces champs). **La spécification MWG elle-même n'a pas pu être obtenue.**
- **Observé sur nos fixtures** : ce qu'ImageIO rend par format ; la perte du nom MWG en HEIC ; ce que fait `XMLParser`.
- **Règle XML d'imbrication des préfixes** : règle de « Namespaces in XML 1.0 », **connue mais non retéléchargée ce jour** ; le comportement de l'extracteur est, lui, testé.

### Tableau H1 → V

| # | Hypothèse | Issue | Preuve |
|---|---|---|---|
| H1 | ImageIO expose les structures imbriquées | **V pour JPEG, TIFF, PNG ; HEIC : structures vues, nom MWG perdu** | `PeopleImageIOProbeTests`, `PeopleEmbeddedFormatsTests` |
| H2 | URI et noms de champs | **V par niveaux** (section ci-dessus) ; MWG **C** seulement | `research.md` 2 bis |
| H3 | Sérialisations RDF des outils réels | **V pour les quatre formes écrites par nous** ; outils réels **non vus** | `PeopleXMPExtractorTests` |
| H4 | Autre préfixe, même URI | **V** (P23, `PeopleXMPExtractorTests`) | idem |
| H5 | XMP étendu (JPEG) | **non levée**, limite déclarée | — |
| H6 | Les photos réelles contiennent ces données | **non levée** par cette slice | — |
| H7 | IPTC-IIM sans champ « personne » | **non vérifiée**, sans conséquence | — |

## 6. Ce qui n'est pas prouvé, et réserves à garder

- **Fichiers réels de digiKam (et de tout autre outil)** : jamais ouverts. Les fixtures prouvent uniquement les cas testés. Les sérialisations réelles sont inconnues.
- **HEIF** : seule la fixture **adaptée** P28 (un HEIC dont la marque `ftyp` est `mif1`, extension `.heif`) existe ; aucun encodeur HEIF indépendant. **HEIF n'est pas présenté comme vérifié** ; sa limitation MWG est signalée par prudence.
- **HEIC** : le nom MWG est perdu sur ce système ; la cause (lecture d'ImageIO ou écriture) n'est pas établie. Les autres structures et le sidecar sont lus.
- **GIF et WebP** : XMP embarqué non lu ; sidecars lus (P29 le prouve pour GIF ; WebP : même code, pas de fixture WebP avec sidecar).
- **Géométrie** : jamais conservée ; la **validité** repose sur la lecture (`x`, `y`, `w`, `h`, unité) selon le repère rapporté par l'étude (centre MWG, coin Microsoft), **non confirmé sur des fichiers réels**.
- **Libellé « Aucune personne lue »** pour une lecture limitée : validé par l'utilisateur le 2026-12-02, **à condition** qu'il soit accompagné de « Lecture des noms de personnes potentiellement incomplète ».
- **Actualisation (⌘R) essayée à la main** : non. **Détails de rendu** non consignés par l'utilisateur ; VoiceOver, clic droit, **performances** de la relecture unique sur une grande bibliothèque, **tri des accents** (comme la liste des mots-clés : un nom accentué se classe après « z ») : non essayés.
- **Mutations** : 16 mutations, pas toutes les possibles ; M03 n'est gardée que par un test du **réglage**, pas du comportement.

## 7. Clôture

**Close le 2026-12-02.** T039 est faite par l'utilisateur (section 3 bis) ; T040 est faite : statuts, README, `docs/`, commit local dédié, **aucun push**. Limites ouvertes à conserver : actualisation non essayée à la main, fichiers digiKam réels non vérifiés, HEIF par fixture adaptée seulement, HEIC sans nom MWG, XMP étendu et corrompu non détectés, performances de la relecture unique non mesurées, identité des photos toujours fondée sur le chemin. Slice suivante : 007 (`specs/007-year-month-navigation`), documents seulement.
