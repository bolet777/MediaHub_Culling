# Mesures « après » (code final de la slice 012)

Statut : **consigné** (T022), le 2026-12-02. Même harnais (mêmes fichiers de test, mêmes variables, même commande, `measures.md`, § 7), mêmes conditions que `measures-before.md` (Apple M5 Pro, 18 cœurs, 64 Go, macOS 26.7.3, Swift 6.4.2, secteur, build **release**, données synthétiques temporaires, aucune vraie photo ni application installée). Les chiffres sont ceux du harnais ; ce sont des **mesures de machine**, séparées de toute validation de la personne. Aucun seuil n'a été modifié après coup.

## Campagnes

1. **Campagne complète**, une fois, **6 min 54 s** (20 min 29 s « avant ») : tous les scénarios, aucune réduction, aucun `budget-épuisé`, aucune passe omise (M-C et M-D1 **à 20 000** ont pu être mesurés, ce que le code d'avant n'avait pas permis).
2. **M-C et M-D1 à 5 000** (3 passes, 1 chauffe), **identique** à la réduction faite « avant », pour comparer sur le **même** protocole (l'« avant » à 20 000 dépassait 120 s dès la première passe).
3. Un essai intermédiaire de M-A après T010 (la grille seule) a confirmé l'ordre de grandeur ; il n'est **pas** utilisé pour les verdicts.
4. **Aucun réglage** (T019) : les valeurs de départ (premier lot 20, plafond de découverte 500, lot de l'indexeur 50, délai 0,25 s, borne de la grille 2 000) satisfont tous les critères sur cette machine ; aucune valeur candidate n'a donc été essayée (pas de campagne supplémentaire). Ces valeurs sont **mesurées sur cette machine et ces conditions**, pas garanties ailleurs.

## Verdict par critère (§ 5 de `measures.md`)

Distinction du bruit : le harnais note « à répéter » quand l'écart max/min d'une médiane dépasse 25 %. Les critères relatifs **ne sont pas** appliqués comme verdict automatique sur de très courtes durées : les valeurs absolues sont données.

| ID | Mesure (avant → après) | Verdict |
|---|---|---|
| A1 | `t(50 000) / t(10 000)` après : T1 10,4 / 7,6 = **1,4** ; T2 27,6 / 10,2 = **2,7** ; T3 19,8 / 9,0 = **2,2** (seuil ≤ 8) | **tenu** |
| A2 | à 50 000 : T1 4,53 s → 10,4 ms (**437×**) ; T2 4,50 s → 27,6 ms (**163×**) ; T3 2,45 s → 19,8 ms (**124×**) (seuil : ≥ 10×) | **tenu** |
| A3 | sélection multiple, principale, défilement après T1 à T6 : exacts, mesurés dans le harnais (« sélection exacte », « déplacement max de l'origine » 0 pt) et par `GridReloadCharacterizationTests`, `GridUpdatePathsTests` | **tenu** (tests) |
| A4 | T4 (inversion) à 50 000 : 28,2 s → **31,1 ms**, ne s'arrête pas, liste obtenue identique (test) | **tenu** |
| A5 | T5 / T6 à 10 000, 20 000, 50 000 : T5 5,0 → 5,1 ms, 10,0 → 10,0 ms, 25,6 → 25,2 ms ; T6 7,2 → 6,2 ms, 12,1 → 11,2 ms, 28,9 → 26,6 ms (≤ × 1,10 ; différences dans le bruit) | **tenu** |
| A6 | `apply` à 50 000, T1 : **10,4 ms** (≤ 250 ms) | **tenu** (indicatif, cette machine) |
| B1 | publications de la liste après la valeur initiale (redécouverte inchangée, 20 000) : 1 000 → **0** | **tenu** |
| B2 | transactions d'écriture de la découverte réelle (20 000) : 1 000 → **44** (≤ 50) | **tenu** |
| B3 | durée de catalogue de la découverte réelle : 20,78 s → 3,63 s (**5,7×** ≥ 5) ; part « catalogue » (total − fichiers) 19,15 s → 2,02 s (**9,5×**) ; rejeu aux lots croissants 1,16 s contre 17,2 s pour des lots de 20 (**14,8×**) | **tenu** (marge étroite sur le total ; le rejeu de lots est une même exécution du harnais avant et après, voir ci-dessous) |
| B4 | `t(20 000) / t(10 000)` du rejeu aux lots croissants : 1,16 / 0,62 = **1,87** (≤ 3) | **tenu** |
| B5 | découverte réelle, durée totale : 20,78 s → **3,63 s** (non-régression) | **tenu** |
| B6 | temps de fichiers 1,64 s → 1,62 s ; écart d'attribution 2,02 s | **publié** |
| C1 | transactions d'indexation (20 000) : **400** (varié et uniforme) ≤ 400 + ⌈9,1 / 0,25⌉ = 437 (varié) et ≤ 400 + ⌈5,7 / 0,25⌉ = 423 (uniforme) | **tenu** |
| C2 | durée de catalogue de l'indexation, **à 5 000** (réduction dite) : varié 10,38 s → 1,33 s (**7,8×**) ; uniforme 9,41 s → 0,93 s (**10,1×**) (seuil ≥ 3×). À 20 000 : « avant » **> 120 s** (première passe, non terminée) ; « après » 9,11 s (varié) et 5,72 s (uniforme), soit **au moins 13×** et **20×** | **tenu** à 5 000 ; à 20 000 borne basse seulement |
| C3 | 20 000 photos complètes à la fin (`src_meta` 20 000), excès maximal de la progression **0** à chaque annonce | **tenu** |
| C4 | appels reçus par chaque observation : annonces de progression 5 001 → 101 (à 5 000), publications du modèle 715 → 100 (varié) | **publié** (après ≤ avant) |
| C5 | durée de catalogue, non-régression : voir C2 (amélioration) | **tenu** |
| D1 | décisions pendant les lots : M-D1 (20 000) 273 émises, M-D2 (20 000) 112 émises, M-D1 (5 000) 39 émises : **0 refusée, 0 non relue identique** | **tenu** |
| D2 | attente maximale d'une décision ≤ 2 × plus longue transaction + 100 ms : M-D1 20 000 : 32,6 ms ≤ 2 × 38,9 + 100 ; M-D1 5 000 : 17,9 ms ≤ 2 × 23,1 + 100 ; M-D2 20 000 : 34,2 ms ≤ 2 × 37,4 + 100 | **tenu** |
| D3 | plus longue transaction de lot : 38,9 ms (indexation, 20 000), 37,4 ms (découverte, 20 000), 36,1 ms (M-C, 20 000) (≤ 250 ms) | **tenu** (indicatif, cette machine) |
| D4 | latences d'une décision, publiées (ci-dessous) : l'attente **augmente** pendant un rangement | **publié** |

## Latences absolues des décisions et des transactions (D4)

| Mesure | Avant | Après |
|---|---|---|
| Décision sans écriture de fond (référence, 20 000) : médiane / p95 / max | 2,9 / 4,0 / 5,0 ms | 2,7 / 4,0 / 7,2 ms |
| M-D1 à 5 000 : médiane / p95 / max | 1,1 / 2,5 / 5,2 ms | **4,2 / 17,9 / 17,9 ms** |
| M-D1 à 5 000 : plus longue transaction de lot ; plus long écart du fil principal | 8,0 ms ; 14,9 ms | 23,1 ms ; 26,2 ms |
| M-D1 à 20 000 : médiane / p95 / max | non mesuré avant (> 120 s) | 10,9 / 25,9 / 32,6 ms |
| M-D2 (découverte) à 20 000 : médiane / p95 / max | 7,2 / 16,5 / 18,9 ms | 0,09 / **32,4 / 34,2 ms** |
| M-D2 à 20 000 : plus longue transaction de lot ; plus long écart du fil principal | 29,7 ms ; 27,6 ms | 37,4 ms ; 43,3 ms |

Lecture, **sans la lisser** : le travail total d'écriture baisse fortement (indexation à 20 000 : de plus de 120 s à 9,1 s ; redécouverte : 20,8 s à 3,6 s), mais **chaque transaction est plus longue** (un lot), donc une décision posée **pendant** un rangement attend davantage : le p95 passe de 2,5 à 17,9 ms (indexation à 5 000) et de 16,5 à 32,4 ms (découverte à 20 000), le plus long écart du fil principal de 14,9 à 26,2 ms et de 27,6 à 43,3 ms. Ces attentes restent **sous le seuil D2** et bien en dessous de 100 ms, mais elles sont **plus élevées qu'avant**. Les échantillons « après » sont **petits** (39 décisions à 5 000, 112 en découverte à 20 000, car le travail dure moins longtemps) ; le p95 et le max y coïncident parfois et le harnais signale un écart max/min supérieur à 25 % pour plusieurs médianes (« à répéter ») : ces latences sont **indicatives**, pas un verdict statistique. La **médiane** de M-D2 (0,09 ms contre 7,2 ms) reflète que la plupart des décisions tombent **hors** d'une transaction, plus rares et plus courtes en nombre.

## Limites de ces mesures

- Le « rejeu » de M-B (lots de 20 et lots croissants) est une **réexécution du harnais** avec des tailles de lot imposées : ses durées sont les **mêmes avant et après** (17,2 s et 1,16 s à 20 000) ; c'est un **témoin** de l'effet des lots, pas du code. Le changement du code se lit dans la **découverte réelle** (20,78 s → 3,63 s ; 1 000 → 44 transactions ; 1 000 → 0 publication).
- M-C et M-D1 comparés **à 5 000** seulement (réduction dite) ; à 20 000 l'« avant » n'est qu'une borne basse.
- Une seule machine, un seul état thermique, données synthétiques de très petites images, lecture réelle des fichiers non extrapolée (échantillon de 2 000 : 0,80 s avant, 0,79 s après), disque interne, aucune bibliothèque réelle, aucun disque lent ou réseau, mémoire non mesurée.
- Les mesures de grille sont **hors écran** et ne disent rien du rendu perçu.

## Résultats détaillés (médianes ; sortie du harnais)

| Scénario | Taille | Variante | Métrique | Valeur |
|---|---|---|---|---|
| MD2 | 20000 | pendant la découverte | décision médiane (médiane) | 0.1 ms |
| MD2 | 20000 | pendant la découverte | note | décision médiane : écart max/min = 1267 % (> 25 %, à répéter) |
| MD2 | 20000 | pendant la découverte | décision p95 (médiane) | 32.4 ms |
| MD2 | 20000 | pendant la découverte | décision max (médiane) | 34.2 ms |
| MD2 | 20000 | pendant la découverte | décision max.max | 36.7 ms |
| MD2 | 20000 | pendant la découverte | écart max du fil principal (médiane) | 43.3 ms |
| MD2 | 20000 | pendant la découverte | plus longue transaction de lot (médiane) | 37.4 ms |
| MD2 | 20000 | pendant la découverte | décisions émises | 112 décisions |
| MD2 | 20000 | pendant la découverte | décisions refusées | 0 décisions |
| MD2 | 20000 | pendant la découverte | décisions non relues identiques | 0 décisions |
| MC | 20000 | jeu varié | catalogue (médiane) | 9.11 s |
| MC | 20000 | jeu varié | transactions (médiane) | 400 transactions |
| MC | 20000 | jeu varié | plus longue transaction (médiane) | 36.1 ms |
| MC | 20000 | jeu varié | note | plus longue transaction : écart max/min = 52 % (> 25 %, à répéter) |
| MC | 20000 | jeu varié | transaction médiane (médiane) | 22.0 ms |
| MC | 20000 | jeu varié | publications de la liste (médiane) | 0 publications |
| MC | 20000 | jeu varié | publications du modèle (toutes) (médiane) | 400 publications |
| MC | 20000 | jeu varié | annonces de progression (médiane) | 401 appels |
| MC | 20000 | jeu varié | annonces au-delà des écritures validées (total) | 0 annonces |
| MC | 20000 | jeu varié | excès maximal de la progression | 0 photos |
| MC | 20000 | jeu varié | lignes src_meta à la fin (min) | 20000 photos |
| MC | 20000 | jeu varié | note | issue : completed(read: 20000, failedPhotos: 0, notReread: 0) |
| MD | 20000 | référence sans écriture | décision (médiane) | 2.7 ms |
| MD | 20000 | référence sans écriture | décision.p95 | 4.0 ms |
| MD | 20000 | référence sans écriture | écart max du fil principal | 20.3 ms |
| MD1 | 20000 | pendant l'indexation | décision médiane (médiane) | 10.9 ms |
| MD1 | 20000 | pendant l'indexation | décision p95 (médiane) | 25.9 ms |
| MD1 | 20000 | pendant l'indexation | décision max (médiane) | 32.6 ms |
| MD1 | 20000 | pendant l'indexation | décision max.max | 36.1 ms |
| MD1 | 20000 | pendant l'indexation | écart max du fil principal (médiane) | 44.6 ms |
| MD1 | 20000 | pendant l'indexation | plus longue transaction de lot (médiane) | 38.9 ms |
| MD1 | 20000 | pendant l'indexation | décisions émises | 273 décisions |
| MD1 | 20000 | pendant l'indexation | décisions refusées | 0 décisions |
| MD1 | 20000 | pendant l'indexation | décisions non relues identiques | 0 décisions |
| MC | 20000 | jeu uniforme | catalogue (médiane) | 5.72 s |
| MC | 20000 | jeu uniforme | transactions (médiane) | 400 transactions |
| MC | 20000 | jeu uniforme | plus longue transaction (médiane) | 22.9 ms |
| MC | 20000 | jeu uniforme | transaction médiane (médiane) | 13.3 ms |
| MC | 20000 | jeu uniforme | publications de la liste (médiane) | 0 publications |
| MC | 20000 | jeu uniforme | publications du modèle (toutes) (médiane) | 0 publications |
| MC | 20000 | jeu uniforme | annonces de progression (médiane) | 401 appels |
| MC | 20000 | jeu uniforme | annonces au-delà des écritures validées (total) | 0 annonces |
| MC | 20000 | jeu uniforme | excès maximal de la progression | 0 photos |
| MC | 20000 | jeu uniforme | lignes src_meta à la fin (min) | 20000 photos |
| MC | 20000 | jeu uniforme | note | issue : completed(read: 20000, failedPhotos: 0, notReread: 0) |
| MC | 2000 | lecture réelle (échantillon, non extrapolé) | fichiers (médiane) | 793.5 ms |
| MB | 20000 | rejeu lots de 20 | catalogue (médiane) | 17.11 s |
| MB | 20000 | rejeu lots de 20 | publications de la liste (médiane) | 0 publications |
| MB | 20000 | rejeu lots de 20 | transactions (médiane) | 1000 transactions |
| MB | 20000 | rejeu lots croissants 20→500 | catalogue (médiane) | 1.16 s |
| MB | 20000 | rejeu lots croissants 20→500 | publications de la liste (médiane) | 0 publications |
| MB | 20000 | rejeu lots croissants 20→500 | transactions (médiane) | 44 transactions |
| MB | 10000 | rejeu lots de 20 | catalogue (médiane) | 8.51 s |
| MB | 10000 | rejeu lots de 20 | publications de la liste (médiane) | 0 publications |
| MB | 10000 | rejeu lots de 20 | transactions (médiane) | 500 transactions |
| MB | 10000 | rejeu lots croissants 20→500 | catalogue (médiane) | 621.7 ms |
| MB | 10000 | rejeu lots croissants 20→500 | publications de la liste (médiane) | 0 publications |
| MB | 10000 | rejeu lots croissants 20→500 | transactions (médiane) | 24 transactions |
| MB | 20000 | fichiers seuls | fichiers (médiane) | 1.62 s |
| MB | 20000 | découverte réelle | total (médiane) | 3.63 s |
| MB | 20000 | découverte réelle | publications de la liste (médiane) | 0 publications |
| MB | 20000 | découverte réelle | transactions (médiane) | 44 transactions |
| MB | 20000 | découverte réelle | écart total − fichiers | 2.02 s |
| MA | 10000 | T1 | apply (médiane) | 7.4 ms |
| MA | 10000 | T1 | apply+mise en page (médiane) | 7.6 ms |
| MA | 10000 | T1 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T1 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T2 | apply (médiane) | 10.1 ms |
| MA | 10000 | T2 | apply+mise en page (médiane) | 10.2 ms |
| MA | 10000 | T2 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T2 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T3 | apply (médiane) | 8.8 ms |
| MA | 10000 | T3 | apply+mise en page (médiane) | 9.0 ms |
| MA | 10000 | T3 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T3 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T4 | apply (médiane) | 10.8 ms |
| MA | 10000 | T4 | apply+mise en page (médiane) | 11.0 ms |
| MA | 10000 | T4 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T4 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T5 | apply (médiane) | 5.1 ms |
| MA | 10000 | T5 | apply+mise en page (médiane) | 5.1 ms |
| MA | 10000 | T5 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T5 | déplacement max de l'origine | 0 pt |
| MA | 10000 | T6 | apply (médiane) | 6.2 ms |
| MA | 10000 | T6 | apply+mise en page (médiane) | 6.2 ms |
| MA | 10000 | T6 | sélection exacte (passes) | 5 sur 5 |
| MA | 10000 | T6 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T1 | apply (médiane) | 8.0 ms |
| MA | 20000 | T1 | apply+mise en page (médiane) | 8.1 ms |
| MA | 20000 | T1 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T1 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T2 | apply (médiane) | 14.4 ms |
| MA | 20000 | T2 | apply+mise en page (médiane) | 14.6 ms |
| MA | 20000 | T2 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T2 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T3 | apply (médiane) | 11.4 ms |
| MA | 20000 | T3 | apply+mise en page (médiane) | 11.5 ms |
| MA | 20000 | T3 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T3 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T4 | apply (médiane) | 15.8 ms |
| MA | 20000 | T4 | apply+mise en page (médiane) | 16.0 ms |
| MA | 20000 | T4 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T4 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T5 | apply (médiane) | 10.0 ms |
| MA | 20000 | T5 | apply+mise en page (médiane) | 10.0 ms |
| MA | 20000 | T5 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T5 | déplacement max de l'origine | 0 pt |
| MA | 20000 | T6 | apply (médiane) | 11.1 ms |
| MA | 20000 | T6 | apply+mise en page (médiane) | 11.2 ms |
| MA | 20000 | T6 | sélection exacte (passes) | 5 sur 5 |
| MA | 20000 | T6 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T1 | apply (médiane) | 10.2 ms |
| MA | 50000 | T1 | apply+mise en page (médiane) | 10.4 ms |
| MA | 50000 | T1 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T1 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T2 | apply (médiane) | 27.5 ms |
| MA | 50000 | T2 | apply+mise en page (médiane) | 27.6 ms |
| MA | 50000 | T2 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T2 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T3 | apply (médiane) | 19.7 ms |
| MA | 50000 | T3 | apply+mise en page (médiane) | 19.8 ms |
| MA | 50000 | T3 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T3 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T4 | apply (médiane) | 30.9 ms |
| MA | 50000 | T4 | apply+mise en page (médiane) | 31.1 ms |
| MA | 50000 | T4 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T4 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T5 | apply (médiane) | 25.1 ms |
| MA | 50000 | T5 | apply+mise en page (médiane) | 25.2 ms |
| MA | 50000 | T5 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T5 | déplacement max de l'origine | 0 pt |
| MA | 50000 | T6 | apply (médiane) | 26.6 ms |
| MA | 50000 | T6 | apply+mise en page (médiane) | 26.6 ms |
| MA | 50000 | T6 | sélection exacte (passes) | 5 sur 5 |
| MA | 50000 | T6 | déplacement max de l'origine | 0 pt |
| MA2 | 50000 | bibliothèque → collection de 500 | modèle (médiane) | 4.0 ms |
| MA2 | 50000 | collection → bibliothèque | modèle (médiane) | 0.5 ms |
| MC | 5000 | jeu varié | catalogue (médiane) | 1.33 s |
| MC | 5000 | jeu varié | transactions (médiane) | 100 transactions |
| MC | 5000 | jeu varié | plus longue transaction (médiane) | 22.9 ms |
| MC | 5000 | jeu varié | transaction médiane (médiane) | 11.3 ms |
| MC | 5000 | jeu varié | publications de la liste (médiane) | 0 publications |
| MC | 5000 | jeu varié | publications du modèle (toutes) (médiane) | 100 publications |
| MC | 5000 | jeu varié | annonces de progression (médiane) | 101 appels |
| MC | 5000 | jeu varié | annonces au-delà des écritures validées (total) | 0 annonces |
| MC | 5000 | jeu varié | excès maximal de la progression | 0 photos |
| MC | 5000 | jeu varié | lignes src_meta à la fin (min) | 5000 photos |
| MC | 5000 | jeu varié | note | issue : completed(read: 5000, failedPhotos: 0, notReread: 0) |
| MD | 5000 | référence sans écriture | décision (médiane) | 1.8 ms |
| MD | 5000 | référence sans écriture | décision.p95 | 2.6 ms |
| MD | 5000 | référence sans écriture | écart max du fil principal | 16.9 ms |
| MD1 | 5000 | pendant l'indexation | décision médiane (médiane) | 4.2 ms |
| MD1 | 5000 | pendant l'indexation | note | décision médiane : écart max/min = 146 % (> 25 %, à répéter) |
| MD1 | 5000 | pendant l'indexation | décision p95 (médiane) | 17.9 ms |
| MD1 | 5000 | pendant l'indexation | note | décision p95 : écart max/min = 95 % (> 25 %, à répéter) |
| MD1 | 5000 | pendant l'indexation | décision max (médiane) | 17.9 ms |
| MD1 | 5000 | pendant l'indexation | décision max.max | 20.6 ms |
| MD1 | 5000 | pendant l'indexation | note | décision max : écart max/min = 95 % (> 25 %, à répéter) |
| MD1 | 5000 | pendant l'indexation | écart max du fil principal (médiane) | 26.2 ms |
| MD1 | 5000 | pendant l'indexation | note | écart max du fil principal : écart max/min = 71 % (> 25 %, à répéter) |
| MD1 | 5000 | pendant l'indexation | plus longue transaction de lot (médiane) | 23.1 ms |
| MD1 | 5000 | pendant l'indexation | décisions émises | 39 décisions |
| MD1 | 5000 | pendant l'indexation | décisions refusées | 0 décisions |
| MD1 | 5000 | pendant l'indexation | décisions non relues identiques | 0 décisions |
| MC | 5000 | jeu uniforme | catalogue (médiane) | 930.7 ms |
| MC | 5000 | jeu uniforme | transactions (médiane) | 100 transactions |
| MC | 5000 | jeu uniforme | plus longue transaction (médiane) | 12.5 ms |
| MC | 5000 | jeu uniforme | transaction médiane (médiane) | 8.2 ms |
| MC | 5000 | jeu uniforme | publications de la liste (médiane) | 0 publications |
| MC | 5000 | jeu uniforme | publications du modèle (toutes) (médiane) | 0 publications |
| MC | 5000 | jeu uniforme | annonces de progression (médiane) | 101 appels |
| MC | 5000 | jeu uniforme | annonces au-delà des écritures validées (total) | 0 annonces |
| MC | 5000 | jeu uniforme | excès maximal de la progression | 0 photos |
| MC | 5000 | jeu uniforme | lignes src_meta à la fin (min) | 5000 photos |
| MC | 5000 | jeu uniforme | note | issue : completed(read: 5000, failedPhotos: 0, notReread: 0) |
