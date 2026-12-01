# Research: Décisions sur les photos

Décisions d'implémentation pour `specs/002-photo-decisions`. Les justifications
d'architecture restent dans `docs/`. Ceci ne les recopie pas.

## 1. Modèle de stockage d'une décision

- **Decision**: une table `cull_decision`, une ligne par photo décidée. « Sans décision » est l'**absence de ligne**. Revenir à « Sans décision » supprime la ligne. Clé primaire sur la photo : une décision active par photo, garantie par le schéma. Valeurs stockées : `keep`, `maybe`, `reject`.
- **Rationale**: `docs/02-architecture.md`, section 6, prévoit `cull_decision (asset_id, flag[keep|reject|maybe|null], stars, updated_at)`. Stocker `null` obligerait à distinguer une ligne « sans drapeau » d'une absence de ligne, et ferait de « Sans décision » un cas particulier de « À revoir » dans une requête mal écrite. L'absence de ligne rend « jamais évaluée » et « ramenée à Sans décision » identiques par construction (SC-004), et la requête « Sans décision » de la section « À trier » future reste une anti-jointure simple.
- **Alternatives considered**: colonne `flag` nullable sur `src_asset`. Écartée : elle mélange une donnée de Culling (`cull_`) avec les faits lus dans les fichiers (`src_`), contre le principe IV et la séparation des familles. Une ligne avec `flag = 'none'`. Écartée : elle ajoute une valeur qui ne dit rien de plus que l'absence.

## 2. Écart avec le schéma de l'étude

- **Decision**: `cull_decision` ne reçoit pas `stars` dans cette slice. Elle reçoit deux colonnes d'instantané, `lib_id` et `rel_path`, copiées de la photo au moment de la décision et jamais lues par l'application dans cette slice.
- **Validation (2026-12-01)**: l'utilisateur valide les deux colonnes, à condition que leur rôle soit documenté comme contexte de récupération, qu'elles restent cohérentes avec la photo référencée, qu'elles ne constituent pas une identité durable et qu'elles ne déclenchent aucun rapprochement automatique. Le rôle est écrit dans `data-model.md`, « Rôle de `lib_id` et `rel_path` », et dans le commentaire de la migration.
- **Rationale**: les étoiles sont hors périmètre ; une colonne se rajoute par migration sans toucher aux lignes. Les deux colonnes d'instantané existent pour une seule raison : sans elles, une décision dont la photo a quitté la liste (section 4) serait un nombre sans contexte, que même une future slice de rapprochement ne saurait pas rattacher. Elles conservent le travail manuel de l'utilisateur sans engager le rapprochement. Elles ne servent à rien d'autre ici : pas de requête, pas d'interface.
- **Alternatives considered**: ne rien conserver d'autre que `asset_id`. Écarté : la décision devient irrécupérable après un renommage. Reprendre `libraryId` + `relativePath` comme clé primaire à la place de `asset_id`. Écarté : cela contredit l'étude (la décision porte sur la photo, pas sur un chemin) et revient à une refonte de l'identité.

## 3. Raccourcis clavier

- **Decision**: `P` Conserver, `R` À revoir, `X` Rejeter, `U` Sans décision. Reconnus par le caractère produit (`charactersIgnoringModifiers`, insensible à la casse), sans touche de modification. Traités dans `keyDown` de la grille, uniquement quand elle est le premier répondeur. Pas de raccourci sans modificateur déclaré dans un menu.
- **Rationale**: la maquette fixe `P` (Garder) et `X` (Rejeter). L'étude demande d'ajouter « à revoir » au bandeau (`docs/02-architecture.md`, section 5). `R` est l'initiale de « revoir ». `U` (« unflag ») est la convention des outils de tri photo pour retirer un drapeau. Par le caractère, et non par le code de touche, la disposition du clavier (AZERTY, QWERTY) ne change pas la lettre vue par l'utilisateur. Le traitement d'un raccourci à lettre seule déclaré dans un menu SwiftUI, par rapport à une zone de saisie active, dépend de la version du système et n'a pas été éprouvé ; ne le traiter que dans la grille garantit qu'une zone de saisie, un panneau modal ou une feuille ne le reçoivent jamais (FR-007). Le test isolé ne sait pas prouver l'absence d'un raccourci de menu ; ne pas en déclarer évite d'avoir à le prouver.
- **Alternatives considered**: Maj+lettre, ou chiffres `1` à `3`. Écartés : les chiffres sont réservés aux étoiles dans la maquette. Raccourcis dans un menu « Décision ». Écarté pour la raison ci-dessus ; un menu de simple rappel, sans équivalent clavier, n'apporte rien de plus que le bandeau. Suppression (⌫) pour « Sans décision ». Écartée : la touche évoque une destruction, ce que « Rejeter » n'est pas.

## 4. Identité de la photo et ses limites

- **Decision**: la décision se rattache à `Photo.id` (`src_asset.id`). Aucune modification de `Discovery.swift`, de `removePhotos` ni du modèle d'identité. Aucune clé étrangère de `cull_decision` vers `src_asset`.
- **Ce que l'identité actuelle garantit** (vérifié dans `Catalog.upsertPhotos`) :
  - `Photo.id` est `AUTOINCREMENT` : un identifiant n'est jamais réattribué à une autre photo, même après suppression de la ligne. Une décision orpheline ne peut donc pas s'attacher à une autre photo.
  - Un même `(bibliothèque, chemin relatif)` relu garde son `Photo.id`, y compris quand la taille ou la date de modification changent (`ON CONFLICT DO UPDATE`). La décision suit.
  - Une bibliothèque `missing` ou `inaccessible` ne supprime aucune photo : les décisions restent visibles.
- **Ce qu'elle ne garantit pas** (limites, non traitées ici) :
  - Un fichier renommé ou déplacé à l'intérieur de la bibliothèque devient une nouvelle photo, « Sans décision ». Une décision peut sembler perdue.
  - Un fichier qui disparaît d'un dossier lisible est supprimé du catalogue (slice 001, FR-012), puis recréé avec un nouvel identifiant s'il revient. Sa décision reste dans `cull_decision`, inerte.
  - Le même contenu dans deux bibliothèques, ou une copie, donne deux photos indépendantes (FR-015).
- **Vérifié sur données temporaires** (`DecisionDiscoveryTests`, avec la vraie découverte de la slice 001, inchangée) : une photo décidée dont le fichier disparaît quitte la liste, sa ligne de décision reste intacte avec son contexte, elle n'est ni lue ni affichée ; un nouveau fichier créé au même chemin devient une photo à l'identifiant supérieur, sans décision, et plusieurs relectures n'y changent rien ; un fichier renommé ou déplacé devient une nouvelle photo sans décision, l'ancienne décision restant inerte.
- **Limite supplémentaire, à ne pas confondre avec la précédente** : un fichier remplacé sur place par un autre contenu (écrasé, ou supprimé puis recréé) **sans qu'aucune découverte l'ait vu absent** garde sa photo et donc sa décision. L'identité est un chemin, pas un contenu. À l'inverse, un fichier **vu absent** par une découverte puis recréé au même chemin devient une nouvelle photo sans décision. Ce qui distingue les deux cas n'est pas le fichier mais l'observation de son absence. Vérifié par `DecisionDiscoveryTests`. L'identité durable n'est pas résolue ; elle n'est pas engagée ici.
- **Chantier conservé** : l'identité durable (rapprochement des fichiers renommés, déplacés ou revenus) est suivie dans `specs/README.md`, « Suivi des chantiers ». Rien dans cette slice ne l'anticipe, hormis le contexte de `lib_id` et `rel_path`.
- **Rationale**: l'étude prévoit un rapprochement par empreinte et une file « À rapprocher » (`docs/02-architecture.md`, section 7 ; `docs/03-plan.md`, étape 2). Les engager maintenant sortirait de la slice. L'absence de clé étrangère évite qu'une suppression de photo supprime (`CASCADE`) ou bloque (`RESTRICT`) la découverte : l'écriture manuelle de l'utilisateur ne doit pas être détruite par un parcours automatique (constitution, principe IV).
- **La règle de la slice 001 ne se resserre pas ici.** `specs/001-browse-library/research.md`, section 7, notait que la slice des décisions devrait resserrer la suppression des photos disparues. Cette slice le reporte à celle du rapprochement, où l'état « absente » et son interface seront conçus. Conséquence visible : une photo décidée dont le fichier disparaît quitte la grille.
- **Alternatives considered**: garder la photo disparue dans la liste tant qu'elle porte une décision, avec l'état `unavailable`. C'est ce que dit l'étude (« une photo absente n'est jamais supprimée du catalogue tant qu'elle porte une décision »). Écarté **pour cette slice** : il faut modifier `removePhotos`, le message d'aperçu (« fichier absent », distinct de « dossier absent »), plusieurs tests de la slice 001, et il laisse l'utilisateur avec des photos mortes sans moyen de les purger ni de les rapprocher. À reconsidérer avec le rapprochement. Utiliser `ON DELETE CASCADE` : écarté, il détruit les décisions de façon silencieuse.

## 5. Écriture et rafraîchissement

- **Decision**: l'écriture d'une décision est une transaction unique, faite sur l'acteur principal par l'API du catalogue, qui vérifie que la photo existe encore. L'interface se met à jour par l'observation du catalogue, déjà employée pour les photos, filtrée sur la bibliothèque affichée et liée aux photos qui existent.
- **Rationale**: une ligne en mode WAL est négligeable devant une frappe ; le travail lourd reste hors de l'acteur principal (principe V). L'état affiché est donc toujours celui du catalogue (FR-019), pas une copie optimiste qui pourrait diverger après un échec. L'action capture l'identifiant de la photo sélectionnée au moment de la frappe (FR-008) : l'ordre d'arrivée de l'observation ne peut pas déplacer une décision sur une autre photo.
- **Alternatives considered**: mise à jour optimiste puis écriture asynchrone. Écartée : elle crée un état à réconcilier en cas d'échec pour un gain imperceptible.

## 6. Garde des raccourcis

- **Decision**: la grille (`GridCollectionView.keyDown`) ignore la frappe si une touche ⌘, ⌃ ou ⌥ est enfoncée, si `event.isARepeat`, si la fenêtre a une feuille ou n'est pas la fenêtre principale active, si `NSApp.modalWindow` existe, ou si la grille n'est pas le premier répondeur. Elle ne livre l'action qu'avec une photo sélectionnée.
- **Rationale**: FR-007. Le premier répondeur couvre la saisie : une zone de saisie devenue premier répondeur reçoit la frappe, pas la grille. Les panneaux modaux (`runModal`) et les feuilles interceptent déjà les événements ; la garde explicite protège contre un changement de l'implémentation du panneau. Les boutons de l'aperçu rendent le focus à la grille après un clic, par le jeton de focus de la slice 001 : une flèche ou un raccourci pressé juste après un clic de bouton agit sur la grille.
- **Alternatives considered**: un moniteur d'événements local (`NSEvent.addLocalMonitorForEvents`). Écarté : il voit les frappes destinées à d'autres vues, y compris les champs de saisie.

## 7. Passage à la photo suivante

- **Decision**: une case « Passer à la photo suivante après une décision » dans le bloc « Votre décision », désactivée par défaut, mémorisée dans les préférences de l'application (`UserDefaults` du conteneur sandbox). Activée, elle fait avancer d'une photo dans l'ordre de la grille après les trois décisions, **seulement une fois l'enregistrement réussi** (y compris une décision déjà enregistrée à l'identique, qui n'est pas une erreur : cela confirme un choix, comportement validé le 2026-12-01), jamais après « Sans décision », une erreur ou une photo disparue, et reste en place sur la dernière photo. La grille défile jusqu'à la nouvelle sélection par `scrollToVisible`, sans republier la sélection. Le même défilement sert désormais aux flèches : `scrollToItems(.nearestVerticalEdge)` ne faisait défiler la grille ni aux flèches ni vers une cellule éloignée dans la fenêtre d'essai (`GridScrollTests`).
- **Rationale**: c'est le choix simple demandé : un réglage visible, explicite, qui n'introduit aucun comportement implicite. Les préférences ne sont pas une donnée de tri et n'ont pas de place dans `cull_decision` ; l'architecture prévoit `cull_setting`, mais une table pour un booléen violerait « ne créer que ce qu'on utilise ».
- **Alternatives considered**: toujours avancer. Écarté : comportement implicite. Ne jamais avancer et n'offrir aucun réglage. Écarté seulement parce que trier vite est le cas d'usage principal ; la User Story 4 reste retirable.

## 8. Symboles et apparence

- **Decision**: indicateur de grille sous forme d'une petite pastille avec un symbole propre : coche (Conserver), horloge (À revoir), croix (Rejeter). Pas de corbeille. Boutons de l'aperçu sur le modèle du bloc « Votre décision » de la maquette (Garder / À revoir / Rejeter), avec les libellés de la spec.
- **Rationale**: la forme du symbole, et non la seule couleur, distingue les trois états (FR-010). La corbeille de la maquette suggère une suppression (FR-014).
- **Alternatives considered**: colorer seulement la bordure de la vignette. Écarté : illisible pour une personne daltonienne, et confondu avec l'anneau de sélection.

## 9. Reports volontaires

- **Decision**: pas de filtres (« Toutes », « À garder », « À revoir », « Rejetées »), pas de compteurs par décision, pas de section « À trier », pas d'étoiles, pas de journal `cull_event`, pas d'annulation.
- **Rationale**: la spec les exclut. La maquette les montre ; ils arrivent avec la slice qui les exploite. Ne pas afficher de compteur évite de promettre un filtre qui n'existe pas (comme pour les sections vides de la slice 001).
- **Alternatives considered**: un compteur discret par décision dans l'aperçu. Écarté : ce n'est pas demandé et il engage le calcul de comptages sur toute la bibliothèque.

## 10. Message d'échec non modal (FR-019)

- **Decision**: l'échec d'écriture d'une décision est exposé par `AppModel.decisionError` et affiché par une bannière (`DecisionErrorBanner`) au-dessus du rappel des raccourcis. Ce n'est pas `notice`, qui reste l'alerte des autres échecs (ajout de dossier, découverte).
- **Rationale**: une alerte SwiftUI est une feuille attachée à la fenêtre : elle exige un OK et suspend les raccourcis (garde « feuille attachée »). Pendant un tri rapide, c'est bloquant. La bannière ne retient rien, annonce l'erreur à VoiceOver (`announcementRequested`), reste jusqu'à sa fermeture, la décision suivante enregistrée ou un changement de bibliothèque.
- **Limite**: les libellés d'accessibilité et l'annonce ne sont pas vérifiés automatiquement (l'arbre d'accessibilité de SwiftUI n'existe pas hors écran) ; ils sont à voir à la main.
