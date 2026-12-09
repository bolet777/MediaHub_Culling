# Feature Specification : Indexation sémantique locale persistante

**Feature Branch** : `041-indexation-semantique-locale-persistante` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created** : 2026-12-08

**Status** : **Implémentée (2026-12-09)** — clôture **avec réserves** ([verification.md](verification.md)) ; **recherche utilisateur hors périmètre** ; modèle / licences bundle non validés pour distribution.

**Input** : Préparer un index sémantique **persistant**, **entièrement local**, **séparé** du catalogue et des métadonnées photos. Aucune écriture dans les images ni sidecar. Aucun envoi de photo, texte, métadonnée ou vecteur à un service externe. La recherche utilisateur, les optimisations GPU/ANE et les index approximatifs sont **hors périmètre** (slice ultérieure).

**Preuves prototype** (hors dépôt, non recopiées dans Git) : mSigLIP révision `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6`, encodeurs Core ML FP16, tokenizer Swift et ressources figées (adaptation `/<>` testée), prétraitement `pillow-bicubic-v1` (mention licence Pillow), embeddings normalisés 768, recherche exacte Accelerate — concordance Python/Swift sur 12 requêtes. Mesures CPU/mémoire sur Mac **64 Gio** ; non valide pour 8 Gio ; baisse mémoire après déchargement encodeur image **non démontrée**.

**Références** : [docs/05-recherche-semantique/](../../docs/05-recherche-semantique/), slice [039-couples-dng-jpeg](../039-couples-dng-jpeg/spec.md), performance fond [012-large-library-performance](../012-large-library-performance/spec.md).

## Clarifications

### Session 2026-12-08

- Q: Où vit le fichier d’index ? → A: Fichier SQLite **séparé** de `catalog.sqlite`, sous Application Support de l’application, lié par **identité d’instance de catalogue** (pas par le chemin seul). Détail : [research.md](research.md) § 3.
- Q: Quel fichier encoder pour un couple DNG+JPEG groupé ? → A: **Le JPEG** (même règle de parcours que 039). Le DNG n’est pas encodé à partir du JPEG ; aucun vecteur ne prétend représenter le contenu raw. Détail : [contracts/couples-dng.md](contracts/couples-dng.md).
- Q: L’utilisateur voit-il une recherche ? → A: **Non** dans cette slice. Seulement stockage, file d’indexation, reprise, invalidation et API interne vérifiable par tests.
- Q: Téléchargement du modèle ? → A: **Aucun** réseau implicite. Paquet importé ou absent → état explicite, pas d’encodage. Détail : [contracts/modele-importe.md](contracts/modele-importe.md).

### Questions bloquantes (à trancher avant implémentation)

| ID | Question | Impact si ouvert |
|---|---|---|
| BQ-2 | Migration catalogue pour `catalog_instance_id` | **Tranché** : migration dans la slice 041 (T003). |

**BQ-1 clos** : [adaptations.md](adaptations.md) — `SemanticIndex/semantic-<uuid>.sqlite`.

**Concordance après restauration** : même `catalog_instance_id` possible ; réutilisation seulement si `libraryId`, chemin relatif NFC et empreinte taille/date concordent ([research.md](research.md) § 4, [contracts/stockage.md](contracts/stockage.md)), jamais sur l’entier `src_asset.id` seul. Même taille/date au même chemin après remplacement fichier : non détecté.

**Couples** : vecteur = fichier analysé ; regroupement/séparation n’invalide pas un JPEG inchangé ([contracts/couples-dng.md](contracts/couples-dng.md)).

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Ouverture sûre : le bon index ou rien (Priority: P1)

À l’ouverture d’un catalogue, l’application charge ou ignore le fichier sémantique selon l’**identité d’instance** du catalogue. Un catalogue restauré, remplacé ou recréé ne réutilise jamais par accident les vecteurs d’un autre catalogue, même si les entiers `src_asset.id` coïncident.

**Why this priority** : Sans cette barrière, toute recherche future serait fausse et silencieuse.

**Independent Test** : Catalogue temporaire A avec identité I₁ ; indexer une photo ; fermer. Remplacer `catalog.sqlite` par catalogue B (identité I₂) au même chemin logique d’ouverture : **aucun** vecteur servi depuis l’ancien fichier sémantique ; l’ancien fichier reste sur disque jusqu’à effacement explicite.

**Acceptance Scenarios** :

1. **Given** catalogue avec identité d’instance, **When** le fichier sémantique correspond, **Then** les vecteurs **valides** peuvent être lus pour l’API interne.
2. **Given** fichier sémantique avec identité absente ou différente, **When** le catalogue s’ouvre, **Then** aucun vecteur n’est adopté ; l’indexation peut créer un nouveau fichier ou marquer « à construire » sans purger l’ancien.
3. **Given** catalogue d’avant l’identité d’instance, **When** il est ouvert, **Then** l’identité est créée une fois ; un fichier sémantique préexistant sans cette identité n’est **pas** adopté.
4. **Given** restauration d’un `catalog.sqlite` plus ancien **avec la même** identité d’instance, **When** les photos et empreintes concordent, **Then** les vecteurs correspondants restent valides ; les orphelins ne sont pas servis.

---

### User Story 2 — Indexation progressive sans bloquer l’application (Priority: P1)

Les photos éligibles sont analysées en arrière-plan par lots, avec progression, annulation et bornes de concurrence et de mémoire. Le fil principal, la découverte de bibliothèque et le chargement des vignettes ne sont pas bloqués ; l’indexation cède quand ces travaux ont la priorité.

**Why this priority** : Même sans UI de recherche, l’indexation doit coexister avec le scan existant (012) et les aperçus.

**Independent Test** : Catalogue temporaire de N JPEG synthétiques ; lancer l’indexation ; pendant celle-ci, déclencher une actualisation et charger des vignettes : pas de gel prolongé du fil UI ; annulation laisse un état reprise idempotente.

**Acceptance Scenarios** :

1. **Given** photos présentes et format pris en charge, **When** l’indexation court, **Then** chaque photo passe par les états explicites ([contracts/etats-analyse.md](contracts/etats-analyse.md)) jusqu’à **valide** ou **échec**.
2. **Given** interruption (annulation, fermeture brutale simulée), **When** l’application rouvre, **Then** reprise sans doublons de vecteurs actifs pour le même `(asset_id, espace_vectoriel)` ; pas de fichier sémantique à moitié visible (écritures atomiques).
3. **Given** modèle absent ou corrompu, **When** l’indexation est demandée, **Then** état **non pris en charge** ou équivalent avec message interne traçable ; **aucun** accès réseau.
4. **Given** lot en cours, **When** l’utilisateur annule, **Then** le lot en cours se termine proprement ou marque **échec** / retour **à analyser** selon contrat ; pas de fuite mémoire documentée par tests de comptage grossier.

---

### User Story 3 — Invalidation honnête (Priority: P1)

Un vecteur n’est **valide** que s’il concorde avec l’espace vectoriel actif, l’identité de source analysée et la photo encore présente dans le catalogue avec empreinte compatible.

**Why this priority** : Évite de servir un vecteur obsolète après remplacement de fichier ou changement de version de pipeline.

**Independent Test** : Indexer ; remplacer le fichier sur disque (même chemin, taille ou date différente) ; le vecteur précédent devient **périmé** et n’est plus servi ; une nouvelle passe le remplace.

**Acceptance Scenarios** :

1. **Given** espace vectoriel versionné (modèle, tokenizer, prétraitement, précision, schéma), **When** l’un des composants change, **Then** tous les vecteurs de l’ancien espace sont **périmés** (non servis) jusqu’à ré-encodage.
2. **Given** empreinte source `(taille, date modification)` documentée, **When** le fichier change sans mettre à jour l’empreinte côté catalogue, **Then** à la prochaine conciliation le vecteur est **périmé** ; les limites de cette empreinte sont documentées ([data-model.md](data-model.md)).
3. **Given** photo supprimée du catalogue ou bibliothèque retirée, **When** la découverte ou la réconciliation s’exécute, **Then** les vecteurs liés deviennent orphelins (non servis) ; purge différée possible après découverte complète.
4. **Given** fichier **illisible** ou **indisponible**, **When** l’indexation le rencontre, **Then** pas de vecteur valide ; état **échec** ou **non pris en charge** avec raison ; nouvelle tentative maîtrisée (backoff, pas de boucle serrée).

---

### User Story 4 — Couples DNG+JPEG et périmètre formats (Priority: P2)

L’indexation respecte les couples de la slice 039 : un vecteur au plus par entrée de parcours effective ; le membre analysé pour un couple groupé est le **JPEG** ; DNG seul reste une photo distincte si hors couple ou affiché séparément.

**Why this priority** : Évite les doublons et les vecteurs qui contredisent le ciblage grille / filtres.

**Independent Test** : Fixture couple non séparé : un seul vecteur, lié à l’`asset_id` du JPEG ; DNG seul dans une bibliothèque sans JPEG jumelé : vecteur sur le DNG **uniquement** si la slice 039 le publie comme photo autonome et le format est dans la liste supportée d’encodage.

**Acceptance Scenarios** :

1. **Given** couple groupé JPEG+DNG, **When** indexé, **Then** exactement un vecteur actif pour l’espace, rattaché au **JPEG** ; pas de vecteur sur le DNG pour la même entrée virtuelle.
2. **Given** couple **séparé**, **When** indexé, **Then** jusqu’à deux vecteurs (un par fichier éligible), sans copie de métadonnées entre membres.
3. **Given** format refusé (GIF, RAW non décodable pour l’encodeur, etc.), **When** rencontré, **Then** **non pris en charge** ; catalogue inchangé.

---

### User Story 5 — Effacement et reconstruction (Priority: P2)

L’utilisateur (ou un test) peut effacer l’index sémantique d’un catalogue et le reconstruire sans modifier `catalog.sqlite` au-delà des champs d’identité requis, ni toucher aux fichiers photo.

**Why this priority** : Migration de modèle, corruption, ou choix de réinitialiser sans perdre les décisions.

**Independent Test** : Effacer le fichier sémantique via l’API interne ; photos et décisions intactes ; ré-indexation complète reproduit des vecteurs concordants avec une golden fixture synthétique.

**Acceptance Scenarios** :

1. **Given** index existant, **When** effacement demandé, **Then** fichier(s) sémantique(s) concernés retirés ou vidés atomiquement ; catalogue et originaux inchangés.
2. **Given** reconstruction, **When** fichiers inchangés depuis la première passe, **Then** second passage sans ré-encodage inutile (idempotence / court-circuit sur **valide**).

---

### User Story 6 — Qualification formats réels (Priority: P3, hors tests automatisés par défaut)

Une checklist séparée guide des essais sur **copies** de vrais JPEG, HEIC et DNG (orientation, profils, RGBA), sans photothèque personnelle.

**Why this priority** : Le prototype a surtout validé des fixtures et un lot de 32 images ; les codecs ImageIO réels restent un risque d’encodage.

**Independent Test** : Documenter dans `verification.md` quels formats ont été copiés en laboratoire vs synthétiques uniquement.

## Requirements *(mandatory)*

### Functional Requirements

| ID | Exigence |
|---|---|
| FR-001 | Le stockage sémantique est un fichier (ou ensemble) **distinct** de `catalog.sqlite`, famille de données `ai_`, dans Application Support. |
| FR-002 | Chaque fichier sémantique porte l’**identité d’instance du catalogue** ; aucune adoption si mismatch ou absence (règles [docs/05-recherche-semantique/03-architectures.md](../../docs/05-recherche-semantique/03-architectures.md) § 2.1). |
| FR-003 | **Espace vectoriel** identifié : révision Git `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6`, tokenizer Swift figé, prétraitement `pillow-bicubic-v1`, dimension 768, normalisation L2, précision FP16 des poids, empreintes des paquets Core ML et schéma SQLite versionné. |
| FR-004 | Au plus **un** vecteur actif par `(src_asset.id, espace_vectoriel)` ; pas de doublons après reprise. |
| FR-005 | **Identité source** persistée avec chaque vecteur ; changement d’empreinte ou d’espace → **périmé** ; limites taille/date documentées. |
| FR-006 | États d’analyse : à analyser, en cours, valide, périmé, échec, non pris en charge ([contracts/etats-analyse.md](contracts/etats-analyse.md)). |
| FR-007 | Écritures **atomiques** (fichier temporaire + rename) ; reprise **idempotente** après crash. |
| FR-008 | Indexation en arrière-plan : lots, annulation, concurrence et mémoire **bornées** ; priorité inférieure au scan et aux vignettes ([contracts/concurrence.md](contracts/concurrence.md)). |
| FR-009 | Lecture seule sur les dossiers photo ; **aucune** écriture image/sidecar ; sandbox **sans** réseau pour cette fonctionnalité. |
| FR-010 | Couples DNG+JPEG : alignement slice 039 ([contracts/couples-dng.md](contracts/couples-dng.md)). |
| FR-011 | Modèles locaux : présence et intégrité vérifiées ; manque → comportement déterministe ([contracts/modele-importe.md](contracts/modele-importe.md)). |
| FR-012 | API interne (pas UI recherche) pour : statut, progression, lancer/annuler, lire vecteur si valide, effacer index. |
| FR-013 | Gestion manque d’espace disque : échec explicite, pas de fichier corrompu servi. |
| FR-014 | Bibliothèque retirée de la liste : arrêt indexation ; vecteurs non servis ; pas d’écriture dans le dossier photo. |

### Key Entities

Voir [data-model.md](data-model.md) : `CatalogInstanceIdentity`, `VectorSpace`, `SemanticIndexFile`, `AnalyzedUnit`, `SourceFingerprint`, `EmbeddingRecord`, `IndexingRun`.

### Non-Functional & Budgets

| ID | Sujet | Proposé | Mesuré (prototype) | À mesurer |
|---|---|---|---|---|
| NFR-001 | Taille vecteurs 100 k × FP16 | ~154 Mo + SQLite | calcul étude | app intégrée |
| NFR-002 | Paquet modèle FP16 | ~750 Mo disque | tiers / POC | bundle app |
| NFR-003 | Mémoire pic indexation | plafond à fixer en impl. | 64 Gio Mac | **8 Gio** Mac |
| NFR-004 | Déchargement encodeur image | requis design | **non démontré** | profil Instruments |
| NFR-005 | mmap vecteurs | option accès | — | ne pas supposer RSS bas |

### Out of Scope (cette slice)

- Champ de recherche, mode Contenu, classement UX.
- GPU, ANE, index approximatif (HNSW, etc.).
- Écriture XMP / sidecar / métadonnées photo.
- Téléchargement ou mise à jour réseau des modèles.
- Copie des poids, venv ou caches du prototype dans Git.

## Success Criteria *(mandatory)*

1. Tests automatisés sur catalogues temporaires couvrent FR-001–FR-013 (voir [tasks.md](tasks.md) et [contracts/validation.md](contracts/validation.md)).
2. Passage « inchangé » après indexation complète : **aucun** ré-encodage (compteur ou journal de pipeline).
3. Scénarios interruption, corruption partielle, identité catalogue incorrecte : **aucun** vecteur servi hors concordance.
4. Couple DNG+JPEG : preuve d’un seul vecteur sur JPEG en mode groupé.
5. Assertion explicite : **aucune** écriture dans les fichiers source (octets comparés) ; **aucun** socket réseau ouvert pendant indexation (test hook ou désactivation sandbox documentée).
6. `verification.md` distingue fixtures synthétiques vs copies JPEG/HEIC/DNG réelles (US6).

## Assumptions

- Le pipeline d’encodage image du POC (`pillow-bicubic-v1`, Core ML FP16) est repris tel quel pour l’espace v1 ; changement = nouvel espace.
- `GRDB` reste acceptable pour le fichier sémantique (déjà dans le projet pour le catalogue).
- L’identité d’instance catalogue est un UUID stocké dans `catalog.sqlite` (nouvelle migration).