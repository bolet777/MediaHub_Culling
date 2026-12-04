# Plan d'une tranche d'intégration HEIC : XMP et Exif IFD0 concordants

**Date** : 2026-12-04. **Nature** : document de préparation. Rien n'est écrit dans `Sources`, la constitution, `Config/` ni la file de la 022. Aucune écriture réelle, aucune sonde relancée, aucun commit.

**Statut** : fonction HEIC **non livrée**, chantier **ouvert**. Aucune classe n'est acceptée au sens de [contracts/preservation.md](contracts/preservation.md). T008 à T011 de [tasks.md](tasks.md) restent non cochées. Ce plan décrit la tranche qui suivrait, si Cyril la décide. Il ne la commence pas.

**Mise à jour du 2026-12-04, après le relevé D2.** Sur 50 copies temporaires, 0 fichier est admis par les conditions de la section 5, et aucun n'est proche de l'être. La recommandation est de ne pas implémenter cette tranche telle qu'elle est définie. Voir [verification.md](verification.md), section « Relevé d'admission D2, 50 copies temporaires, lecture seule ». Le reste du plan est conservé tel quel pour le cas où une décision ultérieure rouvrirait le périmètre.

Les preuves citées viennent de [verification.md](verification.md). La preuve réelle tient à **un seul fichier, A** (voir « Portée de la preuve sur A »). Le reste est synthétique.

## 1. Périmètre

### Dans la tranche

Un HEIC dont la structure remplit **toutes** les conditions d'admission de la section 5. La forme de référence est celle de A : grille de tuiles `hvc1`, un `idat`, un `mdat` unique en dernier, un item XMP et un item Exif rattachés à l'image principale par `cdsc`, XMP à `xpacket` avec marge d'espaces, Exif gros-boutiste dont l'IFD0 porte `Rating` et `RatingPercent` en SHORT inline.

Écrits : `xmp:Rating`, et les champs déjà présents **et concordants** `MicrosoftPhoto:Rating`, `acdsee:rating`, Exif IFD0 `Rating` (0x4746) et `RatingPercent` (0x4749). Un champ absent n'est pas créé. L'effacement est une absence, jamais 0 ni −1. Les trois gestes de la 022 : attribution, remplacement, effacement.

### Hors tranche, refusés avec un message

B, C, D, HDR et carte de gain, profondeur au-delà de 8 bits, plusieurs images distinctes ou plusieurs items XMP, HEIF d'encodeur, `xpacket` absent ou sans marge suffisante, Exif absent, Exif non compris, tout champ de note discordant ou sous une forme non comprise. Aucune de ces classes n'est étudiée ici. Le refus tient lieu de traitement.

### Hors tranche, non traités

Écriture sans marge (réécriture de `iloc`), création de l'Exif ou du XMP, sidecar, conversion, réencodage, lecteurs tiers (Photos, digiKam), groupe de photos (la 022 n'écrit pas un groupe). La lecture d'affichage de la note du fichier n'est pas changée (voir 3.4).

## 2. Garanties prouvées et tests encore nécessaires

« Prouvé » veut dire : observé, avec les deux lecteurs quand le lecteur de l'application peut voir le champ, ExifTool 13.36 seul pour l'Exif. Un prototype de test, pas du code livré.

### 2.1 Déjà prouvé

| Garantie | Sur A (1 copie, 1 séquence, 111 contrôles) | Synthétique (615 contrôles) |
|---|---|---|
| Remplacement des cinq champs ensemble, relu champ par champ | oui | oui |
| Effacement = absence des cinq champs, jamais 0 ni −1 | oui | oui |
| Attribution après effacement : `xmp:Rating` seul recréé, état cohérent | oui | oui |
| Longueur du fichier conservée | oui | oui |
| Aucun octet modifié hors items XMP et Exif | oui | oui |
| Tuiles, grille, `idat`, autres items : mêmes SHA-256 | oui | oui |
| Boîtes de premier niveau et de `meta`, rattachements, étendues : identiques | oui | oui |
| Balises ExifTool hors note identiques (181) | oui | non transposé |
| Autres entrées de l'IFD0 identiques | oui | oui |
| Mots-clés et personnes non vides conservés | non (A n'en a pas) | oui |
| Exif gros-boutiste et petit-boutiste | gros seulement | les deux |
| `Rating` seul sans `RatingPercent`, Exif sans champ de note | non (A les a, puis les perd par effacement) | oui |
| Refus : Exif discordant avec le XMP, valeur hors table, champ hors IFD0, type ou nombre non compris, doublon, note XMP sous forme non comprise, marge insuffisante, deux items XMP | non | oui (en mémoire, aucun octet écrit) |
| Contrôle négatif : la voie XMP seul laisse l'Exif contradictoire, et le harnais le voit | oui (A, consigné non conforme) | oui |

### 2.2 Pas prouvé, à tester dans la tranche

| Garantie manquante | Test prévu | Besoin |
|---|---|---|
| **Le lecteur natif de l'Exif lit comme ExifTool** | P03 : comparaison octet par octet des valeurs lues, sur les spécimens synthétiques (BE, LE, rating seul, percent seul, aucun, sous-IFD, type LONG, doublon, tronqué) et sur la forme de A | spécimens existants, ExifTool 13.36 comme outil de test seulement |
| Le lecteur natif refuse ce qu'ExifTool lit mal ou ne lit pas | P03 : corpus de fichiers corrompus par mutation d'un octet, jamais de crash, jamais d'admission silencieuse | aucun nouveau fichier réel |
| **Combien de fichiers réels remplissent l'admission** | P02 : relevé en lecture seule, comptes par code de refus, aucun nom, aucun contenu | **autorisation de Cyril** (voir D2) |
| Au moins un second fichier réel de la forme admise | P10, seulement si P02 en trouve | autorisation de copies temporaires |
| La vérification à l'exécution détecte une écriture fautive | P06 : injection d'un octet faux dans chaque zone (XMP, Exif, tuile, `iloc`, `mdat`), la vérification refuse et la sauvegarde est restaurée | spécimens synthétiques |
| Conflit : fichier modifié pendant la préparation, pendant la relecture, lecture impossible | P07 : les trois tests de la 022 (`testChangementPendantPreparation…`, `…Relecture…`, `testLectureImpossible…`) rejoués sur un HEIC | spécimen synthétique |
| Sauvegarde, journal `pending`, restauration, reprise après interruption | P07 : `testRepriseVerifieeRelitLaNote`, `testRepriseNeVerifiePasSurLeSeulCondensat`, `testRepriseIllisible…`, `testInterruptedRestoreResumes…` rejoués sur un HEIC | spécimen synthétique |
| La reprise sait distinguer un JPEG d'un HEIC | P05, P07 | aucun |
| La restauration remet exactement les octets d'origine d'un HEIC | P07 : SHA-256 identique au témoin | spécimen synthétique |
| Aucun fichier annexe, temporaires `.culling-tmp` nettoyés | P07 : `testCoordinationNeBalayePasLeDossier` et `testEcritureReussieConserveLesTemporairesEtrangers` rejoués | aucun |
| Refus de B, C, D et des HDR par détection, pas par oubli | P04 : un spécimen par code de refus ; les classes réelles ne sont pas copiées | spécimens fabriqués par le prototype, HDR et carte de gain seulement si l'encodeur les produit, sinon noté « non testé » |
| Mots-clés et personnes non vides dans un fichier réel | P10 si un second fichier en porte | copie autorisée |
| Pixels décodés | non testé, voir 3.2 (les octets compressés identiques tiennent lieu de preuve) | aucun |
| Application : la file, le bouton, le message, la note locale séparée de l'écriture | P09 : tests du modèle (`FileWriteModelTests`) étendus aux extensions `heic` et `heif` | aucun fichier réel |

### 2.3 Impossible aujourd'hui, à accepter ou non (voir D3)

- Un second lecteur **indépendant** de l'Exif **dans l'application**. ImageIO ne donne pas `Rating` d'IFD0. Au runtime, le seul lecteur Exif est l'analyseur natif, qui sert aussi à écrire.
- Les lecteurs tiers. Les 24 octets de zéros laissés après la table Exif par un effacement sont acceptés par ExifTool et Pillow seulement.
- Le contenu opaque d'un MakerNote.

## 3. Relecture native des notes Exif

### 3.1 Choix

ExifTool reste un **outil de test**. L'application ne l'appelle pas, ne le suppose pas installé, et la suite de tests normale ne le requiert pas (les essais qui l'utilisent restent opt-in, comme aujourd'hui). Pillow reste un second analyseur de test, optionnel, ignoré s'il est absent.

La lecture native est une relecture **d'octets du conteneur**, pas d'ImageIO : ImageIO ne voit que `xmp:Rating`, `MicrosoftPhoto:Rating` et `acdsee:rating`.

### 3.2 Forme

Un module dans `Sources/CullingMedia`, issu du prototype de `Tests/CullingMediaTests/HEICWriteProbeTests.swift` (`ContainerInventory`, `XPacketEdit`, `ExifRatingEdit`, `NoteSync`), sans changer leur logique :

- `HEICContainer` : analyse en lecture seule de `ftyp`, `meta` (`hdlr`, `pitm`, `iinf`, `iref`, `iprp`, `iloc`, `idat`) et des items. Il renvoie des plages d'octets et un motif de refus structuré. Jamais d'exception non typée, jamais de lecture hors de la donnée.
- `HEICNoteReading` : les cinq champs lus séparément (`xmp`, `microsoft`, `acdsee`, `exifRating`, `exifRatingPercent`) et un résultat combiné de type `ExternalRatingToken` : `.absent` si les cinq sont absents, `.stars(n)` si les présents concordent, `.contradictory` s'ils diffèrent, `.invalid` pour une valeur hors table, `.unsupported` pour une forme non comprise, `.unreadable` si la structure ne s'analyse pas.
- Les valeurs Exif suivent la table déjà utilisée : `Rating` de 1 à 5, `RatingPercent` 1, 25, 50, 75, 99.

### 3.3 Où elle sert

1. **Admission** (avant toute sauvegarde) : l'état de départ doit être cohérent.
2. **Vérification** (après remplacement, dans `constater`) : les cinq champs relus correspondent à la valeur demandée, ou sont absents si l'effacement était demandé.
3. **Reprise** (`verifierReprise`) : relecture du fichier trouvé après interruption.

### 3.4 Ce qui ne change pas

La lecture d'affichage (`MetadataReader.readImage`, « Reprendre la note du fichier », import) reste celle d'ImageIO, donc XMP seul. Un HEIC dont l'Exif contredirait le XMP s'affiche comme avant, mais l'écriture est refusée (R14). L'incohérence est donc signalée au geste d'écriture, pas à l'affichage. Cette asymétrie est connue et assumée dans cette tranche.

### 3.5 Test contre ExifTool

P03, opt-in `CULLING_HEIC_NATIVE_READ=1`, ExifTool 13.36 :

1. Pour chaque spécimen, lecture native des cinq champs, puis ExifTool `-j -G3:1 -a -ee -n`. Égalité champ par champ. Un écart fait échouer le test. Pas de tolérance.
2. Même comparaison après chaque opération de la séquence (remplacement, effacement, attribution).
3. Corpus de mutations : chaque octet de l'item Exif et de l'en-tête de l'item XMP modifié tour à tour sur un spécimen. Le lecteur natif ne plante pas. Quand il renvoie une valeur, ExifTool renvoie la même, sinon le lecteur natif doit avoir refusé.
4. Forme de A : lecture sur un spécimen synthétique reconstruit à la forme de A (15 entrées d'IFD0, 3 038 octets d'Exif, gros-boutiste), sans copier A.

## 4. Réutilisation des protections de la 022

### 4.1 Constat sur le code

Les protections de la 022 travaillent sur des **octets et des empreintes**, pas sur le JPEG. Seules cinq pièces sont propres au JPEG : le contrôle de format (`formatDe`, `.formatRefused` dans `RatingFileWrite.ecrire`), `preparer`, `constater` (entropie, comptage d'images, `horsNote`), `noteDesOctets` (qui écrit un fichier temporaire en `.jpg` pour ImageIO) et le filtre d'extension de l'application (`jpg`, `jpeg` dans `MediaHubCullingApp`).

### 4.2 Table

| Protection | Aujourd'hui | Dans la tranche |
|---|---|---|
| Empreinte du fichier (`EmpreinteFichier`) et identité de la cible (taille, mtime, numéro de fichier) | générique | **réutilisée telle quelle** |
| Sauvegarde hors du dossier de photos (`FileWriteBackup`) | générique | **telle quelle** |
| Journal `pending` avant remplacement, `FileWriteResume.decide`, `reprendre` à la découverte | générique | **telle quelle** |
| Fichier temporaire `.<UUID>.culling-tmp` et `replaceItemAt` | générique | **telle quelle** |
| Relectures d'octets après remplacement, restauration automatique seulement si les octets relus sont les attendus | générique | **telle quelle** |
| `restaurerUnePhoto`, `FileActivitySerializer`, `RestaurationInjection` | générique | **telles quelles** |
| Autorisation d'écriture par dossier (`LibraryAccess.openWrite`), revalidation de la cible dans `DirectFileWriteExecution` | générique | **telles quelles** |
| Raisons d'échec stockées (`formatRefused`, `externalChange`, `preservation`, `unreadable`, `interrupted`, `access`) | contrainte `CHECK` dans le catalogue | **réutilisées, aucune nouvelle valeur** (voir D4) |
| `preparer`, `constater`, `verifierReprise`, `noteDesOctets`, contrôle de format | JPEG seulement | **à généraliser** par un rédacteur par format |
| Filtre d'extension et textes de l'interface | JPEG seulement | **à étendre** à `heic` et `heif`, en dernier |

### 4.3 Généralisation

Un petit protocole interne, par exemple `NoteFormatWriter`, avec quatre opérations : `admettre(octets) -> refus?`, `preparer(octets, valeur) -> octets`, `constater(avant, après, attendu) -> ConstatPreservation`, `lireNote(octets) -> ExternalRatingToken`. `RatingFileWrite.ecrire`, `verifierReprise` et `FileWriteCoordination` choisissent le rédacteur **d'après les octets** (marque `ffd8` ou boîte `ftyp`), pas d'après l'extension, et refusent un fichier dont l'extension et les octets divergent. Le rédacteur JPEG est le code actuel, déplacé sans changement de comportement. Les tests de la 022 doivent passer sans modification avant que le rédacteur HEIC soit branché (P01).

### 4.4 `constater` pour un HEIC

Le contrat `ConstatPreservation` ne change pas. Valeurs :

- `note` : `lireNote(après)` égale la valeur demandée **et** le lecteur ImageIO de l'application lit le même `xmp:Rating` (deux lectures pour le XMP).
- `contenuCompresse` : SHA-256 de chaque item hors XMP et Exif identiques (tuiles, grille, `idat`).
- `imagesAuxiliaires` : liste des items, types, rattachements (`iref`, `pitm`) et étendues identiques. Le nombre d'images reste celui de l'admission.
- `metadonneesEtrangeres` : sémantique du XMP hors champs de note identique, autres entrées de l'IFD0 identiques, boîtes de `meta` hors items identiques.
- `pixels` : **budget d'octets**, pas de décodage. Longueur identique, et chaque octet qui diffère se trouve dans une zone autorisée (voir 4.5). Le décodage n'est pas fait : il coûte cher sur un HEIC, et l'identité des octets compressés prouve plus. Une image qui ne se décode pas déjà avant n'est pas un motif de refus ici.

Si une de ces valeurs est `nonVerifie`, l'écriture est refusée, comme pour le JPEG aujourd'hui.

### 4.5 Budget d'octets, contre le défaut d'un lecteur unique

Le rédacteur HEIC calcule, avant d'écrire, les **zones autorisées** : la plage de l'item XMP (de `<x:xmpmeta` jusqu'à la fin de la marge), les octets de valeur de `Rating` et `RatingPercent` dans l'item Exif, ou la table d'IFD0 compactée et la zone remise à zéro en cas d'effacement. `constater` compare avant et après **octet par octet** et refuse tout écart hors de ces zones. Cette vérification ne dépend pas de l'analyseur : si l'analyseur se trompe sur le sens d'un octet, il ne peut pas faire modifier un octet hors zone. Elle ne dit pas que l'octet modifié dans la zone est le bon : c'est le rôle de `lireNote` et des tests P03.

### 4.6 Conflits

Inchangés. Un fichier modifié entre l'empreinte et le remplacement garde ses nouveaux octets et la note locale (`externalChange`). Une relecture impossible ne restaure rien (`unreadable`). Une vérification fautive restaure la sauvegarde seulement si le fichier relu est celui qui vient d'être écrit (`preservation`). Un fichier devenu non admissible entre le geste et l'exécution est refusé à l'étape d'admission, avant la sauvegarde.

## 5. Conditions d'admission

L'admission est un **contrôle en lecture seule, avant toute sauvegarde et tout journal**, sur les octets entiers du fichier déjà lus pour l'empreinte. Une seule condition fausse refuse le fichier, **sans aucun octet écrit**. Elle est une fonction pure des octets : mêmes octets, même résultat.

Ces conditions sont **structurelles**. Elles décrivent la forme de A et celle des spécimens, pas une liste de fichiers. Un fichier qui les remplit n'est pas pour autant « prouvé » : la vérification de la section 4 s'applique à chaque écriture, avec restauration.

| N° | Condition | Refus | Origine de la condition |
|---|---|---|---|
| C0 | Extension `heic` ou `heif` **et** première boîte `ftyp` | R03 | contrôle de cohérence ajouté |
| C1 | Taille au plus 64 Mio | R01 | à confirmer sur le relevé P02 (D5) |
| C2 | `ftyp` : marque majeure `heic`, marques compatibles dans `{heic, mif1}` | R04 | A ; exclut `tmap`, `MiHB`, `MiPr`, `miaf`, HEIF d'encodeur |
| C3 | Boîtes de premier niveau : exactement `ftyp`, `meta`, `mdat`, `mdat` en dernier et unique, aucune boîte tronquée ou qui déborde | R03 | A (11 boîtes avec celles de `meta`) |
| C4 | `meta` : au plus une fois chacune de `hdlr`, `dinf`, `pitm`, `iinf`, `iref`, `iprp`, `iloc`, `idat`, aucune autre (pas de `grpl`) | R03 | A |
| C5 | `iloc` version 0, 1 ou 2, items XMP et Exif en méthode 0, une étendue, entièrement dans le fichier, sans chevauchement avec une autre étendue | R03 | A, prototype |
| C6 | Types d'items : seulement `hvc1`, `grid`, `Exif`, `mime` de type `application/rdf+xml`. Un seul `pitm`. Un seul item `grid` ou un seul `hvc1` primaire | R05 | A ; exclut auxiliaires, carte de profondeur, carte de gain, `tmap`, deux images distinctes |
| C7 | `iref` : seulement `cdsc`, `dimg`, éventuellement `thmb`. Aucun `auxl` | R05 | A ; `thmb` : 47 fichiers sur 49 en portent dans le relevé D2, A n'en a pas (45 items = 42 tuiles, grille, Exif, XMP). À trancher si la tranche est rouverte |
| C8 | Exactement un item XMP et un item Exif, tous deux liés par `cdsc` à l'image principale | R07 ou R11 | A |
| C9 | Profondeur 8 bits luma et chroma dans tous les `hvcC` | R06 | A (relevé D2 : 8 bits pour 49 fichiers sur 49, aucun refus observé) |
| C10 | Propriétés `iprp/ipco` dans la liste blanche L (liste à fixer au relevé P02, d'après A et les spécimens). Toute autre propriété refuse | R05 | liste blanche proposée par le relevé D2 : `ispe`, `pixi`, `hvcC`, `colr`, `irot`. Le relevé a vu en plus `auxC` (37 fichiers) et `clli` (14), qui refusent. Non confirmée sur A, qui n'a pas été relue |
| C11 | XMP : le paquet commence par `<x:xmpmeta`, se termine par `<?xpacket end=…?>` (apostrophes ou guillemets), au plus un saut de ligne avant, au plus un NUL après, aucun autre octet que des espaces entre `</x:xmpmeta>` et la fin du paquet | R08 | A, B, spécimens |
| C12 | XMP : XML bien formé, un `x:xmpmeta`, un `rdf:RDF`, pas de DOCTYPE, de commentaire, de CDATA ni d'instruction de traitement dans la zone de note, les préfixes de note reconnus par **URI d'espace de noms**, pas par préfixe | R08 | prototype |
| C13 | XMP : chaque champ de note au plus une fois, forme élément, texte entier, `xmp:Rating` de 1 à 5, `MicrosoftPhoto:Rating` et `acdsee:rating` dans la même table que dans la 022, aucun `RatingPercent` dans le XMP, aucune forme attribut | R10 | prototype, 022 |
| C14 | XMP : pour une **pose** (attribution), marge d'espaces suffisante pour ajouter `xmp:Rating` sans changer la longueur. Pour un remplacement ou un effacement, la longueur de l'item est conservée par l'ajout ou le retrait d'espaces de la marge | R09 | prototype, A |
| C15 | Exif : item de type `Exif`, décalage d'en-tête cohérent, `Exif\0\0`, TIFF `II` ou `MM`, marque 42, chaîne d'IFD d'au plus 8 entrées sans boucle, tables entièrement dans l'item | R12 | A (BE), spécimens (BE et LE) |
| C16 | Exif : `Rating` et `RatingPercent` seulement dans l'IFD0, type SHORT, nombre 1, au plus une fois chacun, valeurs de la table. Aucun champ de note dans un sous-IFD ou un IFD suivant | R13 | A, spécimens |
| C17 | Exif : en cas d'effacement, l'IFD0 garde au moins une entrée | R12 | prototype |
| C18 | **Concordance de départ** : les champs présents (`xmp`, Microsoft, ACDSee, `Rating`, `RatingPercent` Exif) donnent tous la même note. Un Exif porteur d'une note avec un XMP sans note est discordant | R14 | A, spécimens |
| C19 | La valeur demandée est 1 à 5, ou l'absence | (erreur de programme) | 022 |
| C20 | Après calcul **en mémoire**, tous les contrôles de `constater` passent sur les octets calculés, avant toute écriture sur disque | R15 | prototype (tout ou rien) |

### Messages de refus

Texte français court, sans jargon de format dans la phrase principale. Le préfixe commun « Ce HEIC n'est pas modifié. » précède le motif. La note enregistrée dans Culling reste. Le motif est calculé par l'admission et **n'est pas inventé après coup**.

| Code | Message | Condition(s) | Raison stockée |
|---|---|---|---|
| R01 | « Fichier trop volumineux pour une écriture vérifiée. » | C1 | `formatRefused` |
| R03 | « Structure du conteneur non comprise. » | C0, C3, C4, C5 | `formatRefused` |
| R04 | « Type de HEIC non pris en charge (HDR, carte de gain ou autre variante). » | C2 | `formatRefused` |
| R05 | « Ce HEIC contient des images ou des éléments qui ne sont pas pris en charge. » | C6, C7, C10 | `formatRefused` |
| R06 | « Couleur au-delà de 8 bits non prise en charge. » | C9 | `formatRefused` |
| R07 | « Le fichier n'a pas un XMP unique. » | C8 | `formatRefused` |
| R08 | « Le XMP a une forme non comprise. » | C11, C12 | `formatRefused` |
| R09 | « Pas assez de place dans le XMP pour écrire cette note. » | C14 | `formatRefused` |
| R10 | « Une note du fichier est écrite sous une forme non comprise. » | C13 | `formatRefused` |
| R11 | « Le fichier n'a pas d'Exif. Forme non vérifiée. » | C8 | `formatRefused` |
| R12 | « L'Exif a une forme non comprise. » | C15, C17 | `formatRefused` |
| R13 | « Une note Exif est placée où l'écriture ne la suit pas. » | C16 | `formatRefused` |
| R14 | « Les notes du fichier se contredisent. Rien n'a été écrit. » | C18 | `formatRefused` |
| R15 | « La vérification prévue a échoué avant l'écriture. Rien n'a été écrit. » | C20 | `preservation` |
| R16 | « Le fichier a changé. La sauvegarde est conservée. » | conflit (022) | `externalChange` |
| R17 | « La vérification a échoué. Le fichier d'avant est remis. » | `constater` après remplacement, restauration faite | `preservation` |
| R18 | « Lecture impossible. » | octets illisibles | `unreadable` |

R16 à R18 sont les messages de la 022 (`FileWriteCopy.failed`), non changés. R01 à R14 remplacent le « Format refusé. » seul quand le fichier est un HEIC. Un refus d'admission n'est pas un « Conflit ou échec » : la légende doit le dire (« Ce HEIC n'est pas modifié. » plutôt que « Conflit ou échec. »).

Les codes R01 à R15 sont un `enum` testable ; chacun a au moins un spécimen dans P04, et chaque message a un test de texte exact.

## 6. Constitution, droits, interface

- **Constitution** : l'exception 2.3.0 de l'article III refuse HEIC et bloque tout JPEG portant un `Rating` EXIF. Aucune écriture HEIC n'est permise sans un amendement. Proposition de texte en D1. **Non appliquée.**
- **Droits** : aucun changement. Même autorisation d'écriture par dossier.
- **Interface** : le filtre d'extension (`jpg`, `jpeg`) dans `MediaHubCullingApp` et les textes `FileWriteCopy.writeHelp`, `DecisionRatingCopy.help`, `refusedFormat` sont étendus **en dernier** (P09), après que tous les tests de P01 à P08 passent. Tant que ce filtre n'est pas changé, la fonction n'existe pas pour l'utilisateur, même si le code du rédacteur est en place. C'est l'interrupteur de la tranche.
- **Un HEIC refusé à l'admission** : le geste d'écriture lit le fichier dans la file, calcule le refus, et le garde comme `failed(formatRefused)` avec le code R. Aucune lecture n'est ajoutée à la sélection d'une photo : la légende continue de ne relire aucun fichier.

## 7. Tâches de la tranche

Numérotées P01 à P11 pour ne pas se confondre avec T001 à T011. **Aucune n'est commencée.** Chaque étape s'arrête si un test échoue.

| Tâche | Contenu | Arrêt |
|---|---|---|
| P01 | Extraire le rédacteur JPEG derrière `NoteFormatWriter`, comportement identique. Tests 022 inchangés. | si un test 022 change |
| P02 | **Fait le 2026-12-04 sur 50 copies, résultat : 0 admis.** Relevé d'admission en lecture seule : compte par code de refus, aucune écriture, aucun nom. Il fixe la liste blanche L (C10) et vérifie C7, C9, C1. | recommandation : arrêt |
| P03 | Lecteur natif et tests contre ExifTool (3.5) | si un écart |
| P04 | Admission : un spécimen par code de refus | |
| P05 | Détection du format par les octets, refus extension/octets | |
| P06 | Rédacteur HEIC : calcul en mémoire, budget d'octets, injections | |
| P07 | Protections de la 022 rejouées sur un HEIC synthétique : conflit, interruption, reprise, restauration, absence de fichier annexe | |
| P08 | Messages R01 à R18 et légende | |
| P09 | Interface : extension, textes, modèle. Interrupteur. | |
| P10 | Seulement si P02 trouve un second fichier admis et si Cyril l'autorise : une copie temporaire, mêmes contrôles que sur A | |
| P11 | Compte rendu dans `verification.md`, alignement de la constitution (si D1), `docs/README.md`, `Tests/README.md`. **Arrêt.** | |

L'intégration reste une décision à part : ce plan ne la déclenche pas.

## 8. Décisions

**D1. Amendement de la constitution. Non appliqué ; texte joint au bilan D2 de `verification.md`.** Sans lui, aucune écriture HEIC. Texte proposé, version 2.4.0, à ajouter à l'exception de l'article III, **non appliqué** : « Pour un HEIC dont la structure est prise en charge, ce qui suit remplace, pour ce seul format, la phrase sur les champs EXIF. L'application peut modifier la note dans l'item XMP, et les champs `Rating` et `RatingPercent` de l'IFD0 de l'item Exif lorsqu'ils sont déjà présents et concordants. Un champ absent n'est pas créé. Un fichier dont les notes se contredisent, dont la structure n'est pas comprise, ou qui n'a pas de place dans le XMP, est refusé avant toute écriture. Pour un JPEG, la règle actuelle reste. » Il faut que Cyril l'accepte, le modifie ou le refuse.

**D2. Relevé d'admission sur des fichiers réels. Fait.** 50 copies temporaires, lecture seule, dossiers désignés. Résultat : 0 fichier admis, aucun proche de l'être, aucune note présente. Voir la section « Relevé d'admission D2, 50 copies temporaires, lecture seule » de `verification.md`. Les comptes décrivent l'échantillon seulement. Reste à décider : ne pas implémenter, quantifier sur toute la population (autorisation de lire plus de 50 fichiers), ou rouvrir le périmètre sur la famille dominante.

**D3. Lecteur Exif unique à l'exécution. Retenu en principe par Cyril (2026-12-04).** Lecteur natif, avec vérification des valeurs attendues, contrôle des octets hors zones modifiées, tests contre ExifTool et injections d'erreurs. Ces contrôles ne font pas une indépendance parfaite : le lecteur et le rédacteur partagent l'analyseur, et le relevé D2 n'a pas éprouvé le lecteur natif sur des Exif réels (un seul item Exif analysé sur 50 fichiers). Le principe ne devient une décision ferme que si la tranche est implémentée.

**Décisions avec défaut proposé, non bloquantes** (changer le défaut ne change pas l'ordre du travail) :

- **D4. Raison stockée du refus.** Défaut : les six raisons actuelles, `formatRefused` pour tout refus d'admission. Le code R fin n'est alors pas persisté : après un redémarrage, la légende dit « Ce HEIC n'est pas modifié. Structure non prise en charge. » ; le motif précis est montré à la session du geste. Alternative : colonne nullable `refusal_code` ajoutée au catalogue, migration additive.
- **D5. Taille maximale.** Défaut 64 Mio, à vérifier sur le relevé P02. Une lecture entière en mémoire est déjà le comportement JPEG.
- **D6. Fichier sans Exif.** Défaut : refusé (R11). Il n'a pas été vu sur un HEIC réel. À rouvrir si le relevé P02 en trouve beaucoup.
- **D7. Notes absentes.** L'attribution ne crée que `xmp:Rating`. Un fichier A écrasé puis renoté ne retrouve pas ses cinq champs. C'est la règle de la 022 (un champ absent n'est pas créé) et c'est cohérent, mais ce n'est pas un retour à l'état d'origine.
- **D8. Affichage.** La lecture d'affichage reste XMP seul (3.4).

## 9. Ce que ce plan ne dit pas

Il ne dit pas que l'écriture HEIC est sûre. Il ne généralise pas A. Il ne couvre aucun fichier de B, C ni D. Il n'a lancé aucune sonde, aucun test, aucune écriture. Les preuves viennent de [verification.md](verification.md), sections « Reprise sur spécimens portant déjà une note », « Synchronisation des notes Exif et XMP, spécimens synthétiques », « Synchronisation Exif et XMP sur une copie temporaire de A » et « Portée de la preuve sur A ».
