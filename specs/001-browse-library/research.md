# Research: Parcourir une bibliothèque

Décisions d'implémentation pour `specs/001-browse-library`. Les justifications
d'architecture restent dans `docs/`. Ceci ne les recopie pas.

## 1. Accès SQLite

- **Decision**: GRDB, licence MIT, ajouté par Swift Package Manager au moment de l'implémentation.
- **Rationale**: `docs/03-plan.md`, section 8, recommande GRDB pour les migrations et l'observation. La constitution laisse ce choix au plan de la slice qui ouvre le catalogue.
- **Alternatives considered**: le module système `SQLite3`, sans dépendance, avec une couche de migration à écrire. Écarté pour cette slice : le gain est réel dès la première migration, et la dépendance est connue.

## 2. Application sandboxée et accès persistant

- **Decision**: application sandboxée, droit « fichiers choisis par l'utilisateur, lecture seule », signets de sécurité conservés dans le catalogue. Au relancement, résoudre le signet et rouvrir l'accès. Identifiant de paquet : `com.mediahub.MediaHubCulling`, aligné sur `com.mediahub.MediaHubUI` et `com.mediahub.MediaHubTimeline` (la première proposition, `mediahub.MediaHubCulling`, n'a pas été retenue).
- **Rationale**: décision acquise de `docs/02-architecture.md`, section 4. Le signet est ce qui permet à macOS de rendre le dossier choisi sans nouveau panneau. L'identifiant est un défaut d'implémentation, réversible avant toute distribution.
- **Mise en œuvre (slice)**: `Scripts/run-app.sh` assemble l'application dans `.build/app/` (Info.plist, signature, entitlements de `Config/MediaHubCulling.entitlements`) ; un exécutable SwiftPM nu ne porte pas la sandbox. Le signet est créé en lecture seule (`.securityScopeAllowOnlyReadAccess`). Un signet qui se résout vers un autre chemin que `Bibliotheque.lastPath` (dossier déplacé ou mis à la corbeille) est traité comme `missing` : la bibliothèque est identifiée par son chemin (`data-model.md`).
- **Alternatives considered**: application non sandboxée avec un simple chemin. Écartée : elle ne tient pas la garantie de lecture seule retenue par l'étude, et un chemin seul ne survit pas à un volume renommé.

## 3. Emplacement du catalogue et du cache

- **Decision**: catalogue SQLite en mode WAL dans le dossier Application Support du conteneur sandbox : `Library/Application Support/MediaHubCulling/catalog.sqlite`. Vignettes jetables dans `Library/Caches/MediaHubCulling/thumbnails/`.
- **Rationale**: le catalogue est la mémoire de l'application (`docs/02-architecture.md`, section 6). Les vignettes sont un cache propre et jetable (section 3). Les placer dans Caches, et non à côté des photos, les sépare des originaux et des autres applications.
- **Alternatives considered**: tout regrouper dans Application Support. Écarté pour les vignettes : un cache doit pouvoir disparaître sans emporter le catalogue.

## 4. Formats de cette livraison

- **Decision**: extensions acceptées, insensibles à la casse : `jpg`, `jpeg`, `heic`, `heif`, `png`, `tif`, `tiff`, `gif`, `webp`. Tout le reste, y compris RAW (`cr2`, `cr3`, `nef`, `arw`, `dng`, `raf`, `orf`, `rw2` et les autres), sidecars `.xmp` et fichiers cachés, n'est pas une photo.
- **Rationale**: la spec limite la promesse. La liste reprend les formats non RAW déjà reconnus par MediaHub (`docs/01-etude-existant.md`), plus HEIF à côté de HEIC. Les RAW dépendent du boîtier et de la version de macOS (`docs/02-architecture.md`, section 5) : les promettre ici serait faux.
- **Alternatives considered**: accepter les RAW via l'aperçu embarqué dès maintenant. Reporté : utile, mais ce n'est pas le critère de cette slice, et l'échec de décodage varie selon les fichiers.

## 5. Grille

- **Decision**: `NSCollectionView` dans un `NSViewRepresentable`. SwiftUI pour la fenêtre et la barre latérale (`NavigationSplitView`).
- **Rationale**: choix déjà fait dans `docs/02-architecture.md`, section 5, pour la mémoire, la sélection et le clavier. L'utiliser dès cette slice évite une grille jetable. La référence visuelle est `Maquette/maquette2.png` ; les sections encore vides ne sont pas affichées comme des commandes.
- **Alternatives considered**: `LazyVGrid`. Suffisant pour 30 photos, insuffisant pour la suite prévue par l'étude. Écarté.

## 6. Interface réactive

- **Decision**: l'énumération et le décodage tournent hors de l'acteur principal, par lots d'environ 20 fichiers. La grille reçoit les identifiants déjà enregistrés et demande une vignette pour les cellules visibles. ImageIO produit une vignette d'environ 512 px, puis la met en cache disque. (Mise en œuvre : décodage réduit de l'image elle-même, `kCGImageSourceCreateThumbnailFromImageAlways`, car l'aperçu embarqué est souvent trop petit pour 512 px ; l'aperçu embarqué reste à étudier avec les RAW.) L'aperçu de sélection vise environ 1600 px et annule la demande précédente. La découverte et les vignettes s'annulent à la fermeture, au changement de bibliothèque, ou quand la cellule n'est plus visible.
- **Rationale**: principe V de la constitution, et chargement progressif de `docs/02-architecture.md`, section 5. Un seul chemin de vignette suffit ici. Les trois niveaux de cache de l'étude (aperçu embarqué, 512 px, 2048 px) sont réduits à une vignette de grille et un aperçu de sélection.
- **Alternatives considered**: décoder chaque original à taille réelle pendant le parcours. Écarté : cela fige la fenêtre et n'apporte rien à une grille.

## 7. Fichiers illisibles et fichiers disparus

- **Decision**: extension acceptée mais ImageIO ne produit pas d'image : photo `unreadable`, placeholder, découverte continuée. Dossier lisible et fichier déjà connu absent : la ligne est retirée, car aucune décision n'y est encore attachée. Dossier `missing` ou `inaccessible` : les lignes restent, état `unavailable`.
- **Rationale**: FR-008 et FR-012. L'étude interdit de supprimer une photo qui porte une décision (`docs/02-architecture.md`, section 6). Cette slice n'a pas de décision. La règle devra être resserrée par la slice des décisions, pas avant.
- **Alternatives considered**: garder aussi les fichiers disparus d'un dossier lisible. Écarté pour l'instant : la grille se remplirait d'absents sans bénéfice visible.

## 8. Schéma retenu, et écarts assumés avec l'étude

- **Decision**: deux tables seulement, `src_root` et `src_asset`, sous-ensemble du schéma de `docs/02-architecture.md`, section 6. Pas de hachage de contenu, pas de familles `dk_`, `ai_` ou `cull_`. États de bibliothèque produits : `online`, `missing`, `inaccessible`. États de photo : `present`, `unreadable`, `unavailable`.
- **Rationale**: la constitution interdit de créer des tables inutilisées. `inaccessible` distingue un refus d'accès d'un dossier absent, ce que la spec exige. `unreadable` distingue un fichier illisible d'une photo absente.
- **Alternatives considered**: créer dès maintenant tout le schéma de l'étude. Écarté : ce serait une couche de données sans usage. Reprendre tel quel `online|offline|missing` sans `inaccessible`. Écarté : `offline`, dans l'étude, prépare le tri sans le disque, qui n'est pas dans cette slice. Un volume absent est `missing`.

## 9. Reports volontaires

- **Decision**: pas de décodeur `library.json`, pas de section années et mois, pas de reconnaissance MediaHub.
- **Rationale**: la spec place la connexion MediaHub hors périmètre. L'étude la met dans le premier geste (`docs/03-plan.md`, section 1) et prévoit l'arborescence dans la barre latérale (`docs/02-architecture.md`, section 5). Le report est écrit ici pour ne pas passer pour un abandon. Les décisions d'architecture restent dans `docs/`.
- **Alternatives considered**: reconnaître `library.json` en lecture seule pendant l'ajout, sans interface MediaHub. Petit et sûr, mais la demande de cette slice l'écarte. À reconsidérer dans la slice MediaHub, pas en silence.

## 10. Tests

- **Decision**: XCTest sur des images générées dans un dossier temporaire, plus l'essai manuel de `quickstart.md`. Pas de test d'interface pixel près. Les signets réels ne se fabriquent pas sans geste utilisateur : les transitions d'état sont testées avec un double, et le panneau système est jugé par l'essai manuel.
- **Rationale**: principe VI. Les paliers de `docs/03-plan.md`, section 3, ne sont pas des critères ici.
- **Alternatives considered**: ouvrir une bibliothèque réelle en lecture seule dans un test automatique. Interdit par la constitution.
