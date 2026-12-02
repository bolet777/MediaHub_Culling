# Contrat : section « PERSONNES », vue d'une personne, bloc de la photo

**Statut (2026-12-02)** : implémenté ; les textes sont ceux de `PeopleText` (`Sources/MediaHubCulling/PeopleSection.swift`).
**Validé à la main par l'utilisateur le 2026-12-02** (cinq contrôles, `verification.md`, section 3 bis), y compris le libellé « Aucune personne lue » accompagné de l'avertissement ; l'agent n'a vu aucun rendu (essais hors écran seulement).

Réutilise sans les redéfinir : la grille, la sélection, l'aperçu, les pastilles, le clavier, l'avance
automatique (001 à 003) ; la barre de portée, `leaveActiveScope()`, `requestGridFocus` et le nombre
« provisoire » (004, 005).

## 1. Vocabulaire

On dit **« personne »** (le mot de l'utilisateur et de la maquette) mais **jamais** « identifiée »,
« reconnue », « même personne », « visage reconnu ». Le texte d'aide explique ce qu'est une ligne :
**un nom inscrit dans les fichiers** (FR-019). On dit « photos », pas « images ».

## 2. Section de la barre latérale

| Élément | Règle |
|---|---|
| Place | après « Collections intelligentes » ; **toujours** présente pour une bibliothèque affichée |
| En-tête | « PERSONNES », infobulle et aide : « Noms inscrits dans les fichiers (zones de visage, personnes représentées). Des personnes de même nom y sont réunies. GIF et WebP : seuls les sidecars sont lus. » |
| Ligne | avatar neutre identique (cercle, pictogramme), nom (orthographe la plus fréquente), nombre à droite ; une ligne = une forme de comparaison |
| Ordre | nombre de photos décroissant, puis nom (casse ignorée, accents conservés) |
| Longueur | 8 lignes ; au-delà : « Toutes les personnes (N) » déplie le reste **sur place** ; « Moins de personnes » replie. Pas de recherche. |
| Nombre | nombre de **photos** de la bibliothèque ; suffixe « … » tant qu'une découverte ou une lecture est en cours |
| Ligne active | surlignée comme les autres sections ; on quitte par le bouton de la barre ou la ligne de la bibliothèque (le comportement d'un second clic n'est pas défini : comme les collections de la 005, non vérifié ici) |
| Menu contextuel | **aucun** (rien à renommer, fusionner ni supprimer : FR-020) |
| Étiquette VoiceOver | « Personne Camille, 6 photos » ; « nombre provisoire » pendant la lecture |

États sans ligne :

| Situation | Texte |
|---|---|
| lecture des fichiers en cours, aucune personne encore | « Lecture des fichiers… » |
| lue, aucune personne | « Aucune personne inscrite dans les fichiers. » |
| photos dont la lecture a échoué (`unread` pour une vraie raison : image ou sidecar illisible) | ligne de limite, sous la liste ou l'état : « N photos : personnes non lues. » (N = 1 : « 1 photo : personnes non lues. ») |
| photos dont la lecture est **potentiellement incomplète** (noms MWG de HEIC ou HEIF non pris en charge, régions non interprétées) | **autre** ligne de limite : « Lecture des noms de personnes potentiellement incomplète (N photos). » ; jamais confondue avec la précédente, jamais « aucune personne » |
| aucune bibliothèque affichée | la section n'existe pas |

La **liste complète** n'est jamais tronquée silencieusement : « Toutes les personnes (N) » dit N.

## 3. Vue d'une personne

Cliquer une ligne (ou un nom du bloc de la photo) :

- remplace la portée courante (filtre, collection intelligente, collection manuelle) par la vue de cette
  personne ; **exclusivité** (FR-011) ; aucune combinaison ;
- la grille montre **exactement** les photos du nombre de la ligne, dans l'ordre de la bibliothèque ;
- la sélection est conservée si sa photo est dans la vue ; sinon elle suit les règles existantes de la
  grille (photo qui sort sans geste : sélection vidée, 003) ;
- le clavier reste à la grille (`requestGridFocus` après le clic) : flèches, `P`, `X`, 1 à 5 agissent aussitôt ;
- barre (même disposition que la barre des collections) : **« Personne : Camille · 7 photos sur 29 »**,
  suffixe **« · résultat partiel, lecture en cours »** pendant une lecture, bouton **« Quitter la personne »** ;
  texte d'accessibilité de la barre : « Personne Camille, nom inscrit dans les fichiers. Des personnes de même
  nom y sont réunies. » ;
- **Quitter** (bouton, clic sur la ligne de la bibliothèque, changement de bibliothèque) rend **toute** la
  bibliothèque, la sélection étant conservée si sa photo y est ;
- **Personne sans photo** (plus aucun fichier ne porte le nom après actualisation) : la vue **reste**, la
  ligne reste à « 0 », la grille est vide avec le message : « Aucune photo de la bibliothèque ne porte plus ce
  nom. » et « Quitter la personne » ; elle ne se ferme jamais seule ; elle disparaît de la liste **après**
  la sortie (FR-014) ;
- **Photo disparue** de la bibliothèque : elle quitte la vue (donnée recalculée) ;
- **Décisions** : écrites comme partout (002) ; la décision reste attachée à la photo, pas à la personne.

## 4. Bloc « Personnes » du panneau de droite

Placé **après** « Mots-clés » (deux blocs de lecture de fichiers, puis « Collections » de la 005). Tient dans
la largeur existante (pas de `fixedSize` horizontal sur un texte flexible).

| Contenu | Texte |
|---|---|
| Titre | « Personnes » |
| `withPeople` | une ligne par `name_key`, triée casse ignorée : nom (orthographe de **cette photo**), puis provenance et nature en gris : « image · zone de visage », « sidecar · nom seul », « image et sidecar · zone de visage »… ; plusieurs schémas pour une même provenance : « (MWG, Microsoft) » en infobulle |
| Visages sans nom | « 1 visage sans nom » / « N visages sans nom » (une ligne grise, **pas** une personne) |
| Zones invalides | « 1 zone de géométrie invalide » (grise) ; la géométrie elle-même n'est ni stockée ni affichée |
| `noPerson` (lecture complète) | « Aucune personne inscrite » |
| `noPerson` avec **limitation** | « Aucune personne lue » + « Lecture des noms de personnes potentiellement incomplète » suivie de la raison (« des zones de visage sont présentes mais n'ont pas pu être interprétées » ; ou « les noms des régions MWG de ce format (HEIC, HEIF) ne sont pas pris en charge. Les noms des autres structures, et ceux d'un sidecar, sont lus. ») ; **jamais** « visages sans nom » |
| `withPeople` avec limitation | les noms lus **et** la même ligne de limitation |
| `unread` | « Personnes non lues » + la raison : « L'image n'a pas pu être lue… », « Les personnes intégrées à ce format (GIF, WebP) ne sont pas lues. Seul un sidecar l'est. », « Le sidecar « x.xmp » est illisible… » |
| `pending` | « Personnes pas encore lues » ; pendant la lecture : « Lecture des personnes en cours… » |

Un nom du bloc est un **bouton** (ouvre la vue de la personne, rend le clavier à la grille). Les noms sont
sélectionnables (copie). Étiquette VoiceOver : « Personne Camille, provenance image, zone de visage ».

## 5. Actualisation et relancement

- **⌘R** : `refresh()` existant : découverte puis lecture des seuls fichiers modifiés (mots-clés **et**
  personnes). La section, les nombres, la vue active et le bloc de la photo suivent **sans autre geste**.
- **Relancement** : la section revient du catalogue (aucun fichier relu), la vue personne **n'est pas**
  restaurée (comme le filtre et les collections ouvertes).
- **Première ouverture après la mise à jour** : chaque photo déjà lue est relue **une fois** ; la progression
  de lecture existante l'affiche (« Lecture des mots-clés et des personnes : n sur N ») ; nombres provisoires.
- **Dossier inaccessible** : les personnes lues restent affichées ; rien n'est effacé ni relu.

## 6. Clavier, disposition, accessibilité

- Toute action de la section et du bloc (clic sur une ligne, sur un nom, sur « Quitter », dépliage) rend le
  clavier à la grille.
- Aucune feuille, aucune confirmation, aucun menu : donc **aucun vol de clavier** à prévoir.
- Taille minimale de fenêtre et trois colonnes **inchangées** ; noms longs tronqués au milieu avec infobulle ;
  41 personnes et une photo à 41 noms : la barre latérale et le panneau défilent.
- Tout état est lisible sans couleur (texte, pictogramme d'avertissement comme dans le bloc des mots-clés).

## 7. Ce que ce contrat ne promet pas

Un rendu essayé (rien n'est vu) ; le comportement avec de vrais fichiers, **digiKam compris** (les fixtures ne prouvent que les cas testés) ; un vrai fichier HEIF (non essayé) ; la restauration de la vue au
relancement ; une recherche ; un tri autre que le nombre ; la reconnaissance d'une personne sous deux noms.
