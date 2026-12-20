# Feature Specification: Banc de fluidité de la galerie et diagnostic « Contenu »

**Feature Branch**: `099-banc-fluidite-galerie` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-20

**Status**: Close le 2026-12-20. Validée par l'auteur comme banc de référence synthétique, avec ses limites documentées ([measures.md](measures.md), §5). Le relevé sur la bibliothèque réelle reste à faire.

**Input**: slice G1 du plan [`docs/08-chantier-fluidite-galerie.md`](../../docs/08-chantier-fluidite-galerie.md), engagée seule par l'auteur le 2026-12-20, avec ces consignes :

- conserver le banc et ses instructions dans le dépôt ;
- relever la mémoire de référence et son évolution ;
- distinguer cache mémoire de l'application, cache de vignettes sur disque et cache du système de fichiers ;
- essais à froid en environnement isolé ; ni `sudo purge`, ni vidage du cache habituel ;
- comparer les mesures avec et sans instrumentation ;
- plusieurs passages, variabilité rapportée, conditions d'écran et de machine notées ;
- procédure courte pour les relevés qui demandent les gestes de l'auteur ;
- si le défaut « Contenu » ne se reproduit pas : documenter conditions et limites, ne forcer ni conclusion ni correction ;
- ne commencer ni G2 ni aucune autre slice.

## Usage attendu

L'auteur, ou un agent, lance une commande et obtient, pour une bibliothèque synthétique de 10 000, 100 000 ou 500 000 entrées, fenêtre de l'application affichée, la fluidité du défilement en mode « Nom » et en mode « Contenu », le délai d'apparition des vignettes selon l'état des caches, l'activité du fil principal et l'empreinte mémoire. Chaque slice suivante du chantier réutilise ce banc pour sa mesure avant/après.

Le comportement de l'application ne change pas. L'instrumentation ajoutée est éteinte par défaut.

## User Scenarios & Testing

### User Story 1 — Mesurer la fluidité « Nom » contre « Contenu » (P1)

Le banc héberge `AppWindowRoot` dans une vraie fenêtre, construit une bibliothèque synthétique, et fait défiler la grille à vitesse constante, en mode « Nom » puis sur un résultat « Contenu » stabilisé de taille comparable, sur la même distance.

**Acceptance** :
1. **Given** une bibliothèque synthétique et une fenêtre affichée, **When** le banc fait plusieurs allers-retours dans chaque mode, **Then** il rapporte pour chaque passage les intervalles entre images (nombre au-delà de 2 périodes et de 32 ms, p95, max), le plus long blocage et le temps occupé du fil principal, et le temps passé dans la mise en page de la fenêtre SwiftUI.
2. **Given** l'analyse sémantique simulée en cours (publications de progression à la cadence mesurée par la 044), **When** le même geste est fait, **Then** les mêmes mesures sont rapportées séparément.

### User Story 2 — Délai d'apparition des vignettes par état de cache (P1)

**Acceptance** :
1. **Given** des photos réelles jamais décodées et absentes du cache du système de fichiers, **When** le banc les fait défiler, **Then** il rapporte la part des cellules qui ont leur image à leur apparition, le délai d'image des autres, et la provenance de chaque image : mémoire de l'application, cache de vignettes sur disque, original.
2. **Given** l'état « vignettes sur disque, mémoire vidée », puis « mémoire chaude », **When** le même geste est fait, **Then** les mêmes mesures sont rapportées par état.
3. **Given** des entrées volontairement sans fichier, **When** le banc défile, **Then** il vérifie et rapporte qu'aucune demande de miniature ne les vise.

### User Story 3 — Mémoire et coût de l'instrumentation (P2)

**Acceptance** :
1. **Given** le banc, **When** il démarre, charge la bibliothèque, affiche la fenêtre, puis enchaîne les allers-retours, **Then** il rapporte l'empreinte physique du processus à chaque étape et son évolution sur une série prolongée.
2. **Given** deux exécutions identiques, instrumentation allumée puis éteinte, **When** on compare la fluidité, **Then** l'écart est rapporté.

### User Story 4 — Relevés sur la bibliothèque réelle (P2)

Une procédure courte (`quickstart.md`) permet à l'auteur de faire les gestes sur « Librairie » dans l'application, pendant qu'Instruments enregistre, sans `sudo` et sans toucher au cache habituel.

### Edge Cases

- Écran éteint ou session verrouillée : les mesures fenêtre affichée sont faussées. Le banc relève l'état de l'écran au début et à la fin, et le rapporte.
- Machine chaude (état thermique) ou sur batterie : relevé et rapporté.
- Défaut « Contenu » non reproduit : conditions testées et limites documentées, aucune conclusion forcée.
- Le défilement piloté par programme n'est pas le défilement au trackpad (pas de défilement réactif d'AppKit) : limite rapportée.

## Requirements

- **FR-001** : Banc opt-in dans le dépôt (`CULLING_MEASURE_TESTS=1`), jamais exécuté par les profils de test ordinaires, avec un script de lancement et d'agrégation, et ses instructions.
- **FR-002** : Fenêtre de l'application réelle (`AppWindowRoot`), taille fixe 1 445 × 752 pt, comme la 057.
- **FR-003** : Deux populations rapportées séparément : entrées sans fichier (taille du catalogue, hors zone parcourue) et photos réelles (seules demandes de miniatures mesurées).
- **FR-004** : Trois caches nommés séparément : mémoire de l'application, vignettes sur disque, système de fichiers. L'état « froid » du système de fichiers est vérifié (pages résidentes des originaux), pas supposé.
- **FR-005** : Données, catalogue et cache de vignettes dans des dossiers temporaires propres au banc (principe VI). Aucun accès au cache, au catalogue ni aux bibliothèques de l'auteur ; aucun `sudo`.
- **FR-006** : Instrumentation (intervalles `OSSignposter`, compteurs) éteinte par défaut, allumée par `MEDIAHUB_GALLERY_TRACE=1`. Éteinte, elle ne change ni le comportement ni les publications. Aucun texte visible ajouté.
- **FR-007** : Plusieurs exécutions et plusieurs passages ; médiane, min et max rapportés ; conditions de machine et d'écran rapportées.
- **FR-008** : Aucune durée n'est une assertion de test. Les assertions ne portent que sur la validité du banc (par exemple : aucune demande vers une entrée sans fichier, résultat « Contenu » obtenu).

## Success Criteria

- **SC-001** : Mesures M0 publiées dans `measures.md` pour 10 000, 100 000 et 500 000 entrées, « Nom » et « Contenu », analyse au repos et en cours, par état de cache, avec variabilité.
- **SC-002** : Coût de l'instrumentation chiffré.
- **SC-003** : Pour le symptôme « Contenu » : soit une cause démontrée par mesure ou trace, soit les conditions testées et les limites, sans conclusion forcée.
- **SC-004** : Ordre des slices du plan actualisé d'après les mesures.
- **SC-005** : Suites existantes vertes ; `swift build` réussi.

## Hors périmètre

Toute correction (G2 et suivantes), tout changement de comportement, de publication ou de texte visible.
