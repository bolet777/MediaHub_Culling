# 02 — Architecture recommandée de MediaHubCulling

Ce document s'appuie sur les constats de [01-etude-existant.md](01-etude-existant.md). Il décrit des choix proposés, pas du code existant : rien de ce qui suit n'est encore développé.

Version du 2026-12-01, seconde passe. Elle intègre l'objectif produit précisé : **trier et retrouver ses images d'abord**, l'analyse IA n'étant qu'une aide complémentaire. Trois choix de la première version changent : la lecture de MediaHub passe par un petit décodeur au lieu du paquet SwiftPM, l'identité des photos distingue fichier et image, et les mots-clés et les personnes deviennent des données de premier plan.

## 1. Recommandation en bref

- **Trier et retrouver d'abord.** MediaHubCulling affiche les bibliothèques, lit les mots-clés et les personnes déjà présents dans les fichiers, gère les collections et les décisions de tri. Rien de cela ne dépend d'un moteur d'analyse.
- **Catalogue autonome.** L'application possède son propre catalogue SQLite privé et fonctionne seule sur n'importe quel dossier de photos. Elle ne partage la base d'aucune autre application et ne réorganise aucun dossier.
- **MediaHub comme facilité.** Un dossier qui contient `.mediahub/library.json` est reconnu comme bibliothèque : identifiant stable, index utilisé comme accélérateur. La lecture passe par un petit décodeur propre à Culling. L'application ne lie pas le paquet `MediaHub` et n'écrit jamais dans `.mediahub/`.
- **Quatre familles de données étanches** : fichiers et sidecars (`src_`), instantané facultatif du catalogue digiKam (`dk_`), résultats IA (`ai_`), décisions et collections de Culling (`cull_`). Un même mot peut exister dans plusieurs familles ; il n'y est jamais fusionné en silence.
- **Trois niveaux d'identité** : la photo, qui porte les décisions ; le fichier, défini par ses octets ; l'image, indépendante des métadonnées. Un déplacement ou une modification de tags ne fait pas perdre une décision. Deux copies ambiguës ne sont jamais fusionnées automatiquement.
- **Moteur d'analyse isolé et facultatif.** Facet tourne dans un environnement Python privé à Culling, piloté comme sous-processus à travers un adaptateur et un contrat versionné. Culling ne lit jamais la base Facet personnelle.

## 2. Place dans la suite

```mermaid
flowchart LR
  subgraph disques["Disques internes et externes"]
    ORIG["Originaux AAAA/MM<br/>JPEG, HEIC, RAW"]
    XMP["Métadonnées embarquées<br/>et sidecars .xmp"]
    MH[".mediahub/<br/>library.json<br/>registry/index.json"]
  end

  subgraph suite["Suite MediaHub existante"]
    UI["MediaHubUI et CLI"]
    TL["MediaHub_Timeline"]
  end

  DK["digiKam"]
  DKC[("Catalogue digiKam")]

  subgraph culling["MediaHubCulling (nouveau)"]
    APP["Application<br/>SwiftUI et AppKit"]
    CAT[("Catalogue SQLite privé<br/>src_ / dk_ / ai_ / cull_")]
    VIG[("Cache de vignettes")]
    ENG["Moteur privé facultatif<br/>adaptateur + Facet épinglé"]
    EDB[("Base Facet privée<br/>du moteur")]
  end

  FP["Facet personnel<br/>et sa base"]

  UI -->|"copie, synchronise, déplace"| ORIG
  UI -->|"écrit"| MH
  TL -.->|"lit"| MH
  DK -->|"écrit selon ses réglages"| XMP
  DK <--> DKC
  APP -.->|"lit seulement"| ORIG
  APP -.->|"lit seulement"| XMP
  APP -.->|"lit seulement"| MH
  APP -.->|"import explicite<br/>d'une copie privée"| DKC
  APP <--> CAT
  APP <--> VIG
  APP <-->|"contrat moteur v1"| ENG
  ENG -.->|"lit seulement"| ORIG
  ENG <--> EDB
```

Flèche pleine : écriture. Flèche pointillée : lecture seule. Le Facet personnel n'a volontairement aucun lien avec MediaHubCulling. Le lien avec le catalogue digiKam est facultatif et n'existe que sur demande explicite (section 6).

## 3. Responsabilités et données échangées

### Qui est responsable de quoi

| Information | Responsable unique | Rôle de MediaHubCulling |
|---|---|---|
| Fichiers originaux, arborescence `AAAA/MM`, copie, synchronisation, déplacements, quarantaine | MediaHub (Core, CLI, MediaHubUI) | lit ; ne déplace, ne renomme, ne supprime jamais |
| Identité de bibliothèque (`libraryId`) et index de référence | MediaHub | lit ; rapproche par `libraryId` |
| Navigation temporelle, cache des dates | MediaHub_Timeline (cache privé) | aucun échange |
| Liste des bibliothèques ouvertes | chaque application, pour elle-même | tient sa propre liste avec signets de sécurité |
| Mots-clés, notes et zones de visage écrits dans les images et les sidecars | le logiciel qui les a écrits (digiKam ou autre) | lit et indexe ; n'écrit pas |
| Tags, personnes et visages du catalogue digiKam | digiKam | copie datée, en lecture seule, sur demande |
| Métadonnées EXIF affichées et filtrées | MediaHubCulling (extraction ImageIO, recalculable) | propriétaire d'un cache, jamais d'une vérité |
| Décisions de tri : conserver, rejeter, à revoir, étoiles | **MediaHubCulling** | propriétaire |
| Collections manuelles et intelligentes, règles | **MediaHubCulling** | propriétaire |
| Tags ajoutés dans Culling | **MediaHubCulling** | propriétaire |
| Scores, visages détectés, embeddings, séries, tags IA | moteur d'analyse | stocke les résultats avec leur provenance |
| Vignettes et aperçus | chaque application, pour elle-même | cache disque propre, jetable |
| Base et réglages du Facet personnel | Facet | aucun accès |

Conséquence : aucun catalogue concurrent n'apparaît. La suite MediaHub ne stocke ni tags, ni collections, ni décisions ; MediaHubCulling devient l'unique propriétaire des collections et des décisions, et un simple lecteur des mots-clés et des personnes.

### Données échangées

| Échange | Sens | Forme | Version | Clé de rapprochement |
|---|---|---|---|---|
| Identité de bibliothèque | MediaHub → Culling | `.mediahub/library.json` | champ `version` | `libraryId` |
| Liste des médias et hachages | MediaHub → Culling | `.mediahub/registry/index.json` | `1.0` ou `1.1` | chemin relatif, puis `sha256` |
| Mots-clés, notes, personnes | fichiers → Culling | XMP embarqué, IPTC, sidecar `.xmp` | schémas XMP publics | la photo elle-même |
| Tags et visages digiKam (facultatif) | digiKam → Culling | copie privée du catalogue SQLite, lue une fois | schéma digiKam, contrôlé à l'import | racine d'album et chemin relatif |
| Demande d'analyse | Culling → moteur | fichier de tâche JSON | protocole moteur `1.x` | `asset_id`, chemin absolu, empreinte |
| Progression, erreurs, résultats | moteur → Culling | événements JSON Lines | protocole moteur `1.x` | `asset_id` |
| Décisions de tri (ultérieur, facultatif) | Culling → autres outils | instantané JSON exporté sur demande | à définir | `libraryId`, chemin relatif, `sha256` |
| Ouverture d'un média (ultérieur) | Culling → Timeline | schéma d'URL, à créer côté Timeline | à définir | `libraryId` et chemin relatif |

## 4. Intégration avec la suite MediaHub

Constat préalable : **la suite MediaHub n'a pas de base de données**. Son état partagé est un jeu de fichiers JSON écrits atomiquement. Les questions SQLite et WAL concernent la base de Facet, le catalogue digiKam et le futur catalogue de Culling, pas MediaHub.

### Options

| Option | Versions de schéma | Accès simultanés | Disponibilité des apps | Maintenance |
|---|---|---|---|---|
| **A. Lecture directe des fichiers `.mediahub/`** par un décodeur propre | à contrôler soi-même sur `version` | sûrs : écriture atomique côté MediaHub, aucun verrou, aucun fichier créé par le lecteur | aucune app requise | deux structures à tenir à jour |
| **B. Module partagé** : produit SPM `MediaHub`, comme Timeline | contrôles fournis par le Core | identiques à A | aucune app à l'exécution ; dépôt MediaHub requis à la compilation | suivre une révision épinglée ; le module expose aussi les écritures |
| **C. Instantané importé** dans le catalogue de Culling | figé au moment de l'import | aucun accès après l'import | aucune | détecter la péremption |
| **D. Catalogue autonome**, intégration facultative | indépendant | aucun | aucune | la plus faible |

### Recommandation

Combiner **D** (socle), **C** (mode de fonctionnement) et **A** (moyen technique). Le module `MediaHub` (option B) ne sert qu'à des tests de contrat facultatifs.

1. Le socle est le catalogue autonome : une « racine » est soit un dossier quelconque, soit une bibliothèque MediaHub. Les deux s'ajoutent de la même façon.
2. Si le dossier ajouté contient `.mediahub/library.json`, Culling en retient le `libraryId` et le nom. C'est la seule différence visible.
3. Si `registry/index.json` est lisible, Culling en importe un instantané pour accélérer le premier affichage et reprendre les hachages. Sinon, il parcourt le dossier.

### Lire `.mediahub/` sans rien créer ni modifier

| Mesure | Détail |
|---|---|
| Deux lectures, rien d'autre | lire `library.json` et `registry/index.json` en mémoire, puis les décoder. Aucun verrou, aucun fichier temporaire, aucune création de dossier. C'est exactement ce que fait le Core en lecture (`BaselineIndex.swift:392-414`). |
| Aucun code d'écriture présent | le décodeur de Culling ne contient que des structures de décodage. Il n'existe aucun chemin, même accidentel, vers une écriture. |
| `LibraryOpener.openLibrary` jamais appelé | cette méthode peut adopter un dossier hérité et y créer `.mediahub/library.json` (`LibraryOpening.swift:384-399`, `:194-238`). Avec un décodeur propre, elle n'est même pas liée à l'application. |
| Parcours en lecture, note dans le fichier à part | les fichiers `.mediahub/` restent lus sans création ni modification. Le parcours d'un dossier de photos reste en lecture. Depuis l'amendement 2.3.0, un second droit, « fichiers choisis par l'utilisateur, lecture et écriture », sert seulement à écrire `xmp:Rating` dans un JPEG dont la structure est prise en charge, ou, depuis l'amendement 2.4.0, dans un HEIC dont l'item XMP de l'image principale est compris (voir [gain-map-slice.md](../specs/023-heic-file-rating/gain-map-slice.md)), ou, depuis l'amendement 2.6.0, dans un PNG ou un TIFF classique. Le geste reste explicite et le signet d'écriture reste distinct du signet de lecture. Un signet de lecture n'est pas promu. Au choix du dossier, Culling conserve le signet de lecture et un signet d'écriture distinct. Ce signet n'est pas un accord : les photos ne sont pas modifiées tant que la personne n'active pas l'écriture des notes, celle des décisions (`digiKam:PickLabel` sur un JPEG pris en charge) et celle des mots-clés. Depuis l'amendement 3.2.0 (slice 091), une case du sélecteur d'ajout, décochée par défaut, active les trois ensemble ; chaque préférence reste mémorisée à part du signet et des autres, et se désactive seule. Désactiver une catégorie empêche ses écritures pas encore remplacées de démarrer ou de reprendre. Aucun geste n'ouvre de fenêtre : sans accord ou sans signet utilisable, la valeur reste dans Culling et l'inspecteur affiche un avis avec « Autoriser… », sauf pour une catégorie désactivée par la personne. Une bibliothèque ancienne, ou un signet d'écriture qui ne se renouvelle plus, passe par l'avis ou par le menu de la bibliothèque : un message préalable, puis le sélecteur ouvert sur le dossier parent, où seule la bibliothèque est acceptée. DNG, GIF, WebP et les RAW propriétaires ne sont pas écrits : Culling ne les prend pas encore en charge, sans conclure qu'ils sont impossibles. Un JPEG ou un HEIC dont la structure n'est pas comprise, un XMP étendu, un index MPF, un BigTIFF, une note Exif ou une note discordante sont refusés avant toute écriture. Aucun sidecar n'est créé. Le catalogue digiKam n'est pas ouvert. Aucune photothèque personnelle n'a servi à valider cette écriture. |
| Lecture cohérente | MediaHub remplace l'index par renommage atomique : une lecture voit l'ancienne ou la nouvelle version, jamais un fichier partiel. Un échec de décodage est retenté une fois, puis traité comme « index illisible ». |
| L'index est un indice, pas une vérité | chaque entrée est confrontée à la taille et à la date réelles du fichier avant usage. Un hachage n'est repris que si elles concordent (voir « index ancien » ci-dessous). |
| Test permanent | copier une bibliothèque synthétique, exécuter tous les chemins de lecture, puis comparer l'arborescence : mêmes fichiers, mêmes octets, mêmes dates de modification. |

Limite connue : le système peut mettre à jour la date de dernier accès d'un fichier lu. Aucun octet ni aucune date de modification ne change.

### Module SwiftPM `MediaHub` ou petit décodeur

| Critère | Lier le produit `MediaHub` | Petit décodeur de lecture |
|---|---|---|
| Volume | 53 fichiers, environ 15 000 lignes, dont import, quarantaine, adoption, accès à Photos | deux structures, une centaine de lignes |
| Écriture implicite | possible par erreur d'appel ; à interdire par une règle de relecture | impossible par construction |
| Compilation | exige le dépôt voisin `../MediaHub` ou une URL git ; sans lui, le dépôt de Culling ne compile pas | aucune dépendance |
| Licence | MediaHub n'a pas de licence : question à régler avant toute diffusion d'un binaire qui le contient | aucun code repris, seulement un format de fichier documenté |
| Versions | pas d'étiquettes ; épinglage par révision ; refus strict de toute version d'index hors `1.0` et `1.1` | même prudence, décidée par Culling |
| Évolution du format | suivie en montant la révision épinglée | à reporter à la main, détectée par les tests de contrat |
| Apport au-delà du décodage | comparaison de `libraryId`, comparaison de versions, liste d'extensions : quelques lignes chacune | à réécrire, sans difficulté |

**Recommandation : le petit décodeur.** La première version de cette étude proposait une dépendance de compilation au paquet `MediaHub` à partir de l'étape 3. Elle n'est plus justifiée :

- Culling n'a besoin que de deux fichiers JSON dont le format est documenté comme contrat du produit (`docs/dev/JSON_ARTIFACTS.md`) ;
- le bénéfice réel du module était d'éviter une centaine de lignes, au prix d'une dépendance de compilation, d'une question de licence et de l'exposition de toutes les API d'écriture ;
- la demande est que MediaHub apporte une facilité sans imposer son fonctionnement : un dépôt qui ne compile pas sans MediaHub irait à l'encontre.

Le Core garde un rôle utile, hors de l'application : un **paquet de tests de contrat séparé**, facultatif, qui dépend à la fois du décodeur de Culling et de `../MediaHub`. Il fait écrire au Core une bibliothèque synthétique dans un dossier temporaire et vérifie que le décodeur la lit à l'identique. Ce paquet n'est exécuté que là où le dépôt MediaHub est présent ; son absence n'empêche ni de compiler ni de tester Culling.

### Index absent, ancien ou incompatible

| Situation | Comportement |
|---|---|
| MediaHubUI et Timeline non installés | aucun effet : Culling ne dépend d'aucune application |
| Dossier sans `.mediahub/` | racine « dossier » : parcours autonome, identifiant de racine propre à Culling |
| `library.json` illisible ou sans `libraryId` | traité comme un dossier ordinaire, avec une mention ; si le fichier devient lisible plus tard, la même racine reçoit son `libraryId` sans perdre ses photos |
| `index.json` absent | bibliothèque reconnue, liste obtenue par parcours du dossier |
| Index au format `1.0`, sans hachages | chemins, tailles et dates utilisés ; hachages calculés par Culling en tâche de fond |
| Index périmé pour un fichier : taille ou date différentes sur disque | l'entrée est ignorée pour ce fichier ; son hachage n'est pas repris. C'est le cas normal après une modification de tags par digiKam |
| Index incomplet : fichier présent sur disque, absent de l'index | le parcours du dossier le trouve. Il reste nécessaire dans tous les cas pour les sidecars et les extensions que MediaHub ne recense pas |
| Entrée d'index sans fichier | ignorée |
| Version d'index inconnue, JSON invalide, chemins hors de la bibliothèque | index écarté en entier ; parcours du dossier ; message « index MediaHub non reconnu par cette version de Culling ». Aucune tentative de réparation |
| Index inchangé depuis le dernier import | rien à relire : comparaison de `lastUpdated`, `entryCount`, taille et date du fichier d'index |

Dans tous les cas, les décisions et les collections existantes restent consultables et modifiables. **MediaHubCulling reste pleinement utilisable seul.** L'intégration apporte trois bénéfices, jamais requis : un identifiant de bibliothèque stable aux déplacements, un premier affichage plus rapide, et des hachages SHA-256 déjà calculés pour les fichiers non modifiés depuis.

Ce bénéfice est plus modeste que dans la première version de l'étude : comme l'index ignore les sidecars et peut être périmé, un parcours du dossier reste nécessaire à chaque actualisation.

### Retrouver les bibliothèques connues de MediaHubUI

La liste de MediaHubUI est dans ses préférences privées, à l'intérieur de son conteneur sandbox, et ses signets de sécurité ne valent que pour elle (voir 01, section 1). Culling ne doit pas lire ce stockage : il n'est pas un contrat, et macOS protège les conteneurs des autres applications.

Proposition :

- **aujourd'hui** : un ajout unique dans Culling. Le panneau d'ouverture accepte plusieurs dossiers à la fois. Si le dossier choisi n'est pas lui-même une bibliothèque, Culling cherche `.mediahub/library.json` dans ses sous-dossiers proches et propose les bibliothèques trouvées, en simple test d'existence. Choisir le dossier parent de Librairie et de Librairie_Amateur suffit donc à retrouver les deux, avec leur nom et leur `libraryId` ;
- **plus tard, côté MediaHubUI** : publier la liste des bibliothèques dans un fichier partagé et documenté. C'est une proposition pour MediaHub, non exécutée ([03-plan.md](03-plan.md), section 9). Même alors, l'autorisation d'accès resterait à donner une fois dans Culling.

### Ce que la suite ne peut pas fournir aujourd'hui

- la liste des bibliothèques (ci-dessus) ;
- des dates, tags ou collections : seules les dates existent, dans un cache privé à Timeline ;
- des vignettes : caches mémoire non partagés ;
- l'ouverture d'un média dans une autre application : aucun schéma d'URL. En attendant, Culling peut révéler le fichier dans le Finder ou l'ouvrir dans l'application par défaut.

## 5. Socle Swift

### Découpage proposé

Un paquet SwiftPM, macOS 14 comme le reste de la suite, avec peu de cibles :

| Cible | Rôle | Dépendances | Arrive |
|---|---|---|---|
| `CullingCore` | modèle, catalogue SQLite et migrations, identité et rapprochement, règles des collections | SQLite | premier parcours |
| `CullingMedia` | parcours de dossiers, EXIF, mots-clés et personnes (XMP, IPTC, sidecars), vignettes, caches disque | ImageIO, Core Image | premier parcours |
| `MediaHubReader` | décodage en lecture seule de `library.json` et `index.json` | Foundation | premier parcours pour `library.json`, plus tard pour l'index |
| `MediaHubCulling` | application : SwiftUI pour la structure, AppKit pour la grille, le zoom et le clavier | les cibles ci-dessus | premier parcours |
| `DigiKamSnapshot` | import facultatif d'une copie privée du catalogue digiKam | SQLite | seulement si nécessaire |
| `CullingEngineClient` | lancement et supervision du moteur, codec du protocole | Foundation | avec le moteur |

Comme dans MediaHub et Timeline, la logique reste hors de l'interface et aucun travail long ne s'exécute sur l'acteur principal.

Accès SQLite : la bibliothèque GRDB (licence MIT) est la candidate la plus adaptée, pour ses migrations, son mode WAL et son observation de requêtes. À défaut, le module système `SQLite3` avec une fine couche maison évite toute dépendance. Aucune dépendance n'a été installée ; ce choix fait partie des décisions de démarrage.

Lecture des métadonnées : ImageIO expose le paquet XMP embarqué d'une image et sait analyser le contenu d'un sidecar ; il expose aussi les mots-clés IPTC. Aucune dépendance externe, ni exiftool, n'est donc prévue. **Hypothèse à confirmer** sur des fixtures synthétiques avant tout développement : la lecture des structures imbriquées (régions de visage) et le cas des RAW. Repli si elle échoue : analyser directement le paquet XMP, qui est du XML.

### Barre latérale de référence

| Section | Contenu | Donnée | Disponible |
|---|---|---|---|
| **Bibliothèques** | Toutes les photos ; Librairie ; Librairie_Amateur ; dossiers ajoutés. Chaque racine se déplie en années et mois | `src_root` ; l'arborescence `AAAA/MM` est déduite des chemins relatifs, sans rien réorganiser | toujours |
| **Collections** | regroupements manuels : « À imprimer », « À partager » | `cull_collection` manuelles, `cull_member` | toujours |
| **Collections intelligentes** | « Architecture », « Cinq étoiles », etc. Chaque ligne indique sa règle, par exemple « Mot-clé : Architecture » | `cull_collection` intelligentes | toujours pour les règles sur fichiers, dates et décisions |
| **Personnes** | noms trouvés dans les données disponibles, avec le nombre de photos | `src_person`, à défaut `dk_face` | **seulement si de telles données existent** ; sinon la section est absente |
| **À trier** | « Sans décision », « À revoir », « Séries similaires » | deux requêtes fixes sur `cull_decision` ; les séries viennent de `ai_group` | les deux premières toujours ; « Séries similaires » seulement après une analyse |

Deux précisions :

- **Parcourir les mots-clés** ne demande pas de section supplémentaire. Un navigateur de mots-clés, ouvert depuis la barre de filtres, présente l'arbre des mots-clés des fichiers avec leurs compteurs. Depuis un mot-clé, une action crée la collection intelligente correspondante. En faire une sixième section de la barre latérale reste possible ; c'est un choix d'interface, pas d'architecture.
- **« Séries similaires »** dépend du moteur. Sans analyse, l'entrée est absente ou inactive. Une variante sans IA existe : regrouper les prises de vue rapprochées d'après l'heure EXIF. Elle serait présentée sous un nom distinct, par exemple « Prises rapprochées », pour ne pas la confondre avec une similarité visuelle.

#### Réalisation (slice 007, clôturée le 2026-12-02) : écart avec le tableau ci-dessus

La ligne « Bibliothèques » dit que chaque racine se déplie en années et mois. La slice 007 a construit un arbre **uniquement sous la bibliothèque affichée** : seules ses photos sont en mémoire et toutes les autres sections de la barre suivent la même règle ; choisir une autre bibliothèque affiche la sienne (détail : `specs/007-year-month-navigation/research.md`, section 4). Le classement est **par nom de dossier** (année : quatre chiffres ASCII de `0001` à `9999` en premier segment ; mois : `01` à `12` en deuxième), jamais par date de prise de vue ; il faut **sélectionner le dossier parent qui contient les années**, l'année n'étant pas déduite du nom de la racine. Les photos hors de cette forme sont comptées sous « Sans mois » ou « Hors structure ». Aucune table ni migration : tout se déduit des chemins relatifs du catalogue.

### Interface

- **Structure** : `NavigationSplitView`. À gauche, la barre latérale ci-dessus. Au centre, grille, vue détaillée ou comparaison. Inspecteur à droite.
- **Grille** : `NSCollectionView` enveloppée dans un `NSViewRepresentable`. `LazyVGrid` atteint ses limites au-delà de quelques milliers d'éléments pour la mémoire, la sélection multiple et le clavier. Timeline a déjà fait ce choix pour son ruban.
- **Chargement progressif** : la source de données est la liste ordonnée des identifiants renvoyée par la requête ; les détails sont lus par fenêtre visible. Les cellules demandent leur vignette à un acteur dédié, avec priorité aux cellules visibles, préchargement et annulation au défilement.
- **Vignettes**, en trois niveaux :
  1. aperçu embarqué du fichier, extrait par ImageIO, pour un affichage immédiat ;
  2. vignette d'environ 512 px mise en cache sur disque, indexée par l'empreinte du fichier ;
  3. aperçu d'environ 2048 px pour le détail et la comparaison, en cache à éviction.
- **Zoom** : `NSScrollView` avec agrandissement ; passage à la pleine résolution au-delà d'un seuil, décodée à la demande.
- **Comparaison** : deux à quatre panneaux dont le zoom et la position sont synchronisés en coordonnées normalisées.
- **Tri** : conserver, rejeter, à revoir, étoiles 0 à 5, avance automatique, annulation. Raccourcis gérés dans la vue AppKit, configurables.
- **Inspecteur** : il sépare visuellement quatre blocs, dans cet ordre : « Votre décision », « Dans le fichier » (mots-clés, personnes, note), « digiKam » si un instantané existe, « Assistant IA » si une analyse existe.

### Correspondance avec la maquette

Référence visuelle validée : `Maquette/maquette2.png` (voir la constitution, version 2.0.0). Le tableau ci-dessous a été établi d'abord d'après `Maquette/maquette1.png`, la première maquette ; `maquette2.png` lui est cohérente (voir plus bas). Aucune nouvelle maquette n'est produite ici ; le tableau indique ce qui change par rapport à elles.

| Élément de la maquette | Donnée ou composant | Ajustement proposé |
|---|---|---|
| Bibliothèques : « Voyage au Japon », « Week-ends », « Portraits » | `src_root` | remplacer par Librairie, Librairie_Amateur et les dossiers ajoutés ; un regroupement par sujet relève des collections |
| Collections : « Mes favoris », « À partager » | `cull_collection` manuelles | inchangé ; ajouter « À imprimer » |
| Collections intelligentes : « Architecture » | règle sur un mot-clé des fichiers | afficher l'origine de la règle sous le nom |
| « Les meilleures », « À vérifier » | règles sur des résultats IA | présentes seulement après une analyse, avec la marque « utilise l'IA » |
| (absent) | section **Personnes** | à ajouter, conditionnelle |
| (absent) | section **À trier** | à ajouter |
| Filtres « Toutes, À garder, À revoir, Rejetées » | `cull_decision.flag` : `keep`, `maybe`, `reject` | inchangé ; « Toutes » inclut les photos sans décision |
| Étoiles et coche sous chaque vignette | `cull_decision` | inchangé |
| Note chiffrée sous chaque vignette | résultat IA, score `aggregate` de Facet | absente tant qu'aucune analyse n'a eu lieu |
| « 32 séries similaires », « Photos similaires », « Doublons » | `ai_group` | absents sans analyse ; les copies exactes, elles, sont connues sans IA (section 6) |
| Badge « Meilleur choix » | `ai_group_member.is_lead` | une suggestion, pas une décision |
| Panneau « Assistant IA » | `ai_result` avec provenance | devient un bloc de l'inspecteur parmi quatre ; l'inspecteur existe sans lui |
| Bloc « Votre décision » | écrit `cull_decision` | passe en tête de l'inspecteur |
| Bouton « Analyser avec l'IA » | lancement explicite d'une tâche du moteur | visible seulement si le moteur est installé |
| Champ de recherche | nom, dossier, mots-clés des fichiers, personnes | la recherche sémantique serait une extension IA |
| Bandeau de raccourcis | P, X, 1 à 5, flèches | ajouter « à revoir » |

Changement de fond par rapport à la maquette : le panneau de droite ne doit pas donner l'impression que l'application est vide sans IA. Sans analyse, il montre la décision, les mots-clés, les personnes et les informations de prise de vue.

`Maquette/maquette2.png` est apparue dans le dépôt après la rédaction de ce tableau. Elle est depuis la référence visuelle validée (style, couleurs, apparence) ; elle n'élargit pas le périmètre fonctionnel. Elle est cohérente avec le tableau ci-dessus sur les bibliothèques, la ligne « Mot-clé : Architecture » et la section Personnes ; elle n'a pas de section « À trier ». Ses portraits ronds dans « Personnes » supposent une zone de visage exploitable : un nom sans zone n'aura qu'une initiale.

### Difficultés identifiées

| Sujet | Difficulté | Réponse proposée |
|---|---|---|
| RAW | prise en charge dépendante de la version de macOS ; boîtiers récents parfois non décodés ; l'aperçu embarqué diffère du rendu développé | trier sur l'aperçu embarqué ; rendu `CIRAWFilter` seulement à la demande ; repli sur le JPEG associé |
| RAW + JPEG | deux fichiers pour une prise de vue | clé de paire (même dossier, même radical) ; décision appliquée à la paire par défaut |
| Extensions | `cr3` absent de `MediaFileFormat` | liste d'extensions propre à Culling, sur-ensemble de celle de MediaHub |
| Disques externes | volume absent, point de montage différent, signet périmé, disque lent ou en veille | signet de sécurité et UUID de volume par racine ; état « hors ligne » ; pas de rafale d'accès disque |
| Travail hors ligne | l'utilisateur veut trier sans le disque | les décisions ne nécessitent pas le fichier : tri possible sur les vignettes en cache |
| Fichiers déplacés ou modifiés | reclassement et transferts par MediaHub, tags réécrits par digiKam | rapprochement à trois niveaux (section 6) |
| Sidecars séparés de leur image | MediaHub ne déplace les sidecars que lors du reclassement par date | sidecar orphelin signalé ; ses mots-clés ne sont pas perdus, car déjà dans le catalogue, marqués « source absente » |
| Noms de chemins accentués | formes Unicode différentes selon le système de fichiers | comparaison des chemins après normalisation |
| Grandes bibliothèques | énumération, hachage, lecture des métadonnées et vignettes coûteux | travail incrémental en tâche de fond ; hachage paresseux ; requêtes indexées ; rien de proportionnel à la bibliothèque en mémoire |
| Sandbox | un sous-processus Python hérite du bac à sable | sans objet pour le premier parcours ; à trancher avant le moteur |

## 6. Modèle de catalogue

Un seul fichier SQLite privé, dans le dossier Application Support de l'application, en mode WAL, avec **un seul processus écrivain : l'application**. Le moteur Python n'y accède jamais. Si une autre application doit un jour lire les décisions, elle recevra un instantané exporté, pas un accès à la base.

### Tables

Le préfixe indique le propriétaire des données. Chaque famille n'est écrite que par un seul chemin de code.

```text
-- src_ : lu dans les fichiers et les sidecars ; recalculable
src_root        (id, kind[folder|mediahub], mediahub_library_id?, name,
                 bookmark, volume_uuid, last_path, state[online|offline|missing])
src_asset       (id, root_id, rel_path, ext, kind, size, mtime,
                 quick_hash?, content_hash?, image_hash?, pair_key?,
                 state[present|missing|offline|ambiguous], first_seen, last_seen)
src_fingerprint (asset_id, content_hash, image_hash?, size, mtime, seen_at)
src_sidecar     (asset_id, rel_path, naming[full|basename], size, mtime, state)
src_meta        (asset_id, capture_date, date_source, camera, lens, iso,
                 aperture, shutter, focal, width, height, orientation,
                 file_rating?, input_fingerprint)
src_keyword     (asset_id, container[embedded|sidecar], field, raw_value,
                 written_by[unknown|facet])
src_tag         (asset_id, path_key, display_path, leaf_key, depth, container)
src_person      (asset_id, name, name_key, evidence[region|name_only],
                 schema[mwg|mp|iptc], container, x?, y?, w?, h?,
                 frame[stored|unknown], applied_w?, applied_h?)

-- dk_ : instantané facultatif du catalogue digiKam ; remplacé à chaque import
dk_snapshot     (id, label, taken_at, source_fingerprint, root_map, status)
dk_tag          (snapshot_id, tag_id, parent_id, name, path_key,
                 kind[user|person|internal])
dk_asset_tag    (snapshot_id, asset_id, tag_id)
dk_face         (snapshot_id, asset_id, tag_id?, x, y, w, h,
                 state[confirmed|suggested|unknown|ignored])

-- cull_ : propre à Culling ; jamais écrit par une lecture, un import ou une analyse
cull_decision   (asset_id, flag[keep|reject|maybe|null], stars, updated_at)
cull_event      (id, asset_id, field, old, new, at, origin)
cull_tag        (asset_id, tag, added_at, origin[typed|from_ai|from_file])
cull_collection (id, parent_id?, name, kind[manual|smart], rule_json?,
                 rule_version?, uses_ai, scope)
cull_member     (collection_id, asset_id, position, added_at)
cull_setting    (scope, key, value)

-- ai_ : résultats d'analyse ; remplaçables, toujours avec provenance
ai_run          (id, engine, engine_version, adapter_version, protocol,
                 config_hash, licensing_mode, started_at, ended_at, status)
ai_result       (asset_id, kind, run_id, model_id, model_version,
                 input_fingerprint, computed_at, values_json)
ai_group        (id, kind[burst|similar|duplicate], run_id)
ai_group_member (group_id, asset_id, rank, is_lead)
ai_tag          (asset_id, tag, confidence, run_id, model_id)
```

`src_keyword` conserve chaque valeur telle qu'elle a été lue, champ par champ. `src_tag` en est la vue consolidée, recalculable à tout moment si une règle de consolidation change.

### Identité : la photo, le fichier, ses copies, ses versions

Trois notions sont distinguées.

| Notion | Définition | Change quand |
|---|---|---|
| **Photo** (`src_asset.id`) | l'objet auquel se rattachent décisions, collections et résultats. Identifiant interne, sans signification | jamais |
| **Fichier** (`content_hash`) | SHA-256 de tous les octets, au format de MediaHub | le fichier est modifié, y compris par un simple ajout de mot-clé |
| **Image** (`image_hash`) | empreinte des seules données d'image, sans les blocs de métadonnées | l'image elle-même est retouchée ou réencodée |

Le chemin n'est qu'un localisateur. S'y ajoutent des **indices faibles**, jamais suffisants seuls : date de prise de vue avec fractions de seconde, appareil et numéro de série, dimensions, nom de fichier d'origine.

L'empreinte d'image est le point nouveau. Proposition : pour les JPEG, un SHA-256 du flux d'image compressé, en sautant les segments de métadonnées ; c'est rapide et indépendant du décodeur. Pour les autres formats, l'empreinte reste vide dans un premier temps. Le Core MediaHub offre un précédent par pixels décodés (`DecodedPixelIdentity`), mais il est coûteux et change si l'on modifie l'orientation EXIF. L'algorithme est nommé dans la valeur stockée, pour pouvoir en changer. Quand l'empreinte manque, la seule conséquence est un rapprochement manuel au lieu d'automatique : le défaut est sûr.

Pour les RAW, digiKam n'écrit pas dans le fichier par défaut : le hachage du fichier reste stable et les tags vont dans un sidecar. **Un changement de sidecar ne touche jamais à l'identité** ; il déclenche seulement une relecture des mots-clés.

| Observation à l'actualisation | Interprétation | Effet |
|---|---|---|
| même chemin, même taille et date | inchangé | rien |
| même chemin, taille ou date différentes | **version modifiée sur place** : tags, note, orientation, retouche | même photo ; décisions et collections conservées ; nouvelle empreinte ajoutée à l'historique ; métadonnées relues ; résultats IA périmés seulement si l'empreinte d'image a changé |
| même chemin, mais image et indices faibles tous différents | fichier remplacé par une autre photo, par exemple un nom réutilisé | l'ancienne photo devient absente, avec ses décisions ; une nouvelle photo est créée |
| chemin disparu ; un seul nouveau fichier de même hachage ; aucune autre photo présente ne le porte | déplacé ou renommé | même photo ; localisateur mis à jour |
| chemin disparu ; un seul nouveau fichier de hachage différent mais de même empreinte d'image | déplacé **et** métadonnées modifiées | même photo ; rapprochement noté dans le journal avec son motif |
| chemin disparu ; plusieurs candidats, ou plusieurs photos disparues pour un même candidat | **ambigu** | aucune fusion ; la photo reste absente avec ses décisions ; les candidats sont proposés dans une file « À rapprocher » et l'utilisateur tranche |
| nouveau fichier dont le hachage ou l'empreinte d'image égale celui d'une photo **présente** | **copie** | nouvelle photo distincte, signalée « copie de… » ; aucune décision héritée automatiquement ; l'interface propose d'appliquer la même décision |
| chemin disparu, aucun candidat | absent | photo marquée absente ; décisions conservées |
| nouveau chemin, empreintes inconnues | nouveau | nouvelle photo |

Précisions :

- **Les copies ne sont pas fusionnées.** La même photo présente dans Librairie et dans Librairie_Amateur donne deux photos reliées par leur empreinte. Les copies se retrouvent par une simple requête, sans IA.
- **Ordre des observations.** Un transfert entre deux bibliothèques peut être vu comme « nouveau fichier ici » avant « fichier disparu là-bas ». Une photo n'est déclarée absente qu'après l'actualisation complète de sa racine. Une copie apparente dont l'original se révèle ensuite disparu est requalifiée en déplacement si elle est unique et ne porte encore aucune décision ; sinon elle passe dans « À rapprocher ».
- **Historique.** `src_fingerprint` garde les empreintes successives d'une photo. Une ancienne sauvegarde du même fichier, avant modification des tags, est ainsi reconnue comme une version antérieure et non comme une inconnue.
- **Sidecars.** `nom.ext.xmp` se rattache au fichier exact. `nom.xmp` se rattache au seul média de même radical ; s'il y en a plusieurs, au RAW, avec une mention d'ambiguïté.
- Le nom de fichier seul n'est jamais utilisé pour rapprocher.

Correspondance avec les autres outils : clé `libraryId:cheminRelatif` pour MediaHub et Timeline, chemin absolu pour Facet, calculés à la demande à partir du localisateur.

### Mots-clés : quatre origines, jamais mélangées

| Origine | Table | Qui l'écrit | Nom dans les règles | Présentation |
|---|---|---|---|---|
| Mots-clés intégrés aux fichiers ou aux sidecars | `src_keyword`, `src_tag` | la lecture des fichiers | `file.tag` | « Mots-clés », l'origine par défaut du navigateur |
| Tags du catalogue digiKam | `dk_tag`, `dk_asset_tag` | l'import explicite d'un instantané | `digikam.tag` | bloc « digiKam », avec la date de l'instantané |
| Tags et suggestions de l'IA | `ai_tag` | une analyse | `ai.tag` | bloc « Assistant IA », avec modèle et confiance, libellé « suggestion » |
| Tags ajoutés dans Culling | `cull_tag` | l'utilisateur | `cull.tag` | bloc « Votre décision » |

Règles de séparation :

- Une règle porte toujours sur une origine nommée. La collection « Architecture » créée depuis le navigateur porte sur `file.tag` : elle ne contient jamais une photo que seule l'IA a étiquetée « architecture ».
- Réunir deux origines demande une règle explicite « l'un ou l'autre ». La collection est alors marquée comme utilisant l'IA, et la barre latérale l'indique.
- Une suggestion IA ne devient un tag de l'utilisateur que par un geste : « retenir cette suggestion ». Elle est alors copiée dans `cull_tag` avec son origine. Rien n'est écrit dans le fichier.
- Un même mot dans deux origines s'affiche deux fois, dans deux blocs. La recherche libre peut chercher partout, mais elle indique pour chaque résultat d'où vient la correspondance.
- **Mots-clés écrits par Facet.** Si un fichier est passé par l'export de Facet, ses mots-clés contiennent des tags IA. Facet y laisse un marqueur de propriété, `facet:KeywordState`. Culling lit ce marqueur et classe ces mots-clés comme « écrits par Facet » (`written_by`), séparés des mots-clés saisis à la main.
- **Notes des fichiers.** Une note `xmp:Rating` lue dans un fichier est une donnée `src_` (`src_file_rating`), distincte des étoiles de Culling (`cull_rating`) et de l'effacement explicite (`cull_rating_clear`). La note affichée suit l'intention Culling, sinon cette lecture. La lecture ne copie pas l'étoile du fichier dans `cull_rating`. « Reprendre la note du fichier » retire seulement l'intention locale. Écrire l'étoile dans le fichier n'est pas fait.

#### Tags hiérarchiques

- Un tag est un **chemin** : une suite de segments, par exemple `Lieux` puis `Architecture`. Les champs hiérarchiques sont découpés selon leur propre séparateur (`/` ou `|` selon le champ, voir 01, section 4).
- Un mot-clé à plat qui contient `/` ou `|` ne crée pas de hiérarchie.
- Deux tags de même nom dans deux branches sont distincts : `Lieux/Architecture` n'est pas `Architecture` à la racine.
- Deux façons de chercher, toutes deux proposées : **par chemin**, descendants inclus par défaut (`Lieux/Architecture` trouve aussi `Lieux/Architecture/Gothique`) ; **par nom**, dans toutes les branches. Le navigateur crée une règle par chemin ; la recherche libre cherche par nom.
- Clé de comparaison : forme Unicode normalisée, espaces réduits, casse ignorée. « Architecture » et « architecture » d'une même origine sont le même tag ; l'orthographe affichée est celle du fichier. Les accents ne sont pas ignorés.

#### Doublons entre champs de métadonnées

Un même tag est souvent écrit dans cinq à huit champs. Consolidation proposée, par photo :

1. chaque champ hiérarchique donne des chemins ; des chemins identiques issus de champs différents n'en font qu'un ;
2. un mot-clé à plat égal à un segment d'un chemin de la même photo est absorbé par ce chemin : il en est la forme abrégée ;
3. un mot-clé à plat sans équivalent hiérarchique devient un tag de premier niveau ;
4. les mots-clés IPTC ne sont utilisés que si le XMP ne contient aucun mot-clé. Leur encodage est moins fiable et leur longueur limitée ; digiKam recommande lui-même de donner la priorité au XMP ;
5. `Exif.Image.XPKeywords` et `Xmp.acdsee.categories` ne sont pas lus dans un premier temps ; ils sont redondants avec les précédents quand digiKam est le rédacteur.

Les valeurs brutes restent dans `src_keyword` : la consolidation peut être refaite sans relire les fichiers, et l'inspecteur peut montrer dans quel champ un mot-clé a été trouvé.

#### Priorité entre image et sidecar

Culling ne connaît pas les réglages de digiKam. Il lit les deux sources et garde les deux.

- **Règle par défaut, champ par champ : le sidecar l'emporte s'il contient le champ.** Dans tous les modes d'écriture de digiKam, un sidecar existant est au moins aussi récent que l'image ; c'est aussi la règle de digiKam quand « lire depuis les sidecars » est coché. Un sidecar écrit par un autre logiciel, sans mots-clés, ne masque pas ceux de l'image.
- Quand les deux sources diffèrent, l'inspecteur le signale et montre ce que contient l'autre.
- La règle se règle par bibliothèque : sidecar prioritaire, image prioritaire, ou réunion des deux. Comme les deux lectures sont conservées, changer de règle ne demande pas de relire les fichiers.
- Deux sidecars pour une même image (`nom.ext.xmp` et `nom.xmp`) : le plus récemment modifié est retenu, l'autre est signalé.

### Personnes

**La présence de noms et de zones de visage dans les photos n'est pas établie.** digiKam ne les écrit dans les fichiers que si l'option « Face Tags » a été activée, et elle ne l'est pas par défaut (voir 01, section 4). Tant que la vérification décrite dans [03-plan.md](03-plan.md), section 5, n'a pas été faite, la section Personnes est une fonction **conditionnelle**. Ce qui suit décrit comment elle fonctionnerait.

#### Niveaux de preuve

| Niveau | Donnée lue | Statut dans Culling |
|---|---|---|
| Zone nommée | région MWG de type visage avec un nom, ou région Microsoft avec nom et rectangle | **personne identifiée**, avec zone |
| Nom sans zone | entrée Microsoft avec nom seul ; champ IPTC « personne représentée » | **personne identifiée**, sans zone |
| Mot-clé sous une branche de personnes | par exemple `People/Camille` | **simple mot-clé**. Il n'entre dans Personnes que si l'utilisateur désigne cette branche comme branche des personnes, et il y est marqué « d'après un mot-clé » |
| Mot-clé quelconque contenant un nom | « Camille » parmi les mots-clés | simple mot-clé ; jamais une personne |
| Zone sans nom | visage détecté non identifié | compté comme visage, pas comme personne |
| Catalogue digiKam, visage confirmé | tag de personne et zone `tagRegion` | personne identifiée, origine digiKam |
| Catalogue digiKam, suggestion | `autodetectedPerson`, `autodetectedFace`, `ignoredFace` | non affiché comme personne ; au plus « à confirmer dans digiKam » |
| Visage détecté par le moteur IA | `ai_result` | bloc « Assistant IA » uniquement |

Deux raisons de ne pas confondre mot-clé et personne. D'abord, un mot-clé ne dit pas que la personne est sur la photo : il peut désigner un auteur, un lieu ou un sujet. Ensuite, le nom de la branche des personnes est traduit par digiKam et modifiable : on ne peut pas la reconnaître automatiquement. Quand digiKam écrit à la fois les tags et les visages, la même personne apparaît sous les deux formes ; la zone nommée prime et le mot-clé n'ajoute pas de doublon.

#### Lecture

- Dans l'image comme dans le sidecar, mêmes règles de priorité que pour les mots-clés.
- Les deux structures, MWG et Microsoft, décrivent en général les mêmes visages. Elles sont rapprochées par nom et par recouvrement des rectangles ; les entrées Microsoft sans rectangle apportent les noms sans zone.
- Un nom est comparé comme un mot-clé : forme normalisée, casse ignorée. Deux orthographes différentes restent deux personnes ; les réunir est un geste de l'utilisateur, stocké côté Culling.

#### Noms sans zone et orientation

- **Retrouver les photos d'une personne ne dépend pas de la géométrie.** La section Personnes repose sur les noms. Les zones ne servent qu'à dessiner un cadre ou à produire un portrait de la personne.
- Les coordonnées sont stockées telles que lues, avec les dimensions de référence (`AppliedToDimensions`) et l'orientation EXIF au moment de la lecture. La conversion vers l'image affichée se fait au rendu.
- digiKam, dans son code actuel, exprime les zones dans le repère de l'image stockée, avant orientation. D'autres logiciels et d'anciennes versions peuvent différer. Contrôle prévu : si les dimensions de référence correspondent à l'image stockée, le repère est connu ; si elles correspondent à l'image tournée, la zone est convertie ; sinon la zone est marquée « géométrie incertaine » et n'est pas dessinée. Le nom reste utilisable dans tous les cas.
- Une image dont l'orientation EXIF change après coup garde ses noms ; ses zones sont recalculées ou marquées incertaines.

#### Réalisation (slice 006, clôturée le 2026-12-02) : écarts avec ce qui précède

Ce que la slice 006 a construit diffère de l'esquisse ci-dessus (détail : `specs/006-people-from-metadata/research.md`, section 11) :

- **deux tables** `src_person` (un nom, sa provenance, `region` valide, invalide ou nom seul) et `src_person_read` (l'état de lecture de la photo), et **aucune colonne de géométrie** : les coordonnées sont lues pour juger la zone, puis oubliées ; une slice qui dessinera les zones relira les fichiers ;
- pas de rapprochement MWG et Microsoft par recouvrement : on compte **par nom, une fois par photo** ;
- section « Personnes » **toujours présente** (état vide ou de lecture), non conditionnelle ;
- HEIC : ImageIO ne rend pas le nom MWG ; la photo porte « Lecture des noms de personnes potentiellement incomplète » et les noms des autres structures et du sidecar sont conservés ; HEIF n'est testé que par une fixture adaptée ; GIF et WebP : sidecars seuls ;
- vérifié sur des **fixtures synthétiques** : la compatibilité avec des fichiers réels de digiKam n'est pas établie.

#### Lecture facultative du catalogue digiKam

À n'envisager que si la vérification montre que les fichiers ne contiennent pas les personnes. Trois voies :

| Voie | Principe | Avantages | Inconvénients |
|---|---|---|---|
| **Écriture par digiKam** | activer dans digiKam l'écriture des tags et des visages, dans les images ou dans des sidecars, puis lui demander de les écrire | les données deviennent portables et lisibles par tout logiciel ; rien à développer de plus dans Culling | c'est une action dans digiKam, hors de Culling ; écrire dans les images modifie tous les fichiers concernés et donc leurs hachages ; écrire dans des sidecars laisse les originaux intacts |
| **Instantané du catalogue** | Culling importe, sur demande, une copie privée du catalogue | aucun fichier modifié ; reprend aussi ce qui n'a jamais été écrit | dépend du schéma interne de digiKam ; à refaire après chaque séance dans digiKam ; ne fonctionne qu'avec un catalogue SQLite |
| Connecteur du fork Facet | passer par le moteur | existe déjà | n'importe que des tags, sans zone ni statut de visage ; exigerait le moteur IA pour une fonction qui ne doit pas en dépendre : **écarté** |

Si l'instantané est retenu, ses règles sont celles que Facet applique déjà à ce catalogue, reprises sans copier de code :

- action explicite, jamais automatique ; refus si digiKam est ouvert ;
- copie du catalogue dans un dossier temporaire, puis ouverture de la copie en lecture seule. Rien n'est créé, modifié ou supprimé à côté du catalogue ;
- correspondance entre racines d'albums digiKam et racines de Culling donnée par l'utilisateur ; aucun rapprochement par nom de fichier seul ;
- tags techniques exclus d'après la propriété `internalTag`, pas d'après leur nom ; personnes reconnues à la propriété `person` ;
- seuls les visages confirmés deviennent des personnes ;
- résultat rangé dans `dk_`, daté ; un nouvel import remplace l'ancien. Les familles `src_`, `cull_` et `ai_` ne sont pas touchées.

### Collections et règles

**Collections manuelles.** `cull_member` est une table d'association : une photo appartient à autant de collections que souhaité, sans copie ni déplacement. Une collection référence des photos, pas des chemins : elle peut traverser plusieurs bibliothèques, et ses membres survivent à un déplacement ou à un disque hors ligne.

**Collections intelligentes.** Une règle est un arbre JSON versionné, compilé en requête SQL :

```json
{ "version": 1, "match": "all", "rules": [
  { "field": "file.tag", "op": "is", "value": ["Lieux", "Architecture"], "descendants": true },
  { "field": "cull.flag", "op": "ne", "value": "reject" },
  { "field": "exif.capture_date", "op": "between", "value": ["2026-07-01", "2026-07-31"] }
]}
```

Une collection intelligente n'est pas une liste enregistrée : c'est une requête évaluée sur le catalogue. Après une actualisation, une nouvelle image qui porte le mot-clé y apparaît donc d'elle-même, et une image dont le mot-clé a été retiré en sort. Les compteurs de la barre latérale suivent par observation de la base.

| Famille | Champs | Disponibilité |
|---|---|---|
| Fichier | bibliothèque, dossier, année et mois, nom, type, taille, présence d'une copie | toujours |
| Dates et prise de vue | date, appareil, objectif, ISO, ouverture, vitesse, focale, dimensions | après lecture locale |
| Décisions de Culling | décision, étoiles, appartenance à une collection, tag ajouté dans Culling | toujours |
| Mots-clés des fichiers | chemin de tag, nom de tag, note du fichier | après lecture locale |
| Personnes | nom, avec ou sans zone, nombre de personnes | si les données existent |
| digiKam | tag, personne | si un instantané a été importé |
| **IA** | netteté, exposition, score, visages détectés, meilleur d'une série, groupe de similarité, tag IA | seulement après analyse |

Les cinq premières familles ne dépendent d'aucun moteur. Une collection contenant au moins un champ `ai.` est marquée `uses_ai` ; l'interface la signale et indique combien de photos attendent une analyse.

### Données absentes ou périmées

- Une photo absente n'est jamais supprimée du catalogue tant qu'elle porte une décision ou une appartenance ; la purge est une action explicite.
- Chaque résultat dérivé enregistre l'empreinte de son entrée. Pour un résultat IA, c'est l'empreinte d'image quand elle existe : une modification de tags ne le périme donc pas.
- Les règles s'évaluent en logique à trois valeurs : vrai, faux, inconnu. Une photo non analysée ne satisfait pas une règle IA ; elle est comptée à part, « en attente d'analyse ».
- Les mots-clés d'une photo hors ligne restent ceux de la dernière lecture, avec sa date.

### Décisions sans modifier les originaux

Les décisions vivent uniquement dans `cull_decision`, avec un journal `cull_event` pour l'annulation et l'audit. Elles n'écrivent aucun fichier, ni fichier annexe à côté d'eux. L'écriture de la note dans un JPEG ou un HEIC pris en charge est l'exception de la section 4 : elle ne transporte pas une décision. Un export XMP des décisions resterait une décision explicite nouvelle.

## 7. Réutilisation du moteur Facet

Le moteur est facultatif et arrive après le premier parcours utile. Les mots-clés et les personnes ne passent pas par lui.

### Par fonction

| Fonction | Modules Facet | Dépendances | Couplage | Réutilisable directement | Adaptation nécessaire | Modèles et redistribution |
|---|---|---|---|---|---|---|
| Métadonnées | `utils/image_loading.py:1631`, `:1007` ; `processing/scorer.py:2815` ; `exiftool/` | rawpy, Pillow, pillow-heif, exifread ; binaire exiftool facultatif | moyen : méthode de la classe de notation | chargement d'image en entrée des autres passes | aucune : **ne pas réutiliser**, ImageIO suffit côté Swift | aucun |
| Qualité technique | `analyzers/technical.py:82` | OpenCV, NumPy | moyen : seuils lus dans la configuration | oui, par la CLI | export des mesures | aucun |
| Esthétique | `models/model_manager.py:106`, `processing/multi_pass.py:272`, `models/pyiqa_scorer.py:1-5`, `models/qrealign_native.py:1-16` | PyTorch, open-clip, transformers, pyiqa | fort : profils mémoire, politique de licences, passes multiples, écriture en base | oui, par la CLI | choix du profil ; export | TOPIQ et LIQE : usage non commercial ; tête CLIP-MLP : incertain ; Q-ReAlign : Apache-2.0 |
| Visages | `analyzers/face.py:27` ; `faces/clusterer.py:1-5` ; `analyzers/face_permissive.py:1-14` | InsightFace, onnxruntime, MediaPipe | moyen à fort ; regroupement en personnes après analyse, sur la base | oui, par la CLI | export des visages ; cache de modèles figé dans `~/.insightface` (`face.py:72`) | buffalo_l : recherche non commerciale ; YuNet (MIT) et SFace (Apache-2.0) en mode commercial |
| Similarité | `utils/duplicate.py:142` ; `api/similarity_groups.py:169` | imagehash, NumPy, PyTorch | fort : lit et écrit la base | oui, par la CLI | export des groupes ; les embeddings restent dans la base du moteur | OpenCLIP ViT-L-14 (MIT) ou SigLIP 2 (Apache-2.0) |
| Séries | `processing/scorer.py:3267` ; `utils/selection.py:31`, `:73` ; `processing/burst_score.py:31` | NumPy | fort : passe globale sur la table des photos | oui, par la CLI | export des groupes et du meilleur cliché | aucun pour le regroupement ; le meilleur cliché est choisi d'après le score global `aggregate`, donc d'après le profil de modèles |

Trois conséquences :

1. Similarité et séries sont des **passes globales sur la base Facet**. Elles exigent que toutes les photos d'une séance soient dans la même base : une base privée par racine convient ; l'analyse fichier par fichier ne suffit pas.
2. Le moteur identifie les photos par **chemin absolu**. L'adaptateur traduit entre `asset_id` et chemin à chaque tâche ; si un point de montage change, la base privée du moteur est un cache qu'on peut reconstruire.
3. **Modèles** : aucun poids n'est inclus dans l'application ; ils sont téléchargés depuis leur source à l'installation du moteur. Le profil par défaut de Facet repose sur des modèles dont l'usage est restreint. Le choix du profil dépend de l'usage prévu, et non du seul fait de diffuser l'application : voir [03-plan.md](03-plan.md), section 7.

La reconnaissance faciale de Facet n'est pas nécessaire à la section Personnes, qui s'appuie sur les données existantes. Elle resterait une extension, et ses résultats resteraient dans la famille `ai_`.

### Trois façons d'intégrer le moteur

| Approche | Avantages | Inconvénients |
|---|---|---|
| **Sous-processus Python isolé, piloté par Swift** | utilise Facet sans le modifier ; progression, annulation et reprise existent déjà ; isolation complète ; moteur facultatif | environnement Python volumineux ; lecture des résultats à travers un adaptateur ; démarrage lent des modèles |
| Service local (serveur Facet) | modèles gardés en mémoire ; API riche | API non versionnée et authentifiée ; port réseau ouvert ; cycle de vie d'un serveur à gérer ; couplage fort au modèle de la galerie |
| Extraction progressive de composants | à terme, pas de Python | réécriture ; divergence avec l'amont, qui publie environ deux versions par semaine ; les passes globales dépendent de la base |

### Solution principale recommandée

**Sous-processus isolé avec adaptateur.**

- Un environnement privé, sous le dossier Application Support de Culling : interpréteur et paquets, Facet à une version épinglée, modèles, configuration générée par Culling, base Facet privée. L'isolation repose sur des réglages existants : `--db`, `--config`, `FACET_MODELS_DIR`, `HF_HOME`, `TORCH_HOME`, `FACET_LICENSING_MODE`.
- Un **adaptateur Python court**, maintenu dans le dépôt de Culling, seul à connaître Facet. Il lance la CLI Facet non modifiée, relaie la progression, puis lit la base privée du moteur en lecture seule et émet les résultats dans le format du contrat.
- Swift ne voit que le contrat. Il n'ouvre jamais une base Facet.
- Le moteur est une **dépendance facultative** : sans lui, l'application fonctionne entièrement, hors champs `ai.`.

Pourquoi ne pas lire directement une base Facet depuis Swift :

- **Schéma** : la version déclarée reste à 1 et le schéma évolue par ajout de colonnes (`db/schema.py:1426-1466`) ; rien ne signale une rupture à un lecteur externe.
- **Accès simultanés** : une analyse écrit par lots pendant toute sa durée et tient un verrou de bibliothèque ; un lecteur concurrent peut ralentir les points de contrôle du journal.
- **WAL** : ouvrir en lecture seule une base en mode WAL n'est pas neutre. Facet le documente et préfère une copie privée cohérente pour lire le catalogue digiKam (`processing/sqlite_readonly.py:1-36`).
- **Réponse retenue** : seul l'adaptateur, livré avec la version épinglée de Facet, lit la base **privée** du moteur, une fois l'analyse terminée, donc sans écrivain concurrent. La base du Facet personnel n'est jamais ouverte, même en lecture.

Limite d'isolation connue : InsightFace range ses poids dans `~/.insightface`, chemin figé dans le code. Lancer le moteur avec un dossier personnel dédié le contourne probablement ; à vérifier au prototype. Le mode commercial n'utilise pas InsightFace.

L'extraction de composants reste pertinente plus tard, et seulement pour ce qui est simple et sans modèle, par exemple une mesure de netteté native. Elle se brancherait derrière le même contrat, comme second fournisseur.

## 8. Contrats versionnés

### Contrat de lecture MediaHub, version 1

- Entrées : `.mediahub/library.json` (seul `libraryId` est requis) et `.mediahub/registry/index.json`, formats `1.0` et `1.1`.
- Garanties prises par Culling : lecture seule ; aucune création de fichier ; tolérance aux champs inconnus ; toute version non reconnue écarte l'index, sans erreur bloquante.
- Rien n'est demandé à MediaHub : le contrat décrit ce qui existe déjà.

### Contrat de lecture des métadonnées, version 1

- Entrées : paquet XMP embarqué, mots-clés IPTC, sidecars `nom.ext.xmp` et `nom.xmp`.
- Champs lus : les quatre premiers champs hiérarchiques de digiKam, `dc:subject`, les mots-clés IPTC en repli, `xmp:Rating`, les régions MWG et Microsoft, le champ IPTC des personnes représentées, le marqueur `facet:KeywordState`.
- Garanties : lecture seule ; valeurs brutes conservées avec leur champ et leur source ; un champ inconnu ou mal formé est ignoré et signalé, sans interrompre la lecture.
- La liste des champs est versionnée : en ajouter un déclenche une relecture, pas une migration des décisions.

### Contrat moteur, version 1

Transport : Culling crée un dossier de tâche, lance l'adaptateur, lit des événements JSON Lines sur la sortie standard. Les résultats sont aussi écrits dans un fichier du dossier de tâche, pour survivre à un arrêt de l'application.

```text
→ tâche     { protocol: "1.0", job_id, analyses: ["technical","bursts",…],
              items: [{ asset_id, path, fingerprint: { size, mtime, sha256? } }] }

← hello     { protocol, adapter_version, engine: { name, version, commit },
              licensing_mode, capabilities: […],
              models: [{ id, version, licence, commercial }] }
← progress  { job_id, phase, current, total, asset_id? }
← result    { job_id, asset_id, kind, values, model: { id, version },
              input_fingerprint, computed_at }
← group     { job_id, kind, members: [{ asset_id, rank, is_lead }] }
← error     { job_id, asset_id?, stage, code, message, retryable }
← done      { job_id, status: completed|cancelled|failed, counts }
```

| Exigence | Mécanisme du contrat | Appui existant dans Facet |
|---|---|---|
| Progression | événements `progress` | lignes `@FACET_PROGRESS` |
| Erreurs | événements `error` par photo, sans interrompre la tâche | table `scan_failures` |
| Annulation | signal d'interruption ; `done` avec `cancelled` | exécution `interrupted`, code 130 |
| Reprise | relancer la même tâche ; les éléments déjà traités sont sautés | `--resume`, photos déjà en base |
| Provenance | `engine`, `model` et `input_fingerprint` sur chaque résultat | `scoring_model`, `config_version`, `scanned_at` |
| Compatibilité | `hello` annonce protocole et capacités ; version majeure inconnue : le moteur est désactivé, l'application continue | sans objet |

### Les décisions manuelles ne sont jamais écrasées

- Séparation physique : une actualisation ne touche que `src_` ; un import digiKam ne touche que `dk_` ; une analyse ne touche que `ai_`.
- Une nouvelle analyse remplace les lignes `ai_result` de même photo et de même nature ; l'ancienne exécution reste dans `ai_run`.
- Une suggestion, qu'elle vienne de l'IA, d'une note de fichier ou de digiKam, ne devient une décision que par une action de l'utilisateur, journalisée avec son origine.
- Test permanent : après toute actualisation, tout import ou toute analyse, les tables `cull_` doivent être strictement identiques.

### Suivre les évolutions sans copier de code

| Projet | Mécanisme |
|---|---|
| MediaHub | aucun code repris : un décodeur de deux fichiers. Paquet de tests de contrat facultatif contre une révision épinglée du Core, sur des bibliothèques synthétiques qu'il écrit lui-même. |
| digiKam | aucun code repris : lecture de schémas XMP publics. Fixtures synthétiques, puis vérification sur un échantillon représentatif. L'import d'instantané, s'il est retenu, contrôle la présence des tables et des colonnes attendues et refuse le reste. |
| Facet | aucun code copié : version épinglée dans un fichier de verrouillage (étiquette, commit, sommes de contrôle des modèles). Seul l'adaptateur change lors d'une montée de version. Des tests de contrat sur images synthétiques décident si une nouvelle version peut être adoptée. |
| Timeline | aucune dépendance. |

Aucune refonte des projets existants n'est nécessaire. Les améliorations possibles côté MediaHub, Timeline et Facet sont listées comme propositions ultérieures dans [03-plan.md](03-plan.md).

## 9. Limites de cette étude

- **La présence de mots-clés, de noms et de zones de visage dans les photos réelles n'a pas été vérifiée.** Aucune photo, aucun sidecar et aucun catalogue digiKam n'a été ouvert.
- La lecture des régions XMP par ImageIO est une hypothèse : aucun essai n'a été exécuté, même sur données synthétiques.
- Les informations sur digiKam décrivent le code actuel de la branche principale. La version installée, ses réglages et le comportement des versions antérieures qui ont pu écrire les fichiers ne sont pas connus.
- L'empreinte d'image est une proposition : son coût, sa stabilité et sa couverture par format restent à mesurer.
- Aucune mesure de performance n'a été faite : les seuils cités sont des cibles à étalonner.
- Le moteur Facet n'a pas été exécuté ; le comportement réel sur Apple Silicon, les durées et la mémoire restent à mesurer.
- L'interaction entre sandbox, sous-processus Python et disque externe n'a pas été vérifiée.
- Les licences sont rapportées telles que les projets les déclarent. Ce n'est pas un avis juridique.
- `/Applications/Facet.app`, les bibliothèques réelles et les fichiers `.mediahub/` réels n'ont pas été examinés.
