# 03 — Plan, tests, effort et décisions

Ce plan découle de [02-architecture.md](02-architecture.md). Version du 2026-12-01, seconde passe : il est réorganisé pour obtenir d'abord un parcours utile sans IA.

Rien de ce plan n'a été exécuté. Aucun prototype Swift ou Python n'a été lancé, aucune dépendance installée. Toutes les expérimentations prévues utilisent des données synthétiques dans des dossiers temporaires.

## 1. Le premier parcours utile

Six gestes, dans l'ordre où ils servent :

| Geste | Ce que fait l'application | Critère de réussite |
|---|---|---|
| **Ouvrir une bibliothèque** | ajout d'un dossier ; reconnaissance d'une bibliothèque MediaHub par son `library.json` ; arborescence années et mois dans la barre latérale | un dossier `AAAA/MM` s'ouvre avec ou sans `.mediahub/` ; dans le premier cas, le nom et le `libraryId` sont repris |
| **Afficher les photos** | grille, vue détaillée, vignettes | parcours fluide de la bibliothèque d'essai |
| **Lire les tags** | mots-clés des images et des sidecars, hiérarchie, dédoublonnage ; l'inspecteur montre d'où vient chaque mot-clé | un tag écrit dans six champs n'apparaît qu'une fois |
| **Retrouver Architecture** | navigateur de mots-clés ; création d'une collection intelligente en un geste | après ajout du mot-clé à une autre photo puis actualisation, cette photo apparaît dans la collection sans autre action |
| **Créer une collection** | collection manuelle « À imprimer » ; une photo dans plusieurs collections | aucun fichier créé, copié ni déplacé |
| **Conserver les décisions** | garder, à revoir, rejeter, étoiles | décisions retrouvées après relance, après modification des tags d'un fichier, après renommage ou déplacement d'un fichier inchangé |

Ce parcours ne contient ni personnes, ni index MediaHub, ni moteur d'analyse. Il n'exige aucune des autres applications.

## 2. Étapes

### Étape 0 — Vérifications préalables

Trois essais courts et jetables, sans interface aboutie. Ils lèvent les hypothèses dont dépend le parcours.

| Essai | Question | Mesure |
|---|---|---|
| 0a — Lecture des métadonnées | ImageIO lit-il les champs hiérarchiques, `dc:subject`, les mots-clés IPTC et les régions de visage, dans l'image et dans un sidecar ? | pour chaque champ et chaque format (JPEG, HEIC, TIFF, sidecar) : lu, non lu ou partiel. Décide entre ImageIO et une analyse directe du paquet XMP |
| 0b — Grille et catalogue | une grille `NSCollectionView` reste-t-elle fluide ? | voir section 3, premier palier |
| 0c — Empreinte d'image | l'empreinte JPEG proposée est-elle stable et bon marché ? | même image après réécriture de ses métadonnées : même empreinte ; durée par fichier |

- **Critère de réussite** : chaque hypothèse est confirmée ou remplacée ; la bibliothèque SQLite est choisie.
- **Tests** : scripts de génération d'images, de sidecars et de catalogues synthétiques, réutilisés ensuite.

### Étape 1 — Premier parcours utile

- **Contenu** : les six gestes de la section 1. Catalogue avec les tables `src_` (sans personnes) et `cull_` ; identité de base : même chemin modifié, même photo ; fichier inchangé déplacé, même photo ; accès en lecture seule aux dossiers.
- **Critère de réussite** : les six critères de la section 1 ; aucun fichier créé ou modifié dans le dossier de photos ; l'application démarre et sert sans aucune autre application installée.
- **Hors périmètre** : personnes, comparaison, bibliothèques hors ligne, index MediaHub, rapprochement d'un fichier à la fois déplacé et modifié, IA.

### Étape 2 — Identité robuste, règles simples, « À trier »

- **Contenu** : empreinte d'image ; fichier déplacé et modifié ; copies ; file « À rapprocher » pour les cas ambigus ; déplacement entre deux bibliothèques ; sidecars orphelins ; règles sur dates, étoiles, décisions et mots-clés, avec éditeur ; section « À trier » (sans décision, à revoir) ; comparaison de deux à quatre photos ; racine hors ligne ; lecture des notes des fichiers et reprise explicite.
- **Critère de réussite** : chaque ligne du tableau d'identité de l'architecture a son test ; deux copies ambiguës ne sont jamais fusionnées ; une collection « cinq étoiles, juillet 2026, hors rejetées » se met à jour dès qu'une décision change ; une collection couvre deux racines dont l'une hors ligne.

### Étape 3 — Personnes (conditionnelle)

Cette étape ne commence qu'après la vérification de la section 5. Son contenu en dépend.

| Résultat de la vérification | Contenu de l'étape |
|---|---|
| Les fichiers ou sidecars contiennent noms et zones | lecture des régions et des noms ; section Personnes ; règle sur une personne ; désignation facultative d'une branche de mots-clés comme branche de personnes ; contrôle de géométrie et portraits |
| Les fichiers contiennent des noms sans zones | section Personnes par noms ; pas de portraits |
| Les fichiers ne contiennent rien | choix à faire : faire écrire les données par digiKam, ou importer un instantané de son catalogue (famille `dk_`) |

- **Critère de réussite**, sur fixtures : une zone nommée donne une personne ; un nom sans zone donne une personne sans portrait ; un mot-clé `People/Camille` seul ne donne pas de personne ; une suggestion non confirmée de digiKam n'apparaît jamais comme personne ; une zone de géométrie incertaine n'est pas dessinée, mais son nom reste trouvable.

### Étape 4 — Accélération par l'index MediaHub

- **Justification** : modeste et sans risque. Elle n'est requise pour aucune autre étape.
- **Contenu** : import d'un instantané de l'index ; reprise des hachages quand taille et date concordent ; relocalisation d'une bibliothèque par `libraryId` ; replis de l'architecture, section 4 ; paquet de tests de contrat facultatif contre le Core.
- **Critère de réussite** : une bibliothèque synthétique de 20 000 entrées s'affiche sans attendre le parcours complet ; le hachage d'une entrée périmée n'est pas repris ; une version d'index inconnue déclenche le repli annoncé ; l'arborescence `.mediahub/` est identique octet pour octet après usage.

### Étape 5 — Moteur d'analyse, premier parcours

- **Préalable** : l'essai de pilotage du moteur, non exécuté à ce jour. Il lance Facet dans un environnement entièrement temporaire sur une cinquantaine d'images synthétiques et mesure l'isolation, la progression, l'annulation, la reprise, la lecture des résultats, le coût réel et le comportement sous sandbox. Il exige d'installer des paquets Python et de télécharger des modèles dans un dossier temporaire, donc un accord explicite.
- **Contenu** : installation du moteur privé comme action explicite ; client du protocole ; adaptateur ; un seul parcours : netteté, exposition et regroupement en séries avec proposition du meilleur choix. Facet choisit le meilleur cliché d'après son score global `aggregate`, corrigé à la marge par la netteté et les yeux ouverts (`utils/selection.py:31-61`) : cette proposition, comme la note affichée, dépend du profil de modèles (section 7).
- **Critère de réussite** : sur un dossier synthétique contenant des séries simulées, les groupes apparaissent ; la progression s'affiche ; l'annulation répond en quelques secondes ; la reprise ne retraite rien ; les tables `cull_` sont inchangées après deux analyses ; chaque résultat affiche moteur, version et date ; aucun tag IA n'apparaît parmi les mots-clés des fichiers.
- **Tests** : client Swift contre un faux moteur qui rejoue des scénarios du protocole, sans Python ; tests de contrat de l'adaptateur contre le Facet épinglé, dans un environnement temporaire.

### Étape 6 — Extensions selon l'usage réel

À choisir une par une : règles sur les champs IA ; « Séries similaires » dans « À trier » ; yeux fermés et qualité des visages ; score esthétique ; similarité hors série ; tags IA comme suggestions ; export explicite des décisions (instantané JSON, puis XMP) ; ouverture d'un média dans Timeline.

## 3. Performance : un objectif progressif

Deux sortes de tests, à ne pas confondre :

| | Tests de catalogue | Tests de rendu et de décodage |
|---|---|---|
| Donnée | lignes synthétiques dans le catalogue ; **aucune image** | **vraies images** décodables, générées avec un contenu bruité de taille réaliste |
| Ce qu'ils mesurent | requêtes, index SQL, règles, compteurs, mémoire du modèle | ImageIO, lecture disque, caches de vignettes, fluidité de la grille, zoom |
| Coût | secondes ; reproductible ; automatisable | minutes ; dépend de la machine et du disque |
| Limite | ne dit rien de l'affichage | des images générées ne remplacent ni des RAW ni un disque externe lent |

Paliers proposés. Les seuils sont des cibles à étalonner à l'étape 0, pas des mesures.

| Palier | Catalogue | Rendu et décodage |
|---|---|---|
| Étape 0 | 100 000 photos : ouverture, requête d'une page de grille, comptage par décision | 2 000 images générées : défilement, délai des vignettes à froid puis à chaud |
| Étape 1 | 100 000 photos et 500 000 affectations de mots-clés : arbre du navigateur, collection intelligente sur un tag | 5 000 images : le parcours complet |
| Étape 2 | 100 000 photos : actualisation sans changement, rapprochement de 1 000 déplacements, règle combinée | 20 000 images, avec copies et déplacements |
| Étape 4 | index synthétique de 100 000 entrées : import et confrontation | sans objet |
| Avant l'usage réel | sans objet | quelques RAW en copie temporaire, puis une bibliothèque réelle en lecture seule ; les deux avec accord |

Cibles de départ : une page de grille ou un compteur en moins de 100 ms sur 100 000 photos ; une actualisation sans changement proportionnelle au nombre de dossiers, pas au nombre de photos lues ; un écran de vignettes en moins d'une seconde à froid ; défilement sans saccade à chaud.

## 4. Tests temporaires proposés

Tous sur données synthétiques, dans un dossier temporaire supprimé en fin de test. Les sidecars sont des fichiers texte écrits d'après le format que digiKam produit ; les images sont générées et leurs métadonnées embarquées par ImageIO ; le catalogue digiKam d'essai est construit par le test, comme le fait déjà Facet (`tests/test_digikam_connector.py`).

Limite : ces fixtures prouvent que Culling lit ce que le code de digiKam décrit. Elles ne prouvent pas ce que contiennent les vraies photos (section 5).

| Sujet | Cas | Résultat attendu |
|---|---|---|
| **Tags hiérarchiques** | même tag dans quatre champs hiérarchiques, `dc:subject` et IPTC | un seul tag |
| | `Lieux/Architecture` sur une photo, `Architecture` à la racine sur une autre | deux tags distincts par chemin ; les deux trouvés par nom |
| | `Lieux/Architecture/Gothique` | trouvé par la règle `Lieux/Architecture` avec descendants, pas sans |
| | mot-clé à plat contenant `/` | aucune hiérarchie créée |
| | « Architecture » et « architecture » ; même mot en deux formes Unicode | un seul tag ; orthographe du fichier affichée |
| | XMP et IPTC différents ; IPTC seul | XMP retenu ; IPTC utilisé seulement s'il est seul |
| | image et sidecar différents | sidecar retenu, différence signalée ; changer la règle ne relit aucun fichier |
| | fichier portant le marqueur `facet:KeywordState` | ses mots-clés IA classés « écrits par Facet » |
| | tag IA « architecture » sur une photo sans mot-clé | absente de la collection Architecture |
| **Personnes** | même visage en région MWG et en région Microsoft | une seule personne, avec zone |
| | nom Microsoft sans rectangle | personne sans zone |
| | mot-clé `People/Camille` seul | pas de personne ; personne « d'après un mot-clé » après désignation de la branche |
| | région sans nom | comptée comme visage, pas comme personne |
| | orientations 6 et 8 ; dimensions de référence égales, transposées, incohérentes | zone correcte ; zone convertie ; zone non dessinée et nom trouvable |
| | catalogue digiKam synthétique : visage confirmé, suggestion, visage ignoré, tag interne, tag utilisateur nommé « People » | seul le confirmé devient une personne ; l'interne est exclu par sa propriété ; le dossier source est inchangé |
| **Collections** | une photo dans trois collections manuelles | aucun fichier créé ni déplacé |
| | mot-clé ajouté puis retiré d'un fichier, avec actualisation | la photo entre puis sort de la collection intelligente |
| | collection sur deux racines dont l'une hors ligne | membres conservés, affichés depuis le cache |
| | règle de version inconnue ; photo non analysée face à une règle IA | refus propre, collection conservée ; photo comptée « en attente » |
| **Déplacements** | renommage ; déplacement vers un autre mois | même photo |
| | transfert vers une autre racine, observé dans les deux ordres | même photo dans les deux cas |
| | déplacement avec et sans son sidecar | mots-clés conservés ; sidecar orphelin signalé |
| | deux copies identiques présentes, original supprimé | **aucune fusion** ; entrée dans « À rapprocher » |
| | copie ajoutée alors que l'original est présent | deux photos, la seconde marquée copie, sans décision héritée |
| **Changements de métadonnées** | mot-clé ajouté dans l'image, sur place | même photo ; décisions intactes ; résultats IA non périmés |
| | mot-clé ajouté dans le sidecar seul | hachage du fichier inchangé ; tags à jour |
| | orientation EXIF modifiée | même photo |
| | fichier déplacé et mot-clé ajouté entre deux actualisations | rapproché par l'empreinte d'image ; sans empreinte, « À rapprocher » |
| | même chemin, autre photo | ancienne photo absente avec ses décisions ; nouvelle photo créée |
| | index MediaHub périmé après ajout d'un mot-clé | hachage de l'index non repris |
| **Conservation des décisions** | actualisation, import digiKam, analyse simulée | tables `cull_` identiques avant et après, à l'octet |
| | relance ; arrêt brutal pendant une écriture | décisions retrouvées |
| | migration du schéma du catalogue | tables `cull_` préservées |
| | annulation d'une décision | état précédent restauré depuis le journal |
| **Absence d'écriture** | tous les parcours de lecture sur une copie de bibliothèque, `.mediahub/` et sidecars compris | mêmes fichiers, mêmes octets, mêmes dates de modification |

## 5. Vérifications représentatives, à faire plus tard

Elles portent sur des données réelles et demandent donc un accord. Elles conditionnent l'étape 3, pas le premier parcours. De la moins intrusive à la plus complète :

1. **Regarder les réglages de digiKam**, sans rien ouvrir d'autre. Dans « Configurer digiKam », page Métadonnées, onglet Comportement : les cases « tags des images » et « tags de visage » sont-elles cochées ? Onglet Sidecars : quel mode d'écriture, quel nom de fichier ? Depuis quand ? La réponse indique ce qui *peut* se trouver dans les fichiers. Des photos étiquetées avant l'activation peuvent ne rien contenir.
2. **Examiner un échantillon copié.** Vingt à trente fichiers choisis par l'utilisateur, copiés dans un dossier temporaire : une photo récente avec des personnes, une ancienne, une en orientation portrait, un RAW avec son sidecar s'il en existe, un HEIC, au moins une de chaque bibliothèque. Lecture de la liste des champs présents sur les copies seulement. Résultat : quels champs existent, sous quelle forme, avec quel repère pour les zones.
3. **Compter sur une bibliothèque**, en lecture seule : proportion de photos avec mots-clés, avec noms, avec zones. C'est ce que fait la première actualisation de l'application ; ce comptage peut donc attendre l'étape 1.
4. **Catalogue digiKam** : seulement si les points précédents montrent que les fichiers ne suffisent pas. Savoir d'abord s'il est en SQLite ou en MySQL ; l'import d'instantané ne vaut que pour SQLite.

## 6. Estimation indicative

En jours de développement concentré.

| Étape | Estimation | Cumul |
|---|---|---|
| 0 — Vérifications préalables | 2 à 4 j | 2 à 4 j |
| 1 — Premier parcours utile | 12 à 18 j | **14 à 22 j** |
| 2 — Identité, règles, « À trier » | 8 à 12 j | 22 à 34 j |
| 3 — Personnes, lecture des fichiers | 4 à 7 j | 26 à 41 j |
| 3 — supplément si instantané digiKam | 4 à 6 j | |
| 4 — Index MediaHub | 2 à 4 j | 28 à 45 j |
| 5 — Moteur, premier parcours | 10 à 15 j | 38 à 60 j |
| 6 — chaque extension | 3 à 8 j | |

Hypothèses :

- une personne, assistée par un agent de code, travaillant par tranches courtes comme dans la suite ;
- hors distribution, signature, notarisation et intégration continue ;
- ImageIO lit les champs attendus ; sinon, ajouter 2 à 4 jours à l'étape 1 pour une analyse directe du XMP ;
- incertitude d'environ 50 %, surtout sur les étapes 3 et 5, qui dépendent de données et d'un moteur non examinés.

## 7. Diffusion, usage commercial et modèles

Trois questions distinctes, souvent confondues :

- **Diffuser** : mettre l'application à disposition d'autres personnes, gratuitement ou non.
- **Usage commercial** : se servir de l'application, ou de ce qu'elle produit, dans une activité rémunérée. Cela peut concerner une application jamais diffusée.
- **Conditions propres à chaque modèle** : elles portent sur l'**usage** du modèle par la personne qui le fait tourner, et parfois sur sa redistribution.

« Diffusé » ne signifie donc pas « commercial ». Une application gratuite peut être utilisée par un photographe professionnel ; une application privée peut servir à un travail payé.

### Ce que disent les licences, telles que Facet les rapporte

| Composant | Condition | Portée |
|---|---|---|
| Code de Culling | licence MIT (fichier `LICENSE` du dépôt) | diffusion libre |
| Code de Facet | licence MIT | installable tel quel, avec sa notice |
| MediaHub | aucune licence | sans effet sur l'application, qui n'en reprend aucun code ; ne concerne que le paquet de tests de contrat, non diffusé |
| digiKam | GPL | sans effet : Culling lit des fichiers et un schéma, il ne reprend pas de code |
| pyiqa (TOPIQ, LIQE et autres) | code PolyForm Noncommercial, poids CC BY-NC-SA | usage non commercial uniquement ; profil par défaut de Facet |
| InsightFace buffalo_l | poids réservés à la recherche non commerciale | plus étroit que « non commercial » : même un usage personnel n'est pas clairement couvert |
| Q-ReAlign, YuNet, SFace, SigLIP 2, OpenCLIP, MediaPipe | licences permissives | profil `commercial` de Facet |
| Tête CLIP-MLP, SAMP-Net, U2-Net-P | licence des poids non déclarée | statut incertain |

Source : `docs/THIRD_PARTY_MODELS.md` et `licensing.py:1-16` de Facet, qui précisent ne pas être un avis juridique et ne pas avoir vérifié les licences des jeux de données d'entraînement.

### Conséquences par situation

| Situation | Profil par défaut de Facet | Profil permissif | Points ouverts |
|---|---|---|---|
| Usage personnel, sans diffusion, hors activité rémunérée | modèles de qualité utilisables ; reconnaissance faciale InsightFace incertaine | utilisable | la reconnaissance faciale n'est pas nécessaire à Personnes |
| Usage par l'auteur dans une activité rémunérée, sans diffusion | **non** : c'est un usage commercial des modèles | utilisable ; scores différents | à quel moment un tri devient-il « commercial » : à apprécier |
| Diffusion gratuite | chaque utilisateur télécharge les modèles et reste tenu par leurs licences ; l'application ne redistribue aucun poids | utilisable par tous | quel profil proposer par défaut ; comment informer ; inclure ou non le paquet pyiqa dans un installeur |
| Diffusion payante, ou usage commercial par les utilisateurs | non | utilisable ; composants « incertains » à exclure | vérification juridique avant diffusion |

Ce qui ne dépend d'aucun de ces choix : tout le premier parcours, les mots-clés, les personnes, les collections et les décisions. Seul le contenu de l'étape 5 en dépend.

Ces choix restent ouverts. L'architecture les rend réversibles : le profil est un réglage du moteur, il est enregistré avec chaque exécution (`ai_run.licensing_mode`), et des résultats obtenus sous un profil ne sont jamais mélangés à ceux d'un autre.

## 8. Décisions

### Pour démarrer le premier parcours

Trois décisions, et elles seules :

1. **Autoriser l'écriture de code dans ce dépôt et l'exécution d'essais sur données synthétiques.** Jusqu'ici, rien n'a été lancé.
2. **Accès SQLite : GRDB ou le module système.** GRDB est une dépendance tierce, sous licence MIT, à télécharger par SwiftPM. Elle apporte les migrations et l'observation de requêtes, utile aux compteurs de la barre latérale. Le module système évite toute dépendance au prix d'une couche à écrire. Recommandation : GRDB.
3. **Application sandboxée, en lecture seule sur les dossiers de photos.** Recommandation : oui. C'est ce qui garantit, par le système, qu'aucune bibliothèque n'est modifiée.

### Avant l'étape 3 (Personnes)

4. Le résultat de la vérification de la section 5.
5. Si les fichiers ne contiennent pas les personnes : les faire écrire par digiKam, de préférence dans des sidecars, ou importer un instantané de son catalogue.

### Avant l'étape 5 (moteur)

6. L'usage visé, parmi les situations de la section 7, donc le profil de modèles.
7. Quel Facet épingler : l'amont, qui publie des versions étiquetées, ou le fork, qui a 71 commits d'avance.
8. L'accord pour une installation Python temporaire, nécessaire à l'essai de pilotage.

### Choix par défaut, modifiables sans conséquence lourde

| Question | Choix par défaut proposé |
|---|---|
| États de tri | quatre : sans décision, garder, à revoir, rejeter |
| RAW et JPEG d'une même prise de vue | décision commune à la paire |
| Priorité image ou sidecar | sidecar, champ par champ ; réglable par bibliothèque |
| Mots-clés : où les parcourir | navigateur ouvert depuis la barre de filtres ; pas de sixième section |
| Recherche d'un tag | par chemin depuis le navigateur, par nom depuis la recherche libre |
| Notes présentes dans les fichiers | affichées à part ; reprise comme étoiles sur demande seulement |
| Version minimale de macOS | 14, comme le reste de la suite |
| Tests RAW | copies temporaires de quelques fichiers, avec accord |
| Méthode de travail | tranches Spec-Kit allégées, comme MediaHub et Timeline |

## 9. Propositions ultérieures dans les autres projets

Aucune n'a été exécutée. Aucune n'est nécessaire au plan ci-dessus.

| Projet | Proposition | Intérêt |
|---|---|---|
| MediaHub | publier la liste des bibliothèques dans un fichier partagé et documenté | retrouver dans Culling les bibliothèques connues de MediaHubUI |
| MediaHub | déplacer les sidecars avec leur image lors d'un transfert et d'une mise en quarantaine | éviter les sidecars orphelins |
| MediaHub | recenser les sidecars et `cr3` dans l'index ; tolérer les versions mineures futures | index plus complet pour les lecteurs |
| MediaHub | ajouter un fichier de licence ; étiqueter des versions du Core | lever l'ambiguïté de réutilisation ; épinglage lisible |
| MediaHubUI | importer une liste de rejets vers la quarantaine | relier le tri à la suppression, sous contrôle de MediaHub |
| Timeline | schéma d'URL pour afficher un média ; lecture d'un instantané des décisions | « ouvrir dans Timeline » ; n'afficher que les photos gardées |
| digiKam (réglage, pas code) | activer l'écriture des tags et des visages, de préférence en sidecars | rendre mots-clés et personnes lisibles par tout logiciel |
| Facet | export complet des résultats, visages et séries compris ; dossier InsightFace configurable ; sortie JSON pour l'analyse à blanc | simplifier l'adaptateur ; isolation complète |

## 10. Synthèse

**Ce que les précisions changent**

- L'ordre : mots-clés, collections et décisions d'abord ; personnes ensuite, si les données existent ; moteur d'analyse en dernier.
- MediaHub : un petit décodeur en lecture seule remplace la dépendance au paquet `MediaHub`. Le dépôt compile seul.
- L'identité : on distingue la photo, le fichier et l'image. Une modification de tags ne fait perdre aucune décision ; deux copies ambiguës ne sont jamais fusionnées d'office.
- Les données : quatre familles séparées au lieu de trois, pour ne jamais confondre un mot-clé d'un fichier, un tag du catalogue digiKam, une suggestion de l'IA et une décision de Culling.
- Les personnes : une fonction conditionnelle. digiKam n'écrit pas les visages dans les fichiers par défaut ; leur présence reste à vérifier.

**Architecture recommandée**

Une application native avec son catalogue SQLite privé, en lecture seule sur les dossiers de photos. Elle lit les mots-clés et les personnes dans les images et les sidecars, reconnaît une bibliothèque MediaHub à son `library.json`, et garde ses collections et ses décisions pour elle. Le catalogue digiKam et le moteur Facet sont deux compléments facultatifs, chacun dans sa propre famille de données.

**Premier parcours réalisable**

Ouvrir une bibliothèque, afficher les photos, lire les tags, retrouver Architecture, créer une collection et conserver les décisions de tri : 14 à 22 jours, vérifications préalables comprises, sans aucune autre application ni moteur.

**Décisions nécessaires pour le démarrer**

Autoriser le développement et les essais sur données synthétiques ; choisir GRDB ou le module SQLite du système ; confirmer l'application sandboxée en lecture seule.

| Dépendance | Statut |
|---|---|
| macOS, ImageIO, AppKit, SwiftUI, SQLite | obligatoires |
| GRDB | selon la décision 2 |
| Dépôt MediaHub | jamais requis ; utile seulement au paquet de tests de contrat |
| Applications MediaHubUI et Timeline | facultatives |
| digiKam et son catalogue | facultatifs ; lecture sur demande seulement |
| Moteur Facet privé et ses modèles | facultatifs ; installés à la demande, après le premier parcours |
| Facet personnel et sa base | jamais utilisés |
