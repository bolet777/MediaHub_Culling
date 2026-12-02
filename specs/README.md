# Slices

L'étude d'architecture et ses justifications restent dans [docs/README.md](../docs/README.md).
Les règles durables sont dans [.specify/memory/constitution.md](../.specify/memory/constitution.md).
La référence visuelle validée est [Maquette/maquette2.png](../Maquette/maquette2.png).

Ce dossier décrit les slices. Il ne reprend pas l'étude. L'ordre ci-dessous est
indicatif : il peut changer selon les résultats et les risques.

| Ordre | Slice | Spécification |
|---|---|---|
| 1 | Choisir un dossier, parcourir ses photos, le retrouver au relancement | [001-browse-library](001-browse-library/spec.md) : clôturée le 2026-12-01, limites non vérifiées dans [verification.md](001-browse-library/verification.md) |
| 2 | Décisions conserver, rejeter ou à revoir, et leur persistance | [002-photo-decisions](002-photo-decisions/spec.md) : clôturée le 2026-12-01 (US1 à US4, 143 tests automatisés verts ; essais manuels validés par l'utilisateur le même jour, à distinguer des tests). Limites ouvertes : rendu réel de la bannière d'erreur et VoiceOver, identité durable, limites de la slice 001 : [verification.md](002-photo-decisions/verification.md) |
| 3 | Lecture des mots-clés et recherche « Architecture » | [003-photo-keywords](003-photo-keywords/spec.md) : spécifiée, planifiée (50 tâches), analyse de cohérence faite le 2026-12-01 ; **jalon 1 implémenté et validé à la main par l'utilisateur le 2026-12-01** (lecture des mots-clés des images et sidecars, affichage pour la photo sélectionnée, T001 à T022) ; **story 2 (filtre par mot-clé, T023 à T033) implémentée et validée à la main par l'utilisateur le 2026-12-01** (son premier essai avait échoué sur la disposition ; défaut corrigé, puis essai refait) ; **story 3 (actualisation « Actualiser » ⌘R, T034 à T041) implémentée et testée automatiquement : 331 tests, 0 échec, 2 sautés par construction. Livraison acceptée par l'utilisateur sur la base des tests automatisés ; procédure manuelle d'actualisation non exécutée.** ([`quickstart.md`](003-photo-keywords/quickstart.md), section 5 non exécutée) ; **slice close le 2026-12-01 avec ces réserves, commit local dédié** ([bilan](003-photo-keywords/verification.md)). IPTC : quand une image porte XMP et IPTC, ses mots-clés IPTC ne sont pas lus et la photo affiche un avertissement « lecture potentiellement incomplète » (lecture complète de l'IPTC différée) |
| 4 | Collections **intelligentes** par mot-clé (« Architecture » enregistrée comme collection) | [004-smart-collections](004-smart-collections/spec.md) : **clôturée le 2026-12-01** (US1 à US3, T001 à T030) : 397 tests automatisés verts (2 sautés par construction) ; **cinq contrôles manuels réalisés et réussis par l'utilisateur le même jour** (ajout du dossier de démonstration, création à 8 photos, réouverture avec navigation et `P`, relance, renommage puis suppression sans perte de photos ni de décisions), à distinguer des tests ; **l'actualisation 8 → 7 n'a pas été essayée à la main** ; limites ouvertes (rendu détaillé, VoiceOver, performances, identité) dans [verification.md](004-smart-collections/verification.md) ; découpage de la demande « collections » en deux slices : voir [`research.md`](004-smart-collections/research.md), section 1 |
| 5 | Collections **manuelles** (créer, renommer, ajouter, retirer des photos) | [005-manual-collections](005-manual-collections/spec.md) : **clôturée le 2026-12-01 (US1 à US4, T001 à T038)** : 486 tests automatisés verts (3 sautés par construction), éprouvés par mutation ; **sept contrôles manuels réalisés et réussis par l'utilisateur le même jour** (création et ajout, clavier après le menu, ouverture et sortie, retrait avec voisine, relance, renommage, suppression), à distinguer des tests ; **le scénario facultatif des fichiers disparus n'a pas été essayé à la main** ([verification.md](005-manual-collections/verification.md)). Identité : appartenance par identifiant interne (jamais réutilisé après suppression : un fichier recréé n'hérite d'aucune appartenance ; un fichier remplacé sur place garde identité et appartenances, limite déclarée), membres disparus conservés, signalés et oubliables ; déplacements et renommages **non rapprochés** (chantier d'identité ci-dessous) ; aucun blocage ([analysis.md](005-manual-collections/analysis.md)) |
| 6 | Personnes issues des métadonnées disponibles | à écrire |
| 7 | Intégrations MediaHub utiles et premier parcours d'analyse Facet | à écrire |

La première étape de [docs/03-plan.md](../docs/03-plan.md) regroupait plusieurs
de ces usages. Les livrer en slices séparées ne retire pas les décisions
d'architecture. Les personnes et le moteur Facet restent conditionnés par les
hypothèses ouvertes de la constitution.

## Suivi des chantiers

Chantiers connus, hors de la slice en cours, à ne pas perdre.

| Chantier | Origine | État | Où c'est décrit |
|---|---|---|---|
| **Identité durable des photos** : une photo renommée, déplacée, ou qui disparaît puis revient retrouve sa décision par un rapprochement explicite (empreinte d'image, file « À rapprocher », jamais d'attribution automatique ambiguë) | slice 002 : l'identité actuelle est le chemin (`Photo.id` lié à bibliothèque + chemin relatif) ; une décision d'une photo disparue reste enregistrée mais inerte | **ouvert, non planifié, non résolu par la slice 002** : à écrire comme slice, avant qu'on trie beaucoup de photos réelles. Deux cas à distinguer : un fichier **remplacé sur place** (écrasé, ou supprimé puis recréé sans qu'une découverte l'ait vu absent) garde sa photo et sa décision, même avec un autre contenu ; un fichier **vu absent** puis recréé au même chemin est une nouvelle photo sans décision, l'ancienne décision restant inerte. Aucun rapprochement automatique | [002 `research.md`, section 4](002-photo-decisions/research.md) ; [002 `data-model.md`, « Rôle de `lib_id` et `rel_path` »](002-photo-decisions/data-model.md) ; [docs/03-plan.md](../docs/03-plan.md), étape 2 ; [docs/02-architecture.md](../docs/02-architecture.md), section 7 |
| Resserrer le retrait des photos disparues (garder la photo décidée, état « absente ») | slice 001 `research.md` section 7, reporté par la slice 002 | ouvert, à décider avec le chantier ci-dessus | [002 `research.md`, section 4](002-photo-decisions/research.md) |
| Rôle des colonnes `lib_id` et `rel_path` de `cull_decision` : les garder, les compléter ou les retirer | slice 002, validées comme contexte de récupération | à revoir avec le chantier d'identité | [002 `data-model.md`](002-photo-decisions/data-model.md) |
| Limites non vérifiées de la slice 001 (performances, volumes externes, vraies photos HEIC et WebP, EXIF, orientation) | slice 001 | ouvertes | [001 `verification.md`](001-browse-library/verification.md) |
