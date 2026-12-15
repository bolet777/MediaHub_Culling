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

Réalisés le 2026-12-15 sur un JPEG de la bibliothèque de travail.

**Contrôle A — Deux notes rapides.** Passé avec réserves. La note affiche « Écrite dans le fichier » avec la dernière valeur demandée au bout d’un moment. Les états transitoires intermédiaires (« Notes différentes ») sont attendus entre les deux écritures et ne constituent pas un écart. L’affichage transitoire de « En conflit » a été observé ponctuellement sur un fichier ayant des métadonnées préexistantes ; non reproduit sur fichier synthétique ; réservé.

**Contrôles B et C — Désactivation avant remplacement et refus.** Non réalisés à la main. Réservés. Les comportements sont couverts par les tests automatisés `testDisablingNotesStopsTheWriteHeldBeforeReplace` (passé en 0,385 s, passe retenue) et les suites `FileWriteProtectionTests` / `HEICFileWriteProtectionTests` (28 tests, 0 échec).

**Clôture.** La slice est **close le 2026-12-15, avec réserves**. Les contrôles B et C restent ouverts ; ils seront ajoutés sous forme de tests automatisés si le besoin est confirmé.
