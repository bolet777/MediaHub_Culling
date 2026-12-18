# Feature Specification: Ouverture rapide d'une bibliothèque

**Feature Branch**: `084-ouverture-rapide` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-17

**Status**: Spec validée par l'auteur le 2026-12-17 (Q1 à Q4). Implémentée le 2026-12-17 ; validée manuellement par l'auteur le 2026-12-17 (SC-004). [Vérification](verification.md).

**Input**: demande de l'auteur du 2026-12-17. À chaque changement de bibliothèque, une phase « Exploration » longue, proportionnelle à la taille de la bibliothèque, rend les filtres et les nombres provisoires et fait attendre la recherche par contenu. Objectif : que la découverte d'une bibliothèque **inchangée** soit quasi immédiate, sans perdre la détection des fichiers ajoutés, modifiés ou disparus.

## Mesure (avant la slice, 2026-12-17)

Sonde hors application (`scratchpad/measure084/probe.swift`), Librairie_Amateur, 12 433 fichiers, SSD externe APFS (PCI-Express), lecture seule :

| Étape de la découverte (`Discovery.swift`) | 1er passage | 2e passage (cache chaud) |
|---|---|---|
| Parcours du dossier (`enumerator`, taille, date) | 0,22 s | 0,06 s |
| `lstat` de chaque fichier (observation, slice 008) | 0,05 s | 0,02 s |
| **`ImageDecoder.isReadable`** : ouverture ImageIO de **chaque** image | **26,8 s** | **12,1 s** |

Extrapolation à Librairie (81 102 photos), **non mesurée** : environ 80 s à 3 min.

Deux autres coûts sont **probables, non mesurés** :

- **Réécriture complète** : chaque photo vue est réécrite dans `src_asset` (`upsertPhotos`, `ON CONFLICT DO UPDATE`), par lots de 20 puis jusqu'à 500 : environ 165 transactions pour Librairie. Chaque transaction réveille les observations du catalogue (photos, décisions, notes, collections…) ; l'observation des photos relit toute la bibliothèque et recalcule l'index des périodes et la grille sur le thread principal.
- **Couples JPEG + DNG** (`CapturePairRefresh`) : après chaque découverte complète, les faits de prise de vue des membres de **tous** les couples candidats sont relus dans les fichiers. Catalogue : 2 358 couples dans Librairie_Amateur (environ 4 700 fichiers ouverts à chaque ouverture), 123 DNG dans Librairie.

## Principe

Une photo **inchangée** (même chemin, même taille, même date de modification que dans `src_asset`) n'est ni rouverte ni réécrite. Son état enregistré (`present` / `unreadable`) est conservé tel quel. Seuls les fichiers nouveaux ou modifiés passent par ImageIO et par une écriture. La détection des disparitions, des rapprochements (008) et des remplacements au même chemin (R13) ne change pas : le parcours du dossier et l'observation `lstat` de chaque fichier restent faits à chaque fois (moins d'une seconde mesurée).

C'est le critère « inchangé » qu'utilise déjà la lecture des métadonnées (règle « une fois » de la 006) : taille et date de modification.

Ce qui ne change pas : quels fichiers sont des photos ; les règles de découverte complète (annulation, erreurs de lecture, volume, dossier suspect) ; la reprise d'une écriture interrompue avant le parcours ; l'ordre « découverte, puis lecture » ; aucune écriture dans un fichier image.

## Métadonnées changées sans changement de date (point de l'auteur, 2026-12-17)

Un outil peut réécrire des métadonnées en gardant la date de modification (`exiftool -P`, digiKam avec conservation de l'horodatage). Si la taille ne change pas non plus (réécriture dans le rembourrage du paquet XMP, fréquente), la photo est vue comme inchangée.

- **Le risque existe déjà avant la 084** pour la lecture des métadonnées. `photosNeedingKeywordRead` (`CatalogKeywords.swift`) ne relit une photo déjà lue que si `src_meta.image_size` ou `image_mtime` diffère de `src_asset`, ou si sa lecture des personnes ou de la date n'a jamais été faite. Mots-clés, personnes, date de prise de vue et note du fichier d'une telle photo restent donc ceux de la lecture précédente.
- **Seule exception aujourd'hui** : au retour dans l'application, la note du fichier est relue pour les photos au premier plan (sélection, vue agrandie, comparaison) même inchangées (`DisplayedMetadataRead.collect`). Pas les mots-clés, ni la date, ni les personnes.
- **Avant la 084, ⌘R ne forçait pas une relecture complète.** « Actualiser » relançait la découverte (avec l'ouverture ImageIO de chaque fichier pour sa lisibilité) puis relisait les métadonnées des photos **changées** (taille ou date), jamais lues, ou dont la lecture avait échoué (`retryUnreadable`). Une photo inchangée et lisible n'était pas relue ; ses couples non plus n'étaient recalculés qu'à partir des fichiers relus à chaque découverte.
- **Ce que la 084 change pour l'ouverture** : seulement la vérification de lisibilité et les couples. Elle n'ajoute aucun risque pour les métadonnées : leur règle est déjà « taille et date ».
- **Décision de l'auteur (Q4)** : ⌘R **doit** forcer une relecture complète. Dans la 084, « Actualiser » rouvre chaque fichier (lisibilité), recalcule tous les couples en relisant leurs fichiers, et relit les métadonnées de **toutes** les photos de la bibliothèque, inchangées comprises (FR-008). C'est le geste à faire après un passage d'`exiftool -P` ou de digiKam avec horodatage conservé. Coût : celui d'une première lecture de la bibliothèque (plusieurs minutes pour Librairie) ; l'ouverture, elle, reste rapide.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Rouvrir une bibliothèque inchangée (Priority: P1)

**Acceptance Scenarios**:

1. **Given** une bibliothèque déjà découverte et dont aucun fichier n'a changé, **When** l'auteur la sélectionne, **Then** l'exploration se termine sans ouvrir aucune image et sans écrire aucune ligne de `src_asset`.
2. **Given** la même bibliothèque, **Then** les photos, décisions, notes, collections et le résultat des filtres sont identiques à ceux d'avant la slice.
3. **Given** une recherche par contenu dont l'analyse tourne, **When** la bibliothèque est rouverte, **Then** le panneau « en attente de l'exploration » ne reste affiché que le temps du parcours (cible : SC-001).

### User Story 2 - Les changements sont toujours vus (Priority: P1)

**Acceptance Scenarios**:

1. **Given** une photo ajoutée, **Then** elle est ouverte une fois, enregistrée `present` ou `unreadable`, et apparaît comme avant.
2. **Given** une photo dont la taille **ou** la date de modification a changé, **Then** elle est rouverte et son état est réévalué ; la lecture de ses métadonnées suit comme avant (006).
3. **Given** une photo supprimée, déplacée ou renommée, **Then** retrait, mise à part et rapprochement se font comme avant (008).
4. **Given** un fichier remplacé au même chemin par un autre fichier (autre numéro de fichier) de même taille et même date, **Then** il est traité comme un remplacement (R13), comme avant : l'observation `lstat` reste comparée pour toute photo.

### User Story 3 - Une image illisible (Priority: P2)

**Acceptance Scenarios**:

1. **Given** une photo enregistrée `unreadable` et inchangée, **When** la bibliothèque est rouverte, **Then** elle reste `unreadable` sans être rouverte.
2. **Given** la même photo, **When** l'auteur demande « Actualiser » (⌘R), **Then** elle est rouverte et son état réévalué (Q1). « Réessayer » (dossier de nouveau accessible) ne la rouvre pas.
3. **Given** une photo enregistrée `present` qui s'abîme **sans** changer de taille ni de date, **Then** l'ouverture ne le voit plus ; la lecture des métadonnées, la vignette ou la vue agrandie le voient, comme pour tout fichier lu (limite acceptée, Q2).

### User Story 4 - « Actualiser » relit tout (Priority: P1, Q4)

**Acceptance Scenarios**:

1. **Given** une photo dont un outil a changé les mots-clés **sans** changer sa taille ni sa date, **When** la bibliothèque est rouverte, **Then** ses mots-clés restent ceux de la lecture précédente (règle « taille et date », inchangée depuis la 006).
2. **When** l'auteur demande « Actualiser » (⌘R), **Then** chaque fichier est rouvert, tous les couples sont recalculés en relisant leurs fichiers, et les métadonnées de toutes les photos sont relues : la photo montre ses nouveaux mots-clés.
3. **Then** le bilan d'« Actualiser » compte toutes les photos relues (avant la 084 : seulement les photos changées et les illisibles retentées).

### Edge Cases

- **Première découverte** d'une bibliothèque : toutes les photos sont nouvelles ; coût inchangé.
- **Catalogue d'avant la slice** : aucune migration ; la première ouverture après la slice est déjà rapide (taille et date sont déjà en base).
- **Date de modification** : comparée exactement telle que la découverte l'enregistre (`Date.timeIntervalSince1970`, `REAL`) ; aucune tolérance.
- **Extension** : une même photo dont l'extension change de casse est réécrite (champ `ext` différent).
- **Annulation** au milieu du parcours : rien de plus n'est écrit ; une photo inchangée n'a rien perdu.
- **Progression** : le nombre affiché pendant l'exploration compte les photos **parcourues**, inchangées comprises (aujourd'hui, les photos écrites), pour qu'il monte toujours jusqu'au total.

## Requirements *(mandatory)*

- **FR-001** : avant le parcours, `LibraryDiscovery` lit en une requête, pour la bibliothèque, `rel_path → (ext, size, mtime, state)` depuis `src_asset` (lecture hors du thread principal, comme toute la découverte).
- **FR-002** : pour un fichier dont `ext`, `size` et `mtime` sont égaux à la ligne connue, `ImageDecoder.isReadable` n'est pas appelé ; l'état connu (`present` ou `unreadable`) est repris. Exception : « Actualiser » rouvre **chaque** fichier (`DiscoveryRecheck.everyFile`, Q1 et Q4).
- **FR-003** : une photo dont la ligne serait réécrite à l'identique **et** dont l'observation (`applyObservation`) ne change rien n'est pas envoyée à `upsertPhotos`. Une photo inchangée dont l'observation diffère (numéro de fichier, volume, liens) suit le chemin actuel.
- **FR-004** : une bibliothèque inchangée ne produit **aucune** transaction d'écriture de `src_asset` ni de `src_file_obs` pendant le parcours ; les observations du catalogue ne sont donc pas réveillées par la découverte.
- **FR-005** : progression : `found` compte les photos parcourues (Edge Cases) ; la fréquence des rappels reste bornée (pas un rappel par photo sur le thread principal).
- **FR-006** : couples JPEG + DNG (Q3, mesure : 5,9 s pour Librairie_Amateur). Les faits lus dans les fichiers ne sont pas enregistrés, mais le **verdict** l'est (`cull_capture_pair`). Un groupe dont **tous les membres sont inchangés** depuis le dernier calcul complet garde son verdict sans rouvrir de fichier : couple formé sur les mêmes photos, liens à nul (contredit), ou aucune ligne (jamais formé) (`CapturePairing.keepsStoredVerdict`). Tout groupe avec un membre nouveau, modifié ou disparu est relu et recalculé comme avant.
- **FR-006 bis** : rien d'ajouté, de modifié ni de retiré pendant une découverte complète, et aucun calcul en retard : le recalcul des couples est sauté (1,05 s mesurée pour Librairie sans fichier ouvert).
- **FR-006 ter** : « calcul en retard » : chaque lot écrit par `upsertPhotos` marque, **dans sa transaction**, les couples de la bibliothèque à recalculer (`cull_catalog_meta`, clé `capture_pairs_pending.<id>`). Le marqueur est levé après le recalcul d'une découverte complète. Une découverte arrêtée, en erreur, sur un autre volume ou sur un dossier suspect le laisse : la découverte complète suivante recalcule alors **tous** les couples. Sans lui, des photos écrites par une découverte inachevée sembleraient inchangées et leurs couples ne seraient jamais formés.
- **FR-007** : aucun changement de schéma, aucune migration ; aucune écriture dans un fichier image, ni dans `dk_*`, `ai_*`, `cull_*` autre que ce que la découverte écrit déjà, plus le marqueur technique de FR-006 ter dans `cull_catalog_meta` (table existante).
- **FR-007 bis** (défaut trouvé par la passe complète) : quand une bibliothèque revient en ligne, le catalogue remet ses photos « indisponibles » à `present` **sans les rouvrir** (`Catalog.apply(state: .online)`, d'avant la 084). Une image illisible serait alors vue lisible à tort. Ce passage pose donc un marqueur (`cull_catalog_meta`, clé `revalidate_states.<id>`, seulement si des photos ont changé d'état) ; la découverte suivante rouvre chaque fichier, puis lève le marqueur si son parcours est allé au bout sans dossier illisible. Coût : celui d'avant la 084, une fois, après un disque rebranché.
- **FR-008** (Q4) : « Actualiser » relit les métadonnées de toutes les photos (`photosNeedingKeywordRead(rereadAll:)`, `KeywordIndexing.run(… rereadAll:)`), en plus de rouvrir chaque fichier et de recalculer tous les couples. L'ouverture et « Réessayer » gardent la règle « taille et date ».

## Tests

- **CT** (code actuel, verts avant la slice) : nouvelle photo, photo modifiée, photo supprimée, renommée (rapprochement), remplacée au même chemin, `unreadable` inchangée puis « Actualiser » : mêmes résultats en base avant et après la slice.
- **T-NoOpen** : un `ImageReadabilityChecking` injecté (compteur) : zéro appel sur une bibliothèque inchangée, illisibles compris ; un appel par fichier ajouté ou modifié ; un appel par fichier avec « Actualiser ».
- **T-Pairs** : verdict « couple » et verdict « contredit » gardés sans fichier ouvert quand les membres sont stables ; un membre changé fait relire le groupe ; un nouveau couple est formé ; des photos écrites par une découverte inachevée (dossier suspect) ont leur couple formé à la découverte complète suivante (FR-006 ter).
- **T-Reread** (US4) : mots-clés changés à taille et date égales : non relus à l'ouverture, relus par « Actualiser » ; le modèle demande `rereadAll` à ⌘R seulement ; bilan d'« Actualiser » = toutes les photos.
- **T-NoWrite** : bibliothèque inchangée : `src_asset` et `src_file_obs` intacts (contenu et nombre de transactions via une observation de test qui ne se réveille pas).
- **T-Replace** : même chemin, même taille et date, autre numéro de fichier (observateur factice) : remplacement R13 comme avant.
- **T-Progress** : `found` atteint le nombre de photos sur une bibliothèque inchangée.
- **SC-002 mutations** : comparer sans la date ; comparer sans la taille ; ne jamais rouvrir les `unreadable` à « Actualiser » ; sauter l'observation des photos inchangées ; ne plus écrire une photo modifiée.
- **Mesures** (tests opt-in, copie du catalogue, refus de `~/Library/Containers/`, comme la 083) :
  - **M-Avant**, avant toute modification : durée de `LibraryDiscovery.runReporting` sur Librairie et Librairie_Amateur, décomposée en parcours, ouverture ImageIO, écriture, rapprochement et couples. Répond aux deux coûts « probables » de la Mesure et à FR-006.
  - **M-Après** : même mesure après la slice.
  - La copie du catalogue doit n'avoir **aucune écriture de fichier en attente** (`pendingFileWrites` vide pour la bibliothèque) ; sinon la mesure refuse de tourner, pour que la reprise d'écriture ne touche jamais un original.

## Success Criteria *(mandatory)*

- **SC-001** : Librairie inchangée : découverte complète (parcours, rapprochement, couples) **sous 2 s** cache chaud, mesurée sur copie ; Librairie_Amateur sous 1 s. Mesure M-Après aussi disque hors cache (cas réel, demande de l'auteur). Chiffres d'avant et d'après dans `verification.md`.
- **SC-002** : mutations détectées.
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : validation manuelle : passer de Librairie à Librairie_Amateur et retour ; l'exploration ne dure que le temps du parcours ; décisions, notes, collections et filtre de date identiques ; ajouter une copie d'une photo dans un dossier de Librairie_Amateur puis rouvrir : elle apparaît.

## Hors périmètre

- Lecture des métadonnées (`KeywordIndexer`), synchronisation des décisions digiKam (`PickSyncIndexer`) et analyse sémantique : déjà incrémentales ; seule la mesure dira si l'une d'elles pèse encore à l'ouverture.
- Surveillance du dossier en continu (FSEvents) pour éviter tout parcours.
- Paralléliser le parcours ou l'ouverture ImageIO.
- Débloquer la recherche par contenu **pendant** le parcours.

## Questions à l'auteur

- **Q1** : une photo `unreadable` inchangée n'est rouverte qu'à « Actualiser » (⌘R), pas à l'ouverture. Proposition : oui (même règle que la relecture des métadonnées, `retryUnreadable`).
- **Q2** : une image abîmée sans changement de taille ni de date n'est plus détectée à l'ouverture (US3.3). Proposition : accepter.
- **Q3** : couples JPEG + DNG : traités dans cette slice si la mesure M-Avant montre un coût de plus d'une seconde et que les faits déjà enregistrés suffisent ; sinon, noté dans le suivi pour une slice à part. Proposition : oui.
- **Q4** : relecture complète forcée pour les fichiers modifiés par un outil qui garde la date. Tranchée par l'auteur : ⌘R la fait (FR-008).

## Décisions de l'auteur (2026-12-17)

- **Q1** : oui, une photo illisible et inchangée n'est revérifiée qu'avec ⌘R.
- **Q2** : oui, accepté.
- **Q3** : oui, couples traités dans cette slice si la mesure montre plus d'1 s et que les données enregistrées suffisent ; sinon slice à part.
- Point « métadonnées changées sans changement de date » : le risque existait avant la 084 pour `src_meta` ; ⌘R ne forçait pas de relecture complète. L'auteur demande qu'il le fasse : FR-008, US4.
- Mesure M-Avant validée ; deux ajouts : garder le verdict des couples quand les deux membres sont inchangés (FR-006) et sauter le recalcul des couples quand rien n'a été ajouté, modifié ou retiré (FR-006 bis).
- Mesure M-Après sur disque hors cache (cas réel).
