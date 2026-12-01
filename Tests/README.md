# Tests

```bash
swift test                                  # tout
swift test --filter CullingCoreTests        # catalogue, identité, relancement, états
swift test --filter CullingMediaTests       # découverte, vignettes, aperçus
swift test --filter MediaHubCullingTests    # clavier de la grille, focus, aperçu, modèle
```

Les tests fabriquent leurs propres données (`Tests/Support/`) : images
synthétiques JPEG, PNG, HEIC, TIFF, GIF et WebP dans un dossier temporaire du
système, catalogue SQLite dans un autre dossier temporaire. Ils ne lisent
aucune bibliothèque, image, sidecar ni catalogue réels et ne touchent ni
MediaHub, ni Timeline, ni Facet. Chaque test supprime ses dossiers.

| Fichier | Vérifie |
|---|---|
| `CullingMediaTests/DiscoveryTests.swift` | découverte imbriquée, formats pris en charge, RAW et sidecars ignorés, fichier illisible, aucune écriture dans le dossier, annulation, reprise au relancement, dossier absent |
| `CullingMediaTests/PreviewImageTests.swift` | aperçu et nom de fichier, vingt demandes successives, annulation de la demande précédente |
| `CullingMediaTests/ThumbnailLoaderTests.swift` | vignette réduite, cache disque dans le dossier de cache, rien à côté des photos |
| `CullingCoreTests/LibraryIdentityTests.swift` | un même dossier ajouté deux fois reste une bibliothèque (chemins équivalents, NFC) |
| `CullingCoreTests/RelaunchTests.swift` | fermeture et réouverture du catalogue, signet conservé, seules `src_root` et `src_asset` existent |
| `CullingCoreTests/AvailabilityTests.swift` | transitions `online`, `missing`, `inaccessible` (double et signets réels), photos conservées |
| `MediaHubCullingTests/GridKeyboardTests.swift` | grille dans une fenêtre hors écran : focus à l'ouverture, après un jeton de focus, après un clic, après changement de bibliothèque ; flèches publiées sans délai ; vingt sélections successives sans annulation par une mise à jour du modèle ; arrivée de photos pendant la découverte |
| `MediaHubCullingTests/PreviewControllerTests.swift` | vingt sélections rapides avec décodages terminés dans le désordre : l'aperçu final est celui de la dernière sélection et aucune image n'est associée à une autre photo ; photo illisible ; bibliothèque hors ligne |
| `MediaHubCullingTests/AppModelFocusTests.swift` | le modèle demande le focus de la grille à l'ajout, au changement de bibliothèque, au retour du panneau (validé ou annulé) et au retour dans l'application |

Ce que ces tests ne couvrent pas : la sandbox, le vrai panneau de choix de
dossier, les vrais événements clavier et souris du système, le rendu, un
volume externe et les performances. Les tests de grille livrent les touches
directement au premier répondeur de la fenêtre ; un clic est simulé par la
sélection et son rappel. Ils se jugent à la main avec
[`specs/001-browse-library/quickstart.md`](../specs/001-browse-library/quickstart.md).
