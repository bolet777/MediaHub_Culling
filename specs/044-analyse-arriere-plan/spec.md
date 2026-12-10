# Feature Specification : Analyse en arrière-plan maîtrisée

**Feature Branch** : `044-analyse-arriere-plan` (répertoire de la spécification ; cette passe ne crée pas de branche git)

**Created** : 2026-12-10

**Status** : **Spécifiée, planifiée, tâches écrites (2026-12-10)** — mesures **vierges** ([measures.md](measures.md)) ; **aucune** implémentation dans cette passe.

**Input** : Sur une bibliothèque d’environ **81 000** photos (~**65 min** d’analyse à ~**19,5** photos/s en Release, slice 043 M6), l’analyse de contenu doit avancer **sans geste répété**, **sans dégrader** le défilement ni la recherche, et **céder** quand le Mac chauffe ou est sur batterie. Pause explicite conservée entre sessions ; reprise exacte après arrêt brutal, fermeture ou changement de bibliothèque. Un **seul** message de couverture remplace les lignes redondantes actuelles.

**Références** : [041](../041-indexation-semantique-locale-persistante/spec.md) (index, reprise, états), [042](../042-recherche-par-contenu/spec.md) (UI Contenu, FR-013 analyse explicite — **évolue** ici), [043](../043-recette-image-v2/spec.md) (recette v2, débit M3/M6, workers ×4), [045](../045-modele-embarque/spec.md) (modèle prêt au lancement), [docs/05-recherche-semantique/07-slices-possibles.md](../../docs/05-recherche-semantique/07-slices-possibles.md) (slice 2 « Une analyse qui dure »).

**Fait mesuré (043, à répliquer / affiner en 044)** :

- Micro-encodage seul (M3, 4 workers) : ~**57** photos/s.
- Pipeline indexeur production (M6, 4 workers, 100 photos) : ~**19,5** photos/s — goulet probable : persistance index, coordination workers, `FileActivitySerializer`, attente limiteur.
- 1 worker (M6) : ~**9,2** photos/s → ~**2,4 h** pour 81 000 photos.

## Clarifications

### Décisions proposées (recommandées — à valider par Cyril)

| ID | Sujet | Proposition | Alternative |
|----|--------|-------------|-------------|
| D-01 | **Délai avant démarrage auto** | **45 s** après que la bibliothèque est `online`, le modèle image est **prêt** (embarqué 045 ou import), et **aucune** découverte ni lecture mots-clés active (`BackgroundWorkAdmission` au repos). Nouvelle file d’attente si la bibliothèque redevient occupée avant le départ. | 30 s (plus agressif) / 120 s (plus discret) |
| D-02 | **« Analyser automatiquement »** | Activé **par défaut** ; libellé et aide dans Réglages › Avancé : explique lecture seule, temps sur grande bibliothèque, lien pause/chaleur/batterie. Désactivé = **jamais** de départ auto tant que réactivé. | Désactivé par défaut (cohérent 041 d’origine, mais contredit l’objectif produit) |
| D-03 | **Pause utilisateur vs auto** | Pause utilisateur **persistée** (préférence par catalogue ou globale — voir [data-model.md](data-model.md)) : bloque tout départ auto jusqu’à « Reprendre ». Pause système (chaleur/batterie) : **non** persistée comme pause utilisateur ; reprise auto si conditions redeviennent favorables, sauf si l’utilisateur avait mis en pause. | — |
| D-04 | **Workers par état thermique** (`ProcessInfo.thermalState`) | `nominal` → plafond **4** ; `fair` → **2** ; `serious` → **1** ; `critical` → **pause auto** (fin image en cours). | `fair` → 1 ; `serious` → pause |
| D-05 | **Batterie** | **Tranché (BQ-044-2)** : secteur = thermique seule ; batterie = 1 worker si > 20 % ; pause si ≤ 20 %, mode économie, ou réglage « Ne pas analyser sur batterie » (défaut **off**). | — |
| D-06 | **Temps restant** | **Tranché (BQ-044-3)** : ETA moyenne 60 s ; masquée en pause / débit instable. | — |
| D-07 | **Portée du démarrage auto** | **Tranché (BQ-044-1)** : bibliothèque affichée en ligne, hors mode Contenu inclus. | — |

### Questions bloquantes — tranchées (Cyril, 2026-12-10)

| ID | Décision |
|----|----------|
| **BQ-044-1** | **Bibliothèque en ligne** : auto-start dès conditions OK, y compris hors mode Contenu ; indicateur principal en Contenu. |
| **BQ-044-2** | « Ne pas analyser sur batterie » **désactivé par défaut** ; sur batterie : **1 worker** ; pause si batterie ≤ 20 % ou mode économie. |
| **BQ-044-3** | **ETA affichée** : moyenne mobile 60 s, libellé « Environ … restantes ». |

## User Scenarios & Testing *(mandatory)*

### User Story 1 — L’analyse démarre toute seule (Priority: P1)

L’utilisateur ouvre une grande bibliothèque déjà connue. Le modèle est prêt (embarqué). Sans cliquer « Analyser », l’application commence, après un court délai et hors pic de découverte, à encoder les photos encore sans vecteur valide pour l’espace v2.

**Why this priority** : C’est le cœur de la slice : rendre 81 000 photos analysables sans ritualiser un clic.

**Independent Test** : Catalogue temporaire, modèle mock, « Analyser automatiquement » activé, bibliothèque `online`, découverte terminée ; attendre le délai → indexation démarre ; désactiver le réglage → aucun départ ; pause utilisateur → aucun départ auto jusqu’à reprise.

**Acceptance Scenarios** :

1. **Given** bibliothèque en ligne, modèle prêt, réglage auto **activé**, pas de pause utilisateur, **When** le délai et les conditions sont réunis, **Then** l’indexation démarre sans geste explicite.
2. **Given** découverte ou lecture mots-clés en cours, **When** le délai expire, **Then** le départ auto **attend** la fin de ce travail prioritaire.
3. **Given** pause utilisateur active, **When** les conditions auto sont réunies, **Then** **aucun** démarrage jusqu’à « Reprendre ».
4. **Given** modèle absent ou non prêt, **When** la bibliothèque s’ouvre, **Then** pas de départ auto ; état « non lancée » avec raison lisible.

---

### User Story 2 — Pause et reprise sous contrôle (Priority: P1)

L’utilisateur met l’analyse en pause depuis la ligne d’état ou Détails. L’image en cours se termine proprement (pas de vecteur partiel servi). Il reprend plus tard ; la progression reprend au bon compteur.

**Why this priority** : Sans pause fiable, l’auto-start serait perçu comme une perte de contrôle.

**Independent Test** : Lancer analyse ; pause à mi-parcours ; vérifier état `paused` UI, aucun vecteur `inProgress` servi ; reprise ; quitter l’app ; rouvrir → pause toujours respectée si préférence persistée.

**Acceptance Scenarios** :

1. **Given** analyse en cours, **When** « Mettre en pause », **Then** état **En pause** distinct de « Non lancée » et « Terminée » ; recherche et défilement restent utilisables.
2. **Given** photo en `inProgress`, **When** pause demandée, **Then** commit soit **valid** soit retour **pending** selon [contracts/etat-analyse.md](contracts/etat-analyse.md) — jamais vecteur partiel.
3. **Given** pause utilisateur, **When** relance de l’app, **Then** pause conservée ; pas de départ auto.
4. **Given** « Reprendre », **When** conditions système OK, **Then** reprise au file d’attente sans ré-encoder les photos déjà **valides**.

---

### User Story 3 — Le Mac ne souffre pas (Priority: P1)

Pendant l’analyse en arrière-plan, si le Mac chauffe ou passe sur batterie faible, l’application ralentit ou se met en pause et **explique pourquoi**, avec un bouton pour forcer la reprise (sauf pause utilisateur qui prime).

**Why this priority** : Objectif explicite « ne pas user le Mac » sur une session de plus d’une heure.

**Independent Test** : Doubles injectables pour `thermalState` et alimentation ; simuler `fair` → 2 workers ; `critical` → pause auto + message ; simuler batterie 15 % → pause ; bouton « Reprendre quand même » relance avec avertissement bref.

**Acceptance Scenarios** :

1. **Given** état thermique `fair`, **When** l’analyse tourne, **Then** plafond workers selon [contracts/politique-thermique.md](contracts/politique-thermique.md).
2. **Given** `critical`, **When** détecté, **Then** pause auto après l’image en cours ; message **ralenti par la chaleur**.
3. **Given** batterie faible ou mode économie, **When** analyse en cours, **Then** pause ou 1 worker selon D-05 ; message adapté.
4. **Given** pause auto système, **When** l’utilisateur appuie « Reprendre l’analyse », **Then** reprise si pause utilisateur inactive ; sinon bouton inactif avec explication.

---

### User Story 4 — L’interface ne répète pas (Priority: P1)

En mode Contenu, un **seul bloc** de couverture décrit l’état : non lancée, en cours (avec ETA si D-06 validé), en pause, terminée, ralentie (chaleur/batterie). Les anciennes lignes dupliquées (« Seulement X % », « · N non analysées », etc.) disparaissent.

**Why this priority** : L’état actuel prête à confusion entre « non lancée », couverture basse et analyse en cours.

**Independent Test** : Tests de texte sur chaque combinaison d’état ; une seule chaîne principale + boutons pause/reprendre/analyser selon l’état.

**Acceptance Scenarios** :

1. **Given** aucune analyse et photos restantes, **When** panneau Contenu ouvert, **Then** un libellé **Non lancée — N photos restantes** (pas de second compteur redondant).
2. **Given** analyse en cours, **When** affichage, **Then** progression **X sur N** et ETA si disponible.
3. **Given** pause utilisateur, **When** affichage, **Then** **En pause** + action Reprendre.
4. **Given** couverture complète v2, **When** affichage, **Then** **Terminée** sans pourcentage parallèle contradictoire.

---

### User Story 5 — Reprise robuste (Priority: P1)

Arrêt brutal, déconnexion bibliothèque, changement de bibliothèque : pas de corruption ; `inProgress` repasse en attente ; vecteurs **valides** inchangés.

**Why this priority** : Hérite 041 ; indispensable pour auto-start de confiance.

**Independent Test** : `SemanticIndexingRecovery` + tests existants étendus ; kill simulé mid-encoding ; changer de bibliothèque annule le run précédent sans toucher l’autre index.

**Acceptance Scenarios** :

1. **Given** encodage interrompu, **When** réouverture, **Then** recovery 041 ; pas de double `valid`.
2. **Given** changement de bibliothèque affichée, **When** switch, **Then** run précédent annulé ; statut de la nouvelle bibliothèque affiché.
3. **Given** bibliothèque hors ligne, **When** détection, **Then** analyse stoppée proprement ; état cohérent au retour en ligne (reprise auto si réglages OK).

---

### User Story 6 — Mesurer avant d’optimiser (Priority: P2)

Avant tout changement de code perf, l’équipe remplit [measures.md](measures.md) : débit par étape en Release sur échantillon représentatif (décodage, prétraitement, Core ML, écriture index, attente verrou), comparaison 1 vs 4 workers dans l’**application** (pas seulement micro-benchmark), défilement et recherche pendant analyse.

**Why this priority** : Écart M3 vs M6 connu ; optimiser sans mesure risque de casser l’équité interactive.

**Independent Test** : Tests opt-in documentés ; mesures M7–M10 dans measures.md après exécution.

**Acceptance Scenarios** :

1. **Given** plan 044, **When** clôture implémentation, **Then** measures.md contient au minimum décomposition pipeline app et test réactivité fil principal / défilement.
2. **Given** mesure montrant goulet unique > 40 % du temps, **When** proposition d’optimisation, **Then** référence une ligne measures.md ; sinon pas d’optimisation hors bornes workers.

---

### Edge Cases

- Utilisateur lance analyse **manuelle** pendant auto déjà en cours → un seul run (idempotent).
- Utilisateur désactive auto **pendant** une analyse → ne stoppe pas le run en cours ; empêche seulement les futurs auto.
- Mode Contenu inactif pendant analyse bibliothèque → analyse continue ; à l’ouverture Contenu, état à jour.
- Photos legacy v1 seulement → compteurs « à réanalyser » 043 préservés ; message couverture les intègre sans doublon.
- Bibliothèque vide ou tout analysé → « Terminée » ou masquage du bloc selon contrat.
- VoiceOver : un résumé d’état + actions pause/reprendre annoncés clairement.

## Requirements *(mandatory)*

### Functional Requirements

| ID | Exigence |
|----|----------|
| FR-001 | Réglage **Analyser automatiquement** (Réglages › Avancé), **activé par défaut** (sauf validation contraire BQ-044-2), avec texte d’aide en français simple. |
| FR-002 | Démarrage auto selon [contracts/demarrage-auto.md](contracts/demarrage-auto.md) : délai, modèle prêt, bibliothèque `online`, pas de pause utilisateur, pas de travail prioritaire découverte/mots-clés. |
| FR-003 | **Aucun** démarrage auto si pause utilisateur ou réglage auto désactivé. |
| FR-004 | Boutons **Mettre en pause** / **Reprendre** visibles ligne d'état et panneau Détails (mode Contenu) ; états distincts selon [contracts/pause-reprise.md](contracts/pause-reprise.md). |
| FR-005 | Politique thermique et batterie selon [contracts/politique-thermique.md](contracts/politique-thermique.md) ; messages et action « Reprendre » quand pause système. |
| FR-006 | QoS indexation **utility/background** ; `BackgroundWorkAdmission` inchangé en principe (cède à découverte/mots-clés). |
| FR-007 | Un **seul** bloc de message de couverture en Contenu ([contracts/etat-analyse.md](contracts/etat-analyse.md)) ; suppression des redondances listées en US4. |
| FR-008 | Reprise après crash / quit / changement bibliothèque : alignement 041 + extensions pause ; photos `inProgress` → `pending`. |
| FR-009 | Recherche par contenu et défilement **non bloqués** ; budget réactivité mesuré (US6). |
| FR-010 | Tests par défaut : doubles (horloge, thermique, alimentation, admission) ; pas de modèle réel ; opt-in Release pour `/Users/cyril/Pictures/TestMediaHubCulling`. |
| FR-011 | Aucune écriture dans les photos utilisateur ; aucune nouvelle dépendance. |
| FR-012 | L’analyse explicite 042 **reste** disponible ; auto-start ne remplace pas annulation manuelle. |
| FR-013 | Évolution documentée de FR-013 / V-24 (042) : **démarrage automatique conditionnel** autorisé quand FR-001–003 satisfaits. |

### Key Entities

- **Politique d’analyse** : préférences auto, pause utilisateur, dernière raison pause système — voir [data-model.md](data-model.md).
- **État présentation analyse** : agrégat UI dérivé de `SemanticIndexingStatus`, compteurs index, politique — voir contrats.
- **Observateur conditions système** : thermique + alimentation (injectable).

## Success Criteria *(mandatory)*

### Measurable Outcomes

| ID | Critère |
|----|---------|
| SC-001 | Sur bibliothèque de test ~81 000 photos (opt-in), débit mesuré en app Release **≥ 18 photos/s** à 4 workers et état thermique nominal (ou expliquer écart dans measures.md). |
| SC-002 | Pendant analyse à 4 workers, écart maximal fil principal **≤ 16 ms** sur essai défilement hors écran (même budget que 012/043) **ou** essai manuel documenté si sonde insuffisante. |
| SC-003 | Pause utilisateur : **0** vecteur `valid` émis pour une photo encore `inProgress` au moment de la pause (tests automatisés). |
| SC-004 | Après kill simulé, **100 %** des `inProgress` récupérés en `pending` sans corruption compteur `valid`. |
| SC-005 | **100 %** des combinaisons d’état UI définies dans le contrat ont un libellé unique (tests texte) ; VoiceOver checklist essai manuel. |
| SC-006 | Démarrage auto : **0** départ quand pause utilisateur ou découverte active (tests avec doubles). |

## Assumptions

- Espace vectoriel actif : **v2** (043) ; modèle embarqué **045** rend le modèle « prêt » sans import pour la plupart des utilisateurs.
- Plafond workers production de base : **4** (`SemanticEncodingConcurrency`) jusqu’à application politique thermique.
- File multi-bibliothèques (slice 7) **hors périmètre** : seule la bibliothèque **affichée** est analysée.
- Les compteurs « analyse ancienne » v1 restent gérés par 043, intégrés au message unique sans ligne séparée superflue.

## Hors périmètre

- Index approché, matrice 8 bits, analyse hors bibliothèque affichée.
- DNG seul, changement de modèle actif, plancher de score (046).
- Réécriture complète du parallélisme sans preuve measures.md.