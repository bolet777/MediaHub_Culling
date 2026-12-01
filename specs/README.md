# Slices

L'étude d'architecture et ses justifications restent dans [docs/README.md](../docs/README.md).
Les règles durables sont dans [.specify/memory/constitution.md](../.specify/memory/constitution.md).
La référence visuelle validée est [Maquette/maquette2.png](../Maquette/maquette2.png).

Ce dossier décrit les slices. Il ne reprend pas l'étude. L'ordre ci-dessous est
indicatif : il peut changer selon les résultats et les risques.

| Ordre | Slice | Spécification |
|---|---|---|
| 1 | Choisir un dossier, parcourir ses photos, le retrouver au relancement | [001-browse-library](001-browse-library/spec.md) : clôturée le 2026-12-01, limites non vérifiées dans [verification.md](001-browse-library/verification.md) |
| 2 | Décisions conserver, rejeter ou à revoir, et leur persistance | à écrire |
| 3 | Lecture des mots-clés et recherche « Architecture » | à écrire |
| 4 | Collections manuelles et intelligentes | à écrire |
| 5 | Personnes issues des métadonnées disponibles | à écrire |
| 6 | Intégrations MediaHub utiles et premier parcours d'analyse Facet | à écrire |

La première étape de [docs/03-plan.md](../docs/03-plan.md) regroupait plusieurs
de ces usages. Les livrer en slices séparées ne retire pas les décisions
d'architecture. Les personnes et le moteur Facet restent conditionnés par les
hypothèses ouvertes de la constitution.
