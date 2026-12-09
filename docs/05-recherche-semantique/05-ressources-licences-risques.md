# Ressources, licences, risques et inconnues

Date : 2026-12-08.

**Ce document ne contient aucune mesure.** Rien n'a été exécuté. Chaque chiffre est soit un calcul exact, soit une estimation sous hypothèse, soit un chiffre publié par un tiers. Le statut est indiqué à chaque fois.

| Statut | Sens |
|---|---|
| **calcul** | Arithmétique exacte sur des tailles connues. |
| **estimation** | Calcul qui dépend d'une hypothèse non vérifiée. L'hypothèse est écrite. |
| **publié** | Chiffre d'un éditeur ou d'un tiers. Ce n'est pas une mesure de MediaHub. |
| **inconnu** | À mesurer pendant la preuve de concept. |

Les sources `[M…]`, `[X…]` et `[I…]` sont listées dans [02-modeles-moteurs-index.md](02-modeles-moteurs-index.md), section 7.

## 1. Disque

### 1.1 Paquet de modèle

Candidat principal : SigLIP 2 base, patch 16, 256 px, 375 millions de paramètres [M1].

| Précision des poids | Image | Texte | Total | Statut |
|---|---|---|---|---|
| 32 bits | 372 Mo | 1 129 Mo | 1 501 Mo | publié [M1], [M9] |
| 16 bits | 185 Mo | 565 Mo | 750 Mo | calcul ; recoupé par un fichier de tiers [M26] |
| 8 bits | 93 Mo | 283 Mo | 376 Mo | calcul ; recoupé par un fichier de tiers [M27] |
| Image en 16 bits, texte en 8 bits | 185 Mo | 283 Mo | 468 Mo | calcul |

À ajouter : le fichier de jetons. 4,2 Mo dans sa forme compacte, 34 Mo dans sa forme JSON [M1].

Pour comparaison, le repli le plus petit, UForm3 multilingue : 198 Mo dans les paquets Core ML de l'éditeur [M5].

### 1.2 Vecteurs

Calcul : nombre de photos × dimension × octets par valeur.

| Dimension | Précision | 10 000 | 100 000 | 1 000 000 |
|---|---|---|---|---|
| 768 (SigLIP 2 base) | 32 bits | 30,7 Mo | 307,2 Mo | 3,07 Go |
| 768 | 16 bits | 15,4 Mo | 153,6 Mo | 1,54 Go |
| 768 | 8 bits | 7,7 Mo | 76,8 Mo | 768 Mo |
| 256 (UForm3) | 32 bits | 10,2 Mo | 102,4 Mo | 1,02 Go |
| 256 | 16 bits | 5,1 Mo | 51,2 Mo | 512 Mo |
| 256 | 8 bits | 2,6 Mo | 25,6 Mo | 256 Mo |

À ajouter : quelques dizaines d'octets par photo pour l'identifiant, la provenance et la structure SQLite. Valeur exacte **inconnue**.

Dans un couple DNG+JPEG, seul le JPEG reçoit un vecteur. Une bibliothèque faite de couples compte donc moitié moins de vecteurs que de fichiers.

### 1.3 Total pour le choix recommandé

Calcul. Vecteurs en 16 bits dans les deux cas.

| Bibliothèque | Poids en 16 bits (retenu au départ) | Poids en 8 bits (si la preuve le valide) |
|---|---|---|
| 10 000 photos | 750 Mo + 15 Mo = 0,77 Go | 376 Mo + 15 Mo = 0,39 Go |
| 100 000 photos | 750 Mo + 154 Mo = 0,90 Go | 376 Mo + 154 Mo = 0,53 Go |
| 1 000 000 photos | 750 Mo + 1,54 Go = 2,29 Go | 376 Mo + 1,54 Go = 1,9 Go |

Le budget fixé le 2026-12-08 est de 750 Mo environ pour le modèle. Les poids en 16 bits y tiennent tout juste : 749 Mo pour les deux encodeurs d'après un fichier de tiers, plus 4 Mo de fichier de jetons dans sa forme compacte.

Trois précisions :

- Le modèle est compté une fois, quel que soit le nombre de bibliothèques.
- Pendant un changement de modèle, deux jeux de vecteurs coexistent. Le disque des vecteurs double, temporairement.
- Aucun aperçu n'est stocké. La recherche renvoie des identifiants ; la grille affiche ses vignettes habituelles.

Repère extérieur : Excire annonce environ 900 Mo de base pour 100 000 photos, et 25 Go d'aperçus [01](01-audit-existant-et-references.md). Chiffre publié, sur un produit dont le contenu de la base n'est pas documenté.

## 2. Mémoire

Trois grandeurs, à ne pas additionner ni échanger :

| Grandeur | Ce que c'est |
|---|---|
| Poids sur disque | Taille du fichier : paquet de modèle, fichier de vecteurs. |
| Allocations comptées | Tampons que le programme demande : matrice, lot d'images, copie transitoire. |
| Mémoire physique | Ce que le processus occupe vraiment (`phys_footprint` sur macOS). Compteur, compression et caches du système ne sont pas dans les deux lignes du dessus. |

Estimations ci-dessous. Hypothèse : un modèle chargé occupe à peu près la taille de ses poids sur disque. L'occupation réelle sous Core ML est **inconnue**. Ces lignes sont des poids et des allocations comptées, pas une mémoire physique mesurée.

L'étape 0 mesure la matrice seule, sur une autre machine que le Mac de 8 Go visé ([06](06-preuve-de-concept.md)). Elle ne remplace pas le tableau. Une limite d'allocation posée sur une machine plus dotée ne vaudrait pas non plus pour ce Mac : le débit mémoire, la compression et le partage avec le processeur graphique n'y sont pas les mêmes. La séance qui compte tient en même temps l'analyse, une requête texte, la matrice chargée, la grille et le visualiseur.

Réserve importante : selon la documentation de Core ML Tools, des poids compressés peuvent être décompressés en 16 bits avant l'exécution ([02](02-modeles-moteurs-index.md), section 3.2). Un encodeur de texte de 283 Mo sur disque pourrait alors occuper environ 565 Mo en mémoire. Les lignes « texte en 8 bits » ci-dessous donnent le cas favorable ; leur cas défavorable est la ligne « texte en 16 bits » correspondante.

| Poste | 10 000 | 100 000 | 1 000 000 |
|---|---|---|---|
| Matrice des vecteurs, 32 bits | 31 Mo | 307 Mo | 3,07 Go |
| Matrice des vecteurs, 8 bits | 8 Mo | 77 Mo | 768 Mo |
| Encodeur de texte, 8 bits | 283 Mo | 283 Mo | 283 Mo |
| Encodeur de texte, 16 bits | 565 Mo | 565 Mo | 565 Mo |
| **Recherche au repos, matrice 32 bits, texte en 16 bits (retenu au départ)** | **0,60 Go** | **0,87 Go** | **3,6 Go** |
| **Recherche au repos, matrice 8 bits, texte en 16 bits** | **0,57 Go** | **0,64 Go** | **1,33 Go** |
| Recherche au repos, matrice 32 bits, texte en 8 bits | 0,31 Go | 0,59 Go | 3,4 Go |
| Recherche au repos, matrice 8 bits, texte en 8 bits | 0,29 Go | 0,36 Go | 1,05 Go |

Pendant l'analyse :

| Poste | Valeur | Statut |
|---|---|---|
| Encodeur d'image | 185 Mo en 16 bits, 93 Mo en 8 bits | estimation |
| Image décodée, bord long de 512 px | 1 Mo au plus par image | calcul : 512 × 512 × 4 octets |
| Lot de 32 entrées du modèle | 25 Mo | calcul : 32 × 256 × 256 × 3 × 4 octets |
| Décodage transitoire d'un JPEG réduit | **inconnu** | à mesurer |
| Décodage transitoire d'un DNG seul | **inconnu**, potentiellement plusieurs centaines de Mo | à mesurer |

Lecture :

- Jusqu'à 100 000 photos, la recherche tient sous 1 Go ajouté selon l'estimation. Avec un encodeur de texte en 16 bits et une matrice en 32 bits, la marge est mince : 0,87 Go. Sur la machine minimale de 8 Go, c'est le premier poste à mesurer.
- À un million, la matrice en 32 bits dépasse 3 Go. Elle n'est pas raisonnable sur une machine de 8 Go. Il faut une matrice en 8 bits, un fichier projeté en mémoire, ou un index.
- L'encodeur de texte se décharge après inactivité. L'encodeur d'image n'est chargé que pendant l'analyse.

## 3. Durée de l'analyse initiale

### 3.1 Calcul

Estimation. Le débit réel est **inconnu**. Trois hypothèses de débit sont posées.

| Bibliothèque | à 5 images/s | à 15 images/s | à 40 images/s |
|---|---|---|---|
| 10 000 | 33 min | 11 min | 4 min |
| 100 000 | 5,6 h | 1,9 h | 42 min |
| 1 000 000 | 56 h | 18,5 h | 6,9 h |

Ce qui borne le débit, dans l'ordre probable :

1. **La lecture et le décodage du fichier.** Un JPEG de 24 mégapixels doit être lu en entier, même décodé en réduction.
2. L'encodeur d'image.
3. L'écriture des vecteurs, négligeable par lots.

### 3.2 Repères extérieurs

| Repère | Valeur | Statut et portée |
|---|---|---|
| Encodeur d'image SigLIP 2 base seul, Core ML 16 bits, M5 Pro | 5,2 ms par image | publié par un tiers [M26]. Sans lecture ni décodage. Soit un plafond théorique voisin de 190 images/s pour l'encodeur seul. |
| Chaîne complète d'un tiers : décodage JPEG, mise à la taille, encodeur, sur M5 Pro | 202 photos par seconde, 262 Mo de mémoire en pointe | publié par un tiers [M26]. Sur 7 349 petites images d'un jeu public, pas sur des photos de 24 mégapixels. |
| Encodeur d'image SigLIP première version, iPhone 12 Pro Max | 9,9 ms par image | publié par Apple [M20]. Autre modèle, autre appareil. |
| Analyse complète d'Excire Search | environ 10 000 photos par heure | publié par l'éditeur. Son analyse fait plus que calculer un vecteur. |

Aucun de ces chiffres ne dit le débit de MediaHub. Ils montrent seulement que l'encodeur n'est probablement pas le facteur limitant.

### 3.3 Volume à lire

Estimation. Hypothèse : le fichier d'origine est lu en entier, à 12 Mo en moyenne.

| Bibliothèque | Volume lu | à 100 Mo/s (disque externe à plateaux) | à 1 Go/s (SSD) |
|---|---|---|---|
| 10 000 | 120 Go | 20 min | 2 min |
| 100 000 | 1,2 To | 3,3 h | 20 min |
| 1 000 000 | 12 To | 33 h | 3,3 h |

Sur un disque lent, la lecture seule dépasse le temps de calcul. Sur le volume de travail actuel de la photothèque, le débit de lecture est **inconnu**.

Une piste réduit ce volume : lire l'aperçu déjà contenu dans le fichier, quand il existe et qu'il est assez grand. Elle change le prétraitement, donc l'espace vectoriel. À évaluer pendant la preuve.

### 3.4 Mise à jour courante

Après l'analyse initiale, seuls les fichiers nouveaux ou modifiés sont traités. Une séance de 500 photos demande entre 13 secondes et 2 minutes aux débits ci-dessus (calcul).

## 4. Latence d'une recherche

| Étape | Valeur | Statut |
|---|---|---|
| Chargement de l'encodeur de texte, première requête | **inconnu** | à mesurer |
| Encodage d'une requête | **inconnu** ; un tiers annonce environ 1,5 ms sur une puce M5 pour une conversion par palette en 8 bits [M29] | à mesurer |
| Chargement de la matrice depuis SQLite | **inconnu** | à mesurer |
| Balayage, dimension 768 | 7,7 / 77 / 768 millions d'opérations pour 10 000 / 100 000 / 1 000 000 | calcul ; latence à mesurer |
| Tri des meilleurs et publication de la grille | **inconnu** | à mesurer |

Le produit matrice-vecteur et le top 200 se mesurent sans photo ni modèle. C'est l'étape 0 de la [preuve de concept](06-preuve-de-concept.md), exécutée le 2026-12-08. Un balayage seul, même sous 150 ms, ne valide ni l'encodage du texte ni la publication dans l'application.

## 5. Chaleur et énergie

**Inconnu.** Aucune source ne donne de chiffre transposable. La preuve relève l'état thermique après quinze minutes d'analyse continue et le débit sur batterie.

Garde-fous proposés, à défaut de mesure : priorité basse, suspension sur batterie et en état thermique élevé. Voir [04](04-fonctionnement-et-experience.md), section 4.

## 6. Licences

Ce tableau relève ce que déclarent les sources. Ce n'est pas un avis juridique.

### 6.1 Modèles et poids

| Élément | Licence déclarée | Où | Remarque |
|---|---|---|---|
| SigLIP 2 base, poids | Apache-2.0 | étiquette de la fiche Hugging Face [M1] | Le dépôt Hugging Face ne contient pas de fichier de licence. |
| SigLIP 2, dépôt d'origine `big_vision` | Apache-2.0 pour le code, « including models » | `README.md` du dépôt | Le document `README_siglip2.md` ajoute : logiciel sous Apache-2.0, « all other materials » sous CC-BY 4.0. Il ne dit pas dans quelle catégorie tombent les poids. Les deux licences permettent l'usage et la redistribution, avec attribution. |
| Fichier de jetons « Gemma » fourni avec SigLIP 2 | couvert par l'étiquette de la fiche | [M1] | Aucune mention séparée n'a été cherchée au-delà de la fiche. À vérifier avant redistribution. |
| mSigLIP base, poids | Apache-2.0 | [M3] | |
| UForm3 multilingue, poids | Apache-2.0 | [M5] | |
| OpenCLIP XLM-R base, poids | MIT | [M4] | Entraîné sur LAION-5B. |
| MobileCLIP, MobileCLIP2, poids | licence de recherche d'Apple | [M10] | **Usage dans un produit exclu.** Licence modifiée en 2025. |
| jina-clip-v2, MetaCLIP 2, NLLB-CLIP | CC BY-NC 4.0 | [M11] à [M13] | Usage commercial exclu. |
| Données d'entraînement de SigLIP 2 (WebLI) | non publiques | [M18] | Aucune garantie de l'éditeur sur les droits des données n'a été trouvée. |

### 6.2 Code et outils

| Élément | Licence | Embarqué dans l'application ? |
|---|---|---|
| Core ML, Accelerate, ImageIO | système | non, fournis par macOS |
| Core ML Tools 9.0 | BSD-3 | non : outil de conversion, sur la machine de développement |
| GRDB 7.12.1 | MIT | oui, déjà présent |
| `swift-transformers` 1.4.0 | Apache-2.0 ; licences des cinq paquets dépendants non relues dans cette passe | seulement si l'égalité des jetons le retient. Pas un choix arrêté. |
| ONNX Runtime 1.32.0 | MIT | seulement dans l'architecture C |
| USearch 2.26.6 et sa dépendance NumKong | Apache-2.0 pour USearch ; NumKong non relevé | seulement dans l'architecture B |
| `sqlite-vec` 0.1.9 | Apache-2.0 selon GitHub | non retenu |
| Facet 1.32.1 | MIT | non. Aucun code copié. |
| MediaHub_Culling | MIT | — |

### 6.3 Ce qu'implique la redistribution d'un modèle sous Apache-2.0

À faire valider. Les obligations habituelles de cette licence sont : fournir le texte de la licence, conserver les mentions d'attribution, signaler les modifications. Une conversion et une quantification sont des modifications.

Proposition pratique : le paquet de modèle contient un fichier de provenance (modèle, révision, licence, recette de conversion). L'application affiche ces informations dans ses réglages.

Avec l'import explicite, l'application elle-même ne redistribue aucun poids.

### 6.4 Jeu d'évaluation

Crossmodal-3600, relevé le 2026-12-08 à l'étape 1 : commit `ad44c380c86cb1240666361caabaf5684507d0ef`. Annotations CC BY 4.0 (Google LLC, page du corpus). Les 3 600 images du fichier d'attributions sont en CC BY 2.0. Détail et empreintes : [06](06-preuve-de-concept.md), section 12.

## 7. Risques

| Risque | Gravité | Ce qui le réduit |
|---|---|---|
| Qualité décevante en français sur des photos personnelles | forte | Mesure avant toute slice. Repli sur mSigLIP. Arrêt si aucun candidat ne tient le seuil. |
| Attentes trop hautes : relations, comptage, négation, noms de personnes | forte | Limites dites dans l'interface. Vocabulaire « proximité ». Pas de pourcentage. |
| Conversion Core ML infidèle | moyenne | Contrôle de fidélité vecteur à vecteur. Repli sur ONNX Runtime. |
| Poids en 8 bits qui dégradent le classement | moyenne | Mesure. Repli sur 16 bits pour l'image, 8 bits pour le texte, puis 16 bits partout. |
| Découpage en jetons non identique à la référence | moyenne | Égalité stricte contrôlée sur un jeu de phrases françaises, avec apostrophes et accents. |
| Prétraitement non identique (interpolation, rendu ImageIO) | moyenne | Contrôle de fidélité de la chaîne Swift contre la référence. |
| Neural Engine non employé, analyse lente | moyenne | Relevé par `MLComputePlan`. Variante à patch 32. |
| Analyse initiale très longue sur disque lent | moyenne | Reprise, pause, progression. Recherche disponible sur l'analyse partielle. |
| Pression mémoire avec la grille et la vue agrandie | moyenne | Lots bornés, déchargement des modèles, matrice en 8 bits. |
| Un fichier corrompu qui bloque ou relance l'analyse en boucle | moyenne | État « non analysé » enregistré avec sa raison. Pas de nouvelle tentative automatique. |
| Vecteurs périmés servis après une modification | moyenne | Même règle que les indicateurs techniques : taille et date d'entrée comparées. |
| Mélange de deux espaces vectoriels | forte si elle survient | Identifiant d'espace sur chaque vecteur. Un seul espace par classement. |
| Purge à tort quand un disque est débranché | forte si elle survient | Aucune purge sans découverte complète. Règle déjà appliquée au catalogue. |
| Fuite de données | forte si elle survient | Sandbox sans droit réseau, conservé. Vérifié sur le binaire signé. |
| Core ML délaissé par Apple au profit de Core AI | faible à court terme, inconnue ensuite | Core ML n'est pas déclaré obsolète. Les encodeurs restent derrière un protocole : changer de moteur ne change ni les vecteurs ni l'interface. |
| Changement de licence d'un modèle | faible pour Apache-2.0 | Révision figée. Licence relevée dans le paquet. L'exemple d'Apple montre que le risque existe. |
| Dépôt de modèle retiré ou modifié | faible | Paquet conservé localement, empreinte vérifiée. |
| Mise à jour de macOS qui change le rendu ou Core ML | faible | Contrôle de fidélité rejouable. Réanalyse seulement si l'écart est mesuré. |
| Application non mesurée au-delà de 50 000 photos | forte pour une cible à un million | Travail préalable sur l'application, hors de cette étude. |
| Charge de maintenance : conversion à refaire, modèle à suivre | moyenne | Recette de conversion écrite et rejouable. Un seul modèle pris en charge à la fois. |

## 8. Inconnues

Les inconnues propres aux modèles et aux moteurs sont dans [02](02-modeles-moteurs-index.md), section 6. S'y ajoutent :

| Inconnue | Pourquoi elle compte |
|---|---|
| Taille réelle de vos bibliothèques, et la plus grande | Elle décide entre balayage exact et index, et entre 32 et 8 bits. |
| Machine minimale visée | Elle fixe les seuils de débit et de mémoire. |
| Part des DNG seuls | Leur décodage est le poste le plus coûteux et le moins connu. |
| Débit de lecture du volume des photos | Il peut dominer la durée d'analyse. |
| Comportement de l'application au-delà de 50 000 photos | Non mesuré, indépendamment de cette fonction. |
| Stabilité des vecteurs d'une version de macOS à l'autre | Elle décide si une mise à jour du système impose une réanalyse. |
| Existence d'un plancher de score utilisable | Elle décide du message « aucune photo ne ressort nettement ». |
