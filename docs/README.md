# Documentation de MediaHubCulling

État au 2026-12-01 : **étude d'architecture**, seconde passe. Deux slices ont du code applicatif : [001-browse-library](../specs/001-browse-library/spec.md) (choisir un dossier, parcourir ses photos, les retrouver au relancement, clôturée) et [002-photo-decisions](../specs/002-photo-decisions/spec.md) (décisions conserver, à revoir, rejeter, pastilles, passage à la suivante : clôturée le 2026-12-01, limites ouvertes dans son `verification.md`). L'identité des photos reste un chemin ; l'identité durable n'est pas résolue. Les mesures à grande échelle de l'étude n'ont pas été faites.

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
