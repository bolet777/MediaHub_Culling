# Recherche sémantique dans les images : étude de faisabilité et d'architecture

État au 2026-12-08 (corpus de l’étude) : **étude documentaire**, **étape 0 exécutée** sur des vecteurs synthétiques ([06](06-preuve-de-concept.md), section 11), et **étape 1 exécutée** sur Crossmodal-3600 seulement (section 12). Le candidat de qualité est mSigLIP. *À cette date*, la conversion, la copie personnelle et l’intégration applicative n’étaient pas faites — voir section 3 ci-dessous (figée 2026-12-08).

### État actuel (2026-12-09)

| Domaine | Statut | Preuves dans le dépôt / la slice |
|---|---|---|
| **Étape 2** — conversion Core ML, contrôles Python, encodeur image | **Livrée** (hors copie personnelle) | [etape-2/](etape-2/) ; synthèse [validation-32-images-LISEZMOI.md](etape-2/validation-32-images-LISEZMOI.md), [validation-32-images.json](etape-2/validation-32-images.json) |
| **Étape 3** — tokenizer, prétraitement image, contrôle Core ML **natif Swift** (prototype isolé) | **Livrée** (pas l’app) | [etape-3/LISEZMOI.md](etape-3/LISEZMOI.md) ; [resultats-controle-natif.md](etape-3/resultats-controle-natif.md), [resultats-controle-tokenizer.md](etape-3/resultats-controle-tokenizer.md), [resultats-pretraitement-image.md](etape-3/resultats-pretraitement-image.md) |
| **Slice 041** — indexation sémantique locale **persistante** (fichier `ai_`, file, invalidation, mock + Core ML opt-in) | **Implémentée, clôture avec réserves** | [spec 041](../../specs/041-indexation-semantique-locale-persistante/spec.md), [verification.md](../../specs/041-indexation-semantique-locale-persistante/verification.md) — prétraitement / encodeur en `Sources/CullingMedia/` (`MSigLIPImagePreprocessor`, tests `SemanticModelEncoderTests`, `MSigLIPPreprocessorLimitsTests`) |
| **Recherche par phrase dans l’UI** | **Close avec réserves (042, 2026-12-09)** | [verification.md](../../specs/042-recherche-par-contenu/verification.md) ; essai manuel [checklists/recherche.md](../../specs/042-recherche-par-contenu/checklists/recherche.md) **non fait** |
| **Modèle embarqué / import utilisateur en .app** | **Import utilisateur (042), pas embarqué** | Application Support ; licences diffusion non closes |
| **HEIC / DNG pour l’index et la recherche** | **HEIC en 042** (même recette que JPEG, sans correction orientation) | DNG seul toujours refusé ; couples DNG+JPEG : JPEG ([contracts couples](../../specs/041-indexation-semantique-locale-persistante/contracts/couples-dng.md)) |
| **Passe tests applicative** | **041** : 2009 / 62 skip / 0 échec (pre-commit) ; **042 clôture** : `.build/semantic-slice042-full-tests.log` |

Les paragraphes et tableaux **antérieurs au 2026-12-09** dans ce README restent l’historique de l’étude ; ils ne sont pas réécrits rétroactivement.

| | |
|---|---|
| Commit de MediaHub_Culling étudié | `328d8f7104ee529bfab3dd9ead4d37559754cf12` |
| Commit de Facet étudié | `9925208059cf9e65be76846a2088404fa83c3057` (2026-12-07) |
| Documentation d'Excire étudiée | Excire Foto 2027, version 5.1.1 |
| Sources Internet | consultées le 2026-12-08, listées dans chaque document |

Ce dossier répond à une question : peut-on chercher des photos par une phrase, en français, entièrement sur la machine, et comment ?

Il ne contient **aucune mesure de l'application**. Les chiffres sont des calculs, des estimations sous hypothèse, des chiffres publiés par des tiers, des mesures de l'étape 0 sur des vecteurs aléatoires, ou des mesures Python de l'étape 1 sur Crossmodal-3600. Le statut est indiqué à chaque fois. Les vecteurs aléatoires ne disent rien de la qualité sémantique. Les rappels de l'étape 1 ne sont pas des performances Core ML ni Swift.

## 1. Synthèse décisionnelle

### La réponse courte

C'est faisable sans réseau et sans toucher au catalogue. « Aucune dépendance nouvelle » est une **hypothèse** : elle tient si le découpage en jetons est écrit dans l'application. Cette écriture n'est pas encore vérifiée, et une bibliothèque maintenue reste une voie ouverte ([02](02-modeles-moteurs-index.md), section 3.2). Trois points ne sont pas démontrés et se mesurent : la qualité en français sur vos photos, la fidélité d'un modèle compressé, le débit d'analyse.

La décision proposée n'est pas « construire ». C'est : **mener une preuve de concept bornée, puis décider**.

### Recommandation principale

| Choix | Proposition | Détail |
|---|---|---|
| Modèle | **mSigLIP base, patch 16, 256 px**, après l'étape 1. SigLIP 2 est second : meilleur en anglais sur ce corpus, derrière en français. | [06](06-preuve-de-concept.md), section 12. La proposition d'avant la mesure était SigLIP 2, [02](02-modeles-moteurs-index.md), section 2 |
| Moteur | **Core ML**, fourni par macOS | [02](02-modeles-moteurs-index.md), section 3 |
| Stockage | Vecteurs dans un **fichier SQLite séparé** du catalogue | [03](03-architectures.md), section 2 |
| Recherche | **Balayage exact** en mémoire, avec Accelerate | [02](02-modeles-moteurs-index.md), section 4 |
| Filtres | Appliqués **avant** le classement, sans perte | [04](04-fonctionnement-et-experience.md), section 7 |
| Précision des poids | **16 bits** au départ. 8 bits seulement si la preuve en montre la fidélité. | [05](05-ressources-licences-risques.md), section 1 |
| Modèle fourni | Par un **import explicite**, une fois | [03](03-architectures.md), section 10 |
| Français | Par l'entraînement multilingue du modèle. Aucune traduction. | [02](02-modeles-moteurs-index.md), section 2.4 |

### Pourquoi elle convient à MediaHub

1. **Aucune dépendance tierce de plus, si le découpage en jetons est écrit en propre.** C'est une hypothèse, pas un choix arrêté. GRDB reste aujourd'hui la seule dépendance. Le moteur, le stockage et le balayage n'en ajoutent pas.
2. **Le sandbox reste sans droit réseau.** L'absence d'envoi est garantie par le système, pas par notre seul code.
3. **Aucune migration du catalogue.** Supprimer le fichier de vecteurs retire la fonction.
4. **Elle réemploie des mécanismes éprouvés** : analyse par lots annulable comme les mots-clés, provenance comme les indicateurs techniques.
5. **Les filtres existants s'appliquent exactement.** L'application calcule déjà l'ensemble filtré en mémoire.
6. **Elle est à l'échelle de l'application.** Celle-ci est mesurée jusqu'à 50 000 photos synthétiques. Un index approché résoudrait un problème qu'elle n'a pas encore.

### Solutions de repli

| Si la preuve montre | Repli |
|---|---|
| Le français de mSigLIP insuffisant sur la copie personnelle | SigLIP 2 base, déjà mesuré sur le corpus public, derrière en français. Sinon, ne pas ouvrir de slice. |
| Une conversion Core ML infidèle | ONNX Runtime, au prix d'une bibliothèque binaire à embarquer. |
| Un paquet trop gros | UForm3 multilingue, vers 200 Mo, de qualité publiée plus basse. |
| Une analyse trop lente | SigLIP 2 base à patch 32 : quatre fois moins de jetons d'image. |
| Une recherche trop lente à la taille cible | Matrice en 8 bits, puis index approché. |

### Alternatives écartées

| Alternative | Raison principale |
|---|---|
| Modèles compacts d'Apple (MobileCLIP) | Poids réservés à la recherche non commerciale. Anglais seulement. |
| jina-clip-v2, MetaCLIP 2, NLLB-CLIP | Licences non commerciales. |
| Facet en sous-processus | Pile Python de plusieurs gigaoctets, modèle de 4,5 Go. |
| Vision d'Apple seul | Pas d'encodeur de texte : images semblables, pas une phrase. |
| MLX | Construction par Xcode, modèle à réécrire, aucun avantage trouvé. |
| Index approché dès le départ | Une dépendance de plus et un classement approché, pour un besoin non établi avant un million de photos. |
| Téléchargement du modèle par l'application | Oblige à ouvrir le réseau dans le sandbox. |
| Traduction du français vers l'anglais | Exclue par la demande. Inutile avec un modèle multilingue. |
| Modèle de langage ou de légendes | Hors besoin. Coût sans bénéfice démontré. |

Détail : [03](03-architectures.md), section 8, et [02](02-modeles-moteurs-index.md), section 2.2.

### Ce qui changerait le choix

| Condition | Conséquence |
|---|---|
| Une bibliothèque d'un million de photos | Index approché à instruire. Et d'abord l'application elle-même, non mesurée à cette taille. |
| Des Mac Intel dans la cible | Débit inconnu, sans Neural Engine. Peut imposer un modèle plus petit. |
| L'anglais seul suffit | Des encodeurs plus petits deviennent candidats. |
| Un budget disque sous 375 Mo environ pour le modèle | SigLIP 2 base ne tient plus. |
| Une distribution publique | Modèle embarqué plutôt qu'importé. |
| Une interface système d'Apple pour ce besoin | À réévaluer entièrement. Aucune n'a été trouvée. Core AI, nouveau, exige macOS 27. |

### Ordres de grandeur

Calculs et estimations, pas des mesures. Détail et hypothèses : [05](05-ressources-licences-risques.md).

| | 10 000 photos | 100 000 photos | 1 000 000 photos |
|---|---|---|---|
| Modèle sur disque, poids en 16 bits | 750 Mo | 750 Mo | 750 Mo |
| Vecteurs sur disque, 16 bits | 15 Mo | 154 Mo | 1,54 Go |
| Analyse initiale, à 15 images/s (hypothèse) | 11 min | 1,9 h | 18,5 h |
| Mémoire de recherche, matrice 32 bits, encodeur de texte en 16 bits | 0,6 Go | 0,9 Go | 3,6 Go |

### Ce que l'étude ne sait pas

- La qualité sur une copie de photos personnelles : l'étape 1 ne couvre que Crossmodal-3600. Sur ce jeu, mSigLIP devance SigLIP 2 en français (rappel à 1 : 64,2 % contre 61,3 %).
- La perte de qualité avec des poids en 8 bits : seules des fiches de tiers l'évoquent.
- Le débit d'analyse réel, et l'emploi réel du Neural Engine.
- La latence d'une requête complète à 100 000 photos : l'étape 0 ne mesure que le produit et le top 200, sur une machine qui n'est pas le Mac de 8 Go visé. L'encodage du texte et la publication dans l'application restent non mesurés.
- La latence du balayage à un million de vecteurs.
- Le comportement de l'application au-delà de 50 000 photos.

### Limites à dire à l'utilisateur

Cette famille de modèles retrouve bien des objets et des scènes. Elle traite mal les relations, le comptage et la négation. « Une personne près d'un canoë rouge » remontera des personnes, des canoës et du rouge, sans garantir le canoë rouge ni la proximité.

Un score de proximité n'est ni une probabilité ni une certitude. L'interface classe ; elle n'affiche pas de pourcentage.

### Étape suivante proposée

L'étape 0 et la partie publique de l'étape 1 sont faites. La suite proposée est la conversion Core ML de mSigLIP et le contrôle de fidélité contre les vecteurs Python. La copie personnelle n'est pas constituée.

### Décisions de cadrage prises le 2026-12-08

| Question | Décision | Conséquence |
|---|---|---|
| Taille de bibliothèque à viser | Environ 100 000 photos | Le balayage exact reste le choix. Aucun index approché. Le million devient un relevé pour information. |
| Machine minimale | Puce Apple, dès 8 Go de mémoire | Les Mac Intel sortent du périmètre. Les seuils de débit et de mémoire se mesurent sur une machine de 8 Go. |
| Langues | Français et anglais | Un modèle multilingue est requis. SigLIP 2 base reste le candidat. |
| Budget disque du modèle | Jusqu'à 750 Mo environ | Des poids en 16 bits sont admis. La recommandation ne dépend plus de la compression en 8 bits, qui devient une optimisation facultative. |

Point d'attention né de ces décisions : à 100 000 photos, l'estimation de mémoire de recherche approche 0,9 Go. C'est proche du seuil proposé de 1 Go ajouté, sur une machine de 8 Go. La preuve doit le mesurer sur une telle machine, pendant qu'une analyse, une requête texte, la matrice, la grille et le visualiseur sont présents ensemble. Une limite imposée à une machine plus dotée ne remplace pas cette mesure. Des vecteurs gardés en 8 bits en mémoire ramènent l'estimation vers 0,65 Go ; c'est une optimisation, pas le point de départ. L'étape 0 ne mesure que le produit et le classement, sur la machine indiquée dans [06](06-preuve-de-concept.md).

## 2. Plan du dossier

| Document | Contenu | Livrable demandé |
|---|---|---|
| README.md (ce document) | Synthèse décisionnelle | 1 |
| [01-audit-existant-et-references.md](01-audit-existant-et-references.md) | MediaHub_Culling vérifié dans le code, Facet, Excire Foto | 2 |
| [02-modeles-moteurs-index.md](02-modeles-moteurs-index.md) | Modèles, moteurs d'exécution, stockage et index ; matrice ; sources | 3 |
| [03-architectures.md](03-architectures.md) | Trois architectures avec schémas, recommandation, replis, alternatives, distribution du modèle | 4 et 5 |
| [04-fonctionnement-et-experience.md](04-fonctionnement-et-experience.md) | Analyse de fond, vie de l'index, couples DNG+JPEG, filtres, limites, interface | 4 et 5, en appui |
| [05-ressources-licences-risques.md](05-ressources-licences-risques.md) | Disque, mémoire, durées, licences, risques, inconnues | 6 |
| [06-preuve-de-concept.md](06-preuve-de-concept.md) | Protocole, corpus, requêtes, mesures, seuils, règle de décision, prototype minimal | 7 |
| [07-slices-possibles.md](07-slices-possibles.md) | Découpage en slices : 041 faite (indexation) ; prochaine = recherche dans l’interface | 8 |

## 3. Ce qui a été fait, ce qui ne l'a pas été

*Tableau figé au **2026-12-08** (clôture de l’étude documentaire). Pour la suite (étapes 2–3, slice 041, T041), voir [État actuel (2026-12-09)](#état-actuel-2026-12-09) ci-dessus.*

| Fait | Non fait |
|---|---|
| Lecture des règles, de la constitution, des documents et du code de MediaHub_Culling | Aucune modification du code de production |
| Lecture du code de Facet à son commit amont | Aucune copie de code tiers |
| Lecture de la documentation officielle d'Excire | Aucune hypothèse sur son modèle : il n'est pas documenté |
| Lecture des fiches, configurations et articles des modèles | Les poids restent hors du dépôt. Ils ne sont pas dans l'application |
| Lecture de la documentation des moteurs et des index | Aucune conversion Core ML |
| Étape 0 : outil Swift jetable, vecteurs synthétiques, Accelerate | Aucune modification de l'application, de ses dépendances, des scripts ou du catalogue |
| Étape 1 : Python hors dépôt, deux modèles, Crossmodal-3600, français et anglais | Conversion Core ML, tokenizer Swift, copie personnelle, seuil « aucun résultat » |
| Rédaction de ce dossier et de deux lignes d'index | Aucune modification de la constitution, aucune migration, aucun commit, aucun push |
| | Aucune photo personnelle parcourue, aucune donnée de la photothèque transmise |

Limites de l'étude :

- Les conversions Core ML de tiers sont citées d'après leurs fiches. Leur contenu n'a pas été examiné.
- Les articles sur les limites de composition ont été lus au niveau du résumé, sauf un tableau.
- Faiss et hnswlib n'ont pas été étudiés au-delà du constat qu'aucun paquet Swift documenté n'existe.
- Les obligations de licence sont relevées, non validées juridiquement.
