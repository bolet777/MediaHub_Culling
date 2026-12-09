# Fonctionnement, grandes collections et expérience utilisateur

Date : 2026-12-08. Proposition d'étude. Les valeurs chiffrées de ce document sont des **points de départ à mesurer**, pas des mesures.

Ce document décrit comment l'architecture recommandée ([03](03-architectures.md), section 6) vivrait dans l'application. Les estimations de taille et de durée sont dans [05-ressources-licences-risques.md](05-ressources-licences-risques.md).

## 1. Ce qui est analysé

### Image d'entrée

| Étape | Règle proposée | Raison |
|---|---|---|
| Source | Le fichier d'origine, par `ImageDecoder.thumbnail`. | Chemin déjà utilisé et testé. L'orientation est appliquée. |
| Taille demandée à ImageIO | Bord long de 512 px. | Suffit pour une entrée de modèle de 224 ou 256 px. ImageIO réduit un JPEG pendant le décodage, à faible coût. |
| Rendu | SDR, 8 bits, sRGB. | Les modèles sont entraînés sur des images ordinaires. |
| Mise à la taille du modèle | Celle que prescrit le modèle. Pour SigLIP 2 : étirement vers le carré, moyenne et écart-type de 0,5 (`preprocessor_config.json`). L'interpolation reste à confirmer : bilinéaire selon Hugging Face, bicubique selon OpenCLIP ([02](02-modeles-moteurs-index.md), section 2.6). | Un écart de prétraitement déplace les vecteurs. |
| Identifiant | La chaîne complète porte un identifiant de prétraitement, compris dans l'identifiant d'espace. | Changer la chaîne, c'est changer d'espace. |

Deux choix à noter :

- **Le cache de vignettes n'est pas la source.** Il est plafonné à 1 Gio et recompressé en JPEG. Il ne couvre pas une grande bibliothèque, et deux chemins différents donneraient deux vecteurs légèrement différents pour un même fichier. Partager un seul décodage entre la vignette et l'analyse reste une optimisation possible, à mesurer.
- **L'identifiant de prétraitement ne contient pas la version de macOS.** Les indicateurs techniques la contiennent (`AnalysisRenderPolicy`), parce qu'ils affichent des nombres. Un vecteur sert à classer : une variation infime de rendu ne justifie pas de réanalyser cent mille photos à chaque mise à jour du système. La preuve de concept vérifie cette tolérance.

### Fichiers

| Cas | Traitement proposé |
|---|---|
| JPEG, HEIC, HEIF, PNG, TIFF, WebP | Analysés. |
| GIF | Première image. |
| HEIC en HDR ou en 10 bits | Décodé vers du SDR, comme pour les indicateurs techniques. À vérifier sur des fichiers réels. |
| DNG seul | Analysé à partir du rendu d'ImageIO. Coût de décodage à mesurer. |
| DNG d'un couple | Non analysé. Voir la section 2. |
| Fichier illisible, ou au-delà du plafond de pixels | État « non analysé », avec sa raison. Jamais retenté en boucle. |

## 2. Couples DNG+JPEG

Rappel de la slice 039. Deux fichiers, deux identités, une relation réversible. L'entrée groupée n'existe que si ses deux membres sont dans le résultat courant et que le couple n'est pas affiché séparément. Si un seul membre passe, l'entrée est seule, et l'autre n'est pas une cible. Une action ne reçoit pas un fichier absent du résultat. Le contrat est `specs/039-couples-dng-jpeg/contracts/publication.md`.

L'analyse reste par fichier. Dans un couple, le fichier analysé est le JPEG. Le DNG du couple n'a pas de ligne de vecteur. Un score calculé sur le JPEG reste identifié comme tel : « calculée sur le JPEG ». Il n'est pas présenté comme une analyse du DNG.

Le classement et la coupe portent sur les **entrées présentées**, pas sur une liste de fichiers qu'on regrouperait ensuite. On part du résultat déjà filtré. On n'y ajoute aucun identifiant pour forcer un regroupement. Parmi ces entrées, seules celles qui ont un vecteur propre servi sont éligibles. On les classe par score décroissant, puis par chemin. On garde les 200 meilleures entrées, ou toutes s'il y en a moins.

| Situation | Classement | Comptage | Provenance | Cible |
|---|---|---|---|---|
| Couple regroupé. Le JPEG a un vecteur servi. Les deux membres sont dans le résultat. | Une entrée. Son score est celui du JPEG. | Une place dans les 200. Deux fichiers dans le compteur déjà livré (« n prises · m fichiers »). Le DNG n'est pas compté comme analysé. | « calculée sur le JPEG » | Les deux membres, parce que les deux sont dans le résultat. |
| Affiché séparément. | Deux entrées sont présentées. Seule l'entrée JPEG est éligible. L'entrée DNG n'est pas classée : recopier le score prendrait une seconde place pour la même analyse, et la ferait lire comme une analyse du DNG. | L'entrée JPEG compte pour une. Le DNG est dans les fichiers de la vue sans vecteur servi, avec cette raison. | Le JPEG seulement. | L'entrée JPEG vise le JPEG. Le DNG n'est pas dans cette cible. |
| Filtre qui ne garde que le DNG. | Le JPEG est hors du résultat. Le couple est publié comme l'entrée seule du DNG. Ce DNG n'a pas de vecteur propre : il n'est pas classé. Un DNG seul, hors couple, qui a le sien, est classé, comme n'importe quel fichier analysé. | Le DNG du couple est compté à part : « pas de vecteur propre ; le JPEG est hors de cette vue ». Il ne remplit pas les 200. | Le DNG seul analysé : « calculée sur le DNG ». Le DNG du couple : aucune. | Jamais le JPEG. Il a été exclu par le filtre. L'entrée seule, si elle est dans le résultat par contenu, ne vise que le fichier affiché. |
| JPEG indisponible, vecteur encore concordant (taille et date inchangées). | L'entrée qui contient ce JPEG peut être classée. L'état indisponible déjà connu du catalogue reste visible. On n'analyse pas le DNG à sa place. | Le JPEG compte comme analysé. Le DNG couvert, non. | « calculée sur le JPEG », et le JPEG est indisponible. | Celle de l'entrée publiée. Si le JPEG n'est plus dans le résultat, il quitte la cible. |
| JPEG non analysé. | Pas de score. L'entrée n'est pas éligible. Le DNG du couple n'en reçoit pas un à sa place. | Les deux sont dans les fichiers de la vue sans vecteur servi. Raison du DNG : couvert, en attente du JPEG. | Aucune. | Aucune, dans le résultat par contenu. |
| Vecteur périmé : taille, date ou espace différents. | La ligne peut encore être dans le fichier. Elle n'est pas servie. L'entrée n'est pas éligible. Le score périmé n'est pas recopié sur le DNG. | Compté « à réanalyser », pas dans les résultats. | Aucune proximité affichée. | Aucune, dans le résultat par contenu. |
| Coupe aux 200. | Les 200 premières entrées éligibles. « Afficher 200 de plus » continue la même liste. S'il y en a moins de 200, on les montre toutes. | « k plus proches sur E entrées éligibles · V fichiers avec un vecteur propre dans cette vue ». k est au plus 200. V ne compte pas les DNG couverts. | Inchangée par la coupe. | Seulement les cibles des entrées publiées. Aucun fichier écarté par un filtre, par la péremption ou par l'absence de vecteur n'est ramené pour compléter les 200. |

Prendre 200 fichiers puis les regrouper peut afficher moins de 200 entrées, et laisser de côté une entrée suivante meilleure que des fichiers consommés par le regroupement. Classer les entrées présentées évite ce décalage.

Si le JPEG d'un couple disparaît, le DNG redevient un fichier seul. Il n'hérite pas du score : il passe « à analyser ». Si un DNG est ajouté à un JPEG déjà analysé, le couple se forme. Le vecteur du JPEG reste valable, et il reste attribué au JPEG.

Le décodage du DNG n'est fait que pour un DNG seul, hors couple. C'est le cas le plus coûteux, et il reste à mesurer.

Facet n'a pas ce découpage d'entrées. Il n'analyse pas un RAW accompagné d'un JPEG de même nom. C'est le seul rapprochement.

## 3. États d'un fichier

```mermaid
stateDiagram-v2
    [*] --> AAnalyser: fichier découvert
    AAnalyser --> Pret: vecteur rangé
    AAnalyser --> NonAnalyse: décodage refusé ou échoué
    AAnalyser --> Couvert: DNG d'un couple
    Pret --> AAnalyser: taille ou date modifiée
    Pret --> AAnalyser: espace actif changé
    NonAnalyse --> AAnalyser: taille ou date modifiée, ou relance explicite
    Couvert --> AAnalyser: le couple n'existe plus
    Pret --> [*]: fichier retiré du catalogue
```

« À analyser » n'est pas un état stocké. Il se déduit : pas de ligne valide pour ce fichier, cette taille, cette date et l'espace actif. C'est la règle de `photosNeedingKeywordRead`.

## 4. Analyse de fond

```mermaid
flowchart LR
    Q["Photos à analyser<br/>requête sur le catalogue"] --> D["Décodage<br/>2 à 4 en parallèle"]
    D --> B["Lot d'images<br/>file bornée"]
    B --> E["Encodeur d'image<br/>un lot à la fois"]
    E --> N["Normalisation"]
    N --> W["Écriture<br/>une transaction par lot"]
    W --> P["Progression<br/>écritures validées"]
    C{{"Annulation · pause<br/>chaleur · mémoire · énergie"}} -. "entre deux lots" .-> D
    C -. "entre deux lots" .-> E
```

| Sujet | Proposition | Précédent dans le code |
|---|---|---|
| Déclenchement | Après la découverte et la lecture des mots-clés. Jamais avant que la grille soit complète. | `refreshAccessAndDiscover` |
| Portée | La bibliothèque affichée, pour un premier périmètre. Changer de bibliothèque suspend l'analyse ; elle reprend au retour. | `WorkScope` |
| Lots | Une transaction par lot de vecteurs. Taille à régler par la mesure. | `IndexerBatchPolicy` |
| Progression | « Analyse du contenu : 8 200 sur 12 430 ». Compte les écritures validées. | `KeywordIndexer` |
| Pause explicite | Un bouton. Le choix est mémorisé. | à créer |
| Pause automatique | État thermique élevé, mode économie d'énergie, pression mémoire. La raison est affichée. | à créer |
| Reprise après interruption | Rien à restaurer. La requête « à analyser » est rejouée. Seul le lot en cours est refait. | `KeywordIndexer` |
| Priorité | Basse. Moins de décodages simultanés que les vignettes, pour laisser la grille servie. | `ConcurrencyLimiter` |
| Fermeture | L'analyse s'annule avec le reste. | `shutDown` |

Limite assumée du premier périmètre : sur une bibliothèque de cent mille photos, l'analyse initiale dure longtemps (voir [05](05-ressources-licences-risques.md)), et elle n'avance que lorsque cette bibliothèque est affichée. Une file d'analyse pour plusieurs bibliothèques est une évolution possible ([07](07-slices-possibles.md)).

### Limites de charge

| Ressource | Garde-fou proposé |
|---|---|
| Processeur | Priorité basse. Nombre de décodages simultanés borné. |
| Mémoire | File bornée entre décodage et inférence. Décodages limités par les pixels pondérés, comme la vue agrandie. Sous pression mémoire : lots plus petits, puis arrêt et déchargement du modèle. |
| Chaleur | Suspension quand le système signale un état thermique élevé. Reprise quand il redescend. |
| Énergie | Sur batterie ou en mode économie d'énergie : suspension par défaut, avec un réglage pour continuer. |
| Disque source | Lecture séquentielle par dossier, dans l'ordre des chemins. Sur un disque externe lent, c'est la lecture qui borne le débit. |
| Modèle de texte | Chargé à la première requête. Déchargé après un temps d'inactivité. |

## 5. Vie de l'index

| Événement | Ce qui se passe |
|---|---|
| Nouveau fichier | Découvert, puis « à analyser » à la passe suivante. |
| Fichier modifié | Taille ou date différente : le vecteur n'est plus servi, puis il est recalculé. Il ne reste pas dans un résultat. |
| Écriture de l'application dans un fichier | Une note ou une décision écrite change la taille et la date. Le vecteur est recalculé, alors que les pixels n'ont pas changé. Coût faible, accepté. Le catalogue connaît ces écritures : une revalidation sans recalcul est possible plus tard. |
| Fichier supprimé | La photo quitte le catalogue après une découverte complète. Son vecteur est purgé au même moment, jamais avant. |
| Renommage reconnu (slice 008) | L'identifiant est conservé : le vecteur suit sans recalcul. |
| Déplacement non reconnu | Nouvel identifiant : recalcul. L'ancien vecteur est purgé comme orphelin. |
| Bibliothèque indisponible | Les vecteurs restent. Aucune purge. La recherche reste possible sur ce qui est déjà analysé ; l'analyse attend. |
| Bibliothèque retirée de l'application | Ses vecteurs sont supprimés. |

Il n'existe pas d'empreinte de contenu dans le catalogue. Deux copies du même fichier sont donc analysées deux fois. C'est un coût, pas une erreur.

Le fichier sémantique identifie le catalogue auquel il appartient. Une restauration, une recréation ou un remplacement du catalogue ne réattache pas les vecteurs à d'autres photos. L'interruption entre les deux fichiers se reprend sans transaction commune. Détail : [03](03-architectures.md), sections 2.1 et 2.2.

## 6. Versions et changement de modèle

L'identifiant d'espace réunit : modèle et révision, recette de conversion, précision des poids, identifiant de prétraitement, dimension.

```mermaid
flowchart LR
    A["Espace actif<br/>recherche disponible"] --> I["Nouveau paquet importé"]
    I --> P["Nouvel espace en préparation<br/>analyse de fond"]
    A -. "la recherche continue<br/>sur l'ancien espace" .-> A
    P --> S{"Analyse complète,<br/>ou bascule demandée"}
    S --> N["Le nouvel espace devient actif"]
    N --> D["Ancien espace supprimé<br/>disque libéré"]
```

| Règle | Contenu |
|---|---|
| Un seul espace sert une recherche | Jamais d'union de deux espaces dans un même classement. |
| Une requête est encodée par le modèle de l'espace interrogé | Le vecteur de texte et les vecteurs d'image viennent du même paquet. |
| Pas de migration de vecteurs | Un vecteur ne se convertit pas d'un espace à l'autre. Il se recalcule. |
| Disque pendant la transition | Les deux espaces coexistent : le double, temporairement. |
| Changement de précision des poids | C'est un autre espace, sauf si la preuve montre une équivalence suffisante. |
| Changement de dimension | Toujours un autre espace. |

## 7. Recherche et filtres existants

La recherche par contenu s'applique **dans la vue courante** (bibliothèque, collection, personne, période, note, règle) et **avec les filtres** (décision, étoiles, mot-clé, nom, format), par ET. C'est la règle de la slice 024.

### Avant ou après le filtrage

| Approche | Principe | Effet sur la qualité | Verdict |
|---|---|---|---|
| Filtrer d'abord, classer exactement | Seules les photos de la vue filtrée reçoivent un rang. | Aucun. Le classement est celui du modèle, restreint à la vue. | **Retenue** |
| Classer tout, garder les k premiers, filtrer ensuite | Les filtres s'appliquent à une liste déjà coupée. | Perte dès que le filtre est sélectif. Exemple : un filtre qui garde 1 % de la bibliothèque, sans lien avec le contenu cherché, laisse en moyenne 2 résultats sur 200, alors que d'autres photos pertinentes existent dans la vue. | Écartée |
| Filtrer pendant le parcours d'un index approché | L'index écarte les photos hors filtre en cours de route. | Correct pour un filtre large. Quand le filtre est sélectif, le rappel baisse ou le parcours dégénère en balayage. | Seulement avec l'architecture B |

Avec un balayage exact, deux calculs donnent les mêmes scores sur les fichiers autorisés : le produit sur toute la matrice, puis la restriction ; ou le produit sur le seul sous-ensemble. L'étape 0 compare ces deux calculs sur des vecteurs synthétiques ([06](06-preuve-de-concept.md)). Le coût de préparation du sous-ensemble est à part : à 100 %, recopier la matrice ne sert à rien.

La liste publiée n'est pas cette liste de fichiers. C'est la liste des entrées présentées, classée ensuite, coupée à 200 entrées (section 2). Un vecteur périmé n'est pas un identifiant autorisé. Un fichier exclu par le filtre ne revient ni dans les scores retenus, ni dans les cibles.

Le plancher de score (section 9) reste absolu. Il ne dépend pas du nombre de photos de la vue.

### Ce que la recherche par contenu ne fait pas avec les filtres

- Elle ne crée pas de mot-clé, de note ni de décision.
- Elle ne se mélange pas à la recherche par nom dans un score commun. Les deux peuvent être actives ensemble : la première classe, la seconde filtre.
- Elle n'est pas enregistrable comme collection intelligente dans un premier périmètre.

## 8. Limites fonctionnelles

Cinq recherches différentes, à ne pas confondre.

| Recherche | Question posée | Donnée utilisée | Aujourd'hui | Premier périmètre |
|---|---|---|---|---|
| Par contenu, texte vers image | « Que montre la photo ? » | vecteur d'image, vecteur du texte | absente | **oui** |
| Exacte, par nom et métadonnées | « Comment s'appelle le fichier, quels mots-clés porte-t-il ? » | nom, mots-clés, personnes inscrites, période de dossier | présente | inchangée |
| Texte dans l'image | « Qu'est-il écrit sur la photo ? » | reconnaissance de caractères | absente | non |
| Personnes | « Qui est sur la photo ? » | visages | absente (noms lus dans les métadonnées seulement) | non |
| Images semblables | « Quelles photos ressemblent à celle-ci ? » | vecteur d'image contre vecteurs d'image | absente | non |

Les vecteurs d'image permettraient « images semblables » sans nouveau calcul. Ce n'est pas une raison pour l'ajouter au premier périmètre.

Limites à dire à l'utilisateur :

| Limite | Exemple |
|---|---|
| Les relations sont approximatives | « une personne près d'un canoë rouge » remonte aussi des canoës rouges sans personne, et des personnes près d'un canoë d'une autre couleur. |
| Les nombres ne sont pas comptés | « trois chiens » se comporte presque comme « des chiens ». |
| La négation est ignorée | « une plage sans personne » remonte des plages avec du monde. |
| Les noms propres de personnes sont inconnus | « Marie » ne trouve pas Marie. |
| Le texte présent dans l'image n'est pas lu de façon fiable | une enseigne, une plaque. |
| Les dates, lieux et réglages ne sont pas pris en compte | « été 2019 » n'est pas une période. |

Ces limites tiennent à la famille de modèles ([02](02-modeles-moteurs-index.md), section 2). La preuve de concept les mesure sans seuil.

## 9. Expérience utilisateur

### Mode de recherche

| Élément | Proposition |
|---|---|
| Emplacement | Le champ de recherche actuel de l'en-tête. |
| Sélecteur | Deux modes dans le champ : **Nom** et **Contenu**. Le mode se lit autrement que par la seule couleur. |
| Mode par défaut | Nom. Le comportement actuel ne change pas. |
| Texte d'invite | Nom : « Rechercher un fichier… ». Contenu : « Décrire ce que montre la photo… ». |
| Déclenchement | Nom : à chaque frappe, comme aujourd'hui. Contenu : à la validation par Entrée. |
| Pastille | « Contenu : chien sur une plage », retirable comme les autres. |
| Détection automatique du mode | Non. L'utilisateur choisit. |
| Sans modèle installé | Le mode Contenu ouvre un panneau sobre : ce que fait la fonction, la taille du modèle, « Importer un modèle… ». Rien ne se lance seul. |

### Pendant une analyse partielle

- La recherche est disponible dès les premiers vecteurs.
- L'en-tête dit la couverture : « 200 plus proches · 8 200 photos analysées sur 12 430 ».
- Le résultat affiché **ne bouge pas** quand l'analyse avance. Une mention propose « Actualiser » quand de nouvelles photos ont été analysées. La sélection ne change jamais d'elle-même.

### Classement et coupe

| Élément | Proposition |
|---|---|
| Ordre | Par proximité décroissante. À égalité, par chemin. |
| Menu « Trier » | Un choix « Proximité » apparaît, coché, tant qu'une recherche par contenu est active. Les ordres par chemin restent disponibles sur le même résultat. |
| Fin de la recherche | L'ordre précédent revient. |
| Coupe | Les 200 plus proches. « Afficher 200 de plus » étend la liste. |
| Pourquoi une coupe par nombre | Un score de similarité n'a pas de zéro naturel. Une liste classée n'a pas de fin. |
| Compteur | « k plus proches sur E entrées éligibles · V fichiers avec un vecteur propre dans cette vue ». V ne compte pas un DNG couvert. |

### Aucun résultat convaincant

Si le meilleur score reste sous un plancher propre au modèle :

> Aucune photo ne ressort nettement pour cette description.
> [Afficher quand même les plus proches]

Ce plancher s'étalonne pendant la preuve de concept. S'il ne sépare pas les requêtes sans réponse des autres, le message est abandonné et la liste est toujours montrée, avec son libellé « classées par proximité ».

### Fichiers non analysés

- L'état de l'analyse donne leur nombre et leurs raisons : illisible, trop grand, décodage refusé.
- Quand une recherche par contenu est active, l'en-tête le rappelle : « 37 fichiers de cette vue ne sont pas analysés ».
- Ils n'apparaissent jamais dans un résultat par contenu. Ils restent visibles partout ailleurs.

### Le score

| Règle | Contenu |
|---|---|
| Pas de pourcentage | Un score de similarité n'est ni une probabilité ni un degré de certitude. |
| Pas de nombre sur la grille | L'ordre suffit. |
| Dans l'inspecteur, au plus | « Proximité : 0,134 · indice sans unité, propre au modèle ». À décider en spécification ; l'omettre est acceptable. |
| Mots à éviter | probabilité, confiance, certitude, « reconnu », « identifié », « correspond ». |
| Mots proposés | proche, proximité, « classées par proximité avec la description ». |

Le code a un précédent : `TechnicalCopy.forbiddenWords` interdit les mots de verdict pour les indicateurs techniques.
