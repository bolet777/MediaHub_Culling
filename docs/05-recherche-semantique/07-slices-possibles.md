# Découpage possible en futures slices

Date : 2026-12-08. **Aucune de ces slices n'est ouverte.** Pas de dossier dans `specs/`, pas de spécification, pas de branche. L'ordre est indicatif.

## 1. Préalable : la preuve de concept

La preuve de [06-preuve-de-concept.md](06-preuve-de-concept.md) n'est pas une slice. Elle produit une décision : un modèle, une précision de poids, un moteur, ou l'abandon.

Elle demande des accords explicites : installation d'outils dans un environnement temporaire, téléchargement de poids, choix d'un échantillon de photos.

## 2. Slices possibles

Chacune donne un résultat visible et utilisable, comme le demande le principe I de la constitution.

| Ordre | Slice possible | Résultat visible | Laisse de côté |
|---|---|---|---|
| 1 | **Chercher par contenu dans une bibliothèque** | Importer un modèle. Voir l'analyse avancer et pouvoir l'arrêter. Reprendre après une interruption. Ne pas servir un vecteur périmé. Rester sous un plafond mémoire. Passer en mode « Contenu », valider une description, obtenir une grille classée par proximité, dans la vue et avec les filtres. | DNG, pause sur chaleur ou batterie, plancher de score, changement de modèle, matrice en 8 bits, index approché, grandes tailles |
| 2 | **Une analyse qui dure** | Pause et reprise explicites. Suspension sur chaleur, batterie ou pression mémoire, avec la raison affichée. Fichiers modifiés réanalysés. Vecteurs orphelins purgés. Liste des fichiers non analysés avec leur raison. | file multi-bibliothèques |
| 3 | **DNG seuls et couples DNG+JPEG** | Un couple reste une seule entrée dans un résultat par contenu. Un DNG seul est trouvé. L'inspecteur dit quel fichier a servi. | RAW propriétaires |
| 4 | **Dire quand rien ne ressort** | Message « aucune photo ne ressort nettement », étalonné. « Afficher 200 de plus ». | seuil réglable par l'utilisateur |
| 5 | **Changer de modèle sans mélange** | Importer un second paquet. La recherche continue sur l'ancien pendant la nouvelle analyse. Bascule, puis libération du disque. | plusieurs modèles actifs à la fois |
| 6 | **Grandes bibliothèques** | Mesures à 100 000 photos et au-delà, puis seulement ce qu'elles exigent : matrice 8 bits, fichier projeté en mémoire, ou index approché. | recherche dans plusieurs bibliothèques |
| 7 | **Analyser hors de la bibliothèque affichée** | Une file d'analyse. Les bibliothèques accessibles sont analysées l'une après l'autre. | — |

La slice 1 est le plus petit parcours utile. Elle suffit à juger la fonction sur une bibliothèque de quelques dizaines de milliers de photos.

Trois garanties en font partie, dès ce premier parcours : la reprise après interruption, une mémoire bornée, et l'exclusion des vecteurs périmés. Ce ne sont pas des optimisations. On peut reporter la matrice en 8 bits, le fichier projeté et l'index approché. On ne reporte pas ces trois garanties. La pause explicite, la chaleur et la batterie restent dans la slice suivante : la reprise minimale, elle, est déjà dans la première.

## 3. Ce que la slice 1 devrait trancher en spécification

| Question | Proposition de l'étude |
|---|---|
| Où ranger les vecteurs | Fichier SQLite séparé du catalogue, sans migration de `catalog.sqlite`. |
| Comment fournir le modèle | Import explicite d'un paquet, empreinte vérifiée. |
| Portée de l'analyse | La bibliothèque affichée. |
| Coupe | Les 200 plus proches. |
| Score affiché | Aucun sur la grille. |
| Texte de l'interface | Mots de proximité. Aucun mot de certitude. |
| Essais | Encodeurs remplacés par des doubles déterministes. Aucun poids dans le dépôt, aucun téléchargement pendant les tests. |
| Reprise | Même règle que [03](03-architectures.md), section 2.2. Un lot interrompu est refait. Un vecteur périmé n'est pas servi. |
| Mémoire | File et lots bornés. La matrice a une taille connue. Dépasser le plafond arrête l'analyse et décharge le modèle, plutôt que de grandir sans limite. |

Sur le dernier point : les tests automatisés ne peuvent ni embarquer ni télécharger un modèle. Les encodeurs doivent donc se placer derrière un protocole, avec un double qui renvoie des vecteurs fixes. La qualité du vrai modèle se vérifie hors de la suite de tests, par le protocole de la preuve de concept.

## 4. Points de gouvernance à vérifier avant d'ouvrir une slice

Cette étude ne modifie pas la constitution. Elle signale ce qu'une spécification devra vérifier.

| Point | État |
|---|---|
| Hypothèse ouverte « licences des modèles » | À fermer pour le modèle retenu, après la preuve. |
| Hypothèse ouverte « moteur Facet » | La recherche sémantique n'en a pas besoin. L'hypothèse reste ouverte pour les autres analyses. |
| Contraintes techniques de la constitution (Swift, ImageIO, SQLite) | Core ML et Accelerate sont des composants du système. À confirmer : leur mention est-elle nécessaire ? |
| Famille `ai_` | Les vecteurs en relèvent. Aucune table `cull_` ni `src_` n'est touchée. |
| Sandbox | Inchangé avec l'import explicite. |
| Principe VI | Les essais de qualité exigent des images réelles. Le corpus temporaire proposé demande votre accord. |

## 5. Hors périmètre maintenu

Ces fonctions sont voisines. Elles ne sont pas préparées par les slices ci-dessus.

| Fonction | Remarque |
|---|---|
| Photos semblables à une photo | Les vecteurs d'image le permettraient. Autre parcours, autre interface. |
| Collection intelligente par contenu | Demande une nouvelle version de règle et une politique de rafraîchissement. |
| Recherche dans toutes les bibliothèques | L'application ne charge qu'une bibliothèque à la fois. |
| Texte visible dans les photos | Reconnaissance de caractères. Autre modèle, autre index. |
| Reconnaissance de personnes | Autre modèle, autres enjeux. |
| Mots-clés proposés par l'IA | Écrirait une suggestion là où la recherche ne fait que classer. |
| RAW propriétaires | Exclus par la slice 039. |
