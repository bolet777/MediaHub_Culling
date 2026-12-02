# Mesures « avant » (code de production inchangé, `9c7918e`)

Statut : **consigné** (T006). Mesures faites le 2026-12-02 sur le code de production **strictement inchangé** (`git diff 9c7918e -- Sources` vide ; seuls des fichiers de test, `Package.swift` et le script de démonstration étaient ajoutés). Les chiffres ci-dessous sont **ceux du harnais** (`PERF|…`), sans retouche ; ce sont des **mesures de machine**, séparées de toute validation de la personne.

## Conditions (§ 2 de `measures.md`)

- Machine : Apple M5 Pro, 18 cœurs, 64 Go, macOS 26.7.3 (25G342), Swift 6.4.2. Secteur, charge 100 %, thermique 0, économie d'énergie désactivée.
- Build : **release** (`-c release -Xswiftc -enable-testing`), commande exacte dans `measures.md`, § 7.
- Données : synthétiques, temporaires (catalogues et dossiers dans le répertoire temporaire, supprimés par le harnais), **aucune** vraie bibliothèque, image, sidecar ni application installée.
- Protocole : 1 chauffe + 5 passes, médiane (min et max conservés dans les sorties). Tailles de grille 10 000 / 20 000 / 50 000, catalogue 20 000, échantillon de lecture 2 000.

## Campagnes et réductions (dites, pas lissées)

1. **Campagne complète**, une seule fois, durée **20 min 29 s** (juste au-dessus des 20 minutes annoncées par l'essai) : M-A, M-A′ (sauf 50 000, voir 2), M-B, M-D (référence), M-D2, échantillon de lecture. Aucun autre lancement long.
2. **M-A′ à 50 000** : le budget total de 1 200 s était épuisé avant ce scénario (`budget-épuisé`) ; relancé **seul** (1,2 s), même harnais.
3. **M-C et M-D1 à 20 000 : non mesurés « avant »**. La **première passe** a dépassé le budget lent de 120 s (les deux jeux, varié et uniforme) ; le harnais n'a pas lancé les suivantes. C'est en soi un résultat : **plus de 120 s** pour l'indexation de 20 000 photos avant, contre 2,0 s à 2 000 photos et 10 s à 5 000 (croissance **plus que linéaire**). Pour garder une comparaison avant / après sur le **même** protocole, M-C et M-D1 ont été mesurés aussi à **5 000 photos** (3 passes, 1 chauffe), seule réduction de taille, appliquée **à l'identique** après.
   - Conséquence pour les critères : **C2** et **C5** sont évalués à 5 000 ; **C1** et **C3** (20 000 photos) ne dépendent pas d'une durée « avant » et seront mesurés **après** ; l'« avant » à 20 000 est consigné comme **> 120 s** (borne basse).
4. Aucun scénario n'a été interrompu par un échec ; tous les tests de mesure sont passés.

## Lecture rapide (valeurs détaillées plus bas)

- **A (grille)** : `apply` est **quadratique** aux transitions T1/T2 : 0,22 s à 10 000, 0,77 s à 20 000, **4,5 s à 50 000** ; T3 : 2,45 s à 50 000 ; **T4 (inversion) : 28 s à 50 000** (1,24 s à 10 000). T5/T6 (sans changement de liste) : 25-29 ms à 50 000.
- **B (redécouverte inchangée, 20 000)** : 1 000 publications de la liste et 1 000 transactions (lots de 20) ; **17,2 s** de catalogue contre **1,16 s** pour des lots croissants 20→500 rejoués (44 transactions) ; vraie découverte **20,8 s** dont 1,6 s de fichiers.
- **C (indexation, 5 000)** : 5 000 transactions, **10,4 s** (varié) / **9,4 s** (uniforme) de catalogue ; 715 publications du modèle sur le jeu varié.
- **D (décisions)** : à 20 000, pendant la découverte (M-D2), médiane 7,2 ms, p95 16,5 ms, max 18,9 ms, plus longue transaction de lot 29,7 ms, plus long écart du fil principal 27,6 ms (référence sans écriture : 2,9 ms / 4,0 ms / 5,0 ms). Pendant l'indexation à 5 000 (M-D1) : médiane 1,1 ms, p95 2,5 ms, max 5,2 ms, plus longue transaction 8,0 ms ; **aucune décision perdue ni refusée**.

## Résultats détaillés (médianes ; `.max` seulement quand utile)

| Scénario | Taille | Variante | Métrique | Valeur |
|---|---|---|---|---|
| MD2 | 20000 | pendant la découverte | décision médiane (médiane) | 7.2 ms |
| MD2 | 20000 | pendant la découverte | note | décision médiane : écart max/min = 55 % (> 25 %, à répéter) |
| MD2 | 20000 | pendant la découverte | décision p95 (médiane) | 16.5 ms |
| MD2 | 20000 | pendant la découverte | décision max (médiane) | 18.9 ms |
| MD2 | 20000 | pendant la découverte | décision max.max | 23.0 ms |
| MD2 | 20000 | pendant la découverte | note | décision max : écart max/min = 29 % (> 25 %, à répéter) |
| MD2 | 20000 | pendant la découverte | écart max du fil principal (médiane) | 27.6 ms |
| MD2 | 20000 | pendant la découverte | note | écart max du fil principal : écart max/min = 38 % (> 25 %, à répéter) |
| MD2 | 20000 | pendant la découverte | plus longue transaction de lot (médiane) | 29.7 ms |
| MD2 | 20000 | pendant la découverte | décisions émises | 649 décisions |
| MD2 | 20000 | pendant la découverte | décisions refusées | 0 décisions |
| MD2 | 20000 | pendant la découverte | décisions non relues identiques | 0 décisions |
| MC | 20000 | jeu varié | note | passes suivantes non lancées (première passe > 120 s) |
| MC | 20000 | jeu varié | note | non mesuré |
| MD | 20000 | référence sans écriture | décision (médiane) | 2.9 ms |
| MD | 20000 | référence sans écriture | décision.p95 | 4.0 ms |
| MD | 20000 | référence sans écriture | écart max du fil principal | 18.3 ms |
| MD1 | 20000 | pendant l'indexation | note | passes suivantes non lancées (première passe > 120 s) |
| MD1 | 20000 | pendant l'indexation | note | non mesuré |
| MC | 20000 | jeu uniforme | note | passes suivantes non lancées (première passe > 120 s) |
| MC | 20000 | jeu uniforme | note | non mesuré |
| MC | 2000 | lecture réelle (échantillon, non extrapolé) | fichiers (médiane) | 797.3 ms |
| MB | 20000 | rejeu lots de 20 | catalogue (médiane) | 17.21 s |
| MB | 20000 | rejeu lots de 20 | publications de la liste (médiane) | 1000 publications |
| MB | 20000 | rejeu lots de 20 | transactions (médiane) | 1000 transactions |
| MB | 20000 | rejeu lots croissants 20→500 | catalogue (médiane) | 1.16 s |
| MB | 20000 | rejeu lots croissants 20→500 | publications de la liste (médiane) | 44 publications |
| MB | 20000 | rejeu lots croissants 20→500 | transactions (médiane) | 44 transactions |
| MB | 10000 | rejeu lots de 20 | catalogue (médiane) | 8.63 s |
| MB | 10000 | rejeu lots de 20 | publications de la liste (médiane) | 500 publications |
| MB | 10000 | rejeu lots de 20 | transactions (médiane) | 500 transactions |
| MB | 10000 | rejeu lots croissants 20→500 | catalogue (médiane) | 642.0 ms |
| MB | 10000 | rejeu lots croissants 20→500 | publications de la liste (médiane) | 24 publications |
| MB | 10000 | rejeu lots croissants 20→500 | transactions (médiane) | 24 transactions |
| MB | 20000 | fichiers seuls | fichiers (médiane) | 1.64 s |
| MB | 20000 | découverte réelle | total (médiane) | 20.78 s |
| MB | 20000 | découverte réelle | publications de la liste (médiane) | 1000 publications |
| MB | 20000 | découverte réelle | transactions (médiane) | 1000 transactions |
| MB | 20000 | découverte réelle | écart total − fichiers | 19.15 s |
| MA | 10000 | T1 | apply (médiane) | 217.6 ms |
| MA | 10000 | T1 | apply+mise en page (médiane) | 217.6 ms |
| MA | 10000 | T1 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T1 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T2 | apply (médiane) | 220.8 ms |
| MA | 10000 | T2 | apply+mise en page (médiane) | 220.8 ms |
| MA | 10000 | T2 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T2 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T3 | apply (médiane) | 119.4 ms |
| MA | 10000 | T3 | apply+mise en page (médiane) | 119.4 ms |
| MA | 10000 | T3 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T3 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T4 | apply (médiane) | 1.24 s |
| MA | 10000 | T4 | apply+mise en page (médiane) | 1.24 s |
| MA | 10000 | T4 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T4 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T5 | apply (médiane) | 4.9 ms |
| MA | 10000 | T5 | note | apply : écart max/min = 32 % (> 25 %, à répéter) |
| MA | 10000 | T5 | apply+mise en page (médiane) | 5.0 ms |
| MA | 10000 | T5 | note | apply+mise en page : écart max/min = 33 % (> 25 %, à répéter) |
| MA | 10000 | T5 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T5 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T6 | apply (médiane) | 7.2 ms |
| MA | 10000 | T6 | apply+mise en page (médiane) | 7.2 ms |
| MA | 10000 | T6 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T6 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T1 | apply (médiane) | 773.9 ms |
| MA | 20000 | T1 | apply+mise en page (médiane) | 773.9 ms |
| MA | 20000 | T1 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T1 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T2 | apply (médiane) | 783.9 ms |
| MA | 20000 | T2 | apply+mise en page (médiane) | 783.9 ms |
| MA | 20000 | T2 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T2 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T3 | apply (médiane) | 423.4 ms |
| MA | 20000 | T3 | apply+mise en page (médiane) | 423.5 ms |
| MA | 20000 | T3 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T3 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T4 | apply (médiane) | 4.71 s |
| MA | 20000 | T4 | apply+mise en page (médiane) | 4.71 s |
| MA | 20000 | T4 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T4 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T5 | apply (médiane) | 9.9 ms |
| MA | 20000 | T5 | apply+mise en page (médiane) | 10.0 ms |
| MA | 20000 | T5 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T5 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T6 | apply (médiane) | 12.1 ms |
| MA | 20000 | T6 | apply+mise en page (médiane) | 12.1 ms |
| MA | 20000 | T6 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T6 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T1 | apply (médiane) | 4.53 s |
| MA | 50000 | T1 | apply+mise en page (médiane) | 4.53 s |
| MA | 50000 | T1 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T1 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T2 | apply (médiane) | 4.50 s |
| MA | 50000 | T2 | apply+mise en page (médiane) | 4.50 s |
| MA | 50000 | T2 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T2 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T3 | apply (médiane) | 2.45 s |
| MA | 50000 | T3 | apply+mise en page (médiane) | 2.45 s |
| MA | 50000 | T3 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T3 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T4 | apply (médiane) | 28.24 s |
| MA | 50000 | T4 | apply+mise en page (médiane) | 28.24 s |
| MA | 50000 | T4 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T4 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T5 | apply (médiane) | 25.5 ms |
| MA | 50000 | T5 | apply+mise en page (médiane) | 25.6 ms |
| MA | 50000 | T5 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T5 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T6 | apply (médiane) | 28.9 ms |
| MA | 50000 | T6 | apply+mise en page (médiane) | 28.9 ms |
| MA | 50000 | T6 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T6 | déplacement max de l'origine | 0 pt |
| MA2 | 50000 | bibliothèque → collection de 500 | modèle (médiane) | 4.0 ms |
| MA2 | 50000 | collection → bibliothèque | modèle (médiane) | 0.5 ms |
| MC | 5000 | jeu varié | catalogue (médiane) | 10.38 s |
| MC | 5000 | jeu varié | transactions (médiane) | 5000 transactions |
| MC | 5000 | jeu varié | plus longue transaction (médiane) | 8.1 ms |
| MC | 5000 | jeu varié | transaction médiane (médiane) | 1.9 ms |
| MC | 5000 | jeu varié | publications de la liste (médiane) | 0 publications |
| MC | 5000 | jeu varié | publications du modèle (toutes) (médiane) | 715 publications |
| MC | 5000 | jeu varié | annonces de progression (médiane) | 5001 appels |
| MC | 5000 | jeu varié | annonces au-delà des écritures validées (total) | 0 annonces |
| MC | 5000 | jeu varié | excès maximal de la progression | 0 photos |
| MC | 5000 | jeu varié | lignes src_meta à la fin (min) | 5000 photos |
| MC | 5000 | jeu varié | note | issue : completed(read: 5000, failedPhotos: 0, notReread: 0) |
| MD | 5000 | référence sans écriture | décision (médiane) | 1.8 ms |
| MD | 5000 | référence sans écriture | décision.p95 | 2.4 ms |
| MD | 5000 | référence sans écriture | écart max du fil principal | 14.0 ms |
| MD1 | 5000 | pendant l'indexation | décision médiane (médiane) | 1.1 ms |
| MD1 | 5000 | pendant l'indexation | décision p95 (médiane) | 2.5 ms |
| MD1 | 5000 | pendant l'indexation | décision max (médiane) | 5.2 ms |
| MD1 | 5000 | pendant l'indexation | décision max.max | 5.4 ms |
| MD1 | 5000 | pendant l'indexation | note | décision max : écart max/min = 43 % (> 25 %, à répéter) |
| MD1 | 5000 | pendant l'indexation | écart max du fil principal (médiane) | 14.9 ms |
| MD1 | 5000 | pendant l'indexation | plus longue transaction de lot (médiane) | 8.0 ms |
| MD1 | 5000 | pendant l'indexation | décisions émises | 317 décisions |
| MD1 | 5000 | pendant l'indexation | décisions refusées | 0 décisions |
| MD1 | 5000 | pendant l'indexation | décisions non relues identiques | 0 décisions |
| MC | 5000 | jeu uniforme | catalogue (médiane) | 9.41 s |
| MC | 5000 | jeu uniforme | transactions (médiane) | 5000 transactions |
| MC | 5000 | jeu uniforme | plus longue transaction (médiane) | 6.6 ms |
| MC | 5000 | jeu uniforme | transaction médiane (médiane) | 1.8 ms |
| MC | 5000 | jeu uniforme | publications de la liste (médiane) | 0 publications |
| MC | 5000 | jeu uniforme | publications du modèle (toutes) (médiane) | 0 publications |
| MC | 5000 | jeu uniforme | annonces de progression (médiane) | 5001 appels |
| MC | 5000 | jeu uniforme | annonces au-delà des écritures validées (total) | 0 annonces |
| MC | 5000 | jeu uniforme | excès maximal de la progression | 0 photos |
| MC | 5000 | jeu uniforme | lignes src_meta à la fin (min) | 5000 photos |
| MC | 5000 | jeu uniforme | note | issue : completed(read: 5000, failedPhotos: 0, notReread: 0) |
