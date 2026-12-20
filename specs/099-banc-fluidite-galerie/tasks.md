# Tâches : banc de fluidité de la galerie (099)

- [x] T001 Préciser le plan d'après la relecture de l'auteur : moteur de grille présenté comme résultat synthétique encourageant, débit théorique distinct du débit observé, deux populations du banc, objectif de G5 reformulé, cibles provisoires ([docs/08](../../docs/08-chantier-fluidite-galerie.md)).
- [x] T002 Écrire la spécification ([spec.md](spec.md)) et le plan ([plan.md](plan.md)).
- [x] T003 Instrumentation éteinte par défaut : `GalleryTrace` (CullingMedia) et ses points de mesure (chaîne des vignettes, index du cache, grille, cellules, recalcul de la liste, relais de la barre d'outils).
- [x] T004 Banc `GalleryFluidityMeasureTests` et son support : vraie fenêtre, bibliothèque synthétique à deux populations, recherche « Contenu » réelle, pilote de défilement, suivi des vignettes, mémoire, conditions.
- [x] T005 Cache du système de fichiers froid sans `sudo` : `F_NOCACHE` inefficace sur APFS (mesuré), éviction par `msync(MS_INVALIDATE)` des seuls fichiers du banc, résidence vérifiée avant chaque phase froide.
- [x] T006 Scripts `gallery-bench.sh` (exécutions répétées, Instruments) et `gallery-bench-report.py` (agrégation).
- [x] T007 Passage de contrôle à 2 000 entrées ; lecture des compteurs.
- [x] T008 Profil Time Profiler « Nom » et « Contenu » avec analyse ; essai discriminant à avancement figé.
- [x] T009 Mesures M0 : 10 000, 100 000, 500 000 entrées, 3 exécutions, instrumentation allumée.
- [x] T010 Coût de l'instrumentation : 100 000 entrées, allumée contre éteinte.
- [x] T011 Consigner M0, causes établies et incertitudes ([measures.md](measures.md)) ; actualiser l'ordre des slices dans docs/08.
- [x] T012 Suites existantes et `swift build` ; cliquet des littéraux ; plafond d'`AppModel`.
- [ ] T013 Relevé sur la vraie bibliothèque par l'auteur ([quickstart.md](quickstart.md)), si l'auteur le souhaite.
- [x] T014 Validation de l'auteur (2026-12-20, comme banc de référence synthétique), puis commit local unique.
