# Étude ciblée : comparer deux prises (slice 010)

**Date** : 2026-12-02 | **Statut** : étude avant plan, **aucun code**. Elle repose sur la **lecture du code de la 009** (`ViewerController`, `ViewerImageLoader`, `ViewerCanvasView`, `PhotoArea`, `AppModel.decide`) et sur les **mesures de la 009** (`specs/009-photo-viewer/research.md`, section 4, images synthétiques, cette machine). **Rien n'a été mesuré pour deux volets** : c'est la tâche T004, **avant** l'implémentation du 100 % à deux.

## 1. Évolutions par rapport au cadrage de la 009 (section 10)

| Point | Cadrage 009 | Décision 010 | Pourquoi |
|---|---|---|---|
| Geste de choix | `C` dans la grille | **inchangé**, **plus** `C` dans la vue agrandie | on parcourt souvent les prises avec la vue agrandie ; le geste reste le même |
| Marque | une seule, en mémoire | **inchangé** ; bandeau visible au-dessus de la grille ; effacée par tout changement de vue | la marque ne doit pas survivre à ce qu'elle désigne |
| Photo active | cadre épais + « Active », Tab ou clic | **inchangé** ; l'active **est** la photo sélectionnée | une seule source de vérité : `decide`, le panneau de droite et les règles de sélection fonctionnent **sans changement** |
| Avance automatique | désactivée, bouton grisé | **inchangé**, mais **c'est la seule règle de la 002 qui change** et elle est testée comme telle | une décision ne doit pas déplacer une photo dont on compare le détail |
| Sortie | Échap | Échap, **Espace** et « Retour à la grille » (comme la 009) | cohérence avec la vue agrandie |
| Mémoire | « deux pleines résolutions au plus, plafond par photo : la moitié si la mesure l'exige » | **budget partagé** de 100 Mpx pondérés pour les deux, plafond d'une photo **inchangé**, **refus et non éviction** | la moitié du plafond interdirait de juger à 100 % une photo de 60 Mpx **que la 009 accepte**, sans abaisser la crête ; la somme borne la crête exactement comme un seul décodage de la 009 (section 3) |
| Zoom synchronisé | reporté | **reporté** (section 8) | sens indéfini quand les tailles ou orientations diffèrent |

## 2. Interaction

### Choisir (marque)

```text
grille, photo P sélectionnée
  C, pas de marque            -> marque P ; bandeau ; rien ne s'ouvre
  C, marque sur P             -> marque retirée
  C, marque sur A (A ≠ P)     -> comparaison (A à gauche, P à droite, P active)
  Échap                       -> marque retirée (si elle existe)
vue agrandie (009) sur P
  C                           -> mêmes trois cas ; la vue reste ouverte pour marquer, se ferme pour comparer
comparaison
  C                           -> aucun effet
```

Pas de sélection multiple, pas de glisser-déposer, pas de menu contextuel (reportés, section 8). Le bandeau est un texte **avec un symbole** (jamais la couleur seule) ; un repère sur la **vignette** marquée serait plus visible mais touche le dessin de chaque cellule de la grille : **reporté**, choix D3.

### Les deux volets

| Élément | Règle |
|---|---|
| Disposition | côte à côte, largeurs égales, **gauche = marquée**, **droite = choisie en second** ; les volets **ne s'échangent pas** |
| Photo active à l'ouverture | **la seconde** (celle que l'utilisateur vient de choisir) |
| Active = sélectionnée | `selectedPhotoID` vaut l'identifiant de l'active ; **toute** décision, tout panneau de droite et toute règle de sélection existante passent par là |
| Marque visuelle de l'active | cadre épais **et** étiquette « Active » dans l'en-tête du volet |
| En-tête d'un volet | nom, « n sur N », décision, niveau, dimensions orientées, notice passagère |
| Pourcentages | **chacun le sien** : « Ajusté : 31 % » à gauche et « Ajusté : 46 % » à droite sont normaux et dits |

### Clavier (sous la garde de la 002, étendue)

| Touche | Dans la comparaison |
|---|---|
| `Tab`, `Maj + Tab` | l'autre volet devient actif (la sélection suit) ; aucune image ne bouge |
| `←`, `→` | **remplace la photo active** par la précédente ou la suivante de la grille affichée, **en sautant la photo de l'autre volet** ; s'arrête aux extrémités ; la nouvelle photo s'ouvre ajustée ; l'autre volet est intact |
| `↑`, `↓` | aucun effet |
| `Z` | bascule **le volet actif** entre ajusté et 100 % |
| `Maj + flèches` | déplacent l'image **du volet actif** à 100 % (64 points) |
| `P` `R` `X` `U` | décision sur **la photo active** ; **aucune avance** |
| `Échap`, `Espace` | sortie vers la grille |
| `C` | aucun effet |

### Pointeur

| Geste | Effet |
|---|---|
| Clic sur un volet **inactif** | l'active ; **rien d'autre** |
| Double-clic sur un volet | l'active (premier clic) puis bascule **son** zoom (second clic) |
| Glisser, molette, trackpad, Maj + flèches | déplacent **le volet actif seulement** (état d'affichage seulement, ni décision ni sélection) ; sans effet sur un volet inactif |
| « Retour à la grille » | sortie |

**Décision de l'utilisateur (validation du périmètre)** : en v1, le zoom et le déplacement se limitent au volet **actif** ; un volet inactif ne change pas en silence. La première rédaction de ce document prévoyait la molette sous le pointeur ; elle est **abandonnée** (D2 tranchée). Le premier clic sur un volet inactif l'active **sans** déplacer ni zoomer, double-clic compris.

### Transitions

| De | Vers | Geste | Sélection | Focus |
|---|---|---|---|---|
| Grille | Grille + marque | `C` | inchangée | grille |
| Grille ou vue agrandie | Comparaison | `C` avec marque ailleurs | **la seconde photo** (active) | **volet actif** |
| Comparaison | Grille | Échap, Espace, bouton | **la photo active**, visible | **grille** (`requestGridFocus`) |
| Comparaison | Grille (forcé) | changement de bibliothèque, période, collection, personne ou filtre ; sélection vidée | règles existantes | grille |
| Comparaison | (rien) | feuille ouverte | — | la garde bloque `Z`, Tab, flèches, décisions comme dans la grille |

### Sélection pendant la comparaison

Le seul chemin qui change `selectedPhotoID` pendant la comparaison est la comparaison elle-même (Tab, clic, flèches). Si le modèle reçoit **une autre** sélection (cas non prévu), la règle est : une valeur égale à la photo inactive **active le volet inactif** ; toute autre valeur **remplace la photo active** ; `nil` **ferme** la comparaison. Cette règle évite qu'une sélection du modèle et un volet divergent ; elle est testée.

## 3. Mémoire : budget, chargement, annulation

### Ce que la 009 a mesuré (rappel, `specs/009-photo-viewer/research.md`, section 4)

- Une image décodée pèse **3,8 Mo par million de pixels pondérés** (8 bits RGBA) : 92 Mo à 24 Mpx, 183 Mo à 48 Mpx, 381 Mo à 100 Mpx. Le 16 bits compte double.
- La **crête pendant un décodage ≈ 3 × la taille décodée** (≈ 1,1 Go pour 100 Mpx).
- Décodage : 0,13 à 0,58 s selon format et taille ; ImageIO **ne s'interrompt pas** : une demande annulée **finit** et son résultat est jeté ; une petite image demandée juste après a attendu 0,48 s.
- Plafond d'**une** photo : 100 Mpx pondérés, vérifié **avant** décodage.

### Le risque de la comparaison

Deux volets peuvent demander deux pleines résolutions. Sans règle, deux photos de 100 Mpx vivraient ensemble (≈ 760 Mo résidents) et la seconde se décoderait **pendant** que la première reste en mémoire (≈ 380 Mo + crête de ≈ 1,1 Go, soit ≈ 1,5 Go) : c'est le cas que la 009 **n'a pas mesuré** et que cette slice **ne suppose pas acceptable**.

### Budget partagé (décision)

| Règle | Valeur | Raison |
|---|---|---|
| Plafond d'**une** photo | 100 Mpx pondérés (009, inchangé) | la 009 l'a mesuré |
| **Budget partagé** des pleines résolutions **vivantes ou en cours de décodage** des deux volets | **100 Mpx pondérés au total** (même constante que le plafond d'une photo) | voir ci-dessous |
| Décodages de pleine résolution simultanés | **un seul** (limiteur **commun** aux deux volets) | la crête vient du décodage |
| Image ajustée | **une par volet**, décodée à la taille du **volet** (au plus 4 096 px, ≈ 64 Mo au pire, quelques Mo en pratique) | borne par la zone, pas par l'original |
| Dépassement | **refus avant tout décodage**, texte chiffré, **jamais d'éviction silencieuse** de l'autre volet | l'utilisateur garde ce qu'il regarde ; il choisit de libérer |
| Préchargement des voisines, mise en cache de pleines résolutions | **aucun** | borne la mémoire |

**Pourquoi la somme borne la crête.** Soit `R` le poids déjà résident (l'autre volet) et `D` celui du décodage en cours, avec `R + D ≤ 100` (le budget). La crête est environ `R + 3D` (résident plus crête de décodage) : `R + 3D = (R + D) + 2D ≤ 100 + 2D ≤ 300` Mpx-équivalents, maximum atteint seulement pour `R = 0`, `D = 100`, **le cas d'une photo seule de la 009 (≈ 1,1 Go)**. Exemples chiffrés (8 bits, 3,8 Mo par Mpx ; **calculs, non mesures**) :

| Cas | R | D | Crête ≈ R + 3D |
|---|---|---|---|
| 2 × 24 Mpx | 92 Mo | 92 Mo | ≈ 370 Mo |
| 2 × 45 Mpx | 171 Mo | 171 Mo | ≈ 690 Mo |
| 48 + 48 Mpx (96 ≤ 100) | 183 Mo | 183 Mo | ≈ 730 Mo |
| 56 + 48 Mpx (104 > 100) | — | — | **refusé** pour le second |
| 1 × 100 Mpx (009) | 0 | 381 Mo | ≈ 1,1 Go (mesuré) |

La crête **de la comparaison ne dépasse donc pas celle de la 009** si l'hypothèse « crête ≈ 3 × taille décodée » tient aussi quand une autre image est résidente. **C'est ce que T004 mesure** (ci-dessous). **Réserve maintenue** : sur une machine à 8 Go la crête de 1,1 Go est déjà à surveiller (constante `ViewerImageLoader.defaultPixelLimit`).

**Image ajustée en parallèle.** Les décodages d'images **ajustées** ne passent pas par le limiteur des pleines résolutions (comme en 009) : deux volets en demandent **au plus deux** à la fois. Pour un JPEG, ImageIO décode réduit (peu de mémoire) ; pour un PNG ou un TIFF de 48 Mpx, le décodage transitoire peut approcher la taille décodée. **Non mesuré** : T004 le mesure aussi ; **repli décidé d'avance** : si la mesure le justifie, les images ajustées passent par le **même** limiteur que les pleines résolutions (un décodage à la fois, quelques dixièmes de seconde de latence en plus).

### Cycle de vie d'une pleine résolution

```text
Z sur le volet V
  1. lire l'en-tête (dimensions, orientation, profondeur) — aucun pixel
  2. poids pondéré > plafond d'une photo      -> refus « trop grande » (009), rien décodé
  3. réserver le poids dans le budget partagé -> refus « budget » si total + poids > 100 Mpx
  4. attendre le limiteur commun (un décodage à la fois)
  5. décoder ; si annulé pendant le décodage : l'image est jetée, la réservation est rendue À LA FIN du décodage
  6. publier seulement si volet, photo et génération sont toujours ceux du volet V
La réservation vit tant que le volet garde l'image ; elle est rendue quand le volet repasse en ajusté,
change de photo ou ferme. Une demande annulée AVANT le limiteur rend sa réservation tout de suite.
```

### Protection contre les résultats périmés

Trois garde-fous **indépendants** (comme en 009) : annulation de la tâche et du chargeur ; **identifiant de photo** ; **génération** du volet. S'y ajoute le **volet** : un résultat porte « gauche » ou « droite » et ne peut **jamais** être publié dans l'autre. Les générations sont **par volet** : remplacer la photo de gauche **n'invalide pas** les résultats de droite. Un test présente un résultat périmé **directement** à la publication (comme les tests V03 de la 009), parce que les autres garde-fous le masqueraient.

### Mesure T004 (sur demande, aucune assertion de temps)

`CULLING_COMPARE_MEASURE=1`, images synthétiques en dégradé (ni photos réelles ni machine plus modeste) :

| Mesure | Question | Critère de décision |
|---|---|---|
| **M1** | une image de 48 Mpx 8 bits **résidente** + décodage d'une seconde de 48 Mpx : crête du processus ? | **≤ 1,2 Go** (la crête mesurée de la 009 + 10 %) ; sinon **le budget partagé baisse** (64 Mpx pondérés) et le texte du refus change |
| **M2** | deux décodages **d'images ajustées** de PNG 48 Mpx simultanés pendant un décodage de pleine résolution : crête ? | **≤ 1,5 Go** ; sinon les images ajustées passent par le limiteur commun |
| **M3** | remplacer la photo d'un volet pendant que l'autre décode en pleine résolution : attente de la nouvelle image ajustée | informatif ; si **> 1 s**, l'image ajustée passe aussi par la **voie rapide** (son propre limiteur) et on le dit |

**Point de décision** : si M1 contredit le calcul **et** que 64 Mpx ne suffit pas à tenir 1,2 Go, **arrêter et informer l'utilisateur avant l'US2** (budget plus bas, ou 100 % **un seul volet à la fois**). L'US1, l'US3 et l'US4 ne dépendent pas de cette décision.

### Résultat de T004 (réalisé le 2026-12-02, **cette machine : 64 Go**, images synthétiques en dégradé, aucune assertion de temps)

Mesure **sur demande** : `CULLING_COMPARE_MEASURE=1 swift test --filter CompareMeasureTests`. Trois grandeurs : la **crête d'empreinte** (`phys_footprint`), la **mémoire résidente** (`resident_size`) et la **taille calculée des tampons tenus** (octets par ligne × hauteur). L'empreinte seule **sous-estime** : elle n'a pas compté un tampon décodé tenu (+1 Mo mesuré pour une image de 183 Mo), d'où les deux autres. La mémoire résidente de départ est **polluée par les tests précédents du même processus** (8 à 2 312 Mo selon la mesure) : lire les **écarts**, pas les absolus.

| Mesure | Résultat | Critère | Verdict |
|---|---|---|---|
| **M1** 48 Mpx résidente + décodage d'une seconde 48 Mpx (8 bits) | PNG : empreinte **+547 Mo**, résidente **+764 Mo**, empreinte + tampon résident calculé **731 Mo** ; JPEG : +551 / +760 / **734 Mo** ; décodage 0,16 à 0,28 s | ≤ 1,2 Go | **atteint** (calcul `R + 3D` ≈ 730 Mo : confirmé) ; **budget 100 Mpx conservé** |
| **M2** pleine résolution 48 Mpx + deux images ajustées de PNG 48 Mpx simultanées | empreinte **+584 Mo**, résidente **+670 Mo** ; tout fini en 0,31 s | ≤ 1,5 Go | **atteint** |
| **M3** image ajustée demandée pendant la pleine résolution de l'autre volet | JPEG 12 Mpx : 0,03 s hors limiteur, 0,15 s derrière le limiteur (attente 0,12 s) ; PNG 48 Mpx : 0,26 s hors limiteur, 0,40 s derrière | > 1 s ⇒ voie rapide | **critère non franchi** : le limiteur coûterait ≈ 0,12 s ; **aucune voie rapide n'est nécessaire pour la latence** |
| **M4** (ajouté) image résidente + pleine résolution **annulée encore en cours** + remplacement + deux images ajustées, ressources partagées | empreinte **+583 Mo**, résidente **+949 Mo**, deux images tenues calculées 366 Mo ; **budget réservé pendant l'annulation : 96 Mpx ≤ 100** | informatif | le budget en pixels **reste borné**, mais **la mémoire réelle (≈ 950 Mo) n'est pas le budget** |
| **M5** (ajouté) douze images ajustées de PNG 48 Mpx demandées à 20 ms d'écart, **sans** plafond commun | empreinte **+310 Mo**, résidente **+422 Mo**, 1 image livrée sur 12 | informatif | **les décodages annulés s'empilent** : plafond commun nécessaire |
| **M5 bis** idem avec le plafond commun de **2** | empreinte **+54 Mo**, résidente +0 Mo ; la dernière image attendue 0,26 s après la fin des demandes | informatif | **plafond de 2 retenu** |

**Aucun point d'arrêt n'a été franchi** (M1 et M2 sous leurs critères) ; l'US2 a pu commencer.

**Décisions** : (1) budget partagé **100 Mpx pondérés conservé** ; (2) pleine résolution : limiteur commun d'**un** décodage ; (3) images ajustées : **hors** du limiteur de pleine résolution (M3), mais sous un **plafond global de 2 décodages, annulés compris** (M5 / M5 bis) — c'est la « voie rapide », qui **reste dans un budget global borné** et **ne contourne aucune protection** (le budget en pixels et le plafond d'une photo sont vérifiés avant tout décodage de pleine résolution) ; (4) le **refus** de budget est pré-contrôlé **avant** de prendre le limiteur, et la réservation définitive se fait **après** l'avoir obtenu.

**Ce que le budget n'est pas.** Le budget compte des **pixels pondérés de pleines résolutions vivantes**. Il **ne garantit pas** la mémoire réelle : les tampons temporaires de décodage (≈ 3 × l'image décodée à la crête), les images ajustées, les vignettes et les **décodages annulés encore en cours** (ImageIO ne s'interrompt pas) s'y ajoutent. **Crêtes mesurées ici : ≈ 730 à 950 Mo** pour deux images de 48 Mpx ; **aucun seuil n'est promis**. Sur une machine à 8 Go, rien n'a été mesuré.

## 4. Chargement à l'ouverture

1. Les deux volets affichent leur **vignette en mémoire** si elle y est (provisoire, marquée) ; jamais le disque pour ce provisoire.
2. Chaque volet demande **son** image ajustée (une par volet, à la taille du volet). Aucune pleine résolution.
3. Le 100 % ne démarre **que** sur `Z` (ou double-clic) du volet concerné.
4. Au **remplacement** d'une photo : les demandes et la pleine résolution **de ce volet seulement** sont annulées et libérées ; sa réservation est rendue ; la nouvelle photo repart de 1.
5. À la **sortie** : tout est annulé, tout est libéré, le registre du budget est vide.

## 5. États par volet

Chaque volet réutilise `ViewerController` de la 009 (une instance par volet) : **mêmes niveaux** (provisoire, ajusté, chargement, 100 %, refus, échec, illisible, indisponible, disparue) et **mêmes textes**. Ajouts : le **refus de budget** (`contracts/comparaison.md`) et « **n'est plus dans la liste** » pour la photo inactive retirée par une actualisation. Un volet en échec ne bloque **jamais** l'autre : leurs contrôleurs, leurs générations et leurs tâches sont **séparés**.

## 6. Focus

- **Un seul premier répondeur** : le **volet actif** (la surface de dessin de la 009). À la sortie, la **grille** (`requestGridFocus`).
- La **garde** de `DecisionShortcut.Environment` est la même ; « la vue qui porte le clavier » est la grille, la vue agrandie **ou** le volet actif.
- Les touches de la comparaison ne se déclenchent pas dans un champ de saisie, une feuille ou un panneau modal ; `C`, `Z`, Tab, Échap et Espace **ne répètent pas** ; les flèches répètent (parcours rapide).
- Les boutons du panneau de droite **rendent le clavier** au volet actif (mécanisme `gridFocusToken` de la 009).

## 7. Disposition

La zone centrale mesure environ **695 points** à 1 280 de large et environ **435** au minimum de fenêtre (1 020 × 640) : un volet fait alors **≈ 215 points**. C'est **étroit mais lisible** (en-têtes tronqués au milieu, jamais superposés) ; le 100 % reste exact (le volet montre une fenêtre sur l'image). **Déclaré** et testé par la disposition ; **non réglé par un second mode** (pile verticale, masquage du panneau) : reporté (D4).

## 8. Reporté, avec la raison

| Fonction | Raison du report |
|---|---|
| **Zoom synchronisé** (même position relative dans les deux volets) | sens indéfini quand les tailles, orientations ou recadrages diffèrent ; double le risque de « 100 % faux » ; la comparaison reste utile avec `Z`, Tab, `Z` |
| Repère sur la vignette marquée, menu contextuel « Comparer avec… » | touche le dessin des cellules de la grille ; le bandeau et `C` suffisent |
| Échanger les volets, pile verticale, masquer le panneau de droite | disposition ; à décider **après usage** |
| Ouvrir un volet seul en vue agrandie | deux écrans à raccorder ; Échap puis Espace suffit |
| Trois photos ou plus, regroupement, prises proches, similarité | hors périmètre (FR-021) |
| Précharger la photo suivante d'un volet | mémoire ; à décider après usage |

## 9. Fixtures temporaires (jamais une vraie image)

Générées dans un dossier temporaire par `Tests/Support/CompareFixtures.swift` (qui **réutilise** `ViewerFixtures` de la 009), **et** écrites par `Scripts/demo-library.sh --compare <dossier>` (mêmes garde-fous que les démonstrations précédentes : marqueur `.culling-demo-fixtures`, refus d'un lien symbolique, d'un dossier hors des répertoires temporaires ou non vide ; **aucun `rm -rf`**).

| Famille | Fichiers | Ce qu'ils permettent de juger |
|---|---|---|
| **Prises proches, détaillées** | `prise-1a.jpg` (4 000 × 3 000, scène à texture fine et petit motif de détail) et `prise-1b.jpg` (même scène, **adoucie** et décalée de quelques pixels) | différence de détail visible à 100 %, pas toujours en ajusté ; deux volets à 100 % |
| **Tailles différentes** | `prise-2a.jpg` (4 000 × 3 000) et `prise-2b.jpg` (2 400 × 1 800, même scène) | pourcentages ajustés **différents** et dits ; 100 % de tailles différentes |
| **Orientations différentes** | `prise-3a.jpg` (paysage) et `prise-3b.jpg` (**EXIF 6**, lettre « F » asymétrique ; **écart de réalisation** : stockée 2 000 × 1 500, affichée en portrait 1 500 × 2 000) | orientation appliquée par volet, dimensions orientées |
| **Voisines** | `prise-4a.jpg` … `prise-4e.jpg` (petites ; **écart de réalisation** : distinguables par leur **nombre de barres**, 1 à 5, non par une lettre) | remplacement par flèches, saut de la photo de l'autre volet, extrémités |
| **Échec** | `prise-5-illisible.jpg` (0 octet), `prise-5-ok.jpg` ; `prise-5-a-supprimer.jpg` (supprimée par l'étape `disparition`) | un volet en échec, l'autre intact ; photo inactive retirée |
| **Budget** | `grande-6a.png` (8 000 × 6 000, 48 Mpx) et `grande-6b.png` (8 000 × 7 000, 56 Mpx) : **uniquement** par l'étape `grandes` du script et un test **sur demande** | 100 % du premier accepté, du second **refusé avec chiffres** (104 > 100) |

Les **tests automatiques** n'écrivent **pas** les grandes images (hors le test `CULLING_COMPARE_LARGE=1`, sur demande) : ils **simulent les dimensions** (60 Mpx) avec des décodeurs injectés. Environ 18 fichiers, quelques mégaoctets (hors les deux grandes, plates donc compactes).

## 10. Défauts et choix à relire (**aucun bloquant**)

| Réf. | Choix par défaut | Alternative |
|---|---|---|
| **D1** | `C` pour choisir (grille et vue agrandie) | menu contextuel « Comparer avec… » ; touche `K` |
| **D2** | **tranchée par l'utilisateur** : clavier **et** souris sur le volet actif seulement (volet inactif « figé ») | molette et glisser sous le pointeur (abandonné) |
| **D3** | bandeau au-dessus de la grille pour la marque | repère sur la vignette marquée (plus visible, touche chaque cellule) |
| **D4** | deux volets côte à côte même étroits | pile verticale ou panneau de droite masqué sous une largeur donnée |
| **D5** | refus de budget **sans éviction** | éviction du volet inactif (une action de moins, mais l'utilisateur perd un 100 % sans l'avoir décidé) |
| **D6** | image ajustée d'un volet **hors** du limiteur commun, **sauf** si T004 (M2, M3) dit le contraire | tout dans le limiteur dès le départ (plus simple, plus lent au remplacement) |
| **D7** | `Tab` / `Maj + Tab` pour changer l'active | `←` `→` avec un modificateur ; touche dédiée |

**Limites non vérifiées d'avance** : mémoire réelle de deux volets (T004) ; écrans à échelle non entière ; VoiceOver ; couleur ; plein écran macOS ; fenêtre étroite (rendu) ; vraies photos.
