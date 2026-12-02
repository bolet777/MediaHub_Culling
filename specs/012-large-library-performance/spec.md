# Feature Specification: Grandes bibliothèques : grille et écritures par lots

**Feature Branch**: `012-large-library-performance`

**Created**: 2026-12-02

**Status**: **Close le 2026-12-02** : implémentée, testée automatiquement (1 214 tests, trois mutations) et mesurée. **Quatre contrôles manuels réalisés et réussis par l'utilisateur le 2026-12-02**, distincts des tests et des mesures (`verification.md`). Commit local dédié, aucun push. **Réserves** : mesures sur données synthétiques ; le critère d'indexation comparé à **5 000** photos (la référence à 20 000 a été interrompue au-delà de 120 s) ; latence des décisions **en hausse** (publiée, sous le seuil) ; **aucune** validation sur une vraie photothèque. Slice qui suit la **011** (sélection multiple, close et commitée le 2026-12-02, `9c7918e`). Elle **ne change aucune fonction visible** : elle change le **coût** de fonctions existantes et la **granularité des transactions**.

**Input**: demande de l'utilisateur : « remplacer le calcul quadratique de différence dans la grille par une approche bornée ; réduire les publications inutiles de la liste des photos ; adapter les lots d'écriture de découverte ; regrouper les écritures de métadonnées pour réduire les transactions et notifications. » Point de départ : [docs/04-analyze-architecture.md](../../docs/04-analyze-architecture.md) (analyse faite sur le commit `58c0952`, **avant** la 011). Ses propositions sont **vérifiées contre le code actuel** dans [research.md](research.md) ; ses mesures et ses essais portaient sur un état antérieur et **ne valident pas** cette intégration.

**Hors périmètre** : extraction d'`AppModel` en sous-modèles, nettoyage général (code mort, compteurs de test dans le code de production, observations génériques), nouveau framework, nouvelle fonctionnalité, refonte du cache de miniatures, refonte de l'identité des photos, déplacement des décisions hors du fil d'interface, lecture des fichiers (ouverture de chaque image à chaque découverte, double ouverture à la lecture des métadonnées).

Cette slice n'ajoute **ni table, ni migration, ni préférence, ni écriture sur un fichier** : le catalogue reste en `v7`. Aucune écriture dans `cull_decision` ni `cull_member`.

## Vocabulaire (à tenir dans les textes, le code et les tests)

- **Publication** : livraison d'une valeur d'observation du catalogue à l'interface, sur le fil principal.
- **Lot** : ensemble de photos écrites dans **une même transaction**.
- **Écriture validée** : photo contenue dans une transaction dont la **validation** (`COMMIT`) a réussi. Une photo lue, écrite dans une transaction pas encore validée, ou annulée, n'est **pas** une écriture validée.
- **Échec d'une photo** : l'écriture d'**une** photo échoue (lecture invalide, contrainte, instruction refusée) ; **cette photo** est annulée seule, la transaction du lot reste ouverte.
- **Échec du lot** : la transaction est annulée **en entier** par le moteur (disque plein, annulation d'office) ; **aucune** photo du lot n'est écrite.
- **Échec de validation de la transaction** : toutes les instructions ont réussi, mais la validation échoue ; **aucune** photo du lot n'est écrite, et les résultats calculés pendant la transaction sont **jetés**.
- **Résultat périmé** : lecture d'une photo plus ancienne que celle que le catalogue contient (`.stale`), ou lecture d'une portée de travail abandonnée (annulation, changement de bibliothèque).
- **Rechargement de la grille** : remplacement complet des cellules (`reloadData`), par opposition à la mise à jour de cellules déterminées.
- **Contrôle de durée** : comparaison de l'heure à un instant de référence, faite **à des points précis** du programme ; ce n'est pas une minuterie.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Changer de vue dans une très grande bibliothèque sans geler la fenêtre (Priority: P1) 🎯 MVP

Dans une bibliothèque de dizaines de milliers de photos, choisir un filtre de mot-clé, une collection, une personne ou une période, puis revenir à toute la bibliothèque, **ne fige plus la fenêtre**. Le temps du changement croît **proportionnellement** au nombre de photos, jamais comme son carré.

**Ce qui doit rester vrai pendant et après tout rechargement de la grille** : la sélection **que le modèle tient à cet instant**, puis la grille la reflète (cadre épais de la principale, pastille des autres) **sans en publier une autre**. Une actualisation (⌘R) **dans la même vue** conserve les photos sélectionnées **encore présentes** et n'en ajoute aucune. Un **changement de vue** a déjà appliqué la règle de la slice 011 (la photo principale seule, si elle est affichée ; sinon aucune) : la grille ne rétablit pas l'ancienne sélection multiple. La **position de défilement** (règle précisée dans `plan.md`, § Grille) et le comportement des **filtres, périodes, personnes, collections, aperçu et comparaison** restent ceux déjà définis.

**Why this priority** : c'est le défaut mesuré le plus visible de l'analyse (4,5 s à 50 000 photos, sur un état antérieur) et le seul qui touche l'usage quotidien. Essayable seul : il ne touche aucune écriture.

**Independent Test** : harnais de mesure sur la vraie grille hors écran ([measures.md](measures.md), M-A) ; tests de la règle pure et de la grille ([plan.md](plan.md), matrice) ; contrôle manuel 1 ([quickstart.md](quickstart.md)).

**Acceptance Scenarios** :

1. **Given** une grille de N photos et une nouvelle liste très différente (changement de vue), **When** la grille se met à jour, **Then** le travail est **linéaire** en N et le nombre de mises à jour de cellules individuelles est **borné** : au-delà de la borne, la grille est rechargée en une fois.
2. **Given** des photos conservées dans le même ordre relatif, avec des ajouts et des retraits **peu nombreux** (la découverte ajoute des photos), **When** la liste arrive, **Then** seules les cellules concernées changent ; les cellules conservées **ne sont pas rechargées** et ne clignotent pas (comportement actuel).
3. **Given** les **mêmes identifiants dans un autre ordre** (une photo renommée ou déplacée par la 008 change de place en gardant son identifiant), **When** la liste arrive, **Then** la grille est **rechargée** ; aucune cellule n'affiche une autre photo que la sienne.
4. **Given** les **mêmes identifiants, la même place, mais des données différentes** (état illisible → lisible, taille, date), **When** la liste arrive, **Then** seules les cellules modifiées sont rechargées (comportement actuel).
5. **Given** une sélection de plusieurs photos **tenue par le modèle** et une liste qui force un **rechargement**, **When** la grille se met à jour, **Then** les photos de **cette** sélection qui sont encore affichées restent sélectionnées, la principale reste principale, et **aucun** changement de sélection n'est publié vers le modèle par la grille elle-même. Un changement de vue a **déjà** réduit la sélection selon la slice 011 avant ce reflet ; une actualisation dans la même vue l'a **déjà** réduite à l'intersection des photos encore présentes.
6. **Given** une grille défilée et une liste qui force un rechargement, **When** elle se met à jour, **Then** la grille ne défile **vers la principale** que si la principale a changé (règle actuelle) ; elle ne saute pas vers le haut sans raison.
7. **Given** une liste **identique** à la précédente, **Then** rien n'est rechargé ni mis à jour.
8. **Given** une liste où un **identifiant apparaît deux fois** (ne devrait pas arriver), **Then** la grille est rechargée ; **aucun arrêt** du programme.

---

### User Story 2 - Redécouvrir ou ouvrir une grande bibliothèque sans republier la liste inutilement (Priority: P2)

À chaque lancement et à chaque sélection de bibliothèque, la découverte repasse sur des fichiers déjà connus. Quand rien n'a changé, **aucune publication** de la liste des photos n'atteint l'interface, et le catalogue reçoit **moins de transactions**, de taille croissante : un **petit premier lot** pour que la grille se remplisse tout de suite, puis des lots plus grands jusqu'à un **plafond** fixé par la mesure.

**Why this priority** : l'analyse mesure 17 s contre 1 s pour 20 000 photos inchangées, **catalogue seul** (état antérieur). Le coût de lecture des fichiers n'a pas été mesuré et n'est **pas** réduit ici.

**Independent Test** : tests de publication et de découverte par lots ([plan.md](plan.md), matrice) ; mesure M-B ([measures.md](measures.md)) ; contrôle manuel 2.

**Acceptance Scenarios** :

1. **Given** une bibliothèque de photos déjà connues et inchangées, **When** la découverte se relance, **Then** la liste des photos **n'est publiée qu'une fois** (valeur initiale) ; aucune publication ensuite, aucun recalcul de l'index des périodes ni de la grille affichée.
2. **Given** une photo dont la taille, la date, l'état ou le chemin a changé, **When** le lot est validé, **Then** la liste est publiée **avec cette modification**, et la **dernière valeur** publiée est toujours l'état final du catalogue (aucune perte d'état final).
3. **Given** une première découverte, **When** les lots sont écrits, **Then** le premier lot garde la taille actuelle (20 photos), les suivants **grandissent** jusqu'au plafond ; le compteur « trouvées » n'annonce que des photos **validées**.
4. **Given** une découverte annulée ou en échec, **Then** les lots **déjà validés** restent, les photos accumulées **non écrites** sont abandonnées, le compteur n'annonce que les photos validées, et aucune décision ni appartenance n'est touchée.

---

### User Story 3 - Lire les mots-clés d'une grande bibliothèque en une fraction du temps (Priority: P3)

La lecture des mots-clés et des personnes range les photos lues **par lots** : une transaction **par lot**, et **par photo** un point de sauvegarde, pour que chaque photo reste enregistrée **entièrement ou pas du tout**. Les compteurs de l'interface (mots-clés, collections, progression) avancent **par à-coups** au lieu de photo par photo.

**Politique de rangement** (formulée précisément dans [contracts/ecritures-par-lots.md](contracts/ecritures-par-lots.md), § 4) : un lot est rangé quand il est **plein**, ou quand, **après la lecture d'une photo**, au moins 0,25 s se sont écoulées depuis le dernier rangement, ou **à la fin**. Ce contrôle de durée a lieu **entre deux lectures de fichiers** : une lecture lente retarde d'autant le rangement. **Ce n'est pas une garantie de publication toutes les 0,25 s.**

**Why this priority** : l'analyse mesure 281 s contre 9 s pour 20 000 photos avec les observations actives, **sur des données synthétiques qui exagèrent probablement le coût** et **catalogue seul**.

**Independent Test** : tests d'écriture par lots et de l'indexeur ([plan.md](plan.md), matrice) ; mesure M-C ; contrôle manuel 3.

**Acceptance Scenarios** :

1. **Given** N photos lues, **When** elles sont rangées par lots, **Then** chaque photo est présente **en entier** (métadonnées, sidecars, mots-clés, étiquettes, personnes) et le nombre de transactions est de l'ordre de N divisé par la taille de lot.
2. **Given** un échec **au milieu d'un lot** sur **une photo**, **Then** cette photo n'est pas écrite (aucune de ses lignes), les photos **précédentes** du lot sont validées avec le lot, les suivantes ne sont pas traitées, la lecture s'arrête (comportement actuel : un échec du catalogue arrête la lecture), et le message annonce **le nombre de photos validées**.
3. **Given** un **échec du lot** (transaction annulée d'office), **Then** **aucune** photo du lot n'est écrite et le nombre annoncé n'inclut **aucune** photo du lot.
4. **Given** un **échec de validation** de la transaction, **Then** **aucune** photo du lot n'est écrite, **les résultats calculés dans la transaction sont jetés**, et le nombre annoncé n'inclut **aucune** photo du lot.
5. **Given** une lecture **plus ancienne** que celle du catalogue, **Then** elle est refusée **dans** la transaction (`.stale`), elle n'est pas comptée, les autres photos du lot sont écrites.
6. **Given** une annulation ou un changement de bibliothèque, **Then** **aucune** transaction ne **commence** après que l'annulation a été constatée ; les photos lues non rangées sont **abandonnées** (relues à la passe suivante) ; une transaction **déjà commencée** se termine entièrement ou pas du tout.
7. **Given** n'importe quel lot, **Then** `cull_decision`, `cull_member` et les fichiers sont **identiques** avant et après.

---

### User Story 4 - Garder la main pendant les écritures par lots (Priority: P4)

Une décision (`P` `R` `X` `U`, ou un bouton) posée **pendant** une découverte ou une lecture est **écrite en entier**, jamais perdue ni refusée. Elle attend au plus la fin de la transaction en cours : la **durée d'une transaction de lot** est donc **bornée par le plafond de lot**, choisi d'après la mesure M-D. Une décision de groupe (011) est dans le même cas.

**Why this priority** : les écritures de décision restent **synchrones sur le fil principal** (analyse, § « À améliorer ») ; des lots plus gros allongent l'attente. Cette histoire n'ajoute rien de visible : elle **contraint** les trois précédentes.

**Independent Test** : mesure M-D ; tests de décision pendant l'indexation ([plan.md](plan.md)) ; contrôle manuel 4.

**Acceptance Scenarios** :

1. **Given** une lecture par lots en cours, **When** l'utilisateur pose une décision, **Then** elle est écrite entièrement, relue identique, et la lecture continue sans perdre de photo.
2. **Given** la même situation, **Then** l'attente d'une décision ne dépasse pas la **plus longue transaction de lot observée** (avec une marge définie dans [measures.md](measures.md)).
3. **Given** un changement de bibliothèque pendant la lecture, **Then** les résultats de l'ancienne portée ne modifient rien de l'état de la nouvelle (garde existante, conservée) et aucune transaction de l'ancienne portée ne commence après l'annulation constatée.

---

### Edge Cases

- Lot vide : **aucune** transaction ouverte.
- Photo supprimée entre la lecture et le rangement (`.photoNotFound`) : non comptée ; les autres photos du lot sont écrites.
- Même photo deux fois dans un lot : traitée **dans l'ordre**, la dernière lecture valable l'emporte ; elle n'est comptée qu'une fois par écriture réelle.
- Premier lot de découverte plus grand que le plafond (paramètre de test) : le plafond ne **réduit** jamais la taille du premier lot ; un plafond inférieur à `batchSize` vaut `batchSize`.
- Bibliothèque vide ou à une photo : aucune différence de comportement.
- Liste qui change **pendant** que l'utilisateur fait défiler : le défilement n'est pas déplacé sans changement de photo principale.
- Fermeture de l'application pendant un lot : le lot non validé est **absent en entier** ; les lots validés sont complets ; la lecture reprend à la prochaine ouverture là où les photos n'ont pas de lecture (règle de la 003).
- Volume lent : le contrôle de durée n'ayant lieu qu'entre deux lectures, le rangement peut avoir lieu **bien après** 0,25 s ; c'est le comportement **voulu et dit**.
- Mémoire : l'observation de la liste garde la **dernière valeur** pour la comparer ; coût en mémoire de l'ordre d'une copie de la liste.

## Requirements *(mandatory)*

### Functional Requirements

**Grille**

- **FR-001** : le calcul de ce qui change entre l'ancienne et la nouvelle liste DOIT avoir un coût **linéaire** en nombre de photos (hors tri) ; il NE DOIT PAS comparer les listes avec un algorithme de différence de coût quadratique.
- **FR-002** : le nombre de cellules **ajoutées ou retirées individuellement** par mise à jour DOIT être **borné** (valeur fixée par le plan, point de départ 2 000). Au-delà, la grille DOIT être rechargée en une fois.
- **FR-003** : si les identifiants communs ne sont pas dans le **même ordre relatif**, la grille DOIT être rechargée.
- **FR-004** : une photo dont l'identifiant est conservé mais dont les données changent DOIT voir **sa seule cellule** rechargée (sauf rechargement général).
- **FR-005** : après une mise à jour (par cellules ou rechargement), la grille DOIT refléter **toute** la sélection du modèle encore affichée, la principale distinguée des autres, **sans publier de changement de sélection** vers le modèle.
- **FR-006** : le défilement DOIT suivre la règle **actuelle** : seule une **nouvelle photo principale** fait défiler la grille vers elle ; un rechargement ne déplace pas la zone visible au-delà de ce que la taille du contenu impose. Cette règle est **caractérisée avant** tout changement (T001) ; si le comportement actuel diffère de cette phrase, **le comportement actuel est consigné** et gardé.
- **FR-007** : un identifiant en double dans la liste NE DOIT PAS provoquer d'arrêt du programme ; la grille est rechargée.
- **FR-008** : aucun comportement de filtre, de période, de personne, de collection, d'aperçu, de vue agrandie, de comparaison ni de décision ne DOIT changer ; les suites existantes passent **sans changement d'assertion**.

**Publication**

- **FR-009** : l'observation de la liste des photos d'une bibliothèque DOIT ne publier qu'une valeur **différente** de la précédente (égalité de **toutes** les valeurs de `Photo`).
- **FR-010** : la **dernière** valeur du catalogue DOIT toujours être publiée : supprimer les doublons NE DOIT PAS faire perdre un état final.
- **FR-011** : cette slice N'introduit **aucune** limitation de cadence de publication et NE promet **aucune** cadence.

**Découverte**

- **FR-012** : la découverte DOIT écrire par lots de **taille croissante** : le premier lot a `batchSize` photos (20 par défaut), la taille double ensuite jusqu'à un **plafond** (point de départ 500, fixé par la mesure). `batchSize` garde son sens de **taille du premier lot**.
- **FR-013** : un lot de découverte DOIT rester **tout ou rien** (une transaction), avec ses observations d'identité (008) **dans la même transaction**.
- **FR-014** : le compteur de photos trouvées DOIT n'inclure que des photos **validées**.
- **FR-015** : à l'annulation, les photos accumulées non écrites DOIVENT être abandonnées ; aucun lot ne DOIT commencer après l'annulation constatée.
- **FR-016** : les identifiants, décisions et appartenances des photos connues DOIVENT être conservés à toute redécouverte (règle de l'`upsert` actuelle).

**Écritures de métadonnées**

- **FR-017** : une API de catalogue DOIT ranger **plusieurs** lectures en **une** transaction ; chaque photo DOIT y être écrite **entièrement ou pas du tout** (point de sauvegarde par photo), avec **les mêmes** validations, refus de lecture périmée et écriture des personnes **dans la même unité** que `writeKeywordRead` aujourd'hui.
- **FR-018** : le résultat DOIT **distinguer** : lot validé ; **échec d'une photo** (photos précédentes validées avec le lot) ; **échec du lot** ; **échec de validation** de la transaction. Chacun a son message et son test.
- **FR-019** : les compteurs (photos lues, rangées, en échec, progression annoncée) DOIVENT ne compter que les photos d'**écritures validées** (ou les photos écartées sans écriture, annoncées comme telles).
- **FR-020** : une lecture périmée DOIT rester refusée **dans** la transaction ; une lecture issue d'une portée annulée NE DOIT PAS être écrite.
- **FR-021** : l'indexeur DOIT appliquer la **politique de rangement** du contrat (§ 4) : lot plein, ou contrôle de durée **après** une lecture, ou fin ; aucun rangement **pendant** la lecture d'un fichier ; **aucune** promesse de cadence.
- **FR-022** : `writeKeywordRead` (une photo) DOIT garder sa signature et son comportement ; ses tests existants passent **sans changement d'assertion**.
- **FR-023** : aucune écriture dans `cull_decision` ni `cull_member` ; aucune écriture sur un fichier de la bibliothèque.

**Évolution documentée**

- **FR-024** : la règle historique « **une photo par transaction** » (003, 006) DOIT être remplacée **explicitement** par « **un lot par transaction, une photo par point de sauvegarde** » dans [contracts/ecritures-par-lots.md](contracts/ecritures-par-lots.md), § 6, **sans réécrire** les validations historiques (`specs/003-photo-keywords/*`, `specs/006-people-from-metadata/*`). L'**invariant** (une photo n'est jamais à moitié lue) est **conservé**.

**Mesures et tests**

- **FR-025** : les mesures avant / après DOIVENT être reproductibles sur données **synthétiques et temporaires**, **sur demande**, **sans assertion de durée** dans la suite ordinaire, et distinguer temps de **catalogue**, de **lecture des fichiers** et d'**interface** ([measures.md](measures.md)).
- **FR-026** : les écritures par lots DOIVENT avoir leurs **propres** tests : succès, échec au milieu, annulation globale, échec de validation, annulation de la lecture, résultat périmé.

### Seules modifications de règle existante

| Règle | Avant | Après | Où |
|---|---|---|---|
| Transaction de lecture des mots-clés | une photo par transaction | un lot par transaction, une photo par point de sauvegarde ; **invariant conservé** | contrat § 6 |
| Compteur de progression de la lecture | avance après **chaque photo lue** | avance après chaque **lot validé** (et pour les photos écartées sans écriture) | contrat § 5 |
| Annulation de la lecture | aucune photo lue non écrite n'existe (écriture immédiate) | les photos lues non rangées sont **abandonnées**, relues à la passe suivante | contrat § 4 |
| Taille des lots de découverte | 20, constante | 20 puis croissante jusqu'au plafond | plan |

### Key Entities

- **Lot de lectures** : suite de `(PhotoKeywordRead, photoID)` rangée en une transaction ; résultat par photo et issue du lot (`data-model.md`).
- **Plan de mise à jour de la grille** : décision pure (inchangé, par cellules, rechargement) calculée à partir de l'ancienne et de la nouvelle liste (`data-model.md`).
- **Politique de rangement** : taille de lot, délai, instants de contrôle (contrat § 4).

## Success Criteria *(mandatory)*

Les seuils relatifs et les conditions de mesure sont dans [measures.md](measures.md) ; ils sont **fixés avant l'implémentation** et ne se règlent pas après coup. Les critères **bloquants** sont ceux qui se comptent (publications, transactions, écritures) ou se comparent **sur la même machine, dans la même passe** ; les durées absolues sont **indicatives**.

- **SC-001** : **changement de liste à 50 000 photos** (le harnais remet à la grille la sélection qu'elle doit montrer) : la durée de mise à jour est **sous-quadratique** (rapport 50 000 / 10 000 borné) et au moins **10 fois** plus courte qu'avant sur les changements massifs, mesurée dans la même passe ; cette sélection, sa principale et le défilement sont conservés (tests). Un changement de vue de l'application suit, lui, la slice 011 : il ne conserve pas toute la sélection d'avant.
- **SC-002** : **redécouverte inchangée à 20 000 photos** : **0** publication de la liste après la valeur initiale ; nombre de transactions **borné** par la formule du plan ; durée de catalogue au moins **5 fois** plus courte qu'avant, mesurée dans la même passe.
- **SC-003** : **indexation de 20 000 photos avec les observations actives** : nombre de transactions de l'ordre de N / taille de lot ; durée de catalogue au moins **3 fois** plus courte qu'avant sur **chacun** des deux jeux de données (uniforme et varié) ; aucun compteur n'annonce une photo non validée.
- **SC-004** : **réactivité d'une décision pendant une écriture par lots** : aucune décision perdue ni refusée ; attente maximale ≤ 2 × la plus longue transaction de lot + marge ; le plafond de lot est le plus grand de la liste du plan qui garde la plus longue transaction sous la limite indicative.
- **SC-005** : aucune **régression** : aucune des quatre mesures n'est plus lente qu'avant de plus de 10 %.
- **SC-006** : les garanties d'écriture sont **prouvées par des tests nommés** (succès, échec au milieu, annulation globale, échec de validation, annulation, résultat périmé) ; **trois** mutations ciblées, au plus, les éprouvent (copie jetable).
- **SC-007** : décisions, appartenances, fichiers : **inchangés** (relevé avant / après) ; schéma `v1` à `v7` identique.
- **SC-008** : les suites existantes (grille, découverte, indexation, personnes, collections, vue agrandie, comparaison, sélection) passent **sans changement d'assertion**, hors règle modifiée consignée dans `verification.md`.

## Assumptions

- **Aucune** des durées de l'analyse n'est reprise comme preuve : elles viennent d'un état antérieur (`58c0952`), d'une seule machine (Apple M5 Pro, 64 Go) et de données synthétiques ; l'état « avant » de cette slice est **remesuré** sur `9c7918e` ([measures.md](measures.md)).
- Le mécanisme exact dans GRDB (l'écrivain ralenti par les relectures des observations) est **déduit**, pas démontré (analyse) : les critères portent sur des **comptes** et des **rapports mesurés**, jamais sur ce mécanisme.
- Les écritures de décision restent **synchrones sur le fil principal** ; les sortir est **hors périmètre**.
- Le plafond de lot (point de départ 500), le plafond de cellules individuelles (2 000) et la taille de lot de l'indexeur (point de départ 50) sont des **points de départ**, fixés ou corrigés par la mesure, pas des optimums.
- **Non vérifié, déclaré d'avance** : bibliothèques réelles de 50 000 photos, disques lents ou réseau, coût de lecture des fichiers, mémoire des miniatures, coût de redessin de SwiftUI, VoiceOver, rendu réel.
