# Research : Indexation sémantique locale persistante

**Date** : 2026-12-08
**Statut** : décisions de design pour la slice 041 ; preuves POC hors dépôt, non importées dans Git.

## 1. Contexte validé par le prototype

| Élément | Valeur retenue | Preuve |
|---|---|---|
| Modèle | mSigLIP, révision Git `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6` | POC étape 2–3 |
| Encodeurs | Core ML FP16 (image + texte) | POC |
| Tokenizer | Swift, ressources figées, adaptation `/<>` testée | POC `recherche-msiglip/` |
| Prétraitement image | `pillow-bicubic-v1` (port Pillow `Resample.c`) | POC, critère B 32 images |
| Embeddings | dimension 768, normalisés L2 | POC |
| Recherche | Balayage exact Accelerate (hors périmètre slice 041 sauf tests unitaires du stockage) | POC 12/12 requêtes |
| Licence prétraitement | Mention Pillow requise si code emprunté | `PILLOW-EMPRUNT` POC |

**Limites explicitement non résolues** : mesures sur Mac 64 Gio ; mémoire résidente après déchargement modèle image ; comportement à 100 000 images dans l’app complète.

## 2. Existant application (intégration)

| Mécanisme | Emplacement / comportement | Implication 041 |
|---|---|---|
| Catalogue | `CullingCore/Catalog.swift`, GRDB, `Application Support` | Ne pas mélanger vecteurs dans `src_*` ; migration légère pour `catalog_instance_id` |
| Identifiants photo | `src_asset.id` AUTOINCREMENT, jamais réutilisé | Clé étrangère logique des vecteurs ; insuffisant seul pour identifier le catalogue |
| Découverte | `CullingMedia/Discovery.swift`, lots croissants (`DiscoveryBatchSchedule`) | Indexation s’enclenche après publication catalogue ; ne pas rivaliser sur les mêmes verrous longtemps |
| Indexation mots-clés | `KeywordIndexer`, `KeywordIndexing` protocol, statuts dans `AppModel` | Modèle de file, progression et annulation |
| Couples DNG+JPEG | `cull_capture_pair`, slice 039, JPEG pour parcours | Unité d’analyse = asset JPEG pour couple groupé |
| Concurrence / UI | Principe V constitution, slice 012 | Bornes, priorité basse, pas de travail lourd sur MainActor |
| Signets | Lecture seule parcours ; pas de réseau sandbox | Indexation lit via mêmes chemins résolus que la grille |
| Vignettes | Cache borné slice 031 | Indexation ne partage pas le budget vignettes ; éviter pic mémoire cumulé |

## 3. Options de stockage

| Option | Pour | Contre | Verdict |
|---|---|---|---|
| **SQLite séparé (GRDB)** | Déjà en projet ; transactions ; schéma versionné ; métadonnées par vecteur | Taille 100k+ ; accès lot à concevoir | **Recommandé** (étude arch. A) |
| Vecteurs dans `catalog.sqlite` | Une transaction « tout ou rien » théorique | Gonfle sauvegardes catalogue ; mélange `ai_` / `cull_` ; risque blocage long | **Refusé** |
| Fichier binaire seul + manifeste JSON | mmap simple | Pas de requêtes d’état fines ; migration douloureuse | Repli partiel (tableau mmap **en plus** possible pour lecture future) |
| Core Data | — | Nouvelle stack | **Refusé** |
| Niveau/`LMDB` tierce | perf | Nouvelle dépendance + licence | **Refusé** pour v1 |

### Format des vecteurs (recommandation)

- Stockage principal : table `ai_embedding` avec blob **FP16** little-endian, 768 × 2 octets, ou table fichier annex + offset (choix implémentation : blob OK jusqu’à ~100k).
- Accès par lots : requêtes par plages d’`asset_id` ou par file d’état `pending`.
- **mmap** : pour une future slice recherche, une vue mmap sur un fichier `.bin` contigu **peut** réduire les copies ; **ne pas** promettre une RSS faible sans mesure (constitution : pas d’hypothèse non vérifiée).
- Migration : `PRAGMA user_version` + table `ai_schema_meta` ; espace vectoriel = clé composite ; bump schéma ≠ bump espace.

### Emplacement fichier

- Dossier Application Support : `MediaHubCulling/SemanticIndex/` ([adaptations.md](adaptations.md)).
- Nom : `semantic-<catalog_instance_id-uuid-minuscule>.sqlite` — **décision définitive**, BQ-1 clos.

## 4. Concordance catalogue ↔ index sans atomicité bi-fichier

Pas de transaction SQLite distribuée. **`catalog_instance_id` seul ne suffit pas** : une restauration peut conserver le même UUID tout en ramenant un instantané où les mêmes entiers `src_asset.id` désignent d’autres fichiers ou d’autres empreintes.

Règles de **réutilisation** d’un vecteur :

1. **Identité d’instance** : égale entre le catalogue ouvert et le fichier sémantique ; sinon **refus de servir** (aucune adoption du fichier).
2. **Photo existante** : `src_asset.id` présent dans le catalogue **vivant** (pas de rattachement sur l’entier seul).
3. **Bibliothèque** : `library_id` enregistré = `Photo.libraryId` (`src_root.id`).
4. **Chemin** : `rel_path` enregistré = `Photo.relativePath` (NFC, conventions `PathNormalization`).
5. **Empreinte source** : `byte_size` et `mtime` concordent avec l’encodage ; sinon vecteur non servi ([data-model.md](data-model.md)).
6. **Espace vectoriel** : `vector_space_id` actif ; changement de pipeline → périmé.
7. **État** : seul `valid` est servi.

Limites inchangées : remplacement iso-taille + mtime identique **non détecté** ; toucher mtime sans changer les pixels peut invalider à tort.

Découverte complète : orphelins (photo absente) non servis ; purge différée optionnelle.

## 5. Identité source et limites

Empreinte proposée v1 : `(byte_size, content_modification_date)` lues comme pour la grille (même source que `Photo` publié).

| Cas | Détecté ? |
|---|---|
| Remplacement fichier autre taille/date | Oui |
| Toucher mtime sans changer pixels | Faux périmé possible |
| Remplacement même taille + mtime forcée | **Non** — limite documentée |
| Déplacement in-library (008) | Catalogue met à jour chemin + id stable ; empreinte si fichier inchangé → vecteur reste valide |

## 6. Dépendances et licences (nécessaires à l’indexation)

| Dépendance | Usage | Licence | Dans Git |
|---|---|---|---|
| GRDB | fichier sémantique | MIT | déjà |
| Accelerate | normalisation / dot futur | Apple SDK | — |
| Core ML | inférence | Apple SDK | — |
| Code tokenizer Swift | texte (hors slice 041 sauf vérif bundle) | dépend ressources HF | sources + ressources figées **sans** poids |
| Port Pillow bicubic | prétraitement | Pillow license + mention | sources + NOTICE |
| mSigLIP poids Core ML | encodage | licence Google / HF model card | **hors Git** ; bundle utilisateur ou import |

**Interdit** : copier `venv`, checkpoints PyTorch, caches embeddings POC dans le dépôt.

## 7. Budgets : proposé vs mesuré vs reste

| Métrique | Proposé (étude / calcul) | Mesuré POC | Reste à faire |
|---|---|---|---|
| Disque vecteurs 100k FP16 | ~154 Mo | — | benchmark intégré |
| Disque modèle | ~750 Mo | fichier tiers ~749 Mo | bundle app réel |
| Temps encodage/image | — | CPU Mac 64 Gio (scripts POC) | Mac 8 Gio, app + scan actifs |
| RSS pic indexation | plafond TBD (ex. 2× lot images + 1 encodeur) | profil partiel 64 Gio | Instruments 8 Gio |
| RSS après unload encodeur | exigence design | **non démontré** | test T0xx |
| Recherche 100k | hors slice | ~47 ms CPU 64 Gio (POC) | — |

## 8. Constitution — statut de l’amendement proposé

**En vigueur aujourd’hui**, la slice 041 reste conforme sans modifier `.specify/memory/constitution.md` :

| Règle | Application à l’index sémantique |
|---|---|
| III Originaux intacts | Lecture seule sur les photos ; index hors dossiers source |
| IV Données non confondues | Famille `ai_`, séparé de `cull_` / `src_` |
| V Pas de sidecar implicite | Fichier sous Application Support, pas à côté des images |
| VI Tests temporaires | Catalogues et index temporaires |

**Renforcement documentaire seulement (optionnel, non bloquant)** : citer explicitement la recherche sémantique locale et l’absence de réseau dans les « décisions acquises », pour aligner la constitution sur l’étude `docs/05-recherche-semantique/`. Ce n’est **pas** une nouvelle exception : c’est une clarification de ce que les principes III–V couvrent déjà.

**Exception réellement nécessaire ?** **Non** pour l’incrément T001–T018 : aucun assouplissement des interdictions d’écriture photo, pas de dépendance réseau, pas de mélange de familles de données.

**Non fait** : amendement silencieux de la constitution. Toute modification formelle reste une décision humaine distincte, avec texte proposé archivé dans l’historique de la slice si besoin.

## 9. Premier incrément vérifiable (MVP technique)

1. Migration `catalog_instance_id` + ouverture fichier sémantique vide avec espace v1 figé.
2. Persistance d’un vecteur synthétique (mock encodeur) pour une photo fixture.
3. Tests identité mismatch + reprise après crash simulé.

## 10. Références

- [docs/05-recherche-semantique/03-architectures.md](../../docs/05-recherche-semantique/03-architectures.md)
- [docs/05-recherche-semantique/05-ressources-licences-risques.md](../../docs/05-recherche-semantique/05-ressources-licences-risques.md)
- POC : `/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/` (hors dépôt)
- [specs/039-couples-dng-jpeg/spec.md](../039-couples-dng-jpeg/spec.md)
- [specs/012-large-library-performance/spec.md](../012-large-library-performance/spec.md)