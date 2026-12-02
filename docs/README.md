# Documentation de MediaHubCulling

État au 2026-12-01 : **étude d'architecture**, seconde passe. Cinq slices ont du code applicatif : [001-browse-library](../specs/001-browse-library/spec.md) (choisir un dossier, parcourir ses photos, les retrouver au relancement, clôturée) et [002-photo-decisions](../specs/002-photo-decisions/spec.md) (décisions conserver, à revoir, rejeter, pastilles, passage à la suivante : clôturée le 2026-12-01, limites ouvertes dans son `verification.md`). Une troisième, [003-photo-keywords](../specs/003-photo-keywords/spec.md), a son **jalon 1** (lecture des mots-clés des images et sidecars, affichage pour la photo sélectionnée : implémenté et validé à la main par l'utilisateur le 2026-12-01) sa **story 2** (liste des mots-clés avec recherche et compteurs, filtre de la grille par un mot-clé : implémentée et validée à la main par l'utilisateur le 2026-12-01, après correction d'un défaut de disposition de son premier essai) et sa **story 3** (actualisation des mots-clés, sans toucher aux décisions : implémentée et testée automatiquement ; livraison acceptée par l'utilisateur sur la base des tests automatisés ; procédure manuelle d'actualisation non exécutée.) ; slice close le 2026-12-01 avec cette réserve, commit local dédié. Une cinquième, [005-manual-collections](../specs/005-manual-collections/spec.md) (collections **manuelles** : ranger la photo sélectionnée dans une collection de sa bibliothèque, l'afficher, la retirer, renommer et supprimer ; membres disparus conservés, signalés, oubliables, sans rapprochement automatique) est **clôturée le 2026-12-01 : 486 tests automatisés et sept contrôles manuels réalisés et réussis par l'utilisateur le même jour, à distinguer des tests ; le scénario facultatif des fichiers disparus n'a pas été essayé à la main** ([verification.md](../specs/005-manual-collections/verification.md)), commit local dédié. Une quatrième, [004-smart-collections](../specs/004-smart-collections/spec.md) (enregistrer un filtre par mot-clé comme collection intelligente, la retrouver dans la barre latérale, la renommer, la supprimer : **clôturée le 2026-12-01 : tests automatisés et cinq contrôles manuels réussis par l'utilisateur, séparés ; actualisation 8 → 7 non essayée à la main**), commit local dédié. L'identité des photos reste un chemin ; l'identité durable n'est pas résolue. Les mesures à grande échelle de l'étude n'ont pas été faites.

Objectif produit : trier et retrouver ses images. Les mots-clés, les personnes, les collections et les décisions fonctionnent sans analyse IA ; celle-ci est une aide complémentaire.

| Document | Contenu |
|---|---|
| [01-etude-existant.md](01-etude-existant.md) | Ce qui existe réellement dans MediaHub, MediaHub_Timeline et Facet, et ce que digiKam peut écrire dans les fichiers : architecture, données, identifiants, mots-clés, personnes, licences, avec références au code |
| [02-architecture.md](02-architecture.md) | Architecture recommandée : place dans la suite, lecture de MediaHub sans écriture, barre latérale, catalogue, identité des photos, mots-clés, personnes, collections, moteur Facet, contrats, limites |
| [03-plan.md](03-plan.md) | Premier parcours utile, étapes, performance, tests temporaires, vérifications à faire plus tard, estimation, licences, décisions, synthèse |

Lecture rapide : la synthèse est à la fin de [03-plan.md](03-plan.md). La référence visuelle validée est `Maquette/maquette2.png` ; les ajustements proposés, établis d'abord d'après `Maquette/maquette1.png`, sont dans [02-architecture.md](02-architecture.md), section 5.

Les slices de réalisation sont dans [../specs/README.md](../specs/README.md). Les règles durables sont dans la constitution (`.specify/memory/constitution.md`). Cette étude n'y est pas recopiée.

## Règles de l'étude, à conserver pour la suite

- Les originaux, les sidecars, les fichiers `.mediahub/`, la base Facet personnelle et le catalogue digiKam ne sont jamais modifiés.
- Culling ne réorganise aucun dossier : ses collections sont virtuelles.
- Les tests et les essais utilisent des données synthétiques dans des dossiers temporaires.
- Une donnée lue dans un fichier, un tag du catalogue digiKam, une suggestion de l'IA et une décision de Culling ne sont jamais confondus.
- Toute modification d'un autre projet de la suite reste une proposition tant qu'elle n'a pas été décidée.
