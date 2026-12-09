# Matrice modèles × moteurs × stockage et index

Date de collecte : 2026-12-08. Recherche documentaire seulement. Aucun poids téléchargé, rien d'installé, aucun essai exécuté.

## 1. Comment lire les chiffres

| Mention | Sens |
|---|---|
| **publié** | Chiffre d'un article, d'une fiche de modèle ou d'un dépôt officiel. Ce n'est pas une mesure de MediaHub. |
| **tiers** | Chiffre d'un dépôt communautaire. Non vérifié. |
| **calcul** | Arithmétique faite pour cette étude, à partir de tailles publiées. |
| **inconnu** | Non trouvé sur une source primaire. Rien n'est supposé à la place. |

Aucune mesure de notre application ne figure dans ce document.

Les sources sont en section 7 : `[M…]` pour les modèles, `[X…]` pour les moteurs d'exécution, `[I…]` pour les index.

## 2. Modèles

### 2.1 Candidats multilingues sous licence permissive

Tailles en mégaoctets décimaux. La colonne « 32 bits » est la taille du fichier de poids listé par Hugging Face. Les colonnes « 16 bits » et « 8 bits » sont des calculs : paramètres × 2 octets et × 1 octet.

| Modèle | Éditeur, année | Licence des poids | Français | 32 bits (publié) | 16 bits (calcul) | 8 bits (calcul) | Dimension | Entrée | Core ML prêt |
|---|---|---|---|---|---|---|---|---|---|
| **SigLIP 2 base, patch 16, 256** `google/siglip2-base-patch16-256` | Google DeepMind, 2025 | Apache-2.0 | entraîné en 109 langues | 1 501 | 750 | 375 | 768 | 256 px, 256 jetons | conversions de tiers seulement |
| SigLIP 2 base, patch 32, 256 `google/siglip2-base-patch32-256` | idem | Apache-2.0 | idem | 1 507 | 754 | 377 | 768 | 256 px, 64 jetons | aucune repérée |
| mSigLIP base, patch 16, 256 `google/siglip-base-patch16-256-multilingual` | Google, 2023-2024 | Apache-2.0 | entraîné sans filtre de langue | 1 483 | 741 | 371 | 768 | 256 px | aucune repérée |
| OpenCLIP XLM-R base, ViT-B/32 `laion/CLIP-ViT-B-32-xlm-roberta-base-laion5B-s13B-b90k` | LAION, 2022 | MIT | entraîné sur LAION-5B complet | 1 465 | 732 | 366 | 512 | 224 px | aucune repérée |
| UForm3 multilingue base `unum-cloud/uform3-image-text-multilingual-base` | Unum, 2024 | Apache-2.0 | 21 langues, dont le français | 412 | — | 198 (paquets Core ML publiés) | 256 | 224 px | **fourni par l'éditeur** |
| Texte DistilBERT multilingue + image CLIP ViT-B/32 `sentence-transformers/clip-ViT-B-32-multilingual-v1` | UKP 2021, OpenAI 2021 | Apache-2.0 (texte), MIT (dépôt CLIP) | texte aligné après coup, `fr` dans la liste | 890 | 445 | 223 | 512 | 224 px | image : tiers ; texte : non |

Sources : [M1] à [M8].

Deux faits pèsent sur le mot « léger » :

- **L'encodeur de texte domine.** SigLIP 2 base compte 375 millions de paramètres : environ 93 pour l'image, environ 282 pour le texte. La seule table de vocabulaire (256 000 jetons × 768) en représente 197 millions (calcul). Les exports ONNX publiés le confirment : 372 Mo pour l'image, 1 129 Mo pour le texte, en 32 bits [M9].
- **Passer au patch 32 n'allège pas le paquet.** Il divise par quatre le nombre de jetons d'image, donc le coût d'analyse, pas la taille sur disque.

### 2.2 Candidats écartés

| Modèle | Motif |
|---|---|
| MobileCLIP, MobileCLIP2, DFN (Apple) | Poids sous licence de recherche : « "Research Purposes" does not include any commercial exploitation, product development or use in any commercial product or service » [M10]. Aucun support du français annoncé. |
| jina-clip-v2 | CC BY-NC 4.0. 865 millions de paramètres. [M11] |
| MetaCLIP 2 (Meta) | CC BY-NC 4.0. [M12] |
| NLLB-CLIP | CC BY-NC 4.0. [M13] |
| OpenCLIP XLM-R large, ViT-H/14 | 4,8 Go en 32 bits. [M14] |
| M-CLIP, AltCLIP | 2 à 3,5 Go. Licence absente ou à clauses d'usage. [M15] |
| CLIP d'OpenAI, OpenCLIP anglais, SigLIP anglais, PE-Core, TinyCLIP | Anglais. La fiche d'OpenAI ajoute que tout usage déployé est hors de son périmètre prévu. [M16] |
| SigLIP 2 SO400M (celui de Facet) | 4,5 Go en 32 bits. [M17] |

La licence des modèles compacts d'Apple a changé en 2025 : leur ancienne licence autorisait la redistribution, l'actuelle la réserve à la recherche [M10]. C'est l'exemple d'un risque à suivre pour tout modèle retenu.

### 2.3 Qualité publiée

Recherche d'image à partir d'un texte, sans entraînement spécifique, rappel au premier rang. Chiffres **publiés**, tirés de l'article SigLIP 2, tableau 1 [M18]. COCO et Flickr sont en anglais. XM3600 est une moyenne sur 36 langues.

| Modèle | Entrée | COCO | Flickr | XM3600, moyenne |
|---|---|---|---|---|
| SigLIP 2 B/32 | 256 | 47,2 | 75,5 | 38,3 |
| SigLIP 2 B/16 | 224 | 52,1 | 80,7 | 40,3 |
| **SigLIP 2 B/16** | **256** | **53,2** | **81,7** | **40,7** |
| SigLIP 2 B/16 | 384 | 54,6 | 83,8 | 41,2 |
| SigLIP (première version) B/16 | 256 | 47,4 | 78,3 | 22,5 |
| CLIP d'OpenAI B/16 | 224 | 33,1 | 62,1 | — |

En français, sur la partie française de Crossmodal-3600. Chiffres **publiés** par le projet OpenCLIP [M19]. SigLIP 2 n'y figure pas : le fichier est antérieur.

| Modèle | Type | Rappel à 1 | Rappel à 10 |
|---|---|---|---|
| OpenCLIP XLM-R large, ViT-H/14 | multilingue, hors gabarit | 68,5 | 94,4 |
| **mSigLIP B/16, 256** | multilingue | **63,3** | **91,8** |
| OpenCLIP XLM-R base, ViT-B/32 | multilingue | 60,6 | 92,3 |
| SigLIP anglais B/16, 224 | anglais | 57,9 | 89,0 |
| OpenCLIP ViT-B/32, LAION-2B | anglais | 36,1 | 70,8 |
| CLIP d'OpenAI ViT-B/32 | anglais | 19,1 | 47,5 |

Trois précautions de lecture :

- Les deux tableaux viennent de protocoles différents. Leurs chiffres ne se comparent pas entre eux.
- **Le rappel de SigLIP 2 en français n'est publié nulle part en clair.** L'article ne donne qu'une figure par langue, avec ce commentaire : SigLIP 2 « almost matches the performance of mSigLIP » en multilingue, tout en étant nettement meilleur en anglais [M18].
- UForm3 publie ses propres chiffres français (rappel à 10 de 94,1 sur XTD-10), sur un jeu dont les images d'origine figuraient dans son entraînement [M5]. Ils sont probablement optimistes.

### 2.4 Le français

| Modèle | Comment le français est pris en charge | Preuve chiffrée en français |
|---|---|---|
| SigLIP 2 | Entraînement multilingue : 109 langues, 10 % de pages non anglaises. | Aucune en clair. Argument indirect par mSigLIP. |
| mSigLIP | Entraînement multilingue. | Oui, par un tiers [M19]. |
| OpenCLIP XLM-R base | Entraînement multilingue. | Oui, par un tiers [M19]. |
| UForm3 | Entraînement multilingue, 21 langues. | Oui, par l'éditeur seulement. |
| DistilBERT multilingue + CLIP | Texte aligné sur un espace d'image anglais. | Aucune. |

Aucun candidat n'a besoin de traduction. La qualité en français du candidat principal reste **à mesurer par nous**.

### 2.5 Objets, scènes, relations

Les encodeurs doubles de cette famille retrouvent bien des objets et des scènes. Leurs faiblesses sont documentées :

| Faiblesse | Source |
|---|---|
| Ordre des mots et relations : comportement de « sac de mots » | Yuksekgonul et al., 2023, arXiv 2210.01936 |
| Liaison entre un attribut et son objet (« cube derrière la sphère ») | Lewis et al., 2022, arXiv 2212.10537 |
| Relations spatiales élémentaires : 18 modèles « all perform poorly » | Kamath et al., 2023, arXiv 2310.19785 |
| Comptage | Paiss et al., 2023, arXiv 2302.12066 |
| Négation : résultats souvent « at chance level » | Alhamoud et al., 2025, arXiv 2501.09425 |
| Compositions à mots identiques : à peine mieux que le hasard | Thrush et al., 2022, arXiv 2204.03162 |

Un point contre-intuitif : sur ces épreuves, un meilleur modèle de recherche n'est pas meilleur. Dans le tableau 8 de l'article MobileCLIP, SigLIP (première version) obtient 35,1 sur les relations, contre 58,7 pour le CLIP d'OpenAI, pourtant bien plus faible en recherche [M20].

SigLIP 2 ne publie aucun résultat sur ces épreuves.

Pour les quatre exemples de la demande, par déduction et non par mesure :

| Requête | Attente |
|---|---|
| « Une rue en hiver » | Scène. Bon cas. |
| « Des montagnes au coucher du soleil » | Scène et lumière. Bon cas. |
| « Un chien qui court sur une plage » | Objet et scène bien servis. L'action « court » l'est moins. |
| « Une personne près d'un canoë rouge » | Remonte personne, canoë et rouge. Ne garantit ni que le canoë soit rouge, ni la proximité. |

### 2.6 Prétraitement et jetons : ce qui doit être exact

Pour SigLIP 2 base, patch 16, 256.

| Élément | Règle | Source |
|---|---|---|
| Mise à la taille | Étirement en carré de 256 px, sans recadrage | `preprocessor_config.json` [M1] |
| Interpolation | Bilinéaire selon Hugging Face ; bicubique selon OpenCLIP. **Les deux sources primaires se contredisent.** | [M1], [M21] |
| Normalisation | Moyenne 0,5 et écart-type 0,5 par canal | [M1] |
| Jetons | SentencePiece « Gemma », 256 000 entrées | [M1], [M18] |
| Casse | Mise en minuscules avant le découpage | [M18] |
| Ponctuation | Supprimée par OpenCLIP, non mentionnée par Hugging Face. **À trancher**, notamment pour l'apostrophe de « d'un ». | [M21] |
| Longueur | 64 jetons, remplissage fixe obligatoire | [M22] |
| Fin de séquence | Jeton de fin ajouté, pas de jeton de début | [M1] |
| Vecteurs | Normalisés avant le produit scalaire | [M23] |

Facet rappelle la règle du remplissage dans son code : sans elle, les similarités « collapse to noise ».

Chaque écart déplace les vecteurs. La preuve de concept contrôle donc l'égalité stricte des jetons et la fidélité des vecteurs avant toute mesure de qualité.

### 2.7 Le score

SigLIP est entraîné avec une fonction sigmoïde par paire. Hugging Face calcule `sigmoïde(cosinus × échelle + biais)` et nomme le résultat « probabilities » dans un exemple de classification [M23].

- Cette valeur est une fonction croissante du cosinus. Trier par l'une ou par l'autre donne le même ordre.
- Elle bascule sur une plage de cosinus très étroite. Avec les constantes rapportées par un tiers, un cosinus de 0,10 donne moins de 1 %, un cosinus de 0,15 donne plus de 50 % (calcul sur chiffres de tiers).
- Aucune source ne montre qu'elle soit une probabilité de pertinence fiable pour une photothèque.

Conséquence : l'interface classe, et n'affiche ni pourcentage ni probabilité.

### 2.8 Précision des poids et des vecteurs

| Sujet | Ce qui est publié | Source |
|---|---|---|
| Poids en 8 bits, en général | « you do not lose much accuracy with 6 or 8 bits of palettization or 8 bits of weight-only quantization » | Core ML Tools [M24] |
| Poids en 8 bits, classifieurs | MobileViTv2 : 78,09 → 77,66 de précision | Core ML Tools [M25] |
| SigLIP 2 en 16 bits contre 32 bits | Cosinus moyen 0,9999, minimum 0,975 | tiers [M26] |
| SigLIP 2 en 8 bits | Cosinus 0,993 (image) et 0,997 (texte) | tiers [M27] |
| Perte de rappel de SigLIP 2 en 8 bits | **inconnu** | — |
| Vecteurs stockés en 8 bits | 91 à 100 % de la qualité conservée, sur des modèles de **texte** | Hugging Face [M28] |
| Vecteurs CLIP ou SigLIP stockés en 16 ou 8 bits | **inconnu** | — |
| Troncature de la dimension | Valable pour les modèles entraînés pour cela. SigLIP 2 ne l'est pas. | [M18] |

Apple recommande de vérifier sur son propre modèle et son propre matériel [M24]. C'est le rôle de la preuve de concept.

### 2.9 Conversions disponibles pour le candidat principal

| Dépôt | Nature | Précision | Taille des poids | Remarque |
|---|---|---|---|---|
| Google | — | — | — | Aucun Core ML officiel. |
| `FluidInference/siglip2-base-patch16-256-coreml` | tiers | 16 bits | 185 + 565 Mo | Apache-2.0. Scripts de conversion publics. [M26] |
| `grj-models/siglip2-base-coreml` | tiers | 8 bits linéaire | 93 + 283 Mo | Apache-2.0. [M27] |
| `dayze/siglip2-base-patch16-256-coreml` | tiers | palette 8 bits | environ 89 + 458 Mo selon sa fiche | Apache-2.0. La table de vocabulaire du texte y est moins compressée. [M29] |
| `onnx-community/siglip2-base-patch16-256-ONNX` | tiers lié à Hugging Face | 32, 16, 8 et 4 bits | 8 bits : 95 + 283 Mo | Licence non renseignée sur la fiche. [M9] |

Ces fichiers n'ont pas été téléchargés ni inspectés. Leur existence montre que la conversion est faisable. Elle ne dispense pas de la refaire : un dépôt tiers peut disparaître, et son contenu n'est pas audité.

## 3. Moteurs d'exécution sur macOS

Trois niveaux sont distingués pour chaque moteur :

- **théorique** : le moteur sait en principe exécuter ce type de modèle ;
- **conversion disponible** : un fichier prêt existe pour le candidat principal ;
- **intégration maintenue** : une voie d'intégration à une application Swift construite par SwiftPM est publiée et entretenue.

### 3.1 Vue d'ensemble

| Moteur | Version relevée | Licence | Théorique | Conversion disponible | Intégration maintenue | Dépendance ajoutée |
|---|---|---|---|---|---|---|
| **Core ML** | système ; outil de conversion Core ML Tools 9.0 (2025-11-10) | système ; outil BSD-3 | oui | de tiers, en 16 et 8 bits | oui, par Apple | aucune dans l'application |
| Vision | système | système | **non** pour le texte | sans objet | sans objet | aucune |
| ONNX Runtime | 1.32.0 (2026-11-13) | MIT | oui | de tiers, en 32, 16, 8 et 4 bits | **non trouvée** pour Swift | une bibliothèque binaire |
| MLX Swift | 0.33.1 (2026-12-07) | MIT | oui | non recherchée | oui, mais la construction passe par Xcode | une bibliothèque, et le modèle à réécrire |
| Core AI | système, **macOS 27.0 et plus** | système | oui | inconnue | oui, par Apple | aucune, mais hors de la cible macOS 14 |

Sources : [X1] à [X12].

### 3.2 Core ML

| Sujet | Constat | Source |
|---|---|---|
| Présence | Fourni par macOS. Rien à embarquer pour l'inférence. | [X1] |
| Conversion | Faite hors de l'application, avec Core ML Tools, sur une machine de développement. Non réalisée ici. | [X2] |
| Choix des unités de calcul | `MLComputeUnits` propose `all`, `cpuOnly`, `cpuAndGPU`, `cpuAndNeuralEngine`. | [X1] |
| Ce que ce réglage garantit | Il **autorise** des unités. Il ne force pas leur emploi. Core ML répartit lui-même le graphe entre Neural Engine, processeur graphique et processeur, et cette répartition « varies with hardware and software ». | [X1], [X11] |
| Précision et Neural Engine | Le Neural Engine et le processeur graphique calculent en 16 bits ; le processeur en 32 bits. Un modèle typé en 32 bits est exclu du Neural Engine. | [X11] |
| Vérifier l'emploi réel | `MLComputePlan`, depuis macOS 14.4, indique l'unité prévue pour chaque opération et son coût estimé. | [X3] |
| Compilation du modèle | `compileModel(at:)` compile un paquet sur la machine. Utile pour un modèle importé. | [X4] |
| Compression | Poids en 16 bits, en 8 bits linéaires, ou par palette, dès macOS 13. La palette « typically works the best on the Neural Engine ». | [X2], [X11] |
| Poids compressés en mémoire | Sur macOS 13, les poids compressés sont décompressés en 16 bits avant l'exécution. macOS 14 ajoute une décompression « on the fly for some cases ». Le gain de mémoire d'un modèle en 8 bits n'est donc **pas acquis**. | [X11] |
| Découpage en jetons | **Hors de Core ML.** À faire en Swift. | — |

Le découpage en jetons est hors de Core ML. « Aucune dépendance nouvelle » n'est donc vrai que si ce découpage est écrit dans l'application. C'est une hypothèse, pas un choix. Deux voies restent ouvertes. Aucune n'est retenue tant que l'égalité des identifiants de jetons avec la référence n'a pas été vérifiée.

| | Bibliothèque maintenue, utilisable hors ligne | Écriture propre |
|---|---|---|
| Quoi | `swift-transformers` 1.4.0 (Hugging Face, 2026-11-02). `GemmaTokenizer` est dans sa table de découpeurs. Cible macOS 13 et plus [X5]. | Le `tokenizer.json` du candidat : paires d'octets, repli sur l'octet, substitution des espaces, jeton de fin [M1]. |
| Fidélité | Non vérifiée. La présence du découpeur ne prouve pas les mêmes jetons que la référence. | Non vérifiée. La description du fichier ne prouve pas non plus cette égalité. |
| Maintenance | Suivre le paquet et ses cinq dépendances. Le découpeur est entretenu en amont. | À notre charge à chaque révision du modèle : paires, espaces, fin de séquence, casse, ponctuation. |
| Licence | Apache-2.0 pour ce paquet [X5]. Les fichiers de licence des cinq dépendances n'ont pas été relus dans cette passe : à lire avant un choix. | Pas de code tiers. La licence du fichier de jetons lui-même reste celle signalée en [05](05-ressources-licences-risques.md), section 6.1 : à vérifier avant redistribution. |
| Dépendances | Cinq paquets listés par le manifeste 1.4.0 : `swift-jinja`, `swift-huggingface`, `swift-collections`, `swift-crypto`, `yyjson`. | Aucune. |
| Hors ligne | Le calcul peut se faire sans réseau. Le paquet Hub contient toutefois du code d'accès au réseau : il ne s'exécute pas sans le droit, mais il est présent. | Aucun code réseau. |

Le manifeste 1.4.0 a été relu le 2026-12-08. Le paquet n'a pas été compilé ni essayé.

Un détail relevé dans `tokenizer.json` : sa partie « normalisation » ne contient pas la mise en minuscules. Celle-ci n'est déclarée que dans `tokenizer_config.json`. Elle reste à la charge de l'appelant, bibliothèque ou code propre. C'est un piège à contrôler par l'égalité stricte des jetons, sur des phrases françaises, avec apostrophes, accents, casse et ponctuation. Cette égalité est le critère. Elle n'a pas été faite.

Sur les unités de calcul, rien n'est acquis :

- Un tiers annonce 5,2 ms par image sur M5 Pro, processeur et Neural Engine, et 202 photos par seconde de bout en bout sur de petites images [M26]. Ce n'est ni une mesure d'éditeur, ni la nôtre.
- La seule mesure d'éditeur concerne la première version de SigLIP, sur un iPhone 12 Pro Max : 9,9 ms pour l'image, 5,8 ms pour le texte [M20].
- Un Mac Intel n'a pas de Neural Engine. Le débit sur ces machines est **inconnu**.

### 3.3 Vision

`VNGenerateImageFeaturePrintRequest` produit une empreinte d'image [X6]. L'interface publique ne fournit pas d'encodeur de texte dans le même espace. Vision sert donc à comparer des images entre elles, pas à chercher par une phrase.

Vision n'est pas retenu pour ce besoin. Il resterait pertinent pour une future recherche d'images similaires.

Aucune autre interface publique d'Apple ne fournit un espace commun au texte et à l'image. Spotlight annonce une recherche sémantique depuis macOS 15, sur le contenu textuel qu'une application lui confie [X12]. Les autres interfaces vues (plongements de texte, modèles de langage du système) ne produisent pas de vecteur d'image comparable à un vecteur de texte. Ce relevé se limite aux pages de premier niveau de la documentation.

### 3.4 ONNX Runtime

| Sujet | Constat | Source |
|---|---|---|
| Version | 1.32.0, du 2026-11-13. Licence MIT. | [X7] |
| Archive macOS | Une seule : `onnxruntime-osx-arm64-1.32.0.tgz`. Pas d'archive Intel ni universelle dans cette version. | [X7] |
| Paquet Swift | Le dépôt `microsoft/onnxruntime-swift-package-manager` répond « introuvable » le 2026-12-08. Le Swift Package Index ne renvoie aucun paquet pour « onnxruntime ». | [X8] |
| Installation documentée | CocoaPods, pour iOS : `onnxruntime-c` et `onnxruntime-objc`. Les notes de la 1.32.0 annoncent : « This is the last release for CocoaPods, and we will switch to Swift Package Manager. » Le nouvel emplacement n'est pas indiqué. | [X7], [X8] |
| Délégation à Core ML | Un fournisseur d'exécution Core ML existe. Il compile pour Core ML les sous-graphes qu'il sait prendre en charge. La page citée, relue le 2026-12-08, ne le qualifie pas de « preview ». Cette qualification est retirée : elle n'est pas établie pour la version 1.32.0. Le fichier de documentation à l'étiquette de cette version n'a pas été retrouvé à l'emplacement attendu. Les tables d'opérateurs de la page restent lisibles : `Gather` figure pour le format NeuralNetwork, pas pour le format MLProgram. Un encodeur de texte commence par cet opérateur. La part réellement déléguée n'a pas été mesurée. Un partage entre Core ML et le processeur est une lecture de ces tables, pas un essai. | [X9] |
| Modèle prêt | Exports du candidat principal, dont 8 bits : 95 Mo (image) et 283 Mo (texte). | [M9] |

Avantage concret : des exports existent déjà, dans plusieurs précisions. Le même fichier s'exécute aussi sous Python, ce qui facilite un contrôle de fidélité.

Coût : une bibliothèque binaire tierce à embarquer, à signer et à suivre. L'intégration à une application SwiftPM serait à faire à la main, par l'interface C.

ONNX Runtime reste un **repli de moteur**, pas un premier choix.

### 3.5 MLX

MLX est « an array framework for machine learning on Apple silicon » [X10]. Trois constats :

- Il ne fonctionne que sur puces Apple.
- Sa documentation précise que SwiftPM en ligne de commande ne construit pas ses programmes graphiques ; la construction finale passe par Xcode [X10]. MediaHub se construit par `swift build` (`Scripts/run-app.sh:225`).
- Il n'exécute pas un fichier de modèle : l'architecture est à réécrire en Swift.

Aucun avantage concret n'a été trouvé pour un encodeur de cette taille. MLX est écarté.

### 3.6 Core AI

Apple documente un nouveau cadre, Core AI : « Run AI models in your app on Apple silicon. » Il exige **macOS 27.0** [X12]. MediaHub cible macOS 14 : Core AI est hors de portée sans relever cette cible.

La page de Core ML ne le déclare pas obsolète. Sa trajectoire à long terme est **inconnue**. C'est un point à suivre, pas un motif pour attendre.

### 3.7 Ce qui n'est pas utilisé

- Aucun grand modèle de langage. Les modèles étudiés sont des encodeurs : ils produisent un vecteur, pas du texte.
- Aucune traduction, locale ou distante. Le français repose sur l'entraînement multilingue du modèle.

## 4. Stockage et index des vecteurs

### 4.1 Options

| Option | Version relevée | Nature | Recherche | Filtres | Dépendance | Constat |
|---|---|---|---|---|---|---|
| **Balayage exact avec Accelerate** | système | produit scalaire sur tous les vecteurs | exacte | appliqués avant, sans perte | aucune | Coût proportionnel au nombre de photos. Latence à mesurer. |
| `sqlite-vec` | 0.1.9 (2026-03-31) ; préversions 0.1.10 jusqu'au 2026-05-18 | extension SQLite en C | exacte, par force brute | colonnes de métadonnées et de partition | une extension à compiler | « pre-v1, so expect breaking changes » [I1]. Intégration à GRDB non essayée. GRDB 7.12.1 prévient que la technique documentée pour compiler un SQLite personnalisé « is not compatible with the Swift Package Manager » [I4]. Cet avertissement vise cette voie-là. Il ne démontre pas qu'aucune intégration de `sqlite-vec` soit impossible. |
| USearch | 2.26.6 (2026-10-25) | index de voisins approchés | approchée | prédicat pendant le parcours, disponible en Swift | un paquet Swift officiel, plus sa dépendance NumKong | Version publiée : macOS 12 et plus. La branche principale prépare une version 3 (`3.0.0-rc.1`) dont le paquet exige Swift 6.4 et **macOS 26**. La durée de vie de la série 2 est inconnue. [I2] |
| Faiss, hnswlib | — | bibliothèques C++ | approchée | — | — | Aucun paquet Swift documenté n'a été trouvé. Un pont en C serait à écrire. Non étudiés plus avant. |

Sources : [I1] à [I3].

Deux remarques :

- `sqlite-vec`, dans sa version stable, fait lui aussi un balayage exhaustif. Il n'apporte pas de gain d'échelle par rapport à un balayage écrit avec Accelerate. Il ajoute une dépendance jeune. Le choix du balayage ne s'appuie pas sur une impossibilité de l'intégrer à GRDB : la voie d'une extension chargée dans le SQLite du système n'a pas été étudiée.
- Facet emploie `sqlite-vec` et garde un repli sans lui. Voir [01](01-audit-existant-et-references.md), section 2.

### 4.2 Où ranger les vecteurs

| Emplacement | Pour | Contre |
|---|---|---|
| **Fichier SQLite séparé**, par GRDB | Aucune migration du catalogue. Transactions. Suppression simple. Reconstructible. | Un second fichier à ouvrir et à surveiller. |
| Fichier plat projeté en mémoire | Chargement immédiat, lecture séquentielle. | Suppressions et reprises à gérer à la main. |
| Table dans `catalog.sqlite` | Un seul fichier. | Migration du catalogue. Alourdit sauvegardes et lectures. Mêle donnée dérivée et décisions. |

### 4.3 Précision de stockage

Calcul exact : nombre de photos × dimension × octets par valeur.

| Dimension 768 | 10 000 | 100 000 | 1 000 000 |
|---|---|---|---|
| 32 bits | 30,7 Mo | 307,2 Mo | 3,07 Go |
| 16 bits | 15,4 Mo | 153,6 Mo | 1,54 Go |
| 8 bits | 7,7 Mo | 76,8 Mo | 768 Mo |

L'effet du stockage en 16 ou 8 bits sur le classement est **inconnu** pour cette famille de modèles. Voir la section 2.8.

Accelerate ne documente pas de produit matriciel en 16 bits. Des vecteurs stockés en 16 bits seraient donc convertis en 32 bits, par blocs, avant le calcul.

### 4.4 Exact ou approché

| Taille | Opérations par requête (calcul) | Mémoire en 32 bits (calcul) | Lecture |
|---|---|---|---|
| 10 000 | 7,7 millions | 31 Mo | Le balayage exact suffit, sans réserve. |
| 100 000 | 77 millions | 307 Mo | Le balayage exact est attendu suffisant. À mesurer. |
| 1 000 000 | 768 millions | 3,1 Go | Mémoire et temps de chargement deviennent les limites. À mesurer. |

Ces lignes sont des calculs, pas des latences. La latence du produit et du top 200 a été mesurée à l'étape 0, sur des vecteurs aléatoires, sans photo ni modèle ([06](06-preuve-de-concept.md), section 11). Cette mesure ne porte pas sur un Mac de 8 Go, ni sur une requête complète.

Repères extérieurs, **publiés** par des tiers. Aucun n'est une mesure de MediaHub.

| Source | Matériel | Données | Résultat |
|---|---|---|---|
| Facet | non précisé ici | 20 000 vecteurs de dimension 1152, en mémoire, en Python | 1,9 à 3,1 ms |
| Auteur de `sqlite-vec` [I3] | Mac mini M1, 8 Go | 500 000 vecteurs de dimension 960, en mémoire, force brute | 41 à 50 ms selon l'outil |
| Auteur de `sqlite-vec` [I3] | idem | 1 000 000 de vecteurs dans des tables sur disque | aucune dimension sous 100 ms ; 192 ms en dimension 192 |

Le même auteur situe la limite pratique de la force brute dans les « 100's of thousands », selon la dimension et la précision [I3]. USearch écrit que l'approché s'impose « when you have millions of entries » [I2].

Ces repères vont dans le même sens que le calcul : sans index jusqu'à 100 000, zone frontière à un million.

Un index approché se justifie quand le balayage exact dépasse le délai accepté. Il coûte un double stockage, un entretien à chaque suppression et un classement qui n'est plus garanti. Voir [03](03-architectures.md).

## 5. Matrice de synthèse

| | Modèle | Moteur | Stockage et recherche | Dépendances ajoutées | Français | Avis |
|---|---|---|---|---|---|---|
| **1** | SigLIP 2 base, patch 16, 256 | Core ML | SQLite séparé, balayage exact | aucune seulement si le découpage en jetons est écrit en propre — hypothèse, non tranchée | par entraînement, à mesurer | **Recommandé** |
| 2 | mSigLIP base | Core ML | idem | aucune | chiffré par un tiers | Repli de modèle. Même chaîne, conversion à faire. |
| 3 | SigLIP 2 base, patch 32 | Core ML | idem | aucune | par entraînement, à mesurer | Repli si l'analyse est trop lente. Qualité publiée plus basse. |
| 4 | UForm3 multilingue | Core ML, paquets de l'éditeur | idem, dimension 256 | aucune | chiffré par l'éditeur | Repli si le paquet doit être petit. Qualité publiée plus basse. Entretien incertain. |
| 5 | SigLIP 2 base | ONNX Runtime | idem | une bibliothèque binaire | comme 1 | Repli de moteur. |
| 6 | SigLIP 2 base | Core ML | USearch 2 | un paquet et sa dépendance | comme 1 | Possible. Sans besoin établi avant un million de photos. Avenir de la série 2 incertain. |
| 7 | SigLIP 2 base | Core ML | `sqlite-vec` | une extension | comme 1 | Sans gain sur 1. |
| 8 | SigLIP 2 base | MLX | — | une bibliothèque, modèle à réécrire | comme 1 | Écarté. |
| 9 | MobileCLIP | Core ML, paquets d'Apple | — | aucune | non | Écarté : licence et langue. |
| 10 | Empreintes Vision | Vision | — | aucune | sans objet | Hors besoin : pas de texte. |

## 6. Ce qui reste inconnu

| Inconnue | Comment la lever |
|---|---|
| Qualité de SigLIP 2 en français | Mesure sur Crossmodal-3600 et sur un corpus autorisé |
| Perte de qualité en 8 bits | Mesure de fidélité, puis de classement |
| Interpolation attendue : bilinéaire ou bicubique | Comparaison des vecteurs avec la référence |
| Ponctuation et apostrophe dans les requêtes | Égalité stricte des jetons avec la référence |
| Emploi réel du Neural Engine | `MLComputePlan` sur le modèle converti |
| Débit d'analyse sur la machine minimale | Mesure |
| Latence du balayage à 100 000 et 1 000 000 | Mesure sur vecteurs aléatoires |
| Débit sur Mac Intel | Mesure, si ces machines sont dans la cible |
| Contenu réel des conversions de tiers | Les refaire plutôt que les reprendre |

## 7. Sources

Toutes consultées le 2026-12-08. Les révisions sont celles relevées ce jour.

### Modèles

| Repère | Source |
|---|---|
| M1 | `google/siglip2-base-patch16-256`, révision `3f9f96c`, modifié le 2025-02-21 : fiche, `config.json`, `preprocessor_config.json`, `tokenizer_config.json`, début de `tokenizer.json`. https://huggingface.co/google/siglip2-base-patch16-256 |
| M2 | `google/siglip2-base-patch32-256`, révision `94dffa8`, 2025-02-21. https://huggingface.co/google/siglip2-base-patch32-256 |
| M3 | `google/siglip-base-patch16-256-multilingual`, révision `8952a4e`, 2024-09-26. https://huggingface.co/google/siglip-base-patch16-256-multilingual |
| M4 | `laion/CLIP-ViT-B-32-xlm-roberta-base-laion5B-s13B-b90k`, révision `506d40e`, 2022-11-14. https://huggingface.co/laion/CLIP-ViT-B-32-xlm-roberta-base-laion5B-s13B-b90k |
| M5 | `unum-cloud/uform3-image-text-multilingual-base`, révision `cd96b4d`, 2024-12-19. https://huggingface.co/unum-cloud/uform3-image-text-multilingual-base |
| M6 | `sentence-transformers/clip-ViT-B-32-multilingual-v1`, révision `58edf8c`, 2024-11-05. https://huggingface.co/sentence-transformers/clip-ViT-B-32-multilingual-v1 |
| M7 | `openai/clip-vit-base-patch32`, révision `3d74acf`. https://huggingface.co/openai/clip-vit-base-patch32 |
| M8 | OpenCLIP, paramètres par encodeur. https://github.com/mlfoundations/open_clip/blob/main/docs/model_profile.csv |
| M9 | `onnx-community/siglip2-base-patch16-256-ONNX`, révision `d111425`, 2025-02-21. https://huggingface.co/onnx-community/siglip2-base-patch16-256-ONNX |
| M10 | Apple, `LICENSE_MODELS` du dépôt `ml-mobileclip` ; étiquette `apple-amlr` des fiches `apple/MobileCLIP*` ; historique du fichier `LICENSE_weights_data`. https://github.com/apple/ml-mobileclip |
| M11 | `jinaai/jina-clip-v2`. https://huggingface.co/jinaai/jina-clip-v2 |
| M12 | `facebook/metaclip-2-worldwide-b16`. https://huggingface.co/facebook/metaclip-2-worldwide-b16 |
| M13 | `visheratin/nllb-clip-base-siglip`. https://huggingface.co/visheratin/nllb-clip-base-siglip |
| M14 | `laion/CLIP-ViT-H-14-frozen-xlm-roberta-large-laion5B-s13B-b90k`. https://huggingface.co/laion/CLIP-ViT-H-14-frozen-xlm-roberta-large-laion5B-s13B-b90k |
| M15 | `M-CLIP/XLM-Roberta-Large-Vit-B-32` ; `BAAI/AltCLIP-m9`. https://huggingface.co/M-CLIP/XLM-Roberta-Large-Vit-B-32 |
| M16 | OpenAI, fiche du modèle CLIP. https://github.com/openai/CLIP/blob/main/model-card.md |
| M17 | `google/siglip2-so400m-patch16-naflex`, révision `cc24074`, 2025-02-21, 4 542 792 928 octets. https://huggingface.co/google/siglip2-so400m-patch16-naflex |
| M18 | Tschannen et al., « SigLIP 2: Multilingual Vision-Language Encoders… », arXiv 2502.14786, février 2025. https://arxiv.org/abs/2502.14786 |
| M19 | OpenCLIP, résultats multilingues, dernier changement le 2024-03-08. https://github.com/mlfoundations/open_clip/blob/main/docs/openclip_multilingual_retrieval_results.csv |
| M20 | Vasu et al., « MobileCLIP », arXiv 2311.17049, tableaux 7 et 8. https://arxiv.org/abs/2311.17049 |
| M21 | `timm/ViT-B-16-SigLIP2-256`, `open_clip_config.json`. https://huggingface.co/timm/ViT-B-16-SigLIP2-256 |
| M22 | Hugging Face Transformers, documentation de SigLIP 2. https://github.com/huggingface/transformers/blob/main/docs/source/en/model_doc/siglip2.md |
| M23 | Hugging Face Transformers, `modeling_siglip.py`. https://github.com/huggingface/transformers/blob/main/src/transformers/models/siglip/modeling_siglip.py |
| M24 | Core ML Tools, vue d'ensemble de l'optimisation. https://apple.github.io/coremltools/docs-guides/source/opt-overview.html |
| M25 | Core ML Tools, performances de la quantification. https://apple.github.io/coremltools/docs-guides/source/opt-quantization-perf.html |
| M26 | `FluidInference/siglip2-base-patch16-256-coreml`, révision `524a5a7`, 2026-09-26. https://huggingface.co/FluidInference/siglip2-base-patch16-256-coreml |
| M27 | `grj-models/siglip2-base-coreml`, révision `91893f6`, 2026-11-25. https://huggingface.co/grj-models/siglip2-base-coreml |
| M28 | Hugging Face, « Binary and Scalar Embedding Quantization ». https://huggingface.co/blog/embedding-quantization |
| M29 | `dayze/siglip2-base-patch16-256-coreml`, révision `04d44e2`, 2026-11-03. https://huggingface.co/dayze/siglip2-base-patch16-256-coreml |

Les articles de la section 2.5 ont été lus au niveau du résumé, sauf le tableau 8 de [M20].

### Moteurs

| Repère | Source |
|---|---|
| X1 | Apple, `MLComputeUnits` et `MLModelConfiguration.computeUnits`. https://developer.apple.com/documentation/coreml/mlcomputeunits |
| X2 | Core ML Tools 9.0, 2025-11-10, licence BSD-3. https://github.com/apple/coremltools ; guide d'optimisation [M24] |
| X3 | Apple, `MLComputePlan`, macOS 14.4. https://developer.apple.com/documentation/coreml/mlcomputeplan-1w21n |
| X4 | Apple, `MLModel.compileModel(at:)`. https://developer.apple.com/documentation/coreml/mlmodel |
| X5 | `huggingface/swift-transformers` 1.4.0, 2026-11-02, Apache-2.0 : `README.md`, `Sources/Tokenizers/Tokenizer.swift`. https://github.com/huggingface/swift-transformers |
| X6 | Apple, `VNGenerateImageFeaturePrintRequest`. https://developer.apple.com/documentation/vision/vngenerateimagefeatureprintrequest |
| X7 | `microsoft/onnxruntime` 1.32.0, 2026-11-13, MIT : liste des fichiers de la version. https://github.com/microsoft/onnxruntime/releases |
| X8 | ONNX Runtime, page d'installation. https://onnxruntime.ai/docs/install/ ; https://github.com/microsoft/onnxruntime-swift-package-manager (introuvable le 2026-12-08) ; https://swiftpackageindex.com/search?query=onnxruntime |
| X9 | ONNX Runtime, fournisseur d'exécution Core ML, page relue le 2026-12-08. Elle ne contient pas la qualification « preview ». https://onnxruntime.ai/docs/execution-providers/CoreML-ExecutionProvider.html |
| X10 | `ml-explore/mlx-swift` 0.33.1, 2026-12-07, MIT : `README.md`. https://github.com/ml-explore/mlx-swift |
| X11 | Core ML Tools, exécution typée et disponibilité des optimisations. https://apple.github.io/coremltools/docs-guides/source/typed-execution.html ; https://apple.github.io/coremltools/docs-guides/source/opt-whats-new.html |
| X12 | Apple, Core AI. https://developer.apple.com/documentation/coreai ; Core Spotlight, « Building a search interface for your app ». https://developer.apple.com/documentation/corespotlight/building-a-search-interface-for-your-app |

### Index

| Repère | Source |
|---|---|
| I1 | `asg017/sqlite-vec` 0.1.9, 2026-03-31 : `README.md`, liste des versions. https://github.com/asg017/sqlite-vec |
| I2 | `unum-cloud/usearch`, Apache-2.0 : version 2.26.6 du 2026-10-25 (`README.md` et `Package.swift` de l'étiquette) ; branche principale au commit `8122c93` du 2026-12-01 (`VERSION`, `Package.swift`, `swift/README.md`). https://github.com/unum-cloud/usearch |
| I3 | A. Garcia, « Introducing sqlite-vec v0.1.0 », 2024. https://alexgarcia.xyz/blog/2024/sqlite-vec-stable-release/index.html |
| I4 | GRDB 7.12.1, `Documentation/CustomSQLiteBuilds.md` : l'avertissement vise la compilation d'un SQLite personnalisé, pas toute extension. https://github.com/groue/GRDB.swift/blob/v7.12.1/Documentation/CustomSQLiteBuilds.md |
