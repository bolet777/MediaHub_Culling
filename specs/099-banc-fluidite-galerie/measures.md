# Mesures : banc de fluidité de la galerie (099)

Mesures M0 du chantier ([docs/08](../../docs/08-chantier-fluidite-galerie.md)), sur le code d'avant toute correction. Elles servent de référence aux slices G2 et suivantes.

Niveaux de preuve, comme dans docs/08 : **Code** (lu dans le code), **Mesure** (banc ou trace, conditions données), **Hypothèse** (non démontrée).

## 1. Conditions

- Machine : Mac17,8, Apple M5 Pro, 18 cœurs, 64 Go ; macOS 26.7.3 (25G342) ; secteur ; état thermique nominal ; mode économie d'énergie éteint.
- Écran : écran Retina intégré, 120 Hz, échelle 2 ; écran éveillé et session déverrouillée au début et à la fin de chaque taille (relevé par le banc). Un second écran (HP E243i, 60 Hz) était branché ; la fenêtre du banc était sur l'écran intégré.
- Build : Release (`swift build --build-tests -c release -Xswiftc -enable-testing`), tests lancés par `Scripts/gallery-bench.sh`, sous `caffeinate -d -i`.
- Fenêtre `AppWindowRoot` de 1 445 × 752 pt ; grille de 860 × 751 pt, 4 colonnes, rangée de 194 pt.
- Bibliothèque synthétique : N entrées sans fichier (zone `z/`, jamais affichée) et 2 × 240 JPEG réels de 2 400 à 2 600 px (zone « Nom » `a1/`, zone « Contenu » `a2/`). Vecteurs semés pour `a2/` seulement ; la recherche « Contenu » rend 200 photos, toutes de `a2/`, force « nette ».
- Défilement piloté à 1 600 pt/s au rythme de l'écran (`CADisplayLink`), 8 755 pt vers le bas puis retour, même distance dans les deux modes (environ 200 photos vues).
- Analyse simulée : publications `.encoding` puis `.running` à 20 photos/s (débit mesuré par la 044) ; l'encodeur ne tourne pas.
- Trois caches nommés séparément : mémoire de l'application (images décodées, budget 256 Mio), vignettes sur disque (dossier temporaire du banc), système de fichiers (pages des originaux, vérifiées par `mincore` : 0 % résident avant chaque phase froide, dans toutes les exécutions).
- M0 : 3 exécutions × 3 tailles, instrumentation allumée, 2026-12-20 de 16 h 08 à 16 h 55 (`.build/gallery-bench/20261220-160814-m0-trace`). Chaque cellule : médiane [min–max] sur tous les passages de la phase.

## 2. Résultats M0

### 2.0 Ce que mesurent les indicateurs

- **Intervalles du pilote** (« >2P », « >32 », « p95 », « max ») : écart entre les horodatages de deux rappels successifs du `CADisplayLink` qui pilote le défilement, sur le fil principal. Ils disent si le fil principal a pu traiter chaque image à sa cadence. Ils **ne mesurent pas les images effectivement présentées à l'écran** : la validation Core Animation, le serveur de rendu et la composition ne sont pas observés, et un rappel tenu à l'heure ne garantit pas que son image soit affichée à l'heure. L'écran intégré est ProMotion (cadence variable) : les intervalles ne sont pas des multiples exacts de 8,3 ms. « >2P » compte les intervalles au-delà de deux fois la période annoncée par le lien (16,7 ms à 120 Hz). Les images présentées se mesureraient avec Instruments (« Animation Hitches ») ; ce n'est pas fait.
- **Retard de reprise du fil principal** (anciennement « blocage ») : plus long écart entre deux reprises d'une tâche `@MainActor` qui dort 1 ms en boucle, sur la même fenêtre de temps que le passage. Ce n'est pas une mesure directe d'un blocage : la reprise passe par la file principale et attend les autres tâches. Plancher mesuré sans défilement, fenêtre affichée (10 000 entrées, deux exécutions, `.build/gallery-bench/ticker-check`) : 6 à 8 ms au plus ; avec les publications d'analyse et sans défilement : 15 à 21 ms. Pendant le défilement : 25 à 50 ms au plus, 0 à 3 retards au-delà de 32 ms par passage, 12 à 36 au-delà de 16,7 ms, alors que les intervalles du pilote restent sous 25 ms dans les mêmes passages.
- **Lecture conjointe** : le profil montre, pendant le défilement, des périodes où le fil principal travaille sans interruption jusqu'à 25 à 39 ms (validation Core Animation et mise à jour SwiftUI), qui contiennent plusieurs rappels du pilote. Le fil principal sert donc les rappels du lien à leur cadence, mais les tâches asynchrones `@MainActor` (par exemple la remise d'une vignette à sa cellule) peuvent attendre jusqu'à 50 ms. Aucun des deux indicateurs ne mesure une image perdue à l'écran.

Autres indicateurs : « image » : part des cellules qui ont leur image dès leur apparition ; « délai » : p95 du délai d'image des autres, mesuré par ce même pilote.

### 2.1 Défilement

Intervalles du pilote, par passage :

| Phase | 10 000 : >2P / >32 / p95 | 100 000 : >2P / >32 / p95 | 500 000 : >2P / >32 / p95 |
|---|---|---|---|
| `name-cold` | 4 [4–10] / 0 / 8,3 | 8 [5–9] / 0 / 8,3 | 5 [3–6] / 0 / 8,3 |
| `name-warm` | 2 [1–6] / 0 / 8,3 | 2 [0–3] / 0 / 8,3 | 1 [0–2] / 0 / 8,3 |
| `content-cold` | 4 [4–5] / 0 / 8,3 | 4 [2–4] / 0 / 8,3 | 4 [2–4] / 0 / 8,3 |
| `content-warm` | 5 [3–8] / 0 / 8,3 | 4 [2–10] / 0 / 8,3 | 5 [0–10] / 0 / 8,3 |
| `content-disk` | 3 [3–5] / 0 / 8,3 | 3 [2–5] / 0 / 8,3 | 5 [3–6] / 0 / 8,3 |
| `name-disk` | 1 [1–3] / 0 / 8,3 | 1 [1–4] / 0 / 8,3 | 2 [1–5] / 0 / 8,3 |
| `name-analysis` | 20 [12–22] / 0 / 8,3 | 26 [25–29] / 0 / 8,3 | **84 [76–91] / 0 / 17,3** |
| `content-analysis` | **66 [62–69] / 0 / 16,8** | **69 [57–76] / 0 / 16,8** | **71 [67–76] / 0 / 17,0** |
| `content-analysis-frozen` | 61 [58–66] / 0 / 14,4 | 65 [59–72] / 0 / 15,7 | 69 [66–72] / 0 / 16,9 |
| `endurance` | 3 [0–8] / 0 / 8,3 | 3 [0–6] / 0 / 8,3 | 2 [0–9] / 0 / 8,3 |

Environ 1 300 rappels du pilote par passage (11 s à 120 Hz). Intervalle maximal du pilote : 17 à 31 ms selon les passages, aucun au-delà de 32 ms. Retard de reprise du fil principal : 23 à 68 ms au plus (médianes 26 à 48 ms), sans lien net avec la phase (voir §2.0 pour ce qu'il mesure).

Mise en page de l'hôte SwiftUI de la fenêtre : 68 à 115 passes et environ 1 ms par passage sans analyse ; 278 à 283 passes et 198 à 222 ms par passage pendant l'analyse, dans les deux modes. Publications d'`AppModel` : 0 sans analyse, 836 à 848 par passage avec.

### 2.2 Vignettes

Portée : ces chiffres valent pour les JPEG synthétiques du banc (bruit, 2 400 à 2 600 px, sur le SSD interne) et pour un cache de vignettes neuf, dont l'index compte moins de 500 entrées. Ils ne disent rien des originaux de « Librairie » (formats, tailles, SSD externe), ni d'un index proche du plafond du cache réel (environ 18 500 entrées, 1 Gio), où chaque réécriture coûte environ 20 ms (docs/08, §5) au lieu de 1,2 ms ici.

Identique aux trois tailles (les photos réelles sont les mêmes) :

| Phase | Image à l'apparition | Délai p95 | Provenance |
|---|---|---|---|
| `name-cold` | 8 % | 51 à 60 ms | 180 originaux décodés, 0 disque |
| `content-cold` | 31 % | 57 à 59 ms | 136 originaux, 0 disque |
| `content-disk`, `name-disk` | 29 % | 13 à 25 ms | 196 vignettes sur disque |
| phases réchauffées | 100 % | 0 | mémoire de l'application |

- Décodage d'un original (2 400 à 2 600 px, SSD interne) : 32 ms en moyenne par miniature (5,7 s pour 180).
- Lecture d'une vignette sur disque : 1,8 ms en moyenne.
- Attente dans la file de décodage : 0 à 0,4 ms au total par passage : à cette vitesse, la file à 4 places ne sature pas.
- Index du cache réécrit 406 à 412 fois pour 180 vignettes (2,3 par vignette), 1,2 ms chacune avec un index de moins de 500 entrées (H4 confirmé en nombre ; coût à 18 500 entrées mesuré dans docs/08, §5 : 20 ms).
- Aucune cellule n'a quitté l'écran sans image ; aucune entrée sans fichier n'a été affichée ni demandée.

### 2.3 Mémoire (empreinte physique du processus)

| Étape | 10 000 | 100 000 | 500 000 |
|---|---|---|---|
| Après installation (catalogue chargé, fenêtre affichée) | 217 Mio | 239 Mio | 430 Mio |
| Après « Nom » froid et réchauffé | 480 Mio | 489 Mio | 677 Mio |
| Après entrée en « Contenu » et défilement | 611 Mio | 627 à 775 Mio | 1 176 Mio |
| Après `discardDecodedImages` | 362 Mio | 377 Mio | 599 à 770 Mio |
| Fin de série prolongée | 614 à 619 Mio | 693 à 703 Mio | 1 085 à 1 113 Mio |

Images décodées comptées par le cache : 256 Mio en fin de série (budget atteint), dans tous les cas. Sur la série prolongée (6 passages alternés), l'empreinte reste en plateau : pas de dérive mesurée sur cette durée (environ 2 minutes par taille). L'entrée en « Contenu » ajoute environ 130 Mio à 10 000, ce qui correspond aux images décodées de la zone « Contenu » (le compte du cache passe de 130 à 256 Mio), mais environ 500 Mio à 500 000 : au-delà des images, environ 370 Mio, soit 0,8 Kio par entrée, non attribués (**Hypothèse** : structures du classement ou du corpus dimensionnées sur la bibliothèque).

Référence de l'application réelle (docs/08, §5, 2026-12-20) : 264 Mio après 38 min au repos sur « Librairie ».

## 3. Coût de l'instrumentation

100 000 entrées, 3 exécutions éteinte et 3 allumée, en alternance, 2026-12-20 de 16 h 55 à 17 h 19 (`.build/gallery-bench/20261220-165509-m0-cost`). Intervalles du pilote au-delà de deux périodes, médiane [min–max] :

| Phase | Éteinte | Allumée |
|---|---|---|
| `name-warm` | 3 [0–5] | 2 [0–4] |
| `content-warm` | 4 [1–7] | 4 [2–7] |
| `name-analysis` | 27 [22–30] | 32 [24–39] |
| `content-analysis` | 61 [56–68], p95 14,5 ms | 70 [59–86], p95 16,8 ms |
| `content-analysis-frozen` | 62 [52–70] | 62 [56–88] |

Aucun intervalle du pilote au-delà de 32 ms dans les deux cas. Délais des vignettes, mémoire et mises en page de l'hôte identiques à 1 % près. **L'instrumentation ne change pas les conclusions** ; pendant l'analyse, elle ajoute peut-être 5 à 9 intervalles longs par passage (environ 10 %), dans la plage de variation des exécutions. Les slices suivantes comparent avant et après au même réglage d'instrumentation.

Un passage aberrant, instrumentation allumée (exécution 3, `name-cold`) : attente cumulée de 10,3 s dans la file de décodage (607 ms au plus) pour des décodages de durée normale ; 12 cellules ont quitté l'écran sans image, délai p95 306 ms. Les 5 autres passages froids de cette série et les 9 de M0 attendent moins de 0,5 ms au total. Une place de la file a été tenue par autre chose que le décodage ; la cause n'est pas établie (**Hypothèse** : écriture de la vignette ou de l'index retenue sous le verrou, H4 et H5). Une seule occurrence sur 15 passages froids.

## 4. Le symptôme « Contenu »

### 4.1 Ce que le banc reproduit

- **Au repos, le défaut ne se reproduit pas** : « Contenu » réchauffé, froid ou disque est aussi fluide que « Nom » aux trois tailles (intervalles du pilote : p95 8,3 ms, 0 au-delà de 32 ms, 0 à 10 au-delà de deux périodes).
- **Pendant l'analyse, « Contenu » se dégrade dès 10 000** : 57 à 86 intervalles du pilote au-delà de deux périodes par passage et p95 de 14 à 17 ms, contre 12 à 39 et 8,3 ms en « Nom » jusqu'à 100 000. Environ un rappel sur vingt arrive en retard d'une période : le fil principal ne tient pas la cadence de 120 Hz à ces moments. Aucun intervalle au-delà de 32 ms. L'effet sur les images présentées à l'écran n'est pas mesuré (§2.0).
- **À 500 000, « Nom » se dégrade autant** pendant l'analyse : 76 à 91 intervalles du pilote au-delà de deux périodes, p95 17,3 ms.

Le symptôme rapporté (« lent et saccadé ») est reproduit dans sa forme « saccadé », à condition que l'analyse publie. Son intensité réelle n'est pas connue : le banc ne reproduit ni la charge CPU de l'encodeur, ni le trackpad, ni la bibliothèque « Librairie », ni un écran à 60 Hz (où le budget de 16,7 ms absorberait peut-être ces dépassements).


### 4.2 Profil Time Profiler, analyse simulée en cours

Conditions : 10 000 entrées, instrumentation du banc éteinte, 14 s enregistrées par mode (un passage froid, puis le début d'un passage chaud), écran intégré 120 Hz, secteur. Échantillons du fil principal (1 ms chacun). Dossiers `.build/gallery-bench/20261220-160007-prof-content` et `20261220-160122-prof-name`.

| Échantillons du fil principal | « Nom » | « Contenu » | Écart |
|---|---|---|---|
| Total | 5 615 | 5 781 | +3 % |
| Mise à jour du graphe SwiftUI (`_updateViewGraph`) | 1 390 | 1 735 | +345 |
| Taille minimale de l'hôte (`NSHostingView.minSize`, depuis `_willUpdateConstraintsForSubtree`) | 133 | 307 | +174 |
| Mise à jour des contraintes (`updateConstraintsForSubtreeIfNeeded`) | 126 | 257 | +131 |
| Mesure de pile SwiftUI (`NavigationStackLayout.sizeThatFits`) | 225 | 442 | +217 |
| Relais de largeur de la barre d'outils (`RelayView.measure`) | 434 | 413 | −21 |
| `L10n.localeBundle` | 186 | 274 | +88 |
| Pilote de défilement du banc (`ScrollDriver.step`) | 468 | 348 | −120 |

Fenêtres de 8,3 ms (une période à 120 Hz) où le fil principal est occupé au moins 8 ms : 139 en « Nom », 215 en « Contenu » (+55 %). Dans les fenêtres occupées au moins 6 ms, la mise à jour du graphe SwiftUI pèse 31 % en « Nom » et 40 % en « Contenu ».

Code de l'application réévalué dans la mise à jour SwiftUI, en plus en « Contenu » : `AppModel.contentSearchStatusLineModel` (propriété calculée, recomposée à chaque lecture : `ContentSearchStatusLineComposer.make`, `spokenSummary`), `ContentSearchResultHeader.body` et `contentSearchHeaderAccessibilityLabel`, `FilterChips.body` et sa `FlowLayout`, `ContentSearchStatusLine.body`.

### 4.3 Essai discriminant : avancement figé

Hypothèse testée (docs/08, §4.3, n° 2) : le texte de la ligne d'état change à chaque publication, ce qui relance la mesure de largeur.

Phase `content-analysis-frozen` : même cadence et même nombre de publications (840 par passage), compte d'avancement figé. 10 000 entrées, deux exécutions, instrumentation éteinte (`.build/gallery-bench/frozen-ab`).

| Phase | Intervalles du pilote > 2 périodes | p95 du pilote | Publications |
|---|---|---|---|
| `name-analysis` | 11, 14, 24, 18 | 8,3 ms | 832 à 844 |
| `content-analysis` | 67, 67, 69, 64 | 16,8 à 17,1 ms | 840 à 844 |
| `content-analysis-frozen` | 71, 65, 68, 54 | 8,3 à 17,0 ms | 840 à 844 |

Le texte relevé à une seconde d'écart est identique dans les deux phases : « Seulement 2 % des photos de cette vue sont analysées pour la recherche. » Dans ce banc, la ligne d'état affiche un message fixe pendant l'analyse ; l'avancement n'y apparaît pas. **L'hypothèse « texte qui change de largeur » est écartée pour ce cas.** Le coût vient de la réévaluation elle-même, à chaque publication.

### 4.4 Causes établies, incertitudes

**Établi (Mesure + Code)** :

1. Chaque publication d'avancement de l'analyse (à 20 photos/s : 40 statuts par seconde, soit environ 76 publications d'`AppModel` par seconde) déclenche une réévaluation SwiftUI de la fenêtre, une application de la grille (`PhotoGridView.apply`, 1 ms) et une mesure du relais de la barre d'outils (`RelayView.measure`, 2,2 ms, 465 ms par passage), dans les deux modes. Au repos : 0 publication, 0 application, 0 mesure du relais pendant le défilement.
2. En « Contenu », la même publication coûte plus : `contentSearchStatusLineModel` recomposé à chaque lecture, en-tête de résultat et son libellé accessible, `FilterChips` et sa `FlowLayout`, puis une passe de taille minimale de la fenêtre (`NSHostingView.minSize` depuis la mise à jour des contraintes, `NavigationStackLayout`). Les fenêtres de 8,3 ms où le fil principal travaille au moins 8 ms augmentent de 55 %.
3. En « Nom », le coût de la publication croît avec N : `PhotoArea.body` lit `AppModel.coupleIdentities`, calculé sur toute la liste (0,7 échantillon/s à 10 000, 32,5 à 500 000). Le pas de défilement invalide aussi toute la disposition de la grille (`_scrollViewDidChangeBounds` → `invalidateLayout`), 2,2 fois plus cher à 500 000.
4. `L10n.localeBundle` refait une recherche de chemin et un `Bundle(path:)` à chaque appel : 3 à 4 % du fil principal pendant l'analyse, dans les deux modes.
5. Le texte de la ligne d'état ne change pas pendant l'analyse dans le cas mesuré (bandeau de faible part analysée) : la piste « largeur qui change » est écartée pour ce cas.

**Incertain** :

- Part du symptôme réel due à la charge CPU de l'analyse (encodeur, lectures), absente du banc.
- États de la ligne d'état non couverts : résultat avec avancement affiché, résultat faible atténué (`opacity` 0,55, hypothèse 4 de docs/08), bandeau prioritaire.
- Effet sur un écran à 60 Hz.
- Comportement au trackpad (défilement réactif d'AppKit).
- Cause de la saturation ponctuelle de la file de décodage (§3).
- Mémoire proportionnelle à N en « Contenu » (§2.3).

Ces points demandent le relevé de l'auteur sur « Librairie » ([quickstart.md](quickstart.md)) ou un banc étendu ; aucun n'est tranché ici.

## 5. Portée et limites de G1

G1 fournit **une cause démontrée dans le banc** de la dégradation « Contenu » pendant l'analyse. Ce n'est **pas encore une explication exhaustive du symptôme réel** :

- **Analyse simulée sans encodeur** : seules les publications d'avancement sont reproduites, à la cadence mesurée par la 044. La charge CPU et disque de l'encodeur, de la lecture des originaux et de l'écriture des vecteurs est absente.
- **Pas de validation sur la bibliothèque réelle** : « Librairie », ses formats, son SSD externe et son cache de vignettes n'ont pas été mesurés ; le relevé de l'auteur ([quickstart.md](quickstart.md)) n'est pas fait.
- **Mémoire observée quelques minutes seulement** : la série prolongée dure environ 2 minutes par taille ; aucune conclusion sur une longue session.
- **Vignettes à froid** : JPEG synthétiques et index de moins de 500 entrées (§2.2).
- **Images présentées** : non mesurées ; les intervalles sont ceux du pilote (§2.0).
- **Défilement par programme**, pas au trackpad ; **écran 120 Hz** seulement.
- **Un seul état de la ligne d'état** (bandeau « faible part analysée »).

## 6. Référence prévue pour G4 (index représentatif)

L'index du banc est neuf (moins de 500 entrées). Pour mesurer G4 avant et après dans un cas représentatif, sans toucher au cache habituel :

- le banc pré-remplira **son propre** cache de vignettes temporaire jusqu'au voisinage du plafond réel : environ 18 500 entrées pour 1 Gio, taille moyenne de 57,5 Kio relevée en lecture seule sur le cache réel (docs/08, §5) ; les fichiers seront des JPEG synthétiques de taille comparable, et l'index sera écrit par l'API du cache, pas copié ;
- variantes : index à 50 % et à 95 % du plafond, pour voir l'effet de l'éviction ;
- mêmes phases froides `name-cold` et `content-cold`, mêmes indicateurs (réécritures et durée de l'index, attente dans la file, délai d'image), instrumentation au même réglage avant et après.

Ce pré-remplissage n'est pas réalisé dans la 099 ; il appartient à la mesure « avant » de G4.

