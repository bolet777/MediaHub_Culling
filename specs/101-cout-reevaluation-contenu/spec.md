# Feature Specification: Coût d'une réévaluation de la fenêtre en « Contenu »

**Feature Branch**: `101-cout-reevaluation-contenu` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-20

**Status**: Close le 2026-12-21, validée par l'auteur sur les mesures du banc. Essai manuel sur la vraie bibliothèque préparé ([essai-manuel.md](essai-manuel.md)), non fait.

**Input**: slice G2 du [chantier fluidité](../../docs/08-chantier-fluidite-galerie.md) (§11.2), engagée seule par l'auteur le 2026-12-20, après la 100 :

- mesurer séparément l'effet de chaque changement, pour garder ceux qui apportent un gain réel ;
- couvrir le défilement et le repos sans défilement, analyse active ;
- garder les retards de reprise du fil principal comme métrique de non-régression, avec le temps occupé total ;
- pour le cache du bundle de `L10n` : préserver le changement de langue à chaud et les replis existants ;
- préserver les états de recherche, l'accessibilité, le focus et la disposition de la barre d'outils ;
- si des retards relèvent de G7b, documenter les preuves et la dépendance sans élargir G2 ;
- préparer un essai manuel court sur la vraie bibliothèque (progression, pause, reprise, annulation, fin, avec et sans défilement) ;
- ne pas commencer G7b.

## Problème

Mesuré par la 099 et la 100 : chaque publication d'`AppModel` réévalue toute la fenêtre. Après la 100, l'analyse ne publie plus que deux fois par seconde, mais chaque mise à jour coûte encore 14 à 55 ms au fil principal et retarde les tâches asynchrones de 17 à 21 ms (100, [measures.md](../100-cadence-avancement-analyse/measures.md), §3.4). Toute autre publication (décision, note, sélection) paie le même coût.

Profil de la base (100), « Contenu », sans défilement, publications non bornées pour grossir le coût par mise à jour, 10 000 entrées : environ 3,3 ms de fil principal par publication, dont

| Part | Échantillons (sur 2 777) | Périmètre |
|---|---|---|
| `L10n.localeBundle` : chemin du `.lproj` puis `Bundle(path:)` à chaque texte (H15) | 200 (7 %) | G2 |
| Relais de largeur de la barre (`RelayView.measure`, parcours de toutes les vues de la fenêtre) (H2) | 184 (7 %) | G2 |
| Ligne d'état « Contenu » recomposée à chaque lecture, cinq lectures par réévaluation (en-tête, son libellé accessible, ligne nominale, actions des pastilles) | 74 (3 %) | G2 |
| Grille réappliquée : `PhotoGridView.apply` → `refreshSelectionChrome` → `PhotoItem.announce` | 96 (3 %) | G7b |
| Mise à jour SwiftUI générique, pile de navigation, taille minimale de l'hôte | le reste | G7b (H12), hors G2 |

## Changements candidats

**Retenu : A seul.** B et C ont été essayés, mesurés seuls et retirés (FR-006).


- **A — Bundle de langue gardé** (H15) : le `.lproj` de la langue courante est cherché une fois par langue et par bundle de base. Un changement de langue (`AppLanguage.apply`) ou de `L10n.bundle` refait la recherche ; sans `.lproj`, repli sur le bundle de base, comme avant.
- **B — Relais de la barre remesuré seulement quand sa géométrie ou le titre change** (H2). Première forme essayée : ignorer les mises en page de l'élément sans changement du cadre du champ. Sans effet : la mesure ne venait pas de là (§ mesures). Cause trouvée : SwiftUI réaffecte le titre de la fenêtre à chaque réévaluation, même inchangé, et l'observation du titre relançait la mesure à chaque fois. Seconde forme : le titre et le sous-titre ne relancent la mesure que si leur valeur change (7 mesures par phase au lieu d'environ 420). **Mesurée, retirée** : elle n'améliore pas les intervalles du pilote et augmente les retards de reprise sans défilement, la métrique de non-régression de cette slice (§ mesures). La cause de cette hausse n'est pas établie. Preuves et piste gardées pour G7b.
- **C — Ligne d'état composée une fois par changement** : le modèle de ligne d'état (et donc le libellé accessible de l'en-tête) recomposé seulement si son entrée ou la langue change. **Essayé, mesuré, retiré** : aucun gain mesurable (FR-006).

Aucun texte visible ajouté ni modifié.

## Requirements

- **FR-001** : chaque changement est mesuré seul contre la base, dans la même session (versions alternées), puis l'ensemble retenu contre la base.
- **FR-002** : phases mesurées : défilement « Nom » et « Contenu » au repos et pendant l'analyse ; sans défilement, « Nom » et « Contenu », sans puis avec analyse. Indicateurs : intervalles du pilote, retards de reprise (> 17 ms, maximum), temps occupé, mise en page de l'hôte.
- **FR-003** : changement de langue suivi au texte suivant ; bundle sans `.lproj` : repli ; retour au bundle d'origine suivi. Tests sans durée.
- **FR-004** : ligne d'état gardée identique à celle composée directement, pour toute entrée et après un changement de langue. Tests.
- **FR-005** : suites existantes vertes : barre d'outils (096), ligne d'état et en-tête (047, 057), localisation, accessibilité.
- **FR-006** : un changement sans gain mesurable est retiré, ou gardé avec sa justification écrite.

## Success Criteria

- **SC-001** : coût d'une mise à jour réduit, mesuré par le temps occupé et les retards de reprise sans défilement, analyse active.
- **SC-002** : aucune régression des retards de reprise ni des intervalles du pilote, dans aucune phase.
- **SC-003** : aucun test de comportement modifié.

## Hors périmètre

G7b (`coupleIdentities`, grille isolée des publications sans rapport, publications globales H12), G4 et les autres slices. La taille minimale de la fenêtre et la mise en page de la pile de navigation (option (b) de G2 dans docs/08) ne sont pas touchées : changement de structure de la fenêtre, hors des quatre points retenus au §11.2 ; leur part mesurée est rapportée ([measures.md](measures.md)).
