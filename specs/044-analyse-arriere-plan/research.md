# Recherche slice 044 — analyse arrière-plan

**Date** : 2026-12-10

## 0. Contexte produit

- Slice **042** a figé « analyse explicite seulement » (FR-013, V-24) pour la première mise en main.
- Slice **045** rend le modèle **prêt au lancement** pour la plupart des utilisateurs → le frein principal n’est plus l’import, mais la **durée** (~65 min @ 19,5 photos/s) et l’**empreinte thermique**.
- Correctif UX récent : `contentSearchAnalysisStatusText` distingue **en cours** / **non lancée** / **terminée** (`FilterBar.swift`, `ContentSearchText`) ; reste redondance avec `contentSearchLowShareNotice` et compteurs Détails.

## 1. Goulet de débit (043 → 044)

| Mesure | Débit | Périmètre |
|--------|-------|-----------|
| M3 (043) | ~57 photos/s | Encodage image seul, 4 workers, 20 photos |
| M6 (043) | ~19,5 photos/s | `SemanticIndexer` production, index SQLite, 100 photos |

**Facteurs plausibles de l’écart ×2,9** (hypothèses à quantifier M7–M9) :

1. **Persistance index** : transactions SQLite sérialisées par asset (`indexWrite` faible en M1 mais contention multi-workers).
2. **`SemanticHeavyEncodingLimiter`** : 4 slots mais modèle / I/O partagés.
3. **`FileActivitySerializer`** : file globale pour certaines lectures disque (vignettes, métadonnées) — risque d’attente si indexeur et UI touchent les mêmes chemins.
4. **Coordination workers** : `BackgroundWorkAdmission.waitForHigherPriorityWork` entre lots.
5. **Recréation d’index / overhead coordinateur** entre passes de test M6 (ne s’applique pas à une session continue de 65 min).

**Décision** : aucune optimisation de sérialisation ou parallélisme index **avant** mesures M7–M9 en Release sur le même corpus que M6.

**Workers par défaut (thermique nominal)** : conserver **4** (043 M3 : rendement utile jusqu’à 4 ; 8 ≈ +13 % seulement).

## 2. Démarrage automatique

**Déclencheurs retenus (proposés)** :

- Bibliothèque affichée `online`.
- Modèle image **ready** (embarqué validé ou import).
- Réglage auto ON.
- Pas de **pause utilisateur** persistée.
- `BackgroundWorkAdmission` : `discoveryDepth == 0` et `keywordDepth == 0`.
- Délai **45 s** après stabilisation (timer annulable si bibliothèque change, modèle devient non prêt, ou pause).

**Non déclencheurs** :

- Simple ouverture de l’app sans bibliothèque.
- Bibliothèque `missing` / `inaccessible`.
- Mode hors Contenu : **analyse autorisée** si D-07 validée (recommandation : oui).

**Relation 042** : V-24 sera **amendé** par contrat [validation.md](contracts/validation.md) pour autoriser auto-start conditionnel ; tests `ContentSearchAnalysisTests` à adapter.

## 3. Pause utilisateur vs pause système

| Type | Persistance | Bloque auto ? | UI |
|------|-------------|---------------|-----|
| Utilisateur | Oui (UserDefaults ou clé catalogue) | Oui | « En pause » |
| Thermique / batterie | Non | Non (reprise auto si conditions OK) | « Ralenti… » / « En pause (chaleur) » |

Fin d’image en cours : aligner 041 `inProgress` → pas de `valid` partiel ; annulation coopérative workers.

## 4. Thermique et batterie (macOS)

**Source thermique** : `ProcessInfo.processInfo.thermalState` (observation périodique, ex. 5 s, injectable).

**Source alimentation** :

- `IOPowerSources` via IOKit **ou** wrapper existant si ajouté — **interdit nouvelle dépendance SPM** ; utiliser API Apple déjà liées (IOKit fait partie du SDK).

**Matrice workers (proposition D-04)** :

| `thermalState` | Workers max |
|----------------|-------------|
| `nominal` | 4 |
| `fair` | 2 |
| `serious` | 1 |
| `critical` | 0 (pause après image courante) |

**Batterie (proposition D-05)** :

- Secteur : thermique seulement.
- Batterie > 20 %, pas Low Power Mode : min(workers thermiques, 1) si option « économiser sur batterie » sinon min(workers, 2) — **recommandation simplifiée** : toujours **1 worker** sur batterie sauf secteur.
- ≤ 20 % ou Low Power Mode : pause auto (comme `critical`).
- Réglage « Ne pas analyser sur batterie » : si ON → pause dès qu’on n’est pas sur secteur.

## 5. Estimation temps restant (D-06)

- Compteur : `remaining = totalPending` (inclut pending + failed retryables, exclut valid).
- Débit : `completedLast60s / 60` (fenêtre glissante, resets on pause).
- ETA : `remaining / rate` si `rate ≥ 0,1` photos/s ; sinon texte « Estimation indisponible ».
- Affichage français : « Environ 1 h 05 restantes » (arrondi humain à la minute supérieure si > 10 min).

## 6. Message de couverture unique

**États agrégés** (`ContentSearchAnalysisPresentation`) :

1. `notStarted(remaining:)` — non lancée, N restantes (pas de % séparé).
2. `running(done:total:eta:)` — en cours.
3. `pausedByUser(done:total:)` — en pause.
4. `throttled(reason:done:total:)` — ralenti / pause système + raison.
5. `complete` — terminée (toutes éligibles v2 valides dans la vue).

**Supprimer / fusionner** :

- `contentSearchLowShareNotice` en parallèle du statut principal → intégrer l’info dans `notStarted` ou `running` si pertinent.
- Ligne « · N non analysées » redondante avec le bloc principal.

## 7. Tests

- `ThermalStateProviding`, `PowerStateProviding`, `AutoStartClock` protocols + fakes dans `Tests/Support/`.
- Tests AppModel : auto-start timer, pause persistence, pas de départ sous découverte.
- Tests indexer : workers cap selon politique injectée.
- Opt-in : `BackgroundAnalysisMeasuresOptInTests` sur TestMediaHubCulling (empreinte).

## 8. Constitution

| Principe | Impact |
|----------|--------|
| III — Originaux intacts | Lecture seule photos |
| V — Essais | Doubles par défaut |
| VI — Accord bibliothèque réelle | Opt-in mesures seulement |

Pas d’amendement constitutionnel prévu.

## 9. Risques

| Risque | Mitigation |
|--------|------------|
| Auto-start sur 81k photos sur portable → drain | Politique batterie + pause |
| Fausse ETA au démarrage (débit instable) | Moyenne 60 s ; masquer si instable |
| Conflit sémantique avec 042 V-24 | Contrat validation + note spec |
| `FileActivitySerializer` bottleneck | Mesurer avant optimiser |
| Utilisateur ne voit pas pause hors Contenu | Future slice barre statut globale — 044 au minimum dans Contenu + option menu |