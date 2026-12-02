# Research : Retrouver une photo renommée ou déplacée

**Date** : 2026-12-02 | **Statut** : étude ciblée ; **les livraisons 1 et 2 sont écrites et validées par l'utilisateur (2026-12-02)** (voir `verification.md` ; ce document garde les raisons des choix, certaines hypothèses d'origine ont été **corrigées** : mentions « [corrigé] ») ; décisions de conception prises par relecture du code et par un essai de système sur fichiers jetables (section 3). Chaque décision peut être renversée à la revue. Les défauts à relire sont en section 12 ; **aucun n'est bloquant** pour commencer la livraison 1.

Objectif de la slice : conserver les décisions et les appartenances aux collections lorsqu'une photo est renommée ou déplacée, **sans jamais les attribuer à une autre image** après un remplacement ou une copie ambiguë.

> Portée de l'étude : le code actuel de découverte et de catalogue, les identifiants, les décisions orphelines, les membres introuvables, les conclusions de `docs/02-architecture.md` (section 6, « Identité »), `docs/01-etude-existant.md` et les limites déclarées des slices 002 et 005. **Aucune bibliothèque réelle, aucune image réelle, aucun sidecar réel, aucune application n'ont été touchés** ; le seul essai (section 3) a créé et supprimé des fichiers dans un dossier temporaire.

## 1. Ce que fait le code aujourd'hui (faits relevés)

| Fait | Où | Conséquence |
|---|---|---|
| Une photo est une ligne de `src_asset`, `id INTEGER PRIMARY KEY AUTOINCREMENT`, unique par `(root_id, rel_path)`. Un identifiant supprimé n'est **jamais** réattribué. | `Catalog.swift`, migration `v1` | l'identifiant ne désigne aucun fichier : il désigne **une ligne née à un chemin** |
| `upsertPhotos` : au **même chemin**, la ligne est mise à jour (taille, date, état) et **garde son identifiant**, quelle que soit la nouvelle image. | `Catalog.swift:221-250` | **trou existant** : une autre image au même chemin hérite des décisions et des appartenances (limite déclarée en 002 et 005, tests `testFileModifiedInPlaceKeepsItsDecision`, `testReplacedInPlaceKeepsTheDecision…`) |
| `removePhotos` **supprime** les lignes dont le chemin n'est pas dans `seen`. Appelée **seulement** si la découverte est complète (`!hadErrors`, non annulée) d'une bibliothèque `online`. | `Catalog.swift:258-275`, `Discovery.swift:150-160` | un renommage ou un déplacement = une suppression **et** une nouvelle ligne (nouvel identifiant) |
| `cull_decision.asset_id` et `cull_member.asset_id` sont **sans clé étrangère** ; chacun garde une **copie de contexte** (`lib_id`, `rel_path`) qui « ne rattache jamais rien ». | `Catalog.swift` (v2), `CatalogMembers.swift` (v5) | la décision et l'appartenance **survivent** à la suppression de la ligne, **inertes** |
| Une décision orpheline n'est **ni lue, ni comptée, ni montrée** : `decision(forPhoto:)` et `decisions(inLibrary:)` joignent `src_asset`. | `Catalog.swift:304-318, 363-` | l'utilisateur ne voit pas ce qu'il a perdu |
| Un membre orphelin est **montré** (« n photos introuvables », avec l'ancien chemin) et **oubliable** : `forgetMissingMembers` supprime `cull_member` des photos absentes de `src_asset`. | `CatalogMembers.swift:117-132, 230-240` ; `ManualCollectionSection.swift` | la seule issue proposée aujourd'hui est **d'oublier** |
| Les tests **fixent** ce comportement : renommer ou déplacer = nouvelle photo, ancienne décision inerte ; supprimer puis recréer au même chemin = nouvelle photo. | `DecisionDiscoveryTests.swift:66-160` | ces tests devront évoluer **délibérément** (section 10) |
| Hors `.completed` : dossier absent ou illisible → `markUnavailable`, photos `unavailable`, **rien supprimé** ; annulation → `.cancelled`, **rien supprimé** ; erreur de lecture d'un sous-dossier (`hadErrors`) → **rien supprimé**. | `Discovery.swift:67-90, 150-160` | bonne base ; les gardes existent déjà pour trois des cas |
| Aucune garde contre un dossier **présent mais vide** (point de montage resté après un démontage, dossier remplacé) : une découverte « complète » qui ne voit rien supprime **toutes** les lignes. `volume_uuid` est **stocké** mais **jamais comparé**. | `Discovery.swift`, `FolderAccess.swift:64-70` | **risque réel** à fermer (section 8) |
| Aucune **empreinte**, aucun **identifiant de fichier**, aucune date à la nanoseconde n'est lu ou stocké. `src_asset.mtime` est un `REAL` en secondes. `src_meta` garde `image_size` et `image_mtime` (pour décider de **relire** les mots-clés), pas d'empreinte. | `Catalog.swift`, `CatalogKeywords.swift` | tout est à créer ; l'étude (`docs/02`, `src_fingerprint`, `content_hash`) est **théorique** |
| La découverte ouvre déjà chaque fichier (`ImageDecoder.isReadable`, dimensions) et lit `size`/`mtime` par fichier. | `Discovery.swift:136-141` | un `stat` de plus est négligeable ; un **hachage** de plus ne l'est pas |
| Un cache de vignettes disque existe, clé `bibliothèque|chemin|taille|date|px`. | `ThumbnailLoader.swift:18-24` | l'ancienne vignette d'un fichier parti **peut** encore y être (aide facultative à la confirmation, jamais une preuve) |
| Les collections sont **par bibliothèque** (`cull_collection.library_id`, nom unique par bibliothèque) ; un membre n'est montré que si sa photo est dans la **même** bibliothèque que la collection (`a.root_id = c.library_id`). | `CatalogCollections.swift`, `CatalogMembers.swift:136-140` | une photo qui change de bibliothèque **ne peut pas** emmener ses appartenances : le déplacement **entre** bibliothèques est une autre question (section 5, cas 2) |
| Aucune lecture de l'index MediaHub (`.mediahub/registry/index.json`) n'existe dans le code. | `rg` sur `Sources/` | l'index facultatif est une intégration **à construire**, pas un signal disponible |

**Ce que ces faits disent de la distinction « photo / fichier / image »** (`docs/02`, section 6) : elle fixe un **vocabulaire**, pas une solution. Trois lacunes, relevées en lisant le code contre le tableau d'observations de l'étude :

1. **Un hachage ne peut pas être calculé après la disparition du fichier.** « Hachage paresseux » (étude) et « rapprochement par hachage » sont incompatibles tels quels : pour reconnaître un fichier parti, il faut que sa signature ait été **enregistrée avant** son départ. Toute stratégie doit donc dire **quand** la signature est prise, **pour quelles photos**, et ce que vaut son absence.
2. **L'identifiant de photo n'est pas durable parce qu'on le nomme ainsi.** `src_asset.id` meurt avec sa ligne (`removePhotos`). Durable, il le devient **seulement si** la ligne n'est pas supprimée, ou est reconstituée avec le même identifiant, à la suite d'un rapprochement décidé.
3. **Le tableau de l'étude traite le « même chemin, autre image » par des « indices faibles tous différents »**, qui supposent des métadonnées (date de prise de vue avec fractions, appareil, dimensions) que le catalogue **ne stocke pas** aujourd'hui (`src_meta` n'a ni dimensions, ni date de prise de vue). Ce cas ne se règle donc pas dans la première livraison (section 5, cas 4).

## 2. Les signaux réellement disponibles

Chaque signal est jugé sur : **ce qu'il garantit**, **ses limites**, **son coût**, **ses conditions d'emploi**. **Aucun signal n'est une preuve seul, sauf là où c'est écrit.**

### 2.1 Chemin (relatif à la bibliothèque)

- **Garantit** : rien sur le contenu. C'est un **localisateur**. Le code l'utilise pourtant comme identité (même chemin = même photo), ce qui est le trou de la section 1.
- **Limites** : deux images différentes peuvent se suivre au même chemin ; la même image change de chemin dès qu'on la renomme ou la range.
- **Coût** : nul.
- **Emploi** : jamais comme preuve. Peut servir à **générer un candidat** (retour au même chemin après une absence **observée**) proposé à confirmation (section 6, règle R5).

### 2.2 Nom de fichier

- **Garantit** : rien. Les appareils produisent `IMG_0001.JPG` sans fin, des outils renomment en série, deux dossiers contiennent le même nom.
- **Emploi** : **jamais** comme preuve ni comme critère de candidat. Peut apparaître dans le **texte** d'une proposition (« même nom ») uniquement quand un autre signal l'a déjà produite.

### 2.3 Identifiant de fichier du volume (numéro d'inode + identité du volume)

- **Garantit** (sur APFS, constat de la section 3 ; HFS+ non essayé) : il **désigne l'objet fichier**, pas son chemin. Il **survit** à un renommage et à un déplacement **dans le même volume**. Une **copie** en reçoit un autre. Un lien dur partage le même.
- **Limites** (constatées ou connues) : une **réécriture atomique** (écrire un temporaire puis renommer par-dessus, ce que font beaucoup d'éditeurs) donne un **nouvel** identifiant au même chemin : **un identifiant différent ne prouve donc pas une autre image**. La réutilisation d'un numéro après suppression n'est pas exclue en général (on ne l'a pas observée ici) : **un identifiant égal ne prouve rien sans la taille et la date**. Sur exFAT, FAT, NTFS, SMB, NFS et la plupart des volumes de sauvegarde, le numéro est synthétique ou instable : **à ne pas utiliser**. `fileResourceIdentifier` de Foundation est opaque et **non persistant entre deux démarrages** (documentation d'Apple) : on stocke `st_ino` et l'identité du volume, pas cet objet. Une restauration de sauvegarde ou un clone de disque recrée tous les numéros.
- **Coût** : un `stat` par fichier, que la découverte fait déjà pour la taille et la date : **~1 µs** (10 000 `stat` : 10 ms, section 3). Aucune lecture du contenu.
- **Conditions d'emploi** : système de fichiers dans une **liste fermée** (**APFS seul en L1** [corrigé] ; HFS+ et autres : signal **absent**, jamais deviné, tant qu'ils n'ont pas été vérifiés sur fichiers temporaires), fichier sur le **même volume** que la racine (même `st_dev` que la racine : un sous-montage est exclu), **un seul lien** (`st_nlink == 1`), identité du volume **connue et inchangée** depuis l'observation précédente. **Toujours associé à la taille ET à la date exacte** (règle R1).

### 2.4 Taille

- **Garantit** : si elle diffère, ce n'est pas le même **octet pour octet**. Si elle est égale, rien.
- **Limites** : une modification de métadonnées (digiKam écrit le XMP dans l'image) **change** la taille d'un fichier qui est pourtant la même photo.
- **Coût** : nul (déjà lue). **Emploi** : filtre de candidats, corroboration. Jamais seule.

### 2.5 Dates (date de modification ; date de création)

- **Garantit** : la date de modification **est préservée** par un renommage ou un déplacement. Elle est préservée aussi par `cp -p`, `rsync -t`, `ditto`, et par `FileManager.copyItem` (constat section 3) : **elle ne distingue pas une copie de l'original**.
- **Limites** : modifiée par toute édition, y compris de métadonnées ; granularité **inégale** (nanoseconde APFS ; 10 ms exFAT ; **2 s** dans une archive zip) : à comparer **à la résolution commune**, jamais arrondie vers le haut. La date de création n'est pas conservée par les outils de copie courants : non retenue.
- **Coût** : nul (déjà lue, mais en `REAL` secondes : la **nanoseconde** est à stocker en entier). **Emploi** : avec la taille, corroboration forte, **jamais** preuve seule (deux fichiers extraits d'une même archive partagent date et parfois taille).

### 2.6 Empreinte du fichier (SHA-256 de tous les octets)

- **Garantit** : deux fichiers de même empreinte (et de même taille) ont les **mêmes octets**, métadonnées comprises. C'est la preuve de contenu la plus solide **pour un fichier inchangé**.
- **Limites** : **change** à la moindre modification, y compris une note ou un mot-clé écrits par digiKam (donc **l'absence de correspondance ne prouve rien**) ; **identique** pour deux copies (elle ne dit pas laquelle est « la » photo) ; **périmée** dès que le fichier change : **une empreinte n'est valable qu'avec la taille et la date (nanoseconde) du fichier au moment du hachage**, et on la **recalcule** si elles diffèrent. **Inutilisable après la disparition** du fichier : elle doit exister **avant**.
- **Coût** : proportionnel aux **octets lus**. Mesure de la section 3 : 21 ms pour 50 Mo **en cache mémoire** (~2,4 Go/s) ; **à froid**, le disque ou le réseau dominent (un disque externe à ~150 Mo/s lit une bibliothèque de 160 Go en ~18 minutes ; non mesuré ici, estimation arithmétique). **Hacher toute la photothèque à chaque ouverture est exclu.**
- **Conditions d'emploi** : voir R3 et la livraison suivante (section 7) : **seulement pour les photos qui portent des données de l'utilisateur**, en tâche de fond, progression et annulation, hors du thread d'interface, avec taille + date enregistrées avec l'empreinte.

### 2.7 Empreinte partielle (taille + 64 Kio de tête + 64 Kio de queue)

- **Garantit** : si elle diffère, les fichiers diffèrent. Égale, **elle ne prouve pas** l'égalité : une retouche au **milieu** d'un fichier TIFF ou PNG qui garde sa taille laisse tête et queue intactes.
- **Coût** : ~0,16 ms (mesure section 3), deux lectures courtes. **Emploi** : **filtre d'élimination** rapide, jamais preuve. Non retenue pour la livraison 1 (l'identifiant de fichier, la taille et la date suffisent là où l'identifiant est fiable ; ailleurs, la livraison 2 propose seulement).

### 2.8 Empreinte du contenu image (flux d'image sans métadonnées, ou pixels décodés)

- **Garantit** : survit à une modification **des seules métadonnées** (note, mot-clé, XMP intégré), exactement le cas où l'empreinte du fichier échoue.
- **Limites** : dépend du **format** : JPEG et PNG se hachent en sautant les blocs de métadonnées (analyse de marqueurs ou de blocs, déterministe) ; TIFF, HEIC, WebP, GIF demandent un analyseur chacun ; les **pixels décodés** coûtent un décodage complet (50 à 300 ms par photo de 24 Mpx, non mesuré ici), dépendent de l'**orientation EXIF** (`docs/01`, ligne 72) et **de la version du décodeur du système** (une mise à jour de macOS peut changer le résultat : l'algorithme doit être **nommé et versionné** dans la valeur stockée).
- **Emploi** : **hors livraison 1 et 2**. Sans lui, « déplacé **et** métadonnées modifiées » reste **non résolu** (défaut sûr : l'étude l'avait déjà écrit).

### 2.9 Index MediaHub facultatif (`.mediahub/registry/index.json`)

- **Garantit** : pour chaque fichier, chemin relatif, taille, date, et **parfois** `sha256:` complet, calculé par MediaHub. **Valable seulement si taille et date de l'index égalent celles du fichier** (règle déjà posée par `docs/02`).
- **Limites** : facultatif, peut être partiel ou ancien ; ne couvre que les bibliothèques gérées par MediaHub ; ne connaît ni les sidecars ni les extensions hors de son périmètre ; **non lu par Culling aujourd'hui** (section 1). Il donne l'empreinte du fichier **à son emplacement actuel**, pas celle du fichier **avant** son départ : pour reconnaître un départ, Culling doit l'avoir **importée avant**.
- **Emploi** : **intégration ultérieure**, en lecture seule, qui **alimente les observations** (provenance « index MediaHub ») pour éviter de lire les fichiers ; elle n'est pas une condition de la slice.

### 2.10 Synthèse

| Signal | Prouve l'égalité ? | Survit à… | Ne distingue pas… | Coût | Livraison |
|---|---|---|---|---|---|
| Chemin | non | rien | deux images au même chemin | nul | candidat « retour » seulement (L2) |
| Nom | non | rien | tout | nul | jamais |
| **Identifiant de fichier + taille + date** | **oui, sur APFS (vérifié sur une machine), 1 contre 1, volume inchangé** ; HFS+ : non vérifié | renommage, déplacement dans le volume | une réécriture atomique (identifiant nouveau) ; une copie (la copie a un autre identifiant) | ~1 µs/fichier | **L1 (automatique)** |
| Taille + date | non | renommage, déplacement, copie `cp -p` | une copie de l'original ; deux fichiers d'une même archive | nul | **L2 (proposition)** |
| Empreinte du fichier | oui, si valide (taille+date au hachage) | déplacement, copie | une copie de l'original ; toute modification | octets lus | livraison ultérieure |
| Empreinte partielle | non | — | une retouche au milieu | ~0,2 ms | filtre, ultérieure |
| Empreinte de l'image | oui (format par format) | métadonnées modifiées | — | lecture + analyse (ou décodage) | ultérieure |
| Index MediaHub | selon son hachage, validé par taille+date | — | — | une lecture de fichier JSON | ultérieure |

## 3. Constats d'un système (essai du 2026-12-02)

Essai sur **fichiers jetables** créés dans `/tmp` (volume de données APFS interne, macOS 26.x, **une seule machine**), puis supprimés. Programme jetable, **non versionné** ; la slice le **refera** sous forme de test d'essai (T002) pour que le constat soit rejouable.

| Opération | Numéro d'inode | Contenu (SHA-256) |
|---|---|---|
| créer `a.jpg` | 47954399 | `ccebd708…` |
| **renommer** (`b.jpg`) | **47954399 (inchangé)** | inchangé |
| **déplacer** dans un sous-dossier | **47954399 (inchangé)** | inchangé |
| **copier** (`copyItem`) | **47954401 (nouveau)** | inchangé ; **date de modification conservée** |
| **lien dur** | **47954399 (le même)**, `nlink` = 2 | inchangé |
| **réécriture atomique** sur place (même chemin) | **47954404 (nouveau)** | modifié |
| écriture **sur place** (ajout d'un octet) | inchangé | modifié |
| **supprimer puis recréer** au même chemin | 47954406 → 47954407 (**nouveau, pas réutilisé** ici) | autre |
| **réécriture atomique par un autre contenu** | 47954408 → 47954409 (nouveau) | autre |

| Mesure | Résultat |
|---|---|
| 10 000 `stat` (fichier en cache) | 10,4 ms (~1 µs chacun) |
| SHA-256 d'un fichier de 50 Mo, **en cache mémoire** | 21 ms (~2,4 Go/s) |
| empreinte partielle (2 × 64 Kio) | 0,16 ms |

**Ce que cet essai établit** : sur ce système de fichiers, l'identifiant survit au renommage et au déplacement, pas à la copie ni à la réécriture atomique ; il est partagé par les liens durs. **Ce qu'il n'établit pas** : le comportement sur HFS+, exFAT, FAT, NTFS, SMB, NFS, un volume chiffré externe, un volume restauré par un outil de clonage, iCloud Drive (fichiers évincés) ou Dropbox (réécritures par le service) ; la réutilisation de numéros sur de longues durées ; les vitesses de lecture à froid. **Ces points restent « non vérifié »** dans tous les documents de la slice.

## 4. Séparer identité, emplacements et observations : est-ce justifié ?

Aujourd'hui `src_asset` mélange trois choses : l'**identité** (`id`, référencé par `cull_decision`, `cull_member`, `src_meta`, `src_keyword`, `src_person`…), l'**emplacement** (`root_id`, `rel_path`) et l'**observation** (`size`, `mtime`, `state`).

**Décision** : **séparation partielle, minimale**, pas de refonte.

- **Identité** : on garde `src_asset.id` comme identité de la photo. Tout le code et toutes les tables le référencent ; le remplacer serait la refonte que le brief interdit. Ce qui change est ce qui le **fait mourir** : la ligne n'est plus supprimée aveuglément quand elle porte des données de l'utilisateur et qu'un rapprochement est décidé (sections 5 et 6).
- **Emplacement** : il **reste dans** `src_asset` (`root_id`, `rel_path`), mais devient **modifiable par un rapprochement journalisé** (un `UPDATE` de la même ligne), au lieu d'être une clé qui tue la ligne.
- **Observation** : **nouvelle table recalculable** `src_file_obs` (identifiant de fichier, volume, système de fichiers, taille, date à la nanoseconde, date d'observation, base). Elle est **de la famille `src_`** : on peut la jeter et la reconstruire sans perdre un choix de l'utilisateur.
- **Départs et journal** : **nouvelle table non recalculable** `cull_relocation` (un départ non résolu, un rapprochement appliqué, avec sa preuve et de quoi le défaire) et `cull_relocation_veto` (« ce n'est pas la même »). Elles sont de la famille `cull_` (choix et historique de l'utilisateur).

**Pourquoi pas une table `photo` + une table `location` complètes** : elles obligeraient à réécrire chaque requête qui lit `src_asset` (grille, compteurs, mots-clés, personnes, collections, décisions : **54 mentions** de `src_asset` dans 8 fichiers de `Sources/`, sans compter les tests ; 694 tests au total) pour un bénéfice que la séparation partielle donne déjà dans le périmètre borné. Elle **reste possible plus tard** : rien de ce qui est posé ici ne l'empêche, et les observations sont déjà à part.

## 5. Les huit cas : ce qui est décidé, par livraison

« Auto » = rapprochement appliqué par l'application, **journalisé, expliqué, défaisable**. « Proposé » = affiché, **jamais appliqué sans geste**. « Non résolu » = rien n'est attribué ; la photo partie reste en attente, ses décisions intactes.

| # | Cas | Preuve nécessaire | Livraison 1 | Livraison 2 | Plus tard |
|---|---|---|---|---|---|
| 1 | **Renommage ou déplacement dans une bibliothèque** | identifiant de fichier + taille + date exacte, 1 contre 1 (R1, R2) | **Auto** (APFS seulement en L1 ; [corrigé] HFS+ : non vérifié, non automatique) | **Proposé** sans identifiant (taille + date, ou retour au même chemin) | Auto par empreinte du fichier, volumes sans identifiant fiable |
| 2 | **Déplacement entre bibliothèques** | idem + règle sur les collections (par bibliothèque) | **Non résolu** | **Non résolu** | **Proposé** (décision seule ; appartenances à une collection d'une autre bibliothèque : politique à décider) |
| 3 | **Modification des seules métadonnées** (même chemin) | — | Comportement actuel conservé (même chemin = même photo) | idem | Détection par empreinte de l'image |
| 3b | Métadonnées modifiées **et** renommage | empreinte de l'image | **Non résolu** (taille et date changent : aucun signal ne tient) | **Non résolu** | **Proposé / auto** par empreinte de l'image |
| 4 | **Remplacement par une autre image au même chemin**, **sans** absence observée | contenu | **Limite actuelle conservée** et **déclarée** (la photo garde ses décisions) | idem | Marque « modifiée depuis la décision » (dimensions, empreinte de l'image) |
| 4b | Remplacement après une **absence observée** (supprimé, recréé) | — | Jamais attribué (nouvelle photo, comme aujourd'hui) | **Proposé** « un fichier est revenu au même chemin, contenu non vérifié » | — |
| 5 | **Copie identique conservée à deux endroits** | — | Aucun départ : rien à faire ; **jamais** de fusion ni d'héritage de décision | idem ; si l'original disparaît ensuite : **proposé**, pas auto | « Doublons » (liste, décision appliquée à la demande) |
| 6 | **Disparition temporaire pendant une réécriture** | — | une découverte qui voit l'absence enregistre un **départ non résolu**, sans rien perdre ; au retour : **Auto** si l'identifiant de fichier est resté, sinon **non résolu** | **Proposé** (retour au même chemin) | Empreinte, délai de grâce |
| 7 | **Volume absent, accès refusé, découverte interrompue ou partielle** | — | **Aucun départ, aucun rapprochement** (gardes existantes + garde de volume + garde de dossier vide, section 8) | idem | — |
| 8 | **Rapprochement ambigu** (plusieurs candidats, plusieurs départs pour un candidat, lien dur) | — | **Non résolu**, rien n'est choisi | **Proposé avec tous les candidats** ; l'utilisateur en choisit **un** ou **aucun** | — |

Les cas 2, 3b et 4 ne sont **pas** faits en livraison 1 ni 2 : la section 7 dit pourquoi et dans quel ordre.

## 6. Règles de rapprochement (le contenu de `contracts/rapprochement-regles.md`)

Vocabulaire : un **départ** est une photo qui porte des données de l'utilisateur (une décision ou une appartenance) et dont le chemin n'a **pas** été revu par une découverte **complète** ; un **candidat** est une ligne de `src_asset` de la même bibliothèque, **sans** donnée de l'utilisateur (L1) ou **avec** (L2, conflit), vue par cette découverte.

- **R0 — Seules les photos qui portent des données de l'utilisateur sont suivies.** Une photo sans décision ni appartenance qui disparaît est supprimée comme aujourd'hui : il n'y a rien à conserver, et ses mots-clés se relisent. Cela **borne** le coût au nombre de photos décidées, pas à la taille de la bibliothèque.
- **R1 — Preuve forte** = **tous** les signaux suivants : identifiant de fichier **utilisable** des deux côtés (section 2.3) et **égal** ; taille **égale** ; date de modification **égale à la nanoseconde** ; extension de la même famille ; bibliothèque identique et volume inchangé.
- **R2 — Unicité.** Le rapprochement automatique n'a lieu que si le départ n'a **qu'un** candidat de preuve forte, que ce candidat n'a **qu'un** départ de preuve forte, et qu'**aucune autre photo présente** ne partage cet identifiant de fichier (lien dur). Sinon : **ambigu**, rien d'appliqué.
- **R3 — Aucune empreinte périmée.** Une empreinte (livraison ultérieure) ne vaut que si la taille et la date enregistrées avec elle égalent celles du fichier au moment de la comparaison. **Jamais** de rapprochement sur une empreinte périmée.
- **R4 — Ne suffisent jamais, seuls ou ensemble** : le chemin, le nom, le dossier, la taille seule, la date seule, la proximité de nom (`IMG_0001` / `IMG_0001-1`), l'ordre de découverte.
- **R5 — Proposition** (jamais appliquée seule) quand **au moins** : (a) taille **et** date exacte égales mais identifiant de fichier absent, inutilisable ou **différent** (copie avec dates conservées, volume sans identifiant fiable) ; ou (b) le départ et un candidat ont le **même chemin** après une absence observée (retour). Un candidat de preuve forte pour **un autre** départ n'est pas proposé pour celui-ci.
- **R6 — Rien d'appliqué après une découverte non complète.** Annulée, partielle (`hadErrors`), dossier absent ou inaccessible, volume différent, dossier **suspect** (section 8) : **aucun départ créé, aucune ligne supprimée, aucun rapprochement**. Seules les lignes déjà écrites par lots restent, comme aujourd'hui.
- **R7 — Une seule transaction.** Départs, rapprochements, suppressions de lignes de photos sans donnée, journal : **ensemble ou rien**. Une interruption laisse le catalogue d'**avant** (le reste est repris à la découverte suivante).
- **R8 — Conflit.** Si le candidat porte **déjà** une décision différente de celle du départ, **rien n'est écrasé** : la décision est **proposée à l'utilisateur** (garder celle du départ, garder celle du candidat), les deux sont **gardées dans le journal**, et le défaire les restitue. Les **appartenances** s'additionnent (union, jamais perdues) ; une appartenance déjà présente n'est pas dupliquée.
- **R9 — Explication.** Chaque rapprochement enregistre **quels signaux** l'ont décidé, avec leurs valeurs (identifiant, taille, date), la **base** de l'observation (`observed` ou `baseline`) et l'heure ; le texte affiché est **calculé** à partir de ce relevé, jamais écrit à la main dans la base.
- **R10 — Défaire.** Un rapprochement appliqué se défait en **une** action : le fichier à son nouvel emplacement redevient **une nouvelle photo** (nouvel identifiant), le départ redevient **non résolu**, la paire est mise au **veto**, et ce que l'utilisateur a fait **depuis** le rapprochement (décisions et appartenances plus récentes que lui) **suit le fichier**, le reste **reste avec la photo partie**.
- **R11 — Rien n'est écrit dans les dossiers de photos.** Un `stat` et une lecture ne créent, ne modifient ni ne suppriment rien (constitution, principe III).

## 7. Découpage en livraisons et slices suivantes

Le chantier entier (identité durable de `docs/02`) est **trop large** pour une slice. La 008 en livre un **premier périmètre utile**, borné, puis s'arrête.

| Livraison | Contenu | Valeur observable | Dans la 008 ? |
|---|---|---|---|
| **L1** | observations (identifiant, taille, date exacte) prises par la découverte ; rapprochement **automatique** à preuve forte dans **une** bibliothèque ; journal ; **explication** et **annulation** ; gardes (volume, dossier vide, découverte incomplète) ; avis après actualisation | « J'ai rangé mes photos en dossiers, j'actualise : mes décisions et mes collections ont suivi » (volumes APFS) | **oui** (US1, US2, US3) |
| **L2** | **propositions** (taille + date, retour au même chemin), liste « À rapprocher », **confirmation**, **refus mémorisé**, **ambiguïtés**, **conflits** de décisions | même geste sur un disque exFAT, ou après une copie avec dates conservées : l'application **propose**, je confirme **oui** (US4, **implémentée le 2026-12-02** ; écarts : aucune migration, relevé JSON facultatif ; « Oublier » un départ **non fait**) ; point d'arrêt entre L1 et L2 respecté |
| Slice suivante A | **empreinte du fichier** en tâche de fond pour les photos décidées (progression, annulation, `WorkScheduler`), rapprochement par empreinte sur volumes sans identifiant | exFAT sans proposition à confirmer | non |
| Slice suivante B | **empreinte de l'image** (JPEG, PNG), « modifiée depuis la décision », renommage **avec** métadonnées modifiées | cas 3b et 4 | non |
| Slice suivante C | **entre bibliothèques**, **doublons** (copies reliées par empreinte), politique des collections par bibliothèque | cas 2 et 5 complets | non |
| Slice suivante D | **orphelins historiques** (décisions et membres d'avant la 008) : rapprochement **manuel guidé** ; **index MediaHub** comme source d'observations | anciennes décisions | non |

**Pourquoi L1 d'abord** : c'est le cas le plus fréquent (ranger, renommer, réorganiser par `AAAA/MM`), le seul où un signal **sans lecture de contenu** suffit **et** est une preuve, et il ne demande ni empreinte, ni analyse de format, ni politique entre bibliothèques. **Pourquoi pas l'empreinte tout de suite** : elle ne remplace pas l'identifiant (elle ne couvre pas les fichiers modifiés), coûte des lectures proportionnelles aux octets, et ajoute progression, annulation, reprise et migrations de valeurs : une slice à elle seule.

## 8. Gardes contre les suppressions et les rapprochements définitifs

Trois gardes existent (dossier absent, annulation, `hadErrors`). **Deux sont à ajouter** :

- **Garde de volume.** `src_root.volume_uuid` est stocké à l'ajout et **jamais relu**. Avant de **retirer ou rapprocher** quoi que ce soit, la découverte relit l'identité du volume de la racine ; si elle est **connue des deux côtés et différente**, c'est un **autre disque monté au même chemin** : la découverte reste **non destructive** (elle peut ajouter des lignes, comme aujourd'hui, mais ne retire ni ne rapproche rien), l'utilisateur est averti, et un geste explicite « Utiliser ce volume » met l'identité à jour. Si l'identité est **inconnue** d'un côté, on **n'invente rien** : comportement actuel.
- **Garde de dossier suspect (heuristique, jamais une garantie).** [corrigé] Elle **s'ajoute** aux contrôles de découverte complète (accès, annulation, lecture sans erreur, volume) et ne les remplace pas ; elle ne prouve rien (un dossier réellement réduit de moitié la déclenche aussi, un dossier à moitié vidé à 51 % ne la déclenche pas). Une découverte complète qui ne voit **aucune** photo alors que le catalogue en connaît, ou qui en voit **moins de la moitié** de **vingt photos ou plus**, est **suspecte** (point de montage resté vide, dossier remplacé) : **aucun départ, aucune suppression, aucun rapprochement** ; avis « Le dossier semble vide ou très différent. Rien n'a été retiré. » ; la découverte suivante, qui revoit les fichiers, remet tout en ordre. Un geste « Retirer quand même » existe pour une bibliothèque réellement vidée. **Le seuil (moitié, vingt) est un défaut à relire** (section 12, D4), mesuré sur les tests, non sur des données réelles.

Quand elle se déclenche : **données conservées**, avis explicite (nombre vu / connu), reprise par l'actualisation suivante ou « Retirer quand même » (confirmation). Aucune suppression ni rapprochement définitif sur découverte incomplète. [corrigé] L'hypothèse « aucun test existant n'est touché » était **fausse** : voir section 10.

## 9. Migration, retour arrière, données de l'utilisateur et index

**Migration `v7-relocation`** (proposée, **non exécutée**) : crée `src_file_obs`, `cull_relocation`, `cull_relocation_veto` et leurs index. **Aucun `ALTER`**, **aucune réécriture** d'une table existante, **aucune lecture de fichier** (la migration ne touche jamais au disque). Le remplissage de `src_file_obs` se fait à la **première découverte complète suivante** (un `stat` par fichier, base `baseline` pour les photos déjà connues).

| Famille | Table | Nature | Perte si on la jette |
|---|---|---|---|
| `src_` | `src_file_obs` | **index recalculable** | rien : refaite à la découverte suivante ; seul effet : les départs à venir ne sont pas reconnus avant la découverte d'après |
| `cull_` | `cull_relocation` | **données de l'utilisateur** (journal, départs non résolus, de quoi défaire) | l'explication et l'annulation ; les départs non résolus redeviennent des décisions orphelines (état actuel) ; **les décisions et appartenances ne sont pas touchées** |
| `cull_` | `cull_relocation_veto` | données de l'utilisateur (refus) | les refus sont oubliés : une proposition peut revenir |

**Retour arrière** (procédure **proposée**, à **tester sur un catalogue temporaire**, jamais exécutée sur le catalogue réel par l'agent) :

1. **Avant** la migration, l'application copie le catalogue (`VACUUM INTO` vers un fichier voisin dans **son propre** dossier d'application, jamais à côté des photos) : `catalog.pre-v7.sqlite`.
2. Retour : `DROP TABLE cull_relocation_veto; DROP TABLE cull_relocation; DROP TABLE src_file_obs;` puis `DELETE FROM grdb_migrations WHERE identifier = 'v7-relocation';`.
3. **Propriété à démontrer par test** : les photos déjà rapprochées gardent leur identifiant à leur nouvel emplacement, leurs décisions et appartenances sont **intactes** après le retour arrière ; il manque seulement le journal.

**Ce qui est écrit ailleurs que dans les nouvelles tables** : un rapprochement **met à jour** `src_asset` (emplacement de la même ligne) et les **copies de contexte** `rel_path` de `cull_decision` et `cull_member` (qui « ne rattachent jamais rien ») ; il **ne modifie jamais** une décision ni une appartenance (sauf, **sur choix explicite**, le conflit de la règle R8, journalisé).

**Anciennes données** :

- Les décisions et membres **déjà orphelins** avant la 008 n'ont **aucune observation** : ils restent comme aujourd'hui (inertes, membres « introuvables »). **Aucune identité certaine ne leur est imposée**, **aucune empreinte ou observation d'aujourd'hui n'est présentée comme celle d'hier**. Leur rapprochement manuel guidé est la slice suivante D.
- Les photos **présentes** à la migration reçoivent à la première découverte une observation `baseline` : elle dit « le fichier de ce chemin est, aujourd'hui, celui auquel la photo est attachée », **ce que le code suppose déjà** (même chemin = même photo). L'explication d'un rapprochement fondé sur une observation `baseline` le **dit** (« référence prise le … ; le contenu au moment de votre décision n'est pas vérifiable »).
- Un renommage fait **avant** la première découverte suivant la migration n'est **pas** reconnu (aucune observation du fichier d'origine).

## 10. Tests existants qui devront évoluer (liste fermée)

La 008 **change volontairement** un comportement fixé par des tests. [corrigé] La liste d'origine (1 test) était **trop courte**. À l'implémentation, **9 fichiers de tests existants** ont été modifiés : **6 attentes de schéma** (liste des migrations et des tables, v6 → v7, dans 6 fichiers) et **3 suites de comportement** (`DecisionDiscoveryTests`, `KeywordRefreshTests`, `ManualCollectionModelTests`) dont l'assistant lance désormais la découverte avec un **observateur sans identifiant de fichier** : leurs **assertions sont inchangées** (elles décrivent le comportement sans rapprochement), mais elles ne couvrent plus le **vrai** observateur sur ces chemins ; le comportement APFS est couvert par des tests **ajoutés** (`RelocationDiscoveryTests`, un test dans `ManualCollectionModelTests`). Détail dans `verification.md`. Intention d'origine : tout autre test existant doit passer **sans modification** (contrôlé au checkpoint SC-005 de la phase 2, puis à T015 et T035 de `tasks.md`).

| Test | Pourquoi | Évolution |
|---|---|---|
| `DecisionDiscoveryTests.testRenamedAndMovedFilesBecomeNewPhotosWithoutDecisionAndOldDecisionStaysInert` | renommer ou déplacer **un fichier de preuve forte** suit désormais la photo | réécrit : **deux** variantes, avec identifiant de fichier (la photo suit) et **sans** (observateur de test qui n'en rend aucun : l'ancien comportement « inerte » est conservé, **mêmes assertions**) |
| `DecisionDiscoveryTests.testDecidedPhotoThatDisappears…` et `testReplacedInPlace…` (cas B) | recréation **au même chemin après absence observée** : le contenu a une autre date ; ne doit **toujours pas** hériter | **inchangés** ; ils servent de garde (aucune attribution) |
| `DiscoveryTests.testRelaunchDiscoversNewFilesAndRemovesVanishedOnesKeepingIdentifiers` | à relire à T002 pour voir s'il renomme | probablement inchangé |

## 11. Matrice de tests (tout sur fichiers et catalogues temporaires)

Détaillée dans `plan.md` ; résumé ici.

| Famille | Preuve visée |
|---|---|
| **Règles pures** (`RelocationRules`) : table de cas + listes aléatoires à graine fixe | R1 à R5 ; propriétés : l'ordre d'entrée ne change pas le résultat ; un candidat n'est jamais utilisé deux fois ; jamais d'automatique sans preuve forte ; échange de deux noms résolu par l'identifiant |
| **Catalogue** : migration, tables, `reconcile` transactionnel, retour arrière | `v1` à `v6` identiques ; transaction (échec simulé) tout ou rien ; retour arrière sans perte de décision |
| **Découverte réelle** sur dossier temporaire : renommage, déplacement, sous-dossier, dossier renommé de 100 fichiers, échange de deux noms, chaîne `A→B, B→C`, sortie puis retour | décisions et appartenances suivent ; aucune attribution à une autre image ; périodes, filtres, collections intelligentes, personnes cohérents après le déplacement |
| **Non-cas** : remplacement au même chemin (limite conservée), supprimer puis recréer, copie identique conservée, copie puis suppression de l'original, lien dur, réécriture atomique, métadonnées modifiées avec renommage | rien d'attribué à tort ; état « non résolu » ; propositions seulement en L2 |
| **Interruption** : annulation en cours de parcours ; arrêt avant la transaction finale ; reprise | aucune suppression, aucun rapprochement ; la découverte suivante termine |
| **Gardes** : dossier absent, inaccessible, sous-dossier illisible, volume différent, dossier vide ou presque | aucun départ, aucune suppression, aucun rapprochement |
| **Modèle et interface** : avis après actualisation, liste, explication, annulation, conflit (L2) | textes, sélection conservée, clavier ; disposition à la largeur minimale |
| **Compatibilité** : tous les tests existants (hors liste de la section 10) | inchangés (SC-005) |
| **Mutations** (T032) : seize modifications ciblées sur une copie | chacune détectée ; sinon un test est ajouté |
| **Mesure** (non assertée) : coût des observations et du rapprochement à 50 000 photos, 1 000 départs | consignée avec ses conditions, jamais présentée comme performance globale |

## 12. Défauts proposés, à relire (aucun n'est bloquant)

| # | Sujet | Défaut retenu | Alternatives |
|---|---|---|---|
| D1 | Rapprochement **automatique** en L1 | **oui**, à preuve forte (R1, R2), avec avis, explication et annulation | tout proposer à confirmation, même la preuve forte (plus sûr, mais le geste le plus courant devient une corvée) |
| D2 | Où voir les rapprochements | une **feuille** « Rapprochements » ouverte depuis une ligne sous la bibliothèque affichée (affichée seulement s'il y a quelque chose), plus un **avis** après l'actualisation | une nouvelle vue exclusive (ajoute une sixième vue à `ViewScope`) |
| D3 | Identité conservée par | **même ligne, même identifiant, emplacement mis à jour** ; photo partie reconstituée avec son identifiant si sa ligne a été supprimée | ré-attacher les données à la nouvelle ligne (plus de conflits possibles, journal plus lourd) |
| D4 | Seuil du dossier suspect | **vide, ou < 50 % de ≥ 20 photos** | seuil configurable ; ne garder que « vide » |
| D5 | Conservation des départs non résolus | **sans limite de durée** ; l'utilisateur peut les oublier | expiration automatique (rejetée : c'est une suppression silencieuse de données de l'utilisateur) |
| D6 | « Oublier les photos introuvables » d'une collection (005) | **corrigé avant l'essai final** : l'oubli **ne retire plus** l'appartenance d'une photo mise à part en attente (garde dans le catalogue, action indisponible et expliquée dans l'interface) ; il reste possible pour les autres introuvables. *Décision d'origine : inchangé avec une invite enrichie ; l'invite n'avait pas été réalisée et le défaut (perte silencieuse de collections à restituer) a été jugé à corriger.* | invite seule (laisse la perte possible) |

Les gestes **réellement bloquants** avant L2 seulement : aucun. Avant L1 : aucun, **sous réserve** de la validation de D1 (rapprochement automatique) à la revue de ce document.

## 13. Livraison 2 : décisions de conception (2026-12-02)

- **Pas de migration.** Le plan d'origine prévoyait des colonnes `displaced_*` et un état `forgotten`. Une migration de plus aurait modifié six tests de schéma existants et le scénario de retour arrière ; les mêmes informations tiennent dans le **relevé JSON** (`evidence.carry`, champs facultatifs, version 1 inchangée). **Contrepartie** : le journal d'une confirmation n'est pas interrogeable en SQL colonne par colonne ; il est lu par le code (`RelocationEvidence.read`).
- **Propositions calculées, jamais stockées** : rien à invalider, rien à migrer, aucune proposition périmée ; coût : un parcours de `src_asset` par calcul, en arrière-plan, filtré par les couples (taille, date) et les chemins des départs. **Non mesuré à 50 000 photos pour la L2** (voir `verification.md`).
- **Refuser = écrire un veto** (la table de « Défaire »), pas un nouvel état : aucune nouvelle structure. Le veto porte le chemin, la taille et la date du candidat tel qu'il est.
- **Deux décisions différentes** : aucune règle inventée (la plus récente, la plus ancienne, « Conserver » avant « Rejeter » seraient arbitraires). L'utilisateur choisit ; sans choix, rien n'est écrit. La décision écartée est journalisée et « Défaire » la restitue ; « Défaire » **refuse** si l'état a changé depuis, plutôt que d'écraser ou de ressusciter.
- **Garde `changedSinceShown`** : l'écran de confirmation montre un état ; la transaction recompare une empreinte de cet état. Si elle diffère, rien n'est écrit, l'écran est relu et le choix à refaire.
- **Raisons** : seules des comparaisons de faits (taille, date, identifiant égal / différent / indisponible, chemin) ; l'interface dit toujours « rien ne prouve… ».
- **Ce qui n'est pas fait** : « Oublier » un départ (aucun besoin démontré, évite un état de plus) ; rapprochement entre bibliothèques ; nouvelle stratégie d'empreintes ; mesure de performance de la L2 à grande échelle.
