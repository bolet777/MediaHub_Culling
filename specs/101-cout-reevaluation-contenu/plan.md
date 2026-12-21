# Plan : coût d'une réévaluation de la fenêtre en « Contenu » (101)

**Spécification** : [spec.md](spec.md). **Chantier** : [docs/08](../../docs/08-chantier-fluidite-galerie.md), §11.2, G2.

## Approche

Trois changements indépendants, chacun dans son fichier, chacun mesuré seul. **Retenu : A seul.** B retiré (régression des retards de reprise sans défilement, aucun gain du pilote) ; C retiré (aucun gain mesurable). Voir [measures.md](measures.md).

| Changement | Pièces | Garde-fous |
|---|---|---|
| A — bundle de langue gardé (H15) | `L10n.swift` : `localeBundle` garde `(bundle de base, langue, bundle résolu)` sous verrou ; la langue vient de `AppLanguage.current`, comme avant par `locale`. | Comparaison d'identité du bundle de base (`===`) et de la langue à chaque lecture : `AppLanguage.apply` et `L10n.bundle = …` sont suivis au texte suivant. Repli sur le bundle de base inchangé. Verrou : `L10n` est lu hors du fil principal. |
| B — relais de la barre remesuré au changement réel du titre (H2, retiré) | Observation de `title` et `subtitle` avec `.old`/`.new`, mesure seulement si la valeur change. Première forme (garde de géométrie dans `layout()`) sans effet : `layout()` n'est jamais appelé par une publication, la mesure vient de l'affectation du titre. | Mesuré seul : retards de reprise sans défilement en hausse, pilote non amélioré. Retiré. |
| C — ligne d'état composée une fois par changement (retiré) | Mémoire d'une entrée (entrée `Equatable` + langue) devant `ContentSearchStatusLineComposer.make`. | Mesuré seul : aucun gain. Retiré : pas de code sans gain mesuré. |

## Mesure

Banc 099, étendu :

- phases `content-idle` et `content-idle-analysis` : fenêtre en « Contenu », sans défilement, sans puis avec analyse ; le relevé sans défilement garde aussi le temps de mise en page de l'hôte ;
- étiquette de variante (`MEDIAHUB_BENCH_VARIANT`) ; `Scripts/gallery-bench.sh save-build NOM` garde une version Release des tests (le code de l'application y est lié), `run --builds a,b,…` les alterne à chaque exécution et chaque taille, puis remet la version courante ; `run --only` restreint les phases ;
- rapport : regroupement par variante, table « sans défilement » (retards > 17 ms, maximum, temps occupé, hôte).

Séries : (1) attribution, chaque changement seul contre la base, publications non bornées (intervalle 0) pour grossir le coût par mise à jour ; (2) ensemble retenu contre la base, cadence de production (0,5 s), 10 000, 100 000, 500 000.

## Contrôle de constitution

| Principe | Respect |
|---|---|
| II (SwiftUI / AppKit) | Aucun déplacement de responsabilité. |
| V (fil principal) | Moins de travail sur le fil principal ; aucune attente ajoutée. Le verrou de `L10n` ne couvre qu'une comparaison et, au premier texte d'une langue, une recherche de chemin. |
| VI (tests) | Données synthétiques ; aucune durée assertée. |
| VII (localisation) | Aucun texte visible ajouté. Le changement de langue reste suivi (tests). |
| VIII (caches, état) | Une seule garde nouvelle, d'une entrée, bornée par construction : celle de `L10n` (propriétaire : `L10n`, protégée par verrou). Aucun `@unchecked Sendable`. Fichiers sous 500 lignes. Mesure avant/après sur le banc. |
