# Mesures : avancement de l'analyse publié à cadence bornée (100)

Banc de la 099 ([quickstart](../099-banc-fluidite-galerie/quickstart.md)). Définitions des indicateurs : [099 measures.md, §2.0](../099-banc-fluidite-galerie/measures.md). Rappel : les « intervalles du pilote » sont ceux des rappels du `CADisplayLink` qui fait défiler la grille, pas les images présentées à l'écran ; le « retard de reprise » est celui d'une tâche `@MainActor` qui dort 1 ms.

Conditions : M5 Pro, macOS 26.7.3, écran intégré 120 Hz, secteur, état thermique nominal, `caffeinate -d -i`, build Release. Instrumentation **éteinte** dans toutes les séries comparées. Analyse simulée : publications à 20 photos/s par `publishProgress`, l'entrée des rappels de l'indexeur ; pas d'encodeur.

## 1. Pourquoi une comparaison entrelacée

Deux séries successives ont d'abord été faites : avant sur `8e68532` (18 h 12, `.build/gallery-bench/20261220-181233-g7a-before`) et après (18 h 55, `…-185552-g7a-after`). Entre les deux, les conditions de la machine ont changé : dans les phases **sans publication** (`name-warm`, `content-warm`), les retards de reprise au-delà de 17 ms passent de 13–23 à 53–63 par passage, et les intervalles longs du pilote augmentent aussi. Ces phases ne dépendent pas de la 100 ; la dérive vient de la machine.

La comparaison retenue est donc **entrelacée dans la même session** (19 h 30 à 20 h 25, `…-193002-g7a-ab`) : intervalle 0, qui publie chaque avancement tout de suite comme avant la 100, puis 0,5 s, en alternance, 3 exécutions de chaque, 10 000, 100 000 et 500 000 entrées. Les séries successives sont conservées et concordent sur le sens du gain.

## 2. Choix de la cadence

Une exécution par valeur, 10 000 et 500 000 entrées (`…-cad-0.1`, `…-cad-0.25`, `…-cad-0.5`). Intervalles du pilote au-delà de deux périodes, par passage :

| Intervalle | Publications / passage | « Nom » 10 000 / 500 000 | « Contenu » 10 000 / 500 000 |
|---|---|---|---|
| immédiat (avant) | 840 à 848 | 14 / 75 | 60 / 64 |
| 0,1 s | 213 | 22 / 42 | 50 / 49 |
| 0,25 s | 86 | 14 / 28 | 23 / 24 |
| 0,5 s | 44 | 6 / 16 | 11 / 16 |

0,1 s ne suffit pas en « Contenu » ; 0,25 s laisse 23 à 28 intervalles longs ; 0,5 s rapproche les deux modes du repos (2 à 10). 0,5 s est aussi la cadence du panneau d'analyse (`panelRefreshDue`, 044). À 20 photos/s, le compteur avance de 10 photos par mise à jour. **Retenu : 0,5 s.**

## 3. Avant / après (comparaison entrelacée)

Médiane [min–max] sur 6 passages (3 exécutions × 2 passages) pour les phases d'analyse, 9 pour les phases au repos.

### 3.1 Intervalles du pilote au-delà de deux périodes

| Phase | 10 000 avant → après | 100 000 avant → après | 500 000 avant → après |
|---|---|---|---|
| `name-warm` (repos) | 3 [1–5] → 4 [1–6] | 1 [0–6] → 2 [1–4] | 2 [1–4] → 1 [1–4] |
| `content-warm` (repos) | 6 [5–8] → 7 [4–8] | 6 [2–9] → 6 [5–8] | 7 [4–8] → 5 [3–9] |
| `name-analysis` | 18 [14–55] → **8 [4–10]** | 30 [23–63] → **12 [7–14]** | 79 [70–88] → **14 [12–19]** |
| `content-analysis` | 68 [58–84] → **16 [11–22]** | 63 [61–86] → **18 [13–19]** | 76 [65–99] → **17 [8–20]** |

### 3.2 Autres indicateurs pendant l'analyse

| Indicateur | Avant | Après |
|---|---|---|
| p95 de l'intervalle du pilote, « Contenu » | 16,7 à 17,1 ms | 8,3 ms aux trois tailles |
| p95, « Nom » à 500 000 | 17,1 ms | 8,3 ms |
| Intervalles du pilote au-delà de 32 ms | 0 | 0 (un seul passage à 1, `name-analysis` 10 000) |
| Publications d'`AppModel` par passage | 828 à 848 | 42 à 44 (÷ 19) |
| Mise en page de l'hôte SwiftUI par passage | 201 à 227 ms | 24 à 30 ms |
| Retards de reprise > 17 ms par passage de défilement (médianes) | 24 à 34 | 16 à 21 |

Délais des vignettes, mémoire et phases au repos : inchangés à la variation près.

### 3.3 Gain et saccades résiduelles

- **Gain** : pendant l'analyse, les intervalles longs du pilote sont divisés par 2 à 6 ; le p95 revient à une période dans les deux modes et aux trois tailles. Le gain croît avec N en « Nom » (×5,6 à 500 000), parce que chaque publication évitée y coûtait plus (`coupleIdentities`).
- **Résiduel** : pendant l'analyse, il reste 8 à 18 intervalles longs par passage, contre 1 à 7 au repos : environ 2 à 3 fois le repos. Chaque publication restante (deux par seconde) coûte toujours une réévaluation complète de la fenêtre ; c'est le périmètre de G2 et G7b.

### 3.4 Effet observé sans défilement

Phase `idle-analysis` (fenêtre affichée, aucun défilement, 11 s) : avec 0,5 s, **chaque** mise à jour publiée retarde les tâches du fil principal de 17 à 21 ms. On compte 6 à 21 retards au-delà de 17 ms par fenêtre de 11 s, contre 0 à 2 avec publication immédiate. Le retard maximal reste le même (19 à 21 ms dans les deux cas) ; le temps occupé total baisse (4,5 s contre 5,7 s par fenêtre de 11 s, essai `.build/gallery-bench/idle-ab`).

Profil Time Profiler de cette phase (`…-202731-prof-idle05`) : chaque mise à jour occupe le fil principal 14 à 55 ms d'un seul tenant. Le temps va à la mise à jour du graphe SwiftUI, à la validation Core Animation, à la reconfiguration de cellules visibles de la grille (`itemForRepresentedObjectAt`, `PhotoItem.configure`, `NoteBandView.show`) et à `RelayView.measure`.

**Non établi** : pourquoi la même réévaluation produisait moins de retards au-delà de 17 ms quand elle se répétait 76 fois par seconde. Hypothèse : avec des publications continues, le travail se répartissait sur des cycles d'affichage consécutifs. À l'arrêt, ce retard ne perd pas d'image de défilement ; il retarde des tâches asynchrones (remise de vignettes, réponses aux gestes) au plus de 20 ms, deux fois par seconde. La reconfiguration de cellules à chaque publication est une piste pour G7b (grille isolée des publications sans rapport).

## 4. Limites

Celles de la 099 ([measures.md, §5](../099-banc-fluidite-galerie/measures.md)) : analyse simulée sans encodeur, pas de mesure sur la bibliothèque réelle, défilement par programme, écran 120 Hz seulement, images présentées non mesurées. La simulation publie deux états par photo ; l'indexeur réel en publie trois, la réduction réelle des publications est donc plus forte encore.
