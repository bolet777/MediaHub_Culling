# Tasks: Écrire la note dans un HEIC

**Input**: `specs/023-heic-file-rating/` — spec, research, plan, contracts/preservation.md, quickstart

**Prerequisites**: 014, 016, 019, 021 et 022 sont closes pour ce qu'elles ont réellement prouvé. Aucune ne prouve une réécriture HEIC sûre. La 022 reste la file JPEG. Elle n'est pas branchée ici.

**Tests**: T001 à T007 sont exécutés le 2026-12-04. Une poursuite bornée, trois voies, est consignée dans [verification.md](verification.md), section « Poursuite bornée ». Aucune classe n'est acceptée. La sonde est ignorée sans `CULLING_HEIC_WRITE_PROBE=1`. T008 à T011 ne sont pas commencés.

**Organization**: US1 l'essai fabriqué, puis l'arrêt. US2 les copies autorisées, puis l'arrêt. L'intégration n'a pas de tâche exécutable.

**Résultat du 2026-12-04** : jalon synthétique terminé, aucune classe acceptée, fonction HEIC non livrée, chantier ouvert pour une reprise. Les quatre classes restent refusées, y compris après la poursuite bornée. `retrait-remplacement` obtient une absence réelle, lue par les deux lecteurs, et garde les payloads des images distinctes. Les marques de compatibilité changent, et cette voie ajoute trois champs IFD0. `balise-nulle` ne retire pas la note. `xmp-en-place` ne trouve pas de `xpacket` et n'édite pas. La carte de gain et le HEIF d'encodeur ne sont pas produits. T008 à T011 restent non exécutées. La sonde est opt-in : `CULLING_HEIC_WRITE_PROBE=1`.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup

**Purpose**: garder l'application hors de l'essai.

- [X] T001 Confirmer que `.specify/memory/constitution.md`, `Config/MediaHubCulling.entitlements` et la file de la 022 ne sont pas modifiés pour cet essai. Le HEIC reste refusé dans l'application. Fait le 2026-12-04 : `ecrire` rend `formatRefused`. Ces fichiers ne sont pas dans le diff.

## Phase 2: User Story 1 - Fichiers fabriqués (Priority: P1)

**Goal**: accepter ou refuser chaque classe sans toucher à l'application.

**Independent Test**: fichiers fabriqués dans un dossier temporaire. Compte rendu écrit. Aucune copie personnelle.

- [X] T002 [US1] Fabriquer, si l'encodeur du système le peut, quatre fichiers séparés : HEIC simple, HDR ou carte de gain, profondeur au-delà de 8 bits, plusieurs images ou HEIF. Une classe non produite est notée refusée. Elle n'est pas remplacée par une autre. Fait : simple, annonce 10 bits et deux images produits. Carte de gain et `public.heif` non produits, refusés.
- [X] T003 [US1] Avant toute écriture, inventorier pour chaque fichier le nombre d'images, le rôle de chacune, les octets compressés primaires et auxiliaires, la profondeur, l'orientation, la couleur, les mots-clés, les personnes et les métadonnées hors note. Si un de ces éléments ne se relève pas, la classe est refusée. Fait. Le second item des deux images n'a pas de rôle. La région MWG n'est pas vérifiable par le lecteur de l'application. Aucun auxiliaire de carte de gain.
- [X] T004 [US1] Tenter la pose, le remplacement et l'effacement avec un moyen déjà présent. Pas de téléchargement, pas d'installation, pas de conversion SDR, pas de réencodage. Si aucun moyen déjà présent ne préserve les octets, écrire que la voie est inconnue et refuser la classe. Fait sur la seule voie `CGImageDestinationCopyImageSource`. Pose et remplacement relus. Effacement : `kCFNull` refusé par `CGImageMetadataSetValueWithPath`. Limite de cette méthode, pas une impossibilité générale.
- [X] T005 [US1] Relire chaque résultat avec le lecteur de l'application et avec ExifTool 13.36 déjà installé, sans le mettre à jour. Deux lectures discordantes refusent la classe. Fait : les deux lecteurs concordent. Ils concordent aussi pour dire que l'effacement n'a pas abouti dans cette méthode.
- [X] T006 [US1] Comparer l'inventaire après écriture. Des pixels décodés identiques sont notés et ne font pas accepter la classe. Le contrat est `contracts/preservation.md`. Fait : les payloads `hvc1` de ces spécimens restent identiques pour 4 puis 2. Les offsets peuvent bouger. Les marques et les références `cdsc` sont relevées à part. Aucune classe n'est acceptée.
- [X] T007 [US1] Écrire le compte rendu : chaque classe acceptée ou refusée, et la comparaison qui a manqué. **Arrêt.** Ne pas modifier l'application, la constitution, les droits, ni la file. Fait : [verification.md](verification.md). Aucune classe acceptée. La poursuite bornée du même jour, section « Poursuite bornée », ne change pas ce résultat et n'ouvre pas T008.

## Phase 3: User Story 2 - Copies autorisées (Priority: P1)

**Goal**: refaire le contrat sur des copies, pour une classe acceptée en T007 seulement.

**Independent Test**: copies dans un dossier temporaire, désignées pour l'essai, supprimées ensuite.

- [ ] T008 [US2] Si T007 n'accepte aucune classe, écrire ce résultat et s'arrêter. Ne pas copier de HEIC pour continuer.
- [ ] T009 [US2] Pour chaque classe acceptée en T007, travailler sur des copies temporaires explicitement autorisées. Pas les originaux, pas le catalogue personnel, pas digiKam, pas Facet.
- [ ] T010 [US2] Refaire T003 à T006 sur ces copies. Une classe qui échoue redevient refusée.
- [ ] T011 [US2] Écrire le second compte rendu. **Arrêt.** Ne pas intégrer.

## Hors de cette liste

L'intégration n'a pas de case. Après T011, une slice ultérieure pourrait, pour une classe acceptée deux fois, amender la constitution puis réutiliser la file, l'autorisation mémorisée, la sauvegarde, la reprise et la restauration de la 022. Cette slice n'est pas décrite ici comme du travail à prendre. Les classes non acceptées restent refusées. Aucun sidecar ne les remplace.

## Notes

- `./Scripts/run-app.sh` reste la commande d'ouverture. Ces tâches ne la lancent pas.
- ExifTool est le second lecteur. Le retenir comme écriture livrée n'est pas décidé : licence aux conditions de Perl, outil hors du bundle.
- La voie sûre est inconnue au moment où ces cases sont écrites. T004 a le droit de le constater.
