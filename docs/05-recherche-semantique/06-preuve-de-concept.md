# Protocole de preuve de concept et critères de décision

Date : 2026-12-08. L'**étape 0** a été exécutée (section 11). L'**étape 1** a été exécutée sur le corpus public seulement (section 12) : environnement Python hors de l'application, deux modèles, Crossmodal-3600. La copie personnelle, la conversion Core ML et l'outil Swift n'ont pas été faits. Aucune photo personnelle.

Il sert à choisir entre les candidats de [02-modeles-moteurs-index.md](02-modeles-moteurs-index.md) et à confirmer ou infirmer la recommandation de [03-architectures.md](03-architectures.md).

## 1. Ce que la preuve doit trancher

| Question | Pourquoi elle reste ouverte |
|---|---|
| Le modèle retenu répond-il bien en français sur des photos comme les vôtres ? | Les chiffres publiés portent sur des jeux publics, pas sur une photothèque personnelle. |
| La conversion Core ML donne-t-elle les mêmes vecteurs que le modèle d'origine ? | Google ne publie aucune conversion Core ML du candidat principal. Celles qui existent viennent de tiers et n'ont pas été examinées. |
| Quelle interpolation et quel traitement de la ponctuation le modèle attend-il ? | Deux sources primaires se contredisent ([02](02-modeles-moteurs-index.md), section 2.6). |
| Quelle précision des poids garder (16 bits, 8 bits) ? | La perte de qualité se mesure, elle ne se devine pas. |
| Quel débit d'analyse, sur quelle puce, avec quelles unités de calcul ? | Core ML choisit lui-même où exécuter. L'usage du Neural Engine n'est pas garanti. |
| Le balayage exact tient-il à 100 000 photos, requête comprise ? | L'étape 0 mesure le produit et le top 200 sur des vecteurs synthétiques, pas la requête complète, et pas sur un Mac de 8 Go. Le million n'est pas mesuré. |
| Un plancher de score sépare-t-il les requêtes sans réponse ? | Sinon le message « aucun résultat net » doit être abandonné. |

## 2. Corpus

La constitution (principe VI) réserve les essais aux données synthétiques ou temporaires. Des images synthétiques ne disent rien de la qualité d'une recherche par contenu. Le corpus proposé a donc deux parties, toutes deux hors des bibliothèques réelles.

| Partie | Contenu | Rôle | Accord nécessaire |
|---|---|---|---|
| Publique | Crossmodal-3600 : 3 600 photos d'Open Images, légendées par des personnes dans 36 langues, dont le français et l'anglais. | Mesure automatique, comparable aux chiffres publiés. Contrôle que la chaîne est correcte. | Téléchargement des images et des légendes. |
| Personnelle | 2 000 à 5 000 photos **choisies et copiées par vous** dans un dossier temporaire. Avec des JPEG, des HEIC, des DNG seuls et quelques couples DNG+JPEG. | Représentativité : vos sujets, vos boîtiers, vos formats. | Votre sélection. Le prototype ne lit que la copie. |
| Synthétique | Vecteurs aléatoires normalisés, 10 000, 100 000 et 1 million. | Latence et mémoire du balayage seulement. Aucune image. | Aucun. |

Précédent : la slice 023 a déjà utilisé trois copies temporaires de fichiers réels.

Licence et version exactes de Crossmodal-3600 : à relever au moment du téléchargement.

## 3. Requêtes

Quarante intentions, chacune écrite en français et en anglais : 80 requêtes.

| Famille | Nombre | Exemples |
|---|---|---|
| Objets | 10 | « un vélo », « un parapluie » |
| Scènes | 10 | « Une rue en hiver », « Des montagnes au coucher du soleil » |
| Attributs et couleurs | 6 | « une voiture jaune », « une porte bleue » |
| Relations et actions | 8 | « Une personne près d'un canoë rouge », « Un chien qui court sur une plage » |
| Absentes du corpus | 6 | un sujet que vous savez absent de l'échantillon |

Les quatre exemples de la demande en font partie. Pour dix intentions, des variantes de forme sont ajoutées en français : avec et sans article, singulier et pluriel, avec et sans accents, tout en minuscules.

## 4. Annotations humaines

- Pour chaque requête, les 20 premiers résultats de chaque candidat sont réunis, dédoublonnés et mélangés. Le candidat d'origine est masqué.
- Vous notez chaque photo : pertinente, partiellement pertinente, non pertinente.
- Effort estimé : une à deux heures pour la partie personnelle.
- Les notes sont conservées avec le corpus temporaire. Elles servent à tous les candidats, y compris ceux ajoutés plus tard.

Limite : seules les photos remontées par au moins un candidat sont notées. Le rappel absolu n'est donc pas mesurable sur la partie personnelle. Il l'est sur la partie publique.

## 5. Mesures

| Domaine | Mesure | Sur quoi |
|---|---|---|
| Qualité des premiers résultats | Précision à 10, son plafond si moins de 10 photos pertinentes existent, précision à min(10, R), nDCG à 10, par famille et par langue | partie personnelle |
| Qualité comparable | Rappel à 1, 5 et 10, texte vers image, en français et en anglais. Rappel à 1 moyen sur les 36 langues, pour le contrôle de chaîne. | Crossmodal-3600 |
| Écart entre langues | nDCG à 10 en français rapporté à l'anglais, même intention | partie personnelle |
| Robustesse de forme | Recouvrement des 10 premiers entre variantes d'une même requête | partie personnelle |
| Requêtes absentes | Meilleur score obtenu, comparé à celui des requêtes présentes | partie personnelle |
| Fidélité de conversion | Cosinus moyen et minimal entre vecteurs Core ML et vecteurs de référence. Recouvrement des 10 premiers. | les deux parties |
| Fidélité du prétraitement | Même comparaison entre la chaîne ImageIO de Swift et le prétraitement de référence | les deux parties |
| Latence d'une requête | Médiane et 95ᵉ centile, à froid et à chaud. Encodage du texte et balayage séparés. | 10 000, 100 000, 1 million de vecteurs synthétiques |
| Débit d'analyse | Images par seconde, par format et par configuration d'unités de calcul | partie personnelle |
| Placement réel | Unités de calcul effectivement utilisées, relevées par l'outil de Core ML, pas supposées | chaque variante convertie |
| Mémoire | Trois grandeurs séparées : poids sur disque, allocations comptées, mémoire physique du processus. Séance où sont présents en même temps l'analyse, une requête texte, la matrice chargée, la grille et le visualiseur. | prototype, sur une machine de 8 Go |
| Disque | Paquet de modèle. Octets par photo analysée. | prototype |
| Chaleur et énergie | État thermique après quinze minutes d'analyse continue. Débit sur batterie. | prototype |

## 6. Scénarios

| Scénario | Attendu |
|---|---|
| Arrêt brutal pendant l'analyse, puis relance | Seul le lot en cours est refait. Aucun vecteur en double. Stockage lisible. |
| Pause puis reprise | Reprise sans rien recalculer de ce qui était rangé. |
| Fichier modifié (pixels changés) | Vecteur recalculé à la passe suivante. L'ancien n'est plus servi. |
| Fichier dont seule la date change | Recalcul. Coût relevé. |
| Fichier supprimé | Vecteur retiré après une découverte complète. |
| Fichier renommé et reconnu | Vecteur conservé, aucun recalcul. |
| Dossier indisponible | Vecteurs conservés. Aucune purge. |
| Couple DNG+JPEG | Selon [04](04-fonctionnement-et-experience.md), section 2 : une entrée groupée si les deux membres sont dans le résultat ; score attribué au JPEG ; aucun membre exclu par un filtre dans les cibles. |
| DNG seul | Analysé, ou signalé non analysable avec sa raison. |
| Deux espaces vectoriels présents | Jamais mélangés dans un même classement. |
| Restauration, recréation ou remplacement du catalogue | Le fichier sémantique dont l'identifiant de catalogue ne correspond pas n'est pas servi. Aucun entier n'est réattaché à une autre photo. |
| Arrêt entre le catalogue et le fichier sémantique | Reprise par la concordance des deux fichiers. Pas de transaction commune. Voir [03](03-architectures.md), section 2.2. |
| Réseau coupé | Analyse et recherche fonctionnent. |
| Réseau disponible | Aucune tentative de connexion. Vérifié deux fois : droits du binaire signé sans accès réseau, et observation du trafic pendant un essai. |

## 7. Seuils d'acceptation proposés

Ce sont des propositions à discuter avant la preuve, pas des résultats attendus.

| Critère | Seuil proposé | Justification |
|---|---|---|
| Objets et scènes, en français | Précision à 10 moyenne ≥ 0,6, lue avec le nombre de pertinentes disponibles | Six photos utiles parmi les dix premières, quand il en existe au moins dix. Si une requête n'a que R pertinentes et R < 10, la précision à 10 ne peut pas dépasser R/10. On publie R, la précision à 10 et ce plafond. On publie aussi la précision à min(10, R). Une valeur basse parce que R est petit n'est pas lue comme un échec du modèle. |
| Français rapporté à l'anglais | nDCG à 10 ≥ 90 % de l'anglais | Le français est la langue d'usage. Un écart plus grand voudrait dire que l'outil pousse à chercher en anglais. |
| Relations et actions | Pas de seuil. Résultat publié. | Limite connue de cette famille de modèles. Elle doit être dite dans l'interface, pas masquée. |
| Requêtes absentes | À décider sur les mesures | Le plancher « aucun résultat convaincant » est choisi sur un jeu de réglage, puis jugé une fois sur un jeu de validation. Les deux jeux sont fixés avant de voir les scores, et ils sont disjoints. Reprendre les mêmes requêtes pour les deux ne confirme rien. Si le plancher ne sépare pas les deux populations sur la validation, le message est retiré. |
| Fidélité, poids 16 bits | Cosinus moyen ≥ 0,99 ; recouvrement des 10 premiers ≥ 90 % | Une conversion fidèle ne doit pas changer le classement de façon visible. |
| Fidélité, poids 8 bits | Baisse de nDCG à 10 ≤ 0,02 par rapport au 16 bits | Sinon le gain de place ne vaut pas la perte. |
| Contrôle de chaîne | Repères cités, pas encore comparables : 40,7 de rappel à 1 moyen sur 36 langues pour SigLIP 2 base ; 91,8 de rappel à 10 en français pour mSigLIP base | On ne compare un chiffre publié au nôtre qu'après avoir vérifié le protocole exact : version du jeu, découpage, formulation des requêtes, prétraitement, langue, agrégation. Tant que ce n'est pas fait, un écart n'est ni une erreur de chaîne ni une confirmation. Aucun chiffre français n'est publié pour SigLIP 2. |
| Requête à chaud, 100 000 photos | 95ᵉ centile ≤ 150 ms pour la requête complète | Perçu comme immédiat. Le seuil couvre l'encodage du texte, le produit, le top 200 et la publication des entrées. Un balayage seul inférieur à 150 ms ne le valide pas. |
| Requête à chaud, 1 million de vecteurs | 95ᵉ centile ≤ 500 ms | Encore interactif. Au-delà, un index approché devient justifié. |
| Première requête, modèle à charger | ≤ 2 s | Attente tolérable une fois par session, à condition de l'afficher. |
| Débit sur la machine minimale retenue | ≥ 15 images par seconde, JPEG de 24 mégapixels, disque interne | 100 000 photos en moins de deux heures. |
| Mémoire au repos, 100 000 photos | ≤ 1 Go ajouté | Doit rester vivable sur 8 Go. |
| Mémoire pendant l'analyse | Pic ≤ 1,5 Go ajouté | Même raison. |
| Paquet de modèle | ≤ 750 Mo environ | Budget fixé le 2026-12-08. Les poids en 16 bits y tiennent. |
| Arrêt brutal | Zéro vecteur perdu hors lot en cours, zéro doublon | Exigence de reprise. |
| Réseau | Zéro connexion | Exigence de confidentialité. |

Cadre fixé le 2026-12-08 : bibliothèque d'environ 100 000 photos, puce Apple dès 8 Go de mémoire, français et anglais, modèle jusqu'à 750 Mo. Les seuils de débit et de mémoire se mesurent sur une machine de 8 Go. Une limite imposée à une machine plus dotée ne les valide pas.

Le seuil à un million de vecteurs sort de la cible. Il reste relevé pour information.

## 8. Règle de décision

1. Écarter tout candidat qui manque un seuil de qualité en français.
2. Parmi ceux qui restent, retenir celui dont le paquet est le plus petit et le débit le plus élevé.
3. Partir des poids en 16 bits, admis par le budget. Ne passer en 8 bits que si le seuil de fidélité est tenu et si la mémoire mesurée le demande.
4. Si aucun candidat ne tient la qualité en français : ne pas ouvrir de slice. Rapporter, puis réexaminer un modèle plus gros ou le périmètre.
5. Si Core ML ne tient pas la fidélité ou le débit : essayer le moteur de repli avant de conclure.
6. Si le balayage exact ne tient pas la latence à la taille cible : mesurer la matrice 8 bits, puis l'index approché.

## 9. Prototype minimal

Un outil jetable, hors des cibles de production. Il n'entre pas dans l'application et ne constitue pas une slice.

```mermaid
flowchart LR
    subgraph Python["Environnement Python temporaire"]
        P1[Vecteurs de référence]
        P2[Conversion Core ML]
        P3[Jetons de référence]
    end
    subgraph Swift["Outil en ligne de commande Swift"]
        S1[Découpage en jetons]
        S2[Prétraitement ImageIO]
        S3[Encodeurs Core ML]
        S4[Stockage SQLite temporaire]
        S5[Balayage Accelerate]
    end
    P2 --> S3
    P3 -. contrôle .-> S1
    P1 -. contrôle .-> S3
    S2 --> S3 --> S4 --> S5
```

| Commande de l'outil | Ce qu'elle mesure |
|---|---|
| `balayage-exact --out resultats.json` | Produit et top 200 sur 10 000 et 100 000 vecteurs. Commande réelle en section 11. Le million n'a pas été lancé. |
| `jetons` | Égalité stricte des identifiants de jetons avec la référence. |
| `fidelite` | Écart entre vecteurs Swift et vecteurs de référence. |
| `analyser <dossier temporaire>` | Débit, mémoire, placement, reprise après arrêt. |
| `chercher "<texte>"` | Latence et liste classée pour l'annotation. |

Ordre proposé, du moins coûteux au plus coûteux :

| Étape | Contenu | Exige |
|---|---|---|
| 0 | Balayage sur vecteurs synthétiques | Rien. Ni dépendance, ni téléchargement. **Exécutée** : 10 000 et 100 000 vecteurs. Le million du tableau de commandes n'a pas été lancé. |
| 1 | Qualité des candidats en Python, sur Crossmodal-3600 puis sur la copie personnelle | Environnement Python temporaire, poids des candidats, jeu public |
| 2 | Conversion Core ML des un ou deux meilleurs, fidélité | `coremltools` |
| 3 | Outil Swift complet, débit, mémoire, scénarios | Rien de plus |

Chaque étape après la 0 demande votre accord explicite : elle installe des outils ou télécharge des poids. Tout se fait dans un dossier temporaire, hors du dépôt et hors des dossiers de photos.

## 10. Ce que la preuve ne dira pas

- Le comportement sur une bibliothèque réelle d'un million de photos.
- Le comportement sur un disque externe lent ou un partage réseau.
- La tenue dans la durée : dérive après des mois d'ajouts et de suppressions.
- La qualité sur des sujets absents de l'échantillon choisi.

## 11. Étape 0 exécutée

Date : 2026-12-08. Outil jetable, hors des cibles du paquet : [etape-0/BalayageExact.swift](etape-0/BalayageExact.swift). Aucune dépendance installée. Aucune photo. Les vecteurs sont aléatoires : ils ne disent rien de la qualité sémantique.

### 11.1 Protocole exécuté

| Élément | Valeur |
|---|---|
| Vecteurs | Float32, dimension 768, normalisés L2 |
| Tailles | 10 000 et 100 000. Pas un million. |
| Générateur | SplitMix64. Graine matrice `0xC0FFEE5EED`. Graine des 5 requêtes `0x5151515151515151`. 24 bits de poids fort, ramenés dans [−1, 1), puis normalisation. Le tirage est séquentiel : la ligne 0 est la même aux deux tailles. |
| Filtre | 100 % ; 10 % (un identifiant sur 10) ; 1 % (un sur 100). Pas régulier, pas un filtre de l'application. |
| Classement | Score décroissant, puis identifiant croissant. L'identifiant tient lieu du chemin. |
| k | 200, ou tout le sous-ensemble s'il est plus petit. À 1 % de 10 000, k vaut 100. |
| Référence | Produit scalaire en boucle, `@_optimize(none)`. Tolérance absolue 5 × 10⁻⁴. |
| Échantillons à chaud | 5 requêtes × 20 répétitions = 100, après 3 échauffements par requête. Les contrôles ont déjà touché la matrice : le « premier appel » n'est pas le premier calcul du processus. |
| Percentile | p95 : index `ceil(0,95 × n) − 1` de la série triée. Médiane : moyenne des deux valeurs centrales, n étant pair. |
| Cache système | Non vidé. Pas de `fsync`. |

Deux stratégies exactes :

1. Produit sur la matrice complète, restriction aux identifiants autorisés, top 200 par tas. À 100 %, la préparation ne construit pas de liste.
2. Préparation du sous-ensemble (liste, puis copie des lignes, sans mise à zéro préalable), produit sur cette copie, top 200.

Le top 200 est un tas de taille k, pas un tri de toute la matrice. Le tri intégral n'est utilisé que dans les contrôles.

Commande, depuis la racine du dépôt. Le binaire et les vecteurs restent dans un dossier temporaire, détruit à la fin. Les résultats restent dans `etape-0/`.

```bash
TMP=$(mktemp -d "${TMPDIR:-/tmp}/mh-balayage-etape0.XXXXXX")
swiftc -O -DACCELERATE_NEW_LAPACK \
  -o "$TMP/balayage-exact" \
  docs/05-recherche-semantique/etape-0/BalayageExact.swift
"$TMP/balayage-exact" --out docs/05-recherche-semantique/etape-0/resultats.json
rm -rf "$TMP"
```

Avec Swift 6.4.2, ce `-D` n'a pas fait taire l'avertissement : le binaire appelle encore `cblas_sgemv` de l'interface classique, marquée dépréciée au profit d'un en-tête nouveau. Les chiffres ci-dessous sont ceux de cette interface. Le journal de la machine est [etape-0/environnement.txt](etape-0/environnement.txt). Les échantillons, dans l'ordre d'acquisition, sont dans [etape-0/resultats.json](etape-0/resultats.json).

### 11.2 Machine

| | |
|---|---|
| Modèle | Mac17,8 |
| Puce | Apple M5 Pro |
| Mémoire | 64 Gio (`hw.memsize` = 68 719 476 736) |
| Cœurs | 18 physiques, 18 logiques, d'après `sysctl` |
| macOS | 26.7.3 (25G342), noyau 25.6.0 |
| Swift | 6.4.2 (swiftlang-6.4.2.1.9), cible `arm64-apple-macosx26.0`, SDK macOS 27.2 |
| Compilation | `swiftc -O -DACCELERATE_NEW_LAPACK` |
| Threads Accelerate | `VECLIB_MAXIMUM_THREADS` non fixé. Le nombre réellement utilisé n'est pas exposé. |

Ce n'est pas un Mac de 8 Go. Rien ici ne valide les seuils prévus pour cette machine.

### 11.3 Contrôles

Tous passés, avant les mesures chronométrées.

| Contrôle | 10 000 | 100 000 |
|---|---|---|
| Écart absolu maximal avec la boucle scalaire | 1,5 × 10⁻⁷ | 1,9 × 10⁻⁷ |
| Inversions de classement hors tolérance | 0 | 0 |
| Égalités du jeu fixe (0,5 ex æquo : le plus petit identifiant d'abord) | oui | — |
| Tas identique au tri intégral sur les mêmes scores | oui | oui |
| Les deux stratégies renvoient les mêmes identifiants | oui | oui |
| Aucun identifiant exclu | oui | oui |
| Sous-ensemble plus petit que 200 rendu en entier | 100 identifiants à 1 % | sans objet (1 000 > 200) |

La tolérance annoncée, 5 × 10⁻⁴, est large devant l'écart observé.

### 11.4 Temps à chaud, 100 000 vecteurs

Millisecondes. 100 échantillons. Matrice déjà dans le processus.

| Stratégie | Filtre | Préparation, médiane / p95 | Produit, médiane / p95 | Top 200, médiane / p95 | Total, médiane / p95 |
|---|---|---|---|---|---|
| Matrice complète | 100 % | ~0 / ~0 | 2,39 / 2,57 | 0,11 / 0,13 | 2,50 / 2,69 |
| Sous-ensemble recopié | 100 % | 4,91 / 5,04 | 2,45 / 2,52 | 0,12 / 0,14 | 7,47 / 7,61 |
| Matrice complète | 10 % | 0,004 / 0,005 | 2,36 / 2,45 | 0,04 / 0,07 | 2,42 / 2,51 |
| Sous-ensemble recopié | 10 % | 2,10 / 2,26 | 0,23 / 0,27 | 0,05 / 0,06 | 2,38 / 2,57 |
| Matrice complète | 1 % | 0,0004 / 0,0006 | 2,37 / 2,48 | 0,03 / 0,04 | 2,41 / 2,52 |
| Sous-ensemble recopié | 1 % | 0,05 / 0,10 | 0,008 / 0,010 | 0,02 / 0,02 | 0,08 / 0,13 |

Le temps de produit comprend l'allocation du tampon de scores (0,4 Mo à 100 000). Premier appel chronométré, matrice complète, filtre 100 % : 2,50 ms au total (produit 2,37 ms). Il suit les contrôles, qui ont déjà parcouru la matrice.

À 10 000, le même total à chaud vaut 0,24 ms en médiane et 0,28 ms au p95 pour la matrice complète sans filtre. Le détail est dans le JSON.

### 11.5 Génération, fichier, mémoire

| | 10 000 | 100 000 |
|---|---|---|
| Tirage | 2,5 ms | 22,5 ms |
| Normalisation | 8,3 ms | 39,9 ms |
| Écriture `write(2)`, sans `fsync` | 3,8 ms | 81 ms |
| Octets du fichier | 30 720 024 | 307 200 024 |
| Lecture dans un tampon neuf | 5,7 ms | 24,6 ms |
| Matrice comptée | 30,7 Mo | 307,2 Mo |
| `phys_footprint` après la lecture | 33,0 Mo | 375,7 Mo |
| `phys_footprint` pendant la copie à 100 % | 67,9 Mo | 688,1 Mo |
| Copie comptée à 100 % | 30,7 Mo | 307,2 Mo |

Au démarrage du processus, `phys_footprint` valait 1,6 Mo. Après avoir relâché la matrice générée, l'empreinte à 100 000 est restée à 375,7 Mo : les pages n'ont pas été rendues. On ne peut donc pas dire que les données avaient quitté la mémoire du processus. La lecture suivante a tenu dans cette empreinte. À 24,6 ms pour 307 Mo, le débit est d'environ 12 Go/s. Cela peut être le cache du système ou un SSD interne. Comme le cache n'a pas été vidé, ce n'est pas une lecture disque froide démontrée.

La copie à 100 % se voit : l'empreinte passe de 376 Mo à 688 Mo, soit l'ordre de la matrice comptée en plus. Le tampon de copie est maintenu vivant le temps de la mesure (`withExtendedLifetime`). La stratégie « matrice complète » n'en fabrique pas (`copie_transitoire_octets` = 0).

### 11.6 Limites

- Machine à 64 Gio, puce M5 Pro. Ni le temps ni l'empreinte ne se transportent tels quels sur un Mac de 8 Go.
- Pas d'encodeur de texte, pas de chargement de modèle, pas de grille, pas de visualiseur, pas d'analyse d'image en parallèle.
- Filtre à pas régulier. Un filtre réel peut regrouper les lignes et changer le coût de la copie.
- Le nombre de threads d'Accelerate n'est pas connu.
- Le « premier appel » n'est pas un démarrage à froid : les contrôles l'ont précédé.
- L'écriture n'est pas un engagement disque. La lecture n'est pas une lecture froide.

### 11.7 Conclusion sur la recherche exacte

Sur cette machine, le produit et le top 200 de 100 000 vecteurs déjà en mémoire tiennent en 2,7 ms au 95ᵉ centile quand on ne recopie pas la matrice. C'est très en dessous de 150 ms. Ce seuil reste celui d'une requête complète : encodage du texte, produit, classement, publication des entrées. Le balayage seul ne le valide pas.

Les deux stratégies sont exactes : les contrôles leur trouvent les mêmes identifiants. Recopier toute la matrice pour un filtre large est un coût net (7,6 ms au p95 à 100 %, contre 2,7 ms sans copie). À 1 %, la copie puis le produit du sous-ensemble descendent à 0,13 ms au p95, parce qu'on ne balaie plus les 99 % écartés. Un filtre à 10 %, avec ce pas régulier, ne gagne rien : la copie coûte autant que le produit complet.

La recherche exacte n'est pas mise en cause par ce chiffre, à cette taille, sur cette puce. Elle n'est pas non plus démontrée pour l'application, ni pour un Mac de 8 Go. L'architecture recommandée ne change pas. Aucun index approché n'est justifié par cette étape.

### 11.8 Suite

L'étape 1 publique est en section 12. La copie personnelle n'a pas été constituée. La séance mémoire sur un Mac de 8 Go, avec l'analyse, la requête, la matrice, la grille et le visualiseur ensemble, reste l'étape 3. L'égalité des jetons Swift avec la référence reste ouverte.

## 12. Étape 1 exécutée, corpus public

Date : 2026-12-08. Qualité texte vers image, en français et en anglais, de deux modèles dans leur environnement Hugging Face. Float32, sans quantification, sans conversion Core ML, sans code de l'application. Le détail reproductible est dans [etape-1/LISEZMOI.md](etape-1/LISEZMOI.md). Les chiffres complets sont dans [etape-1/resultats.json](etape-1/resultats.json).

Ce ne sont pas des performances Core ML, Swift ou MediaHub.

### 12.1 Corpus et licences

| | |
|---|---|
| Jeu | Crossmodal-3600, commit `ad44c380c86cb1240666361caabaf5684507d0ef` (2024-01-23), page [google.github.io/crossmodal-3600](https://google.github.io/crossmodal-3600/) |
| Article | Thapliyal, Pont-Tuset, Chen, Soricut, EMNLP 2022 |
| Légendes | `captions.zip` du dépôt, 16 778 794 octets. Annotations sous CC BY 4.0, Google LLC, indiqué sur la page du corpus |
| Images | `images.tgz`, 316 290 330 octets, SHA-256 `ba57c58d7f7a35d95315157b609ca280d55ba10a107026f67d2e98371e221188`. Les 3 600 images du fichier d'attributions sont en CC BY 2.0 |
| Authentification | Aucune. Les deux modèles Hugging Face sont publics, licence Apache-2.0, non gated |
| Images utilisées | 3 600 / 3 600. Aucune exclusion. Orientation EXIF 1 pour les 3 600 : ne pas appliquer la rotation n'a rien changé |
| Langues | Français et anglais seulement |

Le champ utilisé est `caption`, le texte humain brut. Pas `caption/tokenized`. L'anglais a 2 légendes par image (7 200 requêtes). Le français en a 2, 3 ou 4 (8 562 requêtes : 2 253 images à 2, 1 332 à 3, 15 à 4).

Vérité terrain : chaque légende a été écrite pour une seule image, celle de sa ligne. Le rappel est la part des légendes dont cette image est dans les K premiers. Ce n'est pas un jugement « toute image qui correspondrait ». Cinquante-sept chaînes anglaises et deux chaînes françaises décrivent plus d'une image : chaque occurrence reste notée sur sa seule image source.

Un premier passage de SigLIP 2 n'appliquait pas la minuscule, que `GemmaTokenizerFast` ignore malgré `do_lower_case` dans sa configuration. Il a été refait avant la décision. Les tableaux ci-dessous sont ceux du passage corrigé. Les rappels de mSigLIP n'ont pas bougé au réencodage.

### 12.2 Modèles et chaîne

Révisions figées. Les deux tours, texte et image, viennent du même fichier de poids. Largeur 768, 12 couches de chaque côté. Attention eager, float32. Moteur MPS : l'écart absolu maximal avec le CPU, sur une image et un texte, est inférieur à 5 × 10⁻⁷. Pas de repli.

| | SigLIP 2 base, patch 16, 256 | mSigLIP base, patch 16, 256 |
|---|---|---|
| Dépôt | `google/siglip2-base-patch16-256` | `google/siglip-base-patch16-256-multilingual` |
| Révision | `3f9f96cb90da5dbc758b01813f2f6f1aee24c1ab` | `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6` |
| SHA-256 des poids | `6125cacc01fa93bdc98a0c5101cefcd69b2ed1f8ab4f38d86f4ad5984f5dc863` | `00df88d823790b34a4d2d0047803ffabd47497ae724fd6659b1533dd793255be` |
| Poids | 1 500 985 224 octets | 1 482 553 200 octets |
| Paramètres | 375 234 050, dont 282 303 744 de texte et 92 930 304 de vision | 370 626 050, dont 277 695 744 de texte et 92 930 304 de vision |
| Image | Étirement 256 × 256, bilinéaire, moyenne et écart-type 0,5 | Même taille et même normalisation, bicubique |
| Texte | Minuscules par l'appelant. Ponctuation conservée. Fin de séquence répétée jusqu'à 64, parce que le remplissage (`<pad>`, id 0) n'est pas la fin (`<eos>`, id 1) et que le modèle lit la dernière position. Pas de masque | Minuscules et ponctuation retirées par `SiglipTokenizer`. Remplissage déjà égal à la fin (id 1). Masque du processeur transmis. Longueur 64 |
| Classement | Cosinus des vecteurs L2, exact. À score égal, le plus petit indice d'image d'abord. Le sigmoïde du modèle classerait pareil : l'échelle est un scalaire positif | idem, dans son propre espace |

Les deux espaces ne sont pas mélangés. Les vecteurs d'image sont réutilisés pour toutes les requêtes. Transformers 4.56.2, processeur d'image lent enregistré avec le modèle. Une version plus récente qui activerait le processeur rapide pourrait déplacer les pixels.

### 12.3 Machine

Même machine que l'étape 0 : Mac17,8, Apple M5 Pro, 64 Gio, macOS 26.7.3. Python 3.11.8, torch 2.15.0, transformers 4.56.2, numpy 2.4.6, Pillow 13.0.0, huggingface_hub 0.36.2. Le gel complet est dans [etape-1/environnement.txt](etape-1/environnement.txt).

Ce n'est pas un Mac de 8 Go. La télémétrie Hugging Face est désactivée. `hf-xet` est installé comme dépendance, puis coupé par `HF_HUB_DISABLE_XET`. Après le téléchargement, la mesure tourne avec `HF_HUB_OFFLINE`, `TRANSFORMERS_OFFLINE`, et les connexions IP refusées dans le processus. Le second passage a rechargé les fichiers locaux, sans nouveau téléchargement.

### 12.4 Rappel

Toutes les légendes. 3 600 images des deux côtés.

| Modèle | Langue | Requêtes | Rappel à 1 | Rappel à 5 | Rappel à 10 |
|---|---|---:|---:|---:|---:|
| SigLIP 2 | français | 8 562 | 61,3 % | 84,9 % | 90,4 % |
| SigLIP 2 | anglais | 7 200 | 53,6 % | 79,0 % | 86,1 % |
| mSigLIP | français | 8 562 | 64,2 % | 86,3 % | 91,8 % |
| mSigLIP | anglais | 7 200 | 52,0 % | 77,3 % | 84,9 % |

Écart SigLIP 2 moins mSigLIP, et intervalle à 95 % par 10 000 rééchantillonnages des images. Toutes les légendes d'une image tirée suivent l'image. Graine 20261208.

| | Observé | Intervalle |
|---|---:|---|
| Français, rappel à 1 | −2,9 points | [−4,0 ; −1,8], aucun tirage en faveur de SigLIP 2 |
| Français, rappel à 5 | −1,4 point | [−2,2 ; −0,6] |
| Français, rappel à 10 | −1,4 point | [−2,2 ; −0,8] |
| Anglais, rappel à 1 | +1,7 point | [+0,6 ; +2,8] |
| Anglais, rappel à 5 | +1,7 point | [+0,8 ; +2,6] |
| Anglais, rappel à 10 | +1,2 point | [+0,4 ; +2,0] |

Français moins anglais, au rappel à 1 : SigLIP 2 +7,6 points [+6,2 ; +9,1] ; mSigLIP +12,2 points [+10,8 ; +13,6]. Les deux sont meilleurs en français qu'en anglais sur ce jeu. L'écart n'a pas la même taille.

Contrôle, première légende seulement, le découpage de CLIP_benchmark derrière le tableau OpenCLIP. Ce n'est pas la mesure principale. Pour mSigLIP, le français donne 63,2 / 85,8 / 91,7 et l'anglais 49,1 / 75,4 / 83,5. Le fichier OpenCLIP, colonne recherche d'image, donne 63,3 / 85,8 / 91,8 et 49,1 / 75,5 / 83,4. L'accord est à environ 0,1 point. Il contrôle la chaîne de mSigLIP. Il ne dit rien de SigLIP 2, absent de ce fichier, ni de la moyenne 40,7 sur 36 langues, que cette étape ne calcule pas.

### 12.5 Durées et place

Encodage des 3 600 images, mur compris lecture et prétraitement. Le passage du modèle est séparé. Les vecteurs d'image n'ont pas été recalculés au second passage ; ces durées sont celles du passage complet.

| | Lecture | Prétraitement | Modèle | Mur |
|---|---:|---:|---:|---:|
| SigLIP 2 | 4,6 s | 4,6 s | 29,9 s | 39,1 s |
| mSigLIP | 3,9 s | 5,5 s | 29,8 s | 39,2 s |

Environ 120 images par seconde dans le modèle, 92 en comptant la lecture. Textes, passage corrigé : 16,4 s et 16,8 s pour les 8 562 légendes françaises, 13,9 s et 14,1 s pour les 7 200 anglaises.

Mémoire du processus, `ru_maxrss`, pas `phys_footprint` : 1,74 Go en crête sur le second passage, départ à 224 Mo. Un modèle à la fois. Cela ne mesure pas une séance à 8 Go avec la grille et le visualiseur.

| Emplacement, hors dépôt | Taille |
|---|---:|
| Dossier de travail | 4,6 Go |
| Environnement Python | 965 Mo |
| Deux modèles | 2,8 Go |
| Corpus, archive comprise | 749 Mo |
| Vecteurs | 113 Mo |
| Planches-contact | 1,9 Mo |
| Cache pip, effaçable | 180 Mo |

Le dépôt ne contient que le script, les exigences, ce compte rendu, `resultats.json` (71 Ko), `rangs.npz` (90 Ko), `environnement.txt` et `inventaire.json`.

### 12.6 Requêtes exploratoires

Onze intentions appariées, français et anglais : objets et scènes, attributs et couleurs, relations et actions, comptage et négation. Les huit premiers identifiants de chaque modèle sont dans le JSON. Les planches sont dans le dossier de travail, pas dans Git. Aucune pertinence n'a été notée. Ce ne sont pas des précisions.

La requête « une personne près d'un canoë rouge » remonte des bateaux, de l'eau et des personnes. Elle illustre la limite déjà connue. Elle ne la mesure pas.

Aucun seuil « aucun résultat » n'est fixé. Les cosinus des deux modèles ne se comparent pas entre eux.

### 12.7 Décision

Candidat principal : **mSigLIP base, patch 16, 256**.

Le français prime. Au rappel à 1, mSigLIP devance SigLIP 2 de 2,9 points, l'intervalle exclut zéro, et les 10 000 tirages vont dans le même sens. Les rappels à 5 et à 10 aussi, d'environ 1,4 point. Ce n'est pas une égalité, ni un effondrement de SigLIP 2 : les deux dépassent 90 % de rappel à 10 en français. L'anglais va dans l'autre sens, d'environ 1,7 point au rappel à 1, et ne renverse pas la priorité. Les poids diffèrent de 1,2 %, les durées d'image de moins de 1 % : ils ne départagent pas.

La qualité n'est pas insuffisante au sens fixé avant les scores (rappel à 10 en français sous 50 %). La copie personnelle n'a pas été vue. Cette décision choisit le candidat à convertir. Elle ne valide pas l'intégration.

### 12.8 Étape suivante, non exécutée

1. Convertir mSigLIP en Core ML et comparer ses vecteurs à ceux de ce passage : cosinus, recouvrement des dix premiers. SigLIP 2 n'est pas le candidat principal. Le convertir en plus reste facultatif.
2. Égalité des jetons Swift avec ce processeur : minuscules, suppression de la ponctuation pour mSigLIP (l'apostrophe de « d'un » disparaît), longueur 64, fin de séquence égale au remplissage, pas de jeton de début.
3. Image : étirement bicubique 256, moyenne et écart-type 0,5. Ne pas réutiliser la chaîne bilinéaire de SigLIP 2.
4. Ne pas mélanger les deux espaces.
5. La copie personnelle, si elle est constituée, reste une mesure distincte. Ne pas caler un seuil « aucun résultat » sur Crossmodal-3600 seul.
6. La mémoire à 8 Go, avec l'application, reste l'étape 3.
