# Architectures candidates, recommandation et repli

Date : 2026-12-08. Proposition d'étude. Rien n'est construit.

Les faits sur les modèles, les moteurs et les index sont dans [02-modeles-moteurs-index.md](02-modeles-moteurs-index.md). Le fonctionnement détaillé (analyse de fond, filtres, interface) est dans [04-fonctionnement-et-experience.md](04-fonctionnement-et-experience.md).

## 1. Socle commun aux trois architectures

Ces règles ne dépendent ni du moteur ni de l'index.

| Règle | Contenu |
|---|---|
| Deux encodeurs, un espace | Un encodeur d'image et un encodeur de texte issus du **même** point de contrôle. Un vecteur d'image et un vecteur de texte ne se comparent que dans cet espace. |
| Espace vectoriel identifié | Un identifiant unique décrit : modèle et révision, recette de conversion, précision des poids, prétraitement, dimension. Deux vecteurs d'identifiants différents ne sont jamais comparés. |
| Unité analysée | Le fichier (`src_asset`). Un vecteur au plus par fichier et par espace. |
| Vecteurs normalisés | Norme 1. La similarité est un produit scalaire. |
| Donnée dérivée | Un vecteur se recalcule. Il n'est ni une décision, ni un mot-clé, ni une note. Famille `ai_`. |
| Lecture seule | L'analyse lit les fichiers. Elle n'écrit rien dans un dossier de photos. |
| Aucun réseau | Ni pendant l'analyse, ni pendant la recherche. Le sandbox actuel, sans droit réseau, est conservé. |
| Pas de modèle génératif | Aucune légende produite, aucune traduction, aucun modèle de langage. |

## 2. Architecture A : native, recherche exacte

Core ML pour les deux encodeurs. Vecteurs rangés dans un fichier SQLite séparé du catalogue. Classement par balayage exact en mémoire avec Accelerate. Aucune dépendance tierce nouvelle pour le moteur, le stockage et le balayage. Le découpage en jetons reste une hypothèse : écriture propre, ou bibliothèque maintenue si l'égalité des jetons l'exige ([02](02-modeles-moteurs-index.md), section 3.2).

```mermaid
flowchart TB
    PACK[["Paquet de modèle<br/>importé une fois"]]
    PHOTOS[("Dossiers de photos<br/>lecture seule")]

    subgraph APP["MediaHubCulling.app · sandbox · sans droit réseau"]
        direction TB
        UI["Champ de recherche<br/>mode Contenu"]
        MODEL["AppModel<br/>vue · filtres · classement"]

        subgraph MEDIA["CullingMedia"]
            IDX["Analyse de fond<br/>lots · annulation · pause"]
            DEC["ImageDecoder<br/>ImageIO"]
            EI["Encodeur d'image<br/>Core ML"]
            ET["Jetons + encodeur de texte<br/>Core ML"]
            SCAN["Balayage exact<br/>Accelerate"]
        end

        subgraph CORE["CullingCore"]
            CAT[("catalog.sqlite<br/>inchangé")]
            VEC[("Stockage sémantique<br/>fichier SQLite séparé")]
        end
    end

    PACK --> EI
    PACK --> ET
    PHOTOS --> DEC --> EI --> IDX --> VEC
    CAT -- "photos à analyser" --> IDX
    UI --> MODEL --> ET --> SCAN
    VEC -- "matrice de la bibliothèque" --> SCAN
    CAT -- "vue et filtres" --> MODEL
    SCAN -- "scores" --> MODEL --> UI
```

Une requête, de la validation à la grille :

```mermaid
sequenceDiagram
    participant U as Utilisateur
    participant M as AppModel
    participant T as Encodeur de texte
    participant S as Balayage exact
    participant V as Stockage sémantique

    U->>M: valide « un chien qui court sur une plage »
    M->>T: texte
    T-->>M: vecteur de requête normalisé
    M->>S: vecteur + identifiants de la vue filtrée
    alt matrice absente ou périmée
        S->>V: vecteurs de la bibliothèque, espace actif
        V-->>S: matrice contiguë
    end
    S-->>M: scores des identifiants autorisés
    M->>M: entrées présentées, classement, coupe à 200
    M-->>U: grille classée par proximité
```

La coupe porte sur les entrées présentées, pas sur une liste de fichiers ensuite regroupés. Le détail des couples, des filtres et des cibles est dans [04](04-fonctionnement-et-experience.md), section 2.

### 2.1 À quel catalogue appartient le fichier

Le fichier sémantique ne vit pas dans `catalog.sqlite`. Les vecteurs y sont rangés par l'identifiant entier de la photo (`src_asset.id`). Dans un même fichier de catalogue, cet identifiant est `AUTOINCREMENT` : un identifiant supprimé n'est pas réattribué (`Catalog.swift`, migration `v2-cull-decision`). Cela empêche, dans ce fichier-là, qu'une décision orpheline se rattache à une autre photo. Cela n'identifie pas le catalogue. Un autre `catalog.sqlite`, restauré ou recréé, peut donner les mêmes entiers à d'autres photos.

Le catalogue n'a pas aujourd'hui d'identifiant d'instance. Proposition : en créer un, une fois, au hasard, le conserver dans le catalogue, et le recopier dans le fichier sémantique. Le chemin du catalogue n'est pas cet identifiant. Une restauration, un remplacement ou une copie gardent souvent le même chemin.

À l'ouverture, si les deux identifiants diffèrent, ou si l'un des deux manque, aucun vecteur n'est servi. Le fichier sémantique n'est pas effacé pour autant : il peut encore appartenir au catalogue précédent. Un fichier sémantique sans identifiant n'est pas adopté.

| Événement | Ce qui est vrai | Conséquence |
|---|---|---|
| Restauration d'un `catalog.sqlite` plus ancien, même identifiant d'instance | Les entiers désignent les mêmes photos que dans cet instantané. | Un vecteur n'est servi que s'il concorde encore avec la taille, la date et l'espace. Les vecteurs dont la photo n'est plus dans l'instantané sont orphelins : non servis. Ils ne sont purgés qu'après une découverte complète. Les photos de l'instantané sans vecteur concordant sont à analyser. |
| Restauration du seul fichier sémantique, même identifiant | Les identifiants du catalogue vivant n'ont pas été réattribués. | Même règle de concordance. Un vecteur qui ne correspond plus à la taille ou à la date actuelle n'est pas servi. |
| Recréation du catalogue | Nouvel identifiant d'instance. Les entiers recommencent. | L'ancien fichier sémantique n'est pas ouvert pour servir. Rien n'est réattaché. L'analyse repart de zéro. |
| Remplacement de `catalog.sqlite` par un autre catalogue, même dossier | Identifiant différent, ou absent. | Aucun vecteur de l'ancien fichier n'est servi. L'ancien fichier reste sur le disque tant qu'on ne le retire pas explicitement. Le nouveau catalogue a son propre fichier. |
| Catalogue d'avant l'introduction de l'identifiant | Rien à comparer. | On crée l'identifiant. On ne le recopie pas dans un fichier sémantique déjà là : ce fichier n'est pas adopté. |

### 2.2 Reprise quand les deux fichiers divergent

Aucune transaction n'engage les deux fichiers ensemble. Chacun est commis de son côté. La reprise ne suppose pas le contraire.

Le catalogue fait autorité sur l'existence des photos, leur taille, leur date et leur disponibilité. Le fichier sémantique fait autorité sur les vecteurs déjà commis. Un vecteur est servi seulement si l'identifiant de catalogue correspond, la photo existe, la taille et la date enregistrées avec le vecteur sont celles du catalogue, et l'espace est celui de la requête.

| Moment de l'interruption | État laissé | Reprise |
|---|---|---|
| Pendant l'écriture d'un lot, avant le commit du fichier sémantique | Le lot est absent. Les lots déjà commis restent entiers. | La requête « à analyser » refait ce lot. Pas de vecteur partiel : une transaction par lot, dans ce fichier seul. |
| Après ce commit | Le vecteur est durable. Le catalogue n'a pas de drapeau miroir à écrire. « À analyser » se déduit : pas de vecteur concordant. | Rien à rejouer pour ce lot. |
| La découverte a changé la taille ou la date, le vecteur n'est pas encore recalculé | L'ancien vecteur ne concorde plus. | Il n'est pas servi. La photo est à analyser. On ne l'efface pas avant d'avoir commis le nouveau, dans le fichier sémantique seul. |
| La photo a quitté le catalogue, le vecteur est encore là | Identifiant orphelin. Dans ce catalogue, l'entier ne sera pas réattribué. | Non servi. Purge après une découverte complète, dans le fichier sémantique. |
| Le vecteur a été effacé, la photo est encore au catalogue | Pas de vecteur. | La photo est à analyser. Ce trou est préférable à un vecteur servi pour une autre photo. |
| Le processus s'arrête, la matrice est en mémoire | La mémoire disparaît avec le processus. | Au relancement, la matrice est relue, puis passée par la règle de service. Un compteur de génération, avancé dans la même transaction que le lot, dit si une matrice encore en mémoire est périmée. Ce compteur ne lie pas les deux fichiers. |

On n'écrit pas dans le catalogue un drapeau « cette photo est analysée » comme seule marque. Ce drapeau pourrait être commis sans le vecteur, ou l'inverse. La reprise lirait alors un trou, ou un reste. La concordance, lue dans les deux fichiers, est la reprise.

## 3. Architecture B : native, index approché

Même chaîne que A. Un index de voisins approchés remplace le balayage. Les vecteurs restent la source ; l'index se reconstruit à partir d'eux.

État des bibliothèques au 2026-12-08 ([02](02-modeles-moteurs-index.md), section 4) : USearch 2.26.6 fournit un paquet Swift pour macOS 12 et plus, avec filtrage par prédicat. Sa branche principale prépare une version 3 qui exige macOS 26 ; l'avenir de la série 2 est inconnu. `sqlite-vec`, dans sa version stable, ne fait qu'un balayage exhaustif.

```mermaid
flowchart LR
    Q["Vecteur de requête"] --> ANN["Index approché<br/>fichier par bibliothèque et par espace"]
    F["Identifiants de la vue filtrée"] -. "prédicat pendant le parcours" .-> ANN
    VEC[("Vecteurs<br/>source de vérité")] -- "construction, reconstruction" --> ANN
    ANN --> K["k voisins approchés"]
    K --> R["Rescorage exact facultatif"]
    VEC --> R
    R --> OUT["Classement"]
```

## 4. Architecture C : moteur portable

Même stockage et même balayage que A. ONNX Runtime remplace Core ML pour l'inférence, avec des modèles ONNX déjà exportés. Le fournisseur d'exécution Core ML d'ONNX Runtime peut déléguer une partie du calcul.

État au 2026-12-08 ([02](02-modeles-moteurs-index.md), section 3.4) : aucun paquet Swift officiel n'a été trouvé. L'intégration passerait par la bibliothèque C, à embarquer et à signer.

```mermaid
flowchart LR
    PACK[["Paquet de modèle<br/>fichiers ONNX"]] --> ORT["ONNX Runtime<br/>bibliothèque tierce embarquée"]
    ORT -- "délégation partielle possible" --> CML["Core ML"]
    ORT -- "le reste" --> CPU["Processeur"]
    ORT --> VEC[("Stockage sémantique")]
    VEC --> SCAN["Balayage exact"]
```

## 5. Comparaison

| Critère | A : native exacte | B : native approchée | C : moteur portable |
|---|---|---|---|
| Dépendance tierce ajoutée | aucune pour le moteur et le balayage ; jetons encore ouverts | une bibliothèque C++ d'index | une bibliothèque d'inférence |
| Binaire à signer en plus | non | oui, selon l'intégration | oui |
| Travail de conversion du modèle | oui, à faire et à valider | oui | non, si un export existe |
| Classement | exact | approché, à mesurer | exact |
| Filtres de l'application | toujours respectés, sans perte | dépend du filtrage pendant le parcours | toujours respectés |
| 10 000 photos | largement suffisant | superflu | largement suffisant |
| 100 000 photos | suffisant selon l'estimation, à mesurer | superflu selon l'estimation | comme A |
| 1 million de photos | à mesurer ; mémoire et chargement sont les limites | conçu pour cela | comme A |
| Suppressions et mises à jour | une ligne SQLite | entretien de l'index | comme A |
| Double stockage | non | oui : vecteurs et index | non |
| Neural Engine | possible, non garanti | comme A | incertain, délégation partielle |
| Mac Intel | sans Neural Engine ; débit inconnu | comme A | pas d'archive macOS Intel dans la version 1.32.0 |
| Complexité d'ensemble | la plus faible | la plus forte | moyenne |

## 6. Recommandation principale : l'architecture A

Avec un modèle multilingue de la famille SigLIP 2, taille « base », sous réserve de la preuve de concept ([06](06-preuve-de-concept.md)).

### Pourquoi elle convient à MediaHub

1. **Aucune dépendance nouvelle, sous l'hypothèse du découpage en jetons.** GRDB est aujourd'hui la seule dépendance tierce. Core ML, Accelerate et ImageIO font partie du système. Le moteur, le stockage et le balayage n'ajoutent rien à signer. Si l'égalité des jetons ne peut pas être obtenue sans bibliothèque, cette hypothèse tombe : c'est le repli déjà prévu plus bas, pas un autre moteur.
2. **Le sandbox ne change pas.** L'application n'a aucun droit réseau. « Aucun envoi » est alors garanti par le système, pas seulement par notre code.
3. **Le catalogue ne change pas.** Les vecteurs vivent dans un fichier à part. Aucune migration de `catalog.sqlite`. Supprimer ce fichier retire la fonction sans laisser de trace.
4. **Elle prolonge des mécanismes éprouvés.** L'analyse suit le patron de `KeywordIndexer` (lots, annulation, progression). La provenance suit celui d'`ai_technical` (identifiant de modèle, de paramètres, taille et date d'entrée).
5. **Les filtres existants s'appliquent sans perte.** `recomputeDisplayedPhotos` calcule déjà en mémoire l'ensemble filtré. Un classement exact sur cet ensemble respecte la vue, les décisions, les étoiles, les mots-clés, le nom et le format, quel que soit le degré de sélectivité.
6. **Elle correspond à l'échelle éprouvée de l'application.** La grille est mesurée jusqu'à 50 000 photos synthétiques, et toutes les photos d'une bibliothèque sont en mémoire. Un index approché résoudrait un problème que l'application ne rencontre pas encore.
7. **Le français est natif.** Le modèle est entraîné en plusieurs langues. Aucune traduction, ni locale ni externe.
8. **Elle reste réversible.** Les encodeurs se placent derrière un protocole, comme `KeywordIndexing`. Passer à C ou ajouter B ne change ni les vecteurs stockés ni l'interface.

### Ce qu'elle coûte

- Une conversion Core ML à réaliser et à valider nous-mêmes, puis à refaire à chaque changement de modèle.
- Un découpage en jetons à reproduire exactement en Swift.
- Un paquet de modèle de plusieurs centaines de mégaoctets, dont l'essentiel tient à l'encodeur de texte.
- Une première analyse longue sur une grande bibliothèque.

## 7. Solutions de repli

Chaque repli répond à un échec précis de la preuve de concept. Ils sont indépendants.

| Si la preuve montre | Repli | Ce qui ne change pas |
|---|---|---|
| Conversion Core ML infidèle ou trop lente | Architecture C : ONNX Runtime | stockage, balayage, interface |
| Latence hors seuil à la taille cible | Matrice 8 bits, puis architecture B | encodeurs, vecteurs stockés, interface |
| Chargement de la matrice trop lent | Fichier plat projeté en mémoire à la place des BLOB SQLite | encodeurs, interface |
| Paquet trop gros | Poids en 8 bits. À défaut, UForm3 multilingue, plus petit, de qualité publiée plus basse. | architecture |
| Débit d'analyse trop bas | Variante à patch 32 de la même famille : quatre fois moins de jetons d'image, même taille sur disque. | architecture |
| Qualité insuffisante en français | mSigLIP base, seul candidat de cette taille dont le français est chiffré par un tiers. Puis un modèle plus gros. À défaut : ne pas ouvrir de slice. | architecture |
| Jetons impossibles à reproduire exactement | Bibliothèque de jetons tierce, ou architecture C avec ses extensions | stockage, balayage |

## 8. Alternatives écartées

| Alternative | Raison |
|---|---|
| Facet en sous-processus Python (`docs/02`, section 7) | Pile PyTorch de plusieurs gigaoctets, modèle de 4,5 Go, installation Python. Contraire à « léger » et à « simple à distribuer ». La voie Python a déjà été écartée pour la slice 013. |
| Vision d'Apple seul | Ses empreintes d'image n'ont pas d'encodeur de texte. Elles permettent « images semblables », pas une requête écrite. |
| MLX | Puces Apple uniquement. Construction finale par Xcode, alors que MediaHub se construit par `swift build`. Modèle à réécrire en Swift. Aucun avantage concret trouvé. Voir [02](02-modeles-moteurs-index.md), section 3.5. |
| Modèle de langage ou de légendes | Un encodeur texte et image suffit. Un modèle génératif coûte beaucoup plus, pour un bénéfice non démontré ici. |
| Traduction du français vers l'anglais | Exclue par la demande si elle est externe. En local, elle ajoute un second modèle et ses erreurs. |
| Téléchargement du modèle par l'application | Exige d'ajouter le droit réseau au sandbox. Voir la section 10. |
| Base vectorielle dédiée, en service | Un processus de plus, pour une taille que SQLite et un balayage couvrent. |
| Vecteurs dans `catalog.sqlite` | Possible. Écarté pour ne pas mêler des gigaoctets recalculables aux décisions, et pour éviter toute migration. Reste une option si un seul fichier est préféré. |
| Modèle anglais seulement | Ne répond pas au français. |
| Modèles compacts d'Apple (MobileCLIP) | Poids réservés à la recherche non commerciale par leur licence actuelle. Anglais seulement. |

## 9. Conditions qui changeraient le choix

| Condition | Conséquence |
|---|---|
| Cible d'un million de photos dans une même bibliothèque | Architecture B à instruire. Et d'abord un travail sur l'application elle-même, non mesurée à cette taille. |
| Recherche dans toutes les bibliothèques à la fois | L'application ne charge qu'une bibliothèque. Changement de modèle de données, hors de cette étude. |
| Mac Intel à prendre en charge | Débit sur processeur seul à mesurer. Peut imposer un modèle plus petit, ou exclure ces machines de l'analyse. |
| Budget disque du modèle inférieur à 375 Mo environ | SigLIP 2 base ne tient plus, même en 8 bits. Reste UForm3 multilingue, vers 200 Mo, de qualité publiée plus basse. |
| Anglais seul accepté | Des encodeurs anglais plus petits sous licence permissive deviennent candidats. Ceux d'Apple restent exclus par leur licence. |
| Distribution publique à des personnes non techniques | Modèle embarqué dans l'application plutôt qu'importé. |
| Apple publie une interface d'embeddings texte et image | Plus de modèle à distribuer. À réévaluer entièrement. Aucune n'a été trouvée à ce jour. |
| La cible minimale passe à macOS 27 | Core AI, le nouveau cadre d'Apple, devient accessible. À comparer à Core ML. |
| Besoin limité à « photos semblables » | Vision suffit, sans modèle tiers. Autre fonction, autre étude. |

## 10. Distribution du modèle

### Téléchargement et inférence : deux moments distincts

| Moment | Qui | Ce qui circule sur le réseau | Ce qui ne circule jamais |
|---|---|---|---|
| Préparation du paquet | la personne qui construit, sur sa machine, hors de l'application | les poids publics du modèle et les outils de conversion, depuis leurs dépôts | photo, vignette, métadonnée, requête, vecteur |
| Obtention du paquet | l'utilisateur, hors de l'application | le paquet de modèle, s'il n'est pas embarqué | idem |
| Analyse et recherche | l'application | **rien** | tout reste sur la machine |

Le dépôt qui héberge les poids voit qu'un modèle public est téléchargé. Il ne reçoit rien de la photothèque.

### Trois façons de fournir le modèle

| Critère | Embarqué dans l'application | Importé par un geste explicite | Téléchargé par l'application |
|---|---|---|---|
| Droit réseau dans le sandbox | non | non | **oui** |
| Garantie système « aucun envoi » | conservée | conservée | perdue : elle repose alors sur notre code |
| Taille de l'application | plusieurs centaines de Mo de plus | inchangée | inchangée |
| Chaque construction et installation | copie et signe le modèle | rien | rien |
| Hors ligne après installation | oui | oui | oui, après le premier téléchargement |
| Changement de modèle | nouvelle version de l'application | nouveau paquet, application inchangée | à distance |
| Geste demandé à l'utilisateur | aucun | choisir un fichier une fois | accepter un téléchargement |
| Intégrité | couverte par la signature | empreinte vérifiée contre une liste compilée dans l'application | empreinte à vérifier, reprise à gérer |
| Poids dans le dépôt git | à éviter dans les deux cas | à éviter | sans objet |
| Hébergement à maintenir | non | non, pour un usage personnel | oui |

**Proposition** : l'import explicite.

- L'application reste légère, et ses scripts de construction ne changent pas.
- Le sandbox reste sans réseau.
- Le modèle survit aux mises à jour de l'application. Reconstruire l'application ne déclenche aucune nouvelle analyse.
- Le sélecteur de fichier du système suffit : il donne déjà un accès en lecture au fichier choisi.
- L'application vérifie l'empreinte, copie le paquet dans son dossier privé, puis affiche le nom du modèle, sa version et sa licence.

Le modèle embarqué devient préférable pour une distribution publique. Le téléchargement intégré n'est proposé dans aucun cas tant que la garantie « aucun réseau » est voulue.
