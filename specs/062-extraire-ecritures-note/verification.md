# Vérification : Extraire la coordination des écritures de note

Slice 062. Les essais automatiques et les contrôles manuels restent distincts. Données temporaires seulement.

## T001 — ligne de base avant extraction

Commande, le 2026-12-14, dépôt local, macOS :

```sh
swift test --filter 'FileWriteModelTests|NotesWriteActivationTests|FileWriteFreshnessTests|InspectorNoteGroupTests|GroupActionModelTests'
```

Résultat : **43 tests, 0 échec**.

| Suite | Tests |
|---|---|
| `FileWriteFreshnessTests` | 2 |
| `FileWriteModelTests` | 21 |
| `GroupActionModelTests` | 6 |
| `InspectorNoteGroupTests` | 4 |
| `NotesWriteActivationTests` | 10 |

Durée d’exécution des tests sélectionnés : environ 14,5 s, après compilation. Aucun original personnel. `FileWriteModelTests` comptait alors 21 tests, avant la caractérisation de bibliothèque.

## Extraction

`NoteWriteCoordinator` (`@MainActor`, non observable) possède la file, la valeur en cours, les époques de note et la tâche de drainage. Il est créé après l’ouverture du catalogue, avec le catalogue, l’accès, l’observateur vivant, le dossier de sauvegarde et trois fermetures à capture faible : résultat, activité, accord retiré avant le détachement. `AppModel` construit l’intention, applique le résultat visible et ne mute plus la file. Le changement de bibliothèque ne vide pas cette file et n’avance pas ces époques. La fermeture annule la tâche de notes, vide sa file, puis arrête les décisions. Aucun texte visible nouveau. Le fichier est au plafond 0 dans `Tests/Support/localization-literal-ceiling.json`. Le travail détaché de remplacement et de restauration est prioritaire utilisateur, pour ne pas rester derrière d’autres travaux une fois le geste demandé.

La caractérisation `testAnActiveScopeWithAPendingNoteWriteKeepsThatPhotoWhenTheLibraryChanges` a été vérifiée sur ce coordinateur : portée active, écriture retenue, autre bibliothèque, octets et notes de la seconde copie intacts, accord de la première conservé, note écrite sur la copie d’origine après relâchement.

## Filtre ciblé

Commande, le 2026-12-14, avant l’annotation de priorité du travail détaché. La passe complète ci-dessous rejoue ces suites après cette annotation.

```sh
swift test --filter 'FileWriteModelTests|NotesWriteActivationTests|FileWriteFreshnessTests|InspectorNoteGroupTests|GroupActionModelTests|FileWriteProtectionTests|HEICFileWriteProtectionTests|FileWriteIntegrationTests'
```

Résultat : **75 tests, 0 échec**.

| Suite | Tests |
|---|---|
| `FileWriteFreshnessTests` | 2 |
| `FileWriteModelTests` | 22 |
| `GroupActionModelTests` | 6 |
| `InspectorNoteGroupTests` | 4 |
| `NotesWriteActivationTests` | 10 |
| `FileWriteIntegrationTests` | 3 |
| `FileWriteProtectionTests` | 8 |
| `HEICFileWriteProtectionTests` | 20 |

`swift test --filter 'LocalizationLiteralCeilingTests|LocalizationCatalogTests'` : **10 tests, 0 échec** (8 catalogue, 2 plafonds).

## T026 — clôture automatique

```sh
swift build
./Scripts/test.sh full
```

Passe retenue, le 2026-12-14, journal `.build/test-profile-048-full-20261214-232943.log` : **2 313 réussis, 81 sautés, 0 échec**. Durée murale du script : 455 s. `swift build` préalable réussi. Données temporaires seulement.

Deux passes complètes antérieures le même soir n’ont pas été retenues :

- la première s’est arrêtée sur `testDisablingNotesStopsTheWriteHeldBeforeReplace`, dont l’attente de 8 s a expiré ;
- la deuxième, après la priorité du travail détaché, a vu ce test passer (0,483 s) et s’est arrêtée sur `testFakeAutoStartClockAdvances` (horloge factice : 85 au lieu de 50), hors de cette slice.

La passe retenue rejoue les deux et les voit passer, dont la désactivation avant remplacement en 0,385 s et la caractérisation de bibliothèque en 0,271 s.

## Contrôles manuels (clôture)

Réalisés le 2026-12-15 : A à la main, B et C par simulation automatisée.

**Contrôle A — Deux notes rapides.** Passé. La note affiche « Écrite dans le fichier » avec la dernière valeur demandée au bout d’un moment. Les états transitoires intermédiaires (« Notes différentes ») sont attendus entre les deux écritures et ne constituent pas un écart.

Écart de procédure : ce contrôle a été fait sur un **original** de la photothèque (`R0009894.JPG`), pas sur une copie comme l’exige le quickstart. Vérification en lecture seule, le 2026-12-15, contre la sauvegarde d’avant toute écriture de Culling : flux image sans métadonnées identique, vignette intégrée identique, EXIF/IPTC/MakerNotes identiques (seul `ThumbnailOffset` se décale avec l’insertion XMP), aucun sidecar créé, seul ajout `xmp:Rating`. **L’image est restée intacte.** La note présente dans le fichier est celle posée par l’utilisateur (2 ★, enregistrement `verified`, accord `synced`) ; elle est conservée telle quelle.

**« En conflit » — pas de régression.** L’affichage transitoire observé pendant le contrôle A a été comparé entre `3383282` (avant 062) et `90b4df5` (062) par une sonde temporaire, hors dépôt, sur deux copies de ce JPEG (sans note, avec note) : deux notes rapides 4 puis 2, directement et avec la première écriture retenue avant remplacement. 16 essais par version, aucun `ratingConflictText` observé des deux côtés ; fichier et note locale finissent à 2. Comportement identique avant et après 062. L’affichage observé dans l’application n’est pas reproduit au niveau du modèle ; il n’est pas attribué à 062.

**Contrôles B et C — Désactivation avant remplacement et refus.** Non réalisés à la main : jugés trop délicats à exécuter manuellement. Simulés le 2026-12-15 par une sonde temporaire, hors dépôt, sur des copies du même JPEG réel, avec le correctif ci-dessous :

- **B** : note 3 retenue avant remplacement, notes désactivées, relâchement → octets inchangés ; note 5 ensuite, notes désactivées → octets inchangés ; note locale 5, enregistrement `pending`, rien d’écrit dans le fichier.
- **C** : note 4 retenue avant remplacement, fichier modifié ailleurs (`exiftool -Rating=1`), relâchement → fichier identique à la version externe, enregistrement `failed` / `externalChange`, message d’erreur affiché, note locale 4 non présentée comme écrite.

Ces comportements restent aussi couverts par `testDisablingNotesStopsTheWriteHeldBeforeReplace` et les suites `FileWriteProtectionTests` / `HEICFileWriteProtectionTests`.

## Correctif de clôture — lecture du catalogue sur le fil d’interface

La revue a relevé que `NoteWriteCoordinator.performWrite` lisait `catalog.library(id:)` sur le fil principal, alors qu’avant 062 l’accord était lu dans `libraries` en mémoire. La lecture SQLite est supprimée : le coordinateur reçoit une fermeture `notesWriteEnabled` qui lit `libraries`, comme avant 062. La vérification hors du fil d’interface de `DirectFileWriteExecution` reste en place ; elle ne la remplace pas, car un accord retiré y donne `.skipped` alors que le coordinateur garde la note en attente (`rememberUnwritten`).

Passe après correctif, le 2026-12-15, journal `.build/test-profile-048-full-20261215-074548.log` : `swift build` réussi ; `./Scripts/test.sh full` : **2 313 réussis, 81 sautés, 0 échec** (CullingCore 492, CullingMedia 778 dont 62 sautés, MediaHubCulling 1 124 dont 19 sautés). Durée murale : 402 s. Données temporaires seulement.

**Clôture.** La slice est **close le 2026-12-15**. Contrôle A passé (sur un original, image intacte), B et C simulés, aucune régression « En conflit » attribuable à 062.
