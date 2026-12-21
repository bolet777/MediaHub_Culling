# Mesures : coût d'une réévaluation de la fenêtre en « Contenu » (101)

Banc de la 099 ([quickstart](../099-banc-fluidite-galerie/quickstart.md)), étendu par cette slice ([plan](plan.md)). Définitions : [099 measures.md, §2.0](../099-banc-fluidite-galerie/measures.md). Rappels :

- **intervalles du pilote** : écarts entre rappels du `CADisplayLink` qui fait défiler la grille par programme. Ce ne sont pas les images présentées à l'écran ;
- **retards de reprise** : retard d'une tâche `@MainActor` qui dort 1 ms en boucle ; « > 17 ms » compte les retards de plus de deux périodes, « cumul » additionne tous les retards (au repos, environ 4,4 s par fenêtre de 11 s : c'est le plancher du relevé lui-même) ;
- **hôte** : temps de mise en page de l'hôte SwiftUI de la fenêtre.

Conditions : M5 Pro, macOS 26.7.3, écran intégré 120 Hz, secteur, `caffeinate -d -i`, build Release, instrumentation du banc **éteinte** dans toutes les séries comparées. Analyse simulée (publications de `publishProgress`), sans encodeur. Versions de l'application alternées dans la même session à chaque exécution et chaque taille (`gallery-bench.sh run --builds`).

## 1. Où va le coût d'une mise à jour (profil de la base)

Base = commit `9819d5c` (100). Time Profiler, « Contenu », 10 000 entrées, fenêtre sans défilement, publications non bornées (intervalle 0, environ 78 par seconde) pour grossir le coût par mise à jour (`.build/gallery-bench/20261220-215424-prof-g2-base-cidle0`). 2 777 échantillons du fil principal en 12,3 s pour 860 publications : environ **3,3 ms de fil principal par publication**.

| Part (échantillons inclusifs) | Échantillons | Part |
|---|---|---|
| Mise à jour du graphe SwiftUI (`_updateViewGraph`) | 1 744 | 63 % |
| Mise en page de la pile de navigation (`NavigationStackLayout`) | 346 | 12 % |
| Taille minimale de l'hôte et contraintes | 251 à 265 | 9 % |
| `L10n.text` dont `L10n.localeBundle` | 256 dont 200 | 9 % dont 7 % |
| Relais de la barre (`RelayView.measure`, parcours de toutes les vues) | 184 | 7 % |
| Grille réappliquée : `PhotoGridView.apply` → `refreshSelectionChrome` → `PhotoItem.announce` | 96 | 3 % |
| Ligne d'état « Contenu » (`contentSearchStatusLineModel`, composeur) | 74 | 3 % |

## 2. Attribution : chaque changement seul contre la base

Publications non bornées (intervalle 0), 10 000 entrées, 3 exécutions. Médiane [min–max] ; 6 passages par phase d'analyse, 9 au repos, 3 relevés sans défilement.

### 2.1 Série 1 (base, A, B première forme, C, A+B+C), `.build/gallery-bench/20261220-220421-g2-attr-stress`

Intervalles du pilote au-delà de deux périodes :

| Phase | base | A (bundle) | B1 (géométrie) | C (ligne d'état) | A+B1+C |
|---|---|---|---|---|---|
| `name-warm` (repos) | 3 [1–5] | 2 [0–3] | 1 [0–2] | 2 [1–3] | 3 [1–4] |
| `content-warm` (repos) | 5 [2–11] | 3 [1–7] | 4 [3–10] | 5 [2–9] | 4 [1–10] |
| `name-analysis` | 16 [10–18] | **6 [4–11]** | 16 [11–17] | 17 [13–21] | **6 [5–7]** |
| `content-analysis` | 63 [59–68] | **26 [20–32]** | 60 [57–69] | 62 [58–67] | **27 [20–30]** |
| p95 du pilote, `content-analysis` | 16,7 ms | **8,3 ms** | 14,4 ms | 15,5 ms | 8,3 ms |

Sans défilement, analyse active (fenêtre de 11 s) :

| Relevé | base | A | B1 | C | A+B1+C |
|---|---|---|---|---|---|
| `content-idle-analysis` : cumul des retards | 5 705 ms | **5 613** | 5 671 | 5 687 | 5 599 |
| `content-idle-analysis` : retards > 17 ms | 1 [0–2] | 1 [0–2] | 1 [0–2] | 1 [0–1] | 1 [0–1] |
| `idle-analysis` (« Nom ») : cumul | 5 548 ms | 5 531 | 5 586 | 5 604 | 5 541 |
| retard maximal | 17 à 18 ms | 16 à 18 | 17 à 19 | 18 à 19 | 17 à 18 |

- **A** : seul changement qui joue sur le défilement pendant l'analyse : intervalles longs du pilote ÷ 2,4 en « Contenu », ÷ 2,7 en « Nom », p95 ramené à une période. Retards de reprise non dégradés.
- **B1** (ignorer les mises en page du relais sans changement de géométrie) : aucun effet. Compteur de l'instrumentation : 211 mesures du relais par passage, avec ou sans la garde. Un relevé des déclencheurs (sortie temporaire, retirée) montre pourquoi : `layout()` n'est jamais appelé par une publication ; c'est l'**observation du titre de la fenêtre** qui relance la mesure (479 fois dans une phase), car SwiftUI réaffecte le titre, inchangé, à chaque réévaluation.
- **C** : aucun effet mesurable. Retiré.

### 2.2 Série 2 (base, B2, A+B2), `.build/gallery-bench/20261220-230502-g2-attr2-stress`

B2 : le titre et le sous-titre ne relancent la mesure que si leur valeur change. Relevé des déclencheurs : 7 mesures pour toute la phase, contre environ 420.

| Relevé | base | B2 (titre) | A+B2 |
|---|---|---|---|
| `content-analysis` : pilote > 2 périodes | 60 [57–62] | 70 [67–76] | 31 [22–35] |
| `content-analysis` : p95 du pilote | 14,3 ms | 17,0 ms | 8,3 ms |
| `name-analysis` : pilote > 2 périodes | 14 [12–16] | 18 [12–24] | 8 [4–12] |
| `content-analysis` : cumul des retards par passage | 6 839 ms | 6 635 | 6 567 |
| `idle-analysis` : cumul des retards (11 s) | 5 569 [5 560–5 580] | **5 750 [5 740–5 754]** | 5 717 [5 701–5 728] |
| `content-idle-analysis` : cumul | 5 687 [5 670–5 697] | **5 791 [5 790–5 813]** | 5 700 [5 687–5 736] |
| `idle-analysis` : retards > 17 ms | 0 [0–1] | 1 [1–3] | 1 [0–2] |

B2 retire bien le travail du relais (cumul des retards pendant le défilement −200 ms par passage), mais n'améliore pas les intervalles du pilote, et augmente les retards de reprise sans défilement, plages disjointes de la base. A+B2 ne fait pas mieux que A seul (série 1). **B2 retiré**, la métrique de non-régression l'emporte. Cause de la hausse non établie : la mesure du relais était un bloc distinct de la file principale ; la retirer change le regroupement du travail restant avec les cycles d'affichage, hypothèse non vérifiée.

## 3. Avant / après à la cadence de production

Version finale = A seul. Base contre finale, intervalle d'avancement de 0,5 s (défaut depuis la 100), 10 000, 100 000 et 500 000 entrées, 3 exécutions, `.build/gallery-bench/20261220-233944-g2-prod` (23 h 39 à 0 h 50).

### 3.1 Défilement

| Phase | 10 000 base → finale | 100 000 base → finale | 500 000 base → finale |
|---|---|---|---|
| `name-warm` (repos), pilote > 2P | 3 [1–6] → 4 [0–8] | 3 [0–7] → 3 [1–9] | 2 [1–7] → 2 [0–6] |
| `content-warm` (repos), pilote > 2P | 5 [2–9] → 6 [3–8] | 7 [3–9] → 6 [3–7] | 7 [1–8] → 4 [2–7] |
| `name-analysis`, pilote > 2P | 11 [8–20] → 12 [4–16] | 18 [7–19] → 16 [4–18] | 18 [14–21] → 14 [11–20] |
| `content-analysis`, pilote > 2P | 21 [16–26] → 20 [13–24] | 22 [12–26] → 18 [11–23] | 21 [14–26] → 14 [10–21] |
| p95 du pilote, toutes phases | 8,3 ms | 8,3 ms | 8,3 ms |
| pilote > 32 ms | 1 → 0 | 0 → 0 | 0 → 0 |

### 3.2 Sans défilement, analyse active (11 s, 44 publications)

| Relevé | 10 000 base → finale | 100 000 | 500 000 |
|---|---|---|---|
| `idle-analysis` (« Nom ») : retards > 17 ms | 7 [1–17] → 18 [2–21] | 22 [5–22] → 18 [9–22] | 20 [14–21] → 20 [11–22] |
| `idle-analysis` : retard maximal | 24 → 22 ms | 24 → 22 | 28 → 24 |
| `content-idle-analysis` : retards > 17 ms | 20 [13–22] → 22 [7–22] | 21 [18–22] → 21 [10–22] | 22 [16–22] → 21 [9–21] |
| `content-idle-analysis` : retard maximal | 24 → 24 ms | 26 → 24 | 25 → 25 |
| cumul des retards (les deux phases) | 4 656 à 4 754 ms → 4 681 à 4 723 | | |

Les retards au-delà de 17 ms varient surtout d'un relevé à l'autre, pour les deux versions : la plupart sont entre 17 et 22 (environ un par mise à jour publiée), quelques-uns tombent entre 1 et 14, surtout dans la première exécution. L'écart 7 → 18 de la première ligne vient de cette dispersion : base à 7, 1, 17 et finale à 2, 18, 21 selon l'exécution.

### 3.3 Lecture

- **Aucune régression** : intervalles du pilote, retards de reprise (nombre, maximum, cumul) et mise en page de l'hôte restent dans les plages de la base, aux trois tailles, dans les deux modes, avec et sans défilement.
- **Gain à la cadence de production : faible, dans le bruit.** En « Contenu » pendant l'analyse, les intervalles longs du pilote passent de 21–22 à 14–20, avec des plages qui se chevauchent. Deux mises à jour par seconde ne laissent pas assez de publications pour mesurer 0,2 ms de moins par mise à jour.
- **Gain démontré sous charge** (§2.1) : quand les publications se succèdent, comme avant la 100 ou lors d'une rafale de décisions, de notes ou de sélections, A divise par 2,4 les intervalles longs du pilote en « Contenu ». Le gain porte sur chaque texte localisé, donc sur toutes les publications, pas seulement l'analyse.

## 4. Ce qui reste et relève de G7b

Preuves gardées, sans élargir G2 :

1. **Une mise à jour isolée retarde toujours le fil principal de 17 à 25 ms.** À la cadence de production, environ 20 retards au-delà de 17 ms par 11 s, sans défilement, dans les deux versions (§3.2) : le résiduel de la 100 (§3.4 de sa mesure) n'est pas réduit par A. Le coût dominant est générique : mise à jour du graphe SwiftUI (63 %) et mise en page de la pile (12 %), parce que toute publication d'`AppModel` réévalue toute la fenêtre (H12).
2. **La grille est réappliquée à chaque publication** : `PhotoGridView.apply` puis `refreshSelectionChrome` et `PhotoItem.announce` sur les cellules visibles (3 %), et en « Nom » reconfiguration de cellules (100, §3.4). Isoler la grille des publications sans rapport est l'objet de G7b.
3. **Le titre de la fenêtre est réaffecté à chaque réévaluation**, ce qui relance la mesure du relais de la barre (2,2 ms par publication). La garde sur sa valeur supprime ce travail mais dégrade les retards de reprise (§2.2) : à reprendre avec G7b, quand la barre ne sera plus réévaluée par des publications sans rapport.

Dépendance : la suite de la réduction du coût par mise à jour passe par G7b (publications ciblées), pas par d'autres retouches locales des vues.

## 5. Limites

Celles de la 099 et de la 100 : analyse simulée sans encodeur ni lectures, défilement par programme, écran 120 Hz seulement, images présentées non mesurées, pas de mesure sur la bibliothèque réelle. Le profil du §1 vient d'une seule exécution. Les séries d'attribution ne couvrent que 10 000 entrées (le coût de la ligne d'état et de `L10n` ne dépend pas de N). L'essai manuel sur la vraie bibliothèque est préparé ([essai-manuel.md](essai-manuel.md)), pas fait.
