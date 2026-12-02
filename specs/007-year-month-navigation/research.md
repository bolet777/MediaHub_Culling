# Research : Navigation par années et mois

**Date** : 2026-12-02 | **Statut** : décisions de conception prises **par relecture du code**, puis **périmètre validé par l'utilisateur le 2026-12-02** (ordre des années décroissant, mois croissants, années `0001` à `9999`). Les mesures et les essais sont consignés dans `verification.md`, pas ici.

Sources lues : `Sources/CullingCore/{Catalog,Photo,Bibliotheque}.swift`, `Sources/MediaHubCulling/{MediaHubCullingApp,LibraryWindow,CollectionSidebar}.swift`, `Sources/CullingMedia/Discovery.swift`, `docs/02-architecture.md` (section 5, tableau « Barre latérale de référence » ; section 5, « Fichier » : année et mois), `Maquette/maquette2.png`.

## 1. Constat sur le code existant

| Constat | Conséquence |
|---|---|
| `src_asset.rel_path` est NOT NULL, sans barre initiale, en forme NFC ; `UNIQUE (root_id, rel_path)` ; indexé par `(root_id, rel_path COLLATE NOCASE)` | le chemin relatif est **déjà** la source de la période ; aucune colonne, aucune table, aucune migration |
| `AppModel.photos` contient **toutes** les photos de la bibliothèque affichée (observation du catalogue, ordre `rel_path COLLATE NOCASE, rel_path`) et `displayedPhotos` en est un filtre | l'arbre et la vue de période se **calculent en mémoire** : pas de requête par clic, pas de disque (FR-001) |
| `photoCounts[libraryID]` (observation) donne le nombre par bibliothèque, tous états confondus | même sens que le compteur de l'arbre (« connues du catalogue ») ; le total de l'arbre doit lui être égal |
| Quatre vues exclusives existent : filtre (`keywordFilter` + `filteredPhotoIDs`), collection intelligente (`activeCollectionID` + filtre), collection manuelle (`memberPhotoIDs`), personne (`activePerson` + `personPhotoIDs`) ; **le « vide » de chacune est remis à zéro à la main dans quatre fonctions** (`applyFilter`, `selectManualCollection`, `selectPerson`, `leaveActiveScope`) | une cinquième vue copiée-collée ferait cinq copies d'une règle d'exclusivité ; c'est le risque principal de la slice (section 6) |
| `recomputeDisplayedPhotos()` choisit la source par une chaîne `if / else if` sur trois états | un seul `switch` sur une valeur de vue la remplace sans changer le comportement |
| `isFilterResultPartial`, `areCollectionCountsProvisional`, `requestGridFocus()` existent et sont partagés | réutilisés tels quels |
| `select(libraryID:)` appelle `resetKeywordFilterState()` quand la bibliothèque change, **jamais** pour une relance de la même | la période suit le même cycle de vie que le filtre |
| La découverte ignore les fichiers cachés (`skipsHiddenFiles`) et ne retire une photo que si la découverte est **complète** ; elle ne retire rien sur un dossier inaccessible (`removePhotos` après découverte complète) | les nombres du catalogue **ne diminuent pas** sur une lecture partielle : ils ne disent pas ce que le disque contient (section 3) |
| Au lancement, la première bibliothèque est choisie, la vue entière ; aucune vue n'est restaurée | cohérent avec FR-015 : ne rien persister évite une migration |

## 2. Formes de dossier reconnues (FR-002, FR-003)

**Décision** : année = premier segment de dossier, **exactement** quatre chiffres ASCII, valeur de **`0001` à `9999`** (aucune borne historique) ; mois = deuxième segment de dossier, **exactement** deux chiffres ASCII, **01 à 12** ; nom entier comparé, sur la forme NFC du chemin (déjà stockée) ; le dernier segment (le fichier) n'est jamais un segment de dossier.

| Chemin relatif | Classement |
|---|---|
| `2024/03/a.jpg`, `2024/03/Export/Retouchees/b.jpg` | mois 2024-03 |
| `2024/a.jpg`, `2024/Divers/c.jpg`, `2024/13/d.jpg`, `2024/3/e.jpg`, `2024/03-Vacances/f.jpg` | année 2024 sans mois |
| `1080/h.jpg`, `2160/i.jpg`, `0001/m.jpg` | année 1080, 2160, 1 sans mois (un nom de dossier, pas un jugement de date) |
| `a.jpg`, `Archive/2021/05/g.jpg`, `0000/n.jpg`, `10000/o.jpg`, `2024-05/j.jpg`, `Vacances 2024/03/k.jpg`, `2024 /03/l.jpg` | hors structure |
| `2024/03` (un **fichier** nommé `03` sans extension) | impossible : une photo a une extension prise en charge (`src_asset.ext`) ; sinon le segment est le fichier, donc ignoré |

**Pourquoi `0001` à `9999`, sans borne historique** (décision de l'utilisateur, 2026-12-02) : le classement se fait par le **nom du dossier**, pas par la vraisemblance d'une date de prise de vue. Une borne historique (`1826`) ou une borne haute (`2099`) serait un jugement arbitraire sur le contenu : `1080` et `2160` (hauteurs de vidéo) **deviennent des années** et s'affichent comme telles ; la photo n'est pas perdue, elle est dans la « Sans mois » de cette année. `0000` n'est pas une année (aucune année zéro) ; cinq chiffres, quatre chiffres suivis d'un espace, ou d'autres écritures de chiffres ne sont pas quatre chiffres ASCII. L'intervalle est **une constante d'un seul endroit** (`PeriodRules.yearRange`) ; le changer ne touche rien d'autre.

**Pourquoi strict** (`3` n'est pas un mois, `03-Vacances` non plus) : une tolérance (« un ou deux chiffres », « préfixe ») fait des choix à la place de l'utilisateur et crée des cas ambigus (`2024/10-2` ?). La photo n'est pas perdue : elle est dans « Sans mois ». Élargir la règle plus tard est une décision séparée, visible, testée par la table ci-dessus.

**Pourquoi seulement en tête de chemin** : reconnaître `Archive/2021/05` oblige à décider quel niveau est « l'année » quand plusieurs conviennent (`2021/2022/05`) ; la règle de tête est vérifiable en une phrase. **Limite déclarée** : un dossier choisi **au niveau** d'une année (`…/2024` avec `01`, `02`…) est entièrement « Hors structure » ; **l'utilisateur doit sélectionner le dossier parent qui contient les années** (c'est écrit dans le `README.md`, le `quickstart.md` et la spec). **L'année n'est jamais déduite du nom de la racine dans cette slice** : proposer, quand tous les segments de tête valent 01 à 12, de les lire comme des mois d'une année tirée du nom de la bibliothèque, serait deviner ; l'idée est écartée (peut devenir une autre slice, décidée par l'utilisateur).

## 3. Compteurs du catalogue et disponibilité du volume (FR-006, FR-014)

Deux choses différentes, à ne pas confondre dans les textes :

- **Compteur du catalogue** : nombre de lignes `src_asset` de la bibliothèque rangées dans cette période, quel que soit l'état de la photo. C'est le sens de l'en-tête (« 29 photos ») et de `photoCounts`.
- **Disponibilité du volume** : si le dossier est lisible maintenant (`LibraryState`) ; elle est déjà montrée par la ligne de la bibliothèque (« Absente », « Inaccessible »), la bannière et l'en-tête (« · indisponibles »).

**Décision** : l'arbre ne lit jamais la disponibilité pour compter. Sur une bibliothèque `missing` ou `inaccessible`, il reste, calculé du catalogue, avec la mention « d'après le catalogue » dans l'infobulle de la section ; les photos s'ouvrent comme aujourd'hui (vignettes indisponibles). Il ne dit **pas** « 8 photos présentes » : il dit « 8 photos » (connues). Une lecture **partielle** (dossier d'année inaccessible pendant la découverte) ne retire rien du catalogue ; donc le compteur peut dépasser ce que le disque montre : c'est le même écart que l'en-tête, déjà accepté depuis la 001.

## 4. Présentation : le plus simple, d'après la maquette (décision de présentation)

La maquette 2 montre des lignes de bibliothèque plates (nom, nombre à droite) et des sections de lignes (icône, nom, nombre). Elle ne montre pas d'arbre. **Proposition retenue** : sous la ligne de la bibliothèque **affichée**, des lignes de même style, indentées d'un cran par niveau (année, puis mois), chevron à gauche de l'année et de la ligne de la bibliothèque, nombre à droite en chiffres à chasse fixe, ligne sélectionnée sur le fond « sélectionné » déjà utilisé. Aucune icône, aucun nouveau composant, pas de section de plus à l'écran.

Alternatives écartées : une section « PÉRIODES » séparée (éloigne l'arbre de sa bibliothèque, contredit `docs/02`, « chaque racine se déplie en années et mois ») ; un `OutlineGroup` / `List` (autre comportement de focus et de défilement que le reste de la barre ; régressions de disposition déjà vécues en 003) ; un sélecteur déroulant d'année et de mois dans la barre de filtres (autre geste, autre place).

**Écart avec `docs/02`** : l'étude dit « chaque racine se déplie ». Ici, l'arbre est celui de la bibliothèque **affichée**, parce que seules ses photos sont en mémoire et que toutes les autres sections de la barre suivent la même règle ; choisir une autre bibliothèque affiche la sienne, dépliée. À consigner dans `docs/` à la clôture **si** l'utilisateur valide (comme en 006) ; pas avant.

**Retour** : cliquer la ligne de la bibliothèque **déjà affichée** quitte déjà la collection ou la personne (`SidebarView`, `leaveCollection()`) ; elle quitte aussi la période (même geste, une condition de plus dans `leaveCollection()` et dans le test de surbrillance de la ligne). Un simple filtre n'est pas touché par ce clic, comme aujourd'hui.

**Replier / déplier** : le chevron de la ligne de la bibliothèque (zone de clic distincte du texte) replie tout l'arbre ; le chevron d'une année plie ses mois. Cliquer le **texte** d'une année choisit la période ; cliquer le **chevron** ne choisit rien. Au premier affichage d'une bibliothèque, et après un relancement : l'arbre est présent, **années repliées**, sauf l'année de la période affichée. État déplié : en mémoire pour la session, par année, jamais enregistré.

## 5. Ordre et libellés

- **Ordre** (décision de l'utilisateur, 2026-12-02) : **années de la plus récente à la plus ancienne** (2024, 2023, 2022…), **mois croissants** dans chaque année (janvier à décembre), « Sans mois » après les mois, « Hors structure » après la dernière année. Chaque ordre est une seule fonction : `PeriodIndex.yearOrder` pour les années, tri croissant des mois dans `PeriodIndex.build`.
- **Libellés** : « Janvier » … « Décembre » (`DateFormatter`/liste fixe en français : **liste fixe** dans `PeriodText`, pour ne pas dépendre de la locale du système et rester testable) ; l'année s'écrit telle quelle (« 2024 ») ; « Sans mois » ; « Hors structure ». Barre : « Période (dossiers) : mars 2024 · 8 photos sur 29 » (mois en minuscule dans la phrase).
- **Nombres** : français, séparateur de milliers, suffixe « … » si provisoire : même fonction que `CollectionText.count`.

## 6. Une seule logique de choix de vue (FR-011) : décision de conception

**Constat** : cinq entrées (`select(libraryID:)`, `applyKeywordFilter`/`selectCollection`, `selectManualCollection`, `selectPerson`, `selectPeriod`) et quatre sorties (`clearKeywordFilter`, `leaveCollection`, `leavePerson`, `leavePeriod`) remettent à zéro des états voisins par copie.

**Décision** : une valeur **`ViewScope`** (`.library`, `.period(PeriodSelection)`, `.person`, `.keyword`, `.manualCollection`, plus l'identifiant de collection intelligente éventuel) et **une** fonction privée `replaceScope(with:)` qui : (1) annule les observations de la vue précédente ; (2) remet à zéro **tout** l'état de vue ; (3) installe la nouvelle ; (4) recalcule la grille **une seule fois** ; (5) rend le clavier à la grille. `leaveActiveScope()` devient `replaceScope(with: .library)`. Les **huit points d'entrée publics gardent leur nom, leur signature et leur comportement** ; seuls leurs corps changent. Les propriétés publiées existantes (`keywordFilter`, `memberPhotoIDs`, `activePerson`, `activeCollectionID`) **restent** (les vues SwiftUI et de nombreux tests les lisent) ; elles deviennent la **traduction** de la valeur unique plutôt que des états indépendants.

**Garde-fou** : avant de toucher au code, des **tests de caractérisation** (`ScopeTransitionTests`) écrivent, sur le code actuel et **verts**, la matrice « vue A → vue B » des quatre vues existantes (grille, nombres, barre, sélection, activité des observations). Ils doivent rester verts, **inchangés**, après la mise en commun (SC-007). Si un test existant doit changer, c'est un signal : on s'arrête et on le consigne.

**Alternatives écartées** : (a) copier une cinquième fois le code (rapide, mais c'est la dette que la demande interdit) ; (b) un système général de critères combinables (`ScopeFilter` avec ET/OU) : hors périmètre, fait croire à des combinaisons que l'interface n'offre pas ; (c) migrer toutes les vues vers de nouvelles propriétés : coût en tests sans gain d'usage.

## 7. Sélection, aperçu, clavier au changement de période (FR-009)

Règle déjà établie (004 à 006) et reprise : la **sélection est conservée si sa photo est dans la nouvelle vue, vidée sinon ; jamais déplacée**. L'aperçu suit la sélection (vide quand elle est vide). `requestGridFocus()` est appelé une fois par changement de vue. Choisir la période déjà affichée ne fait rien (pas de recalcul, pas de saut de focus). Quitter conserve la sélection (la photo est dans la bibliothèque).

## 8. Actualisation et relancement (FR-013, FR-015)

- **Actualisation** : `photos` est observé ; chaque émission reconstruit l'arbre (section 9) ; la vue de période se **recalcule** par le même chemin que les autres vues ; elle ne s'ouvre ni ne se ferme seule. Une période devenue vide **reste** (même règle que la personne affichée à « 0 »), avec le message « Aucune photo dans cette période » et sa sortie ; sa ligne n'est plus dans l'arbre (aucune ligne à « 0 » : l'arbre est fait des photos connues). L'état déplié d'une année disparue est oublié.
- **Relancement** : aucune table, donc aucune persistance ; vue entière, arbre présent, années repliées. Persister la dernière période exigerait un état de plus (préférence ou table) et créerait le cas « période disparue au retour » ; non retenu (FR-015), cohérent avec le filtre, la collection et la personne.
- **Changement de bibliothèque** : la période ne survit pas (FR-012), comme le filtre.

## 9. Où calculer, et pour combien de photos

**Décision** : fonction **pure** `PeriodIndex.build(from: [Photo])`, dans `CullingCore`, appelée à chaque émission de `photos` ; elle renvoie l'arbre (nombres) **et** le classement de chaque photo par identifiant, utilisé ensuite pour filtrer en O(n) sans réanalyser les chemins. Pas de requête SQL (les règles se dupliqueraient en SQL `GLOB`, hors de portée des tests purs).

**Risque** : pendant une découverte, `photos` est ré-émise par lots ; reconstruire un arbre de 100 000 photos à chaque lot peut gêner. **Mesure d'abord** (T006, 50 000 chemins synthétiques, `ContinuousClock`, consignée dans `verification.md`, sans assertion de temps dans la suite). Si la mesure dépasse environ 100 ms : (1) construire hors du thread principal (tâche détachée, résultat publié, ancien arbre gardé entre-temps) ; (2) ne pas reconstruire tant que l'arbre est replié et qu'aucune période n'est affichée. Ces replis sont prévus mais **non construits** avant mesure.

## 10. Ce que la démonstration doit contenir (`quickstart.md`)

Une bibliothèque temporaire de **29 photos** (section 11 de ce document) ; une actualisation qui ajoute 4 photos (+ un mois, + une année) ; **aucune suppression** dans le script de démonstration (suppression d'un mois entier couverte par les tests automatiques, sur dossier temporaire du test).

## 11. Fixtures de test (temporaires, sans vraie image)

| Dossier / fichier | Photos | Classement |
|---|---|---|
| `2022/12/noel-1.jpg`, `noel-2.jpg` | 2 | 2022-12 |
| `2023/01/a.jpg`, `b.png`, `c.tiff` | 3 | 2023-01 |
| `2023/07/p1.jpg` à `p4.jpg` ; `2023/07/Mariage/m1.jpg`, `m2.jpg` | 6 | 2023-07 |
| `2023/09/` (dossier **vide**) | 0 | aucune ligne |
| `2023/13/mois-invalide.jpg` ; `2023/3/un-chiffre.jpg` | 2 | 2023 sans mois |
| `2024/03/f1.jpg` à `f5.jpg` ; `2024/03/Export/Retouchees/r1.jpg` à `r3.jpg` | 8 | 2024-03 |
| `2024/06/notes.txt`, `2024/06/brut.cr2` (non pris en charge) | 0 | aucune ligne |
| `2024/11/n1.jpg` | 1 | 2024-11 |
| `2024/racine.jpg` ; `2024/Divers/d1.jpg` | 2 | 2024 sans mois |
| `1080/video-1080.jpg` | 1 | 1080 sans mois (une année : le nom du dossier) |
| `2160/ecran.jpg` | 1 | 2160 sans mois |
| `vrac.jpg` ; `Archive/2021/05/ancien.jpg` ; `2024-05/autre-forme.jpg` | 3 | hors structure |

**Totaux attendus**, dans l'ordre de l'arbre : 2160 = 1 ; 2024 = 8 + 1 + 2 = 11 ; 2023 = 3 + 6 + 2 = 11 ; 2022 = 2 ; 1080 = 1 ; hors structure = 3 ; **29** (1 + 11 + 11 + 2 + 1 + 3). `0000` et `10000` ne sont pas dans la démonstration (la somme resterait la même) : ils sont couverts par les tests de règles et d'index.

**Actualisation** (une fois, additive) : `2024/04/av1.jpg`, `av2.jpg` (nouveau mois, **entre** Mars et Novembre) ; `2025/01/nouvel-an.jpg` (nouvelle année) ; `2024/03/nouvelle.jpg` (Mars 8 → 9). **Après**, dans l'ordre de l'arbre : 2160 = 1 ; 2025 = 1 ; 2024 = 9 + 2 + 1 + 2 = 14 ; 2023 = 11 ; 2022 = 2 ; 1080 = 1 ; hors structure = 3 ; **33**.

**Cas des tests, hors de la démonstration** (dossiers temporaires du test) : disparition d'un mois entier ; période affichée qui devient vide ; dossier déplacé après découverte (bibliothèque `missing`) ; relancement (nouveau modèle, même catalogue) ; liste aléatoire de chemins pour les sommes (SC-003) ; accents décomposés dans un nom de sous-dossier ; 40 années pour la disposition.

## 12. Décisions et défauts proposés (aucun n'est bloquant)

| # | Sujet | Défaut retenu | Si l'utilisateur préfère autrement |
|---|---|---|---|
| D1 | Ordre | **années de la plus récente à la plus ancienne, mois croissants** (validé par l'utilisateur) | `PeriodIndex.yearOrder` : une ligne |
| D2 | Arbre pour quelle bibliothèque | l'affichée, dépliée au choix | il faudrait garder les chemins de toutes les bibliothèques en mémoire : autre slice |
| D3 | Bornes d'année | **`0001` à `9999`**, aucune borne historique (validé par l'utilisateur) | `PeriodRules.yearRange` : une constante |
| D4 | Mois strict (`01` à `12`) | strict | table de la section 2 à étendre |
| D5 | Persistance de la période au relancement | aucune | une préférence plus un cas « période disparue » |
| D6 | Retour à la bibliothèque | bouton « Toute la bibliothèque » de la barre **et** clic sur la ligne de la bibliothèque affichée (déjà le geste de sortie d'une collection ou d'une personne, `SidebarView` : `leaveCollection()`) | retirer l'un des deux : une ligne |

## 13. Ce que cette étude ne prouve pas

Les mesures de performance ne sont pas faites. La disposition réelle (chevrons, indentation, quarante années) n'est jugée que par des tests hors écran puis par l'utilisateur. Aucune bibliothèque réelle n'a été regardée : les formes de dossier réelles de l'utilisateur (`AAAA-MM`, `AAAA/MM-Nom`, `AAAA/AAAA-MM-JJ`) ne sont pas connues ; si elles diffèrent de `AAAA/MM`, elles tombent proprement en « Sans mois » ou « Hors structure », et la règle se corrige alors dans un seul fichier.
