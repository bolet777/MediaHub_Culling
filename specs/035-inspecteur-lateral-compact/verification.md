# Vérification — Inspecteur latéral compact (slice 035)

Date : 2026-12-07. État : **implémentée, non validée à la main**.

Correction du 2026-12-07, après la première livraison : sans photo sélectionnée, la colonne de droite et son séparateur sont absents. Le message « Aucune photo sélectionnée », « Lire les indicateurs » et « Calculer à la sélection » ne restent pas à l’écran. L’inspecteur revient avec une sélection, y compris une photo indisponible, et garde la largeur de 340 pt, les sections dépliées et la préférence de calcul. Le dépliage est porté par la fenêtre. Filtre `InspectorVisibilityTests|InspectorFoldTests|PeopleLayoutTests|ManualCollectionLayoutTests|CollectionLayoutTests|KeywordLayoutTests|InspectorLayoutTests|TechnicalReadingLayoutTests|SelectionLayoutTests|CompareLayoutTests|InspectorSnapshotTests` : **43 tests, 0 échec, 1 ignoré** (`InspectorSnapshotTests`, sans `CULLING_INSPECTOR_SNAPSHOT`). Passe complète non relancée. Parcours dans la fenêtre réelle non fait.

La première livraison n’avait ni commit, ni push, ni installation dans `/Applications`. `Scripts/run-app.sh`, `Scripts/install-app.sh`, `Sources/MediaHubCulling/Theme.swift`, `Sources/CullingCore/`, `Sources/MediaHubCulling/DecisionPanel.swift`, `Sources/MediaHubCulling/GroupActionPanel.swift`, `Sources/MediaHubCulling/PhotoComparison.swift` et `Sources/MediaHubCulling/PhotoGrid.swift` n’ont pas de diff.

Analyse de cohérence, avant le code : les exigences FR-001 à FR-016 et les critères SC-001 à SC-008 sont couverts par les dix-huit tâches. Aucun conflit avec la constitution. Le titre « Détails techniques » et la disparition de la carte s’écartent du contrat de la slice 017, qui figeait « Indicateurs techniques » et la carte. Cet écart est voulu par cette slice. Le calcul, « Détails du calcul », les phrases des boutons et le résumé de comparaison restent.

Réserves de clôture, non levées :

- Le parcours réel de `quickstart.md` n’a pas été exécuté. Les huit essais visuels restent non cochés.
- VoiceOver n’a pas été exécuté.
- L’anneau de focus cuivre n’a pas été vu : hors écran, Tab et le cycle de vues AppKit ne mettent pas `@FocusState` à « focalisé ».
- La reprise après relance du processus n’a pas été essayée. L’état part fermé en mémoire et n’est pas écrit.

Deux choses ne doivent pas être confondues :

- Les cases de `checklists/requirements.md` sont une relecture des exigences. Une case cochée ne dit pas qu’un essai a été exécuté.
- Les essais réellement exécutés sont ceux des sections 1 et 2. La section 3 liste ce qui reste à faire.

## 1. Compilation et tests automatisés

| Commande | Résultat |
| --- | --- |
| `swift build` (racine, `Package.swift`) | `Build complete` |
| Filtre `InspectorSummaryTests`, `InspectorFoldTests`, `InspectorLayoutTests`, `PeopleLayoutTests/testThePanelWithAPhotoOfFortyOneLongNamesKeepsTheLayout`, `TechnicalReadingLayoutTests` | **15 tests, 0 échec** (18,3 s) |
| `swift test` (une passe complète, après ce filtre) | **0 échec**. `MediaHubCullingTests` 752 exécutés (10 ignorés), `CullingMediaTests` 573 (46 ignorés), `CullingCoreTests` 387. Les ignorés comprennent `InspectorSnapshotTests`, lancé seulement avec `CULLING_INSPECTOR_SNAPSHOT` |

| Fichier | Ce que l’essai a montré |
| --- | --- |
| `InspectorSummaryTests` | Le calcul des pastilles est pur : six largeurs en gardent deux et un « +N », tout tient sans « +N », un libellé plus large que le créneau reste visible, l’ordre d’entrée est gardé |
| `InspectorFoldTests` | Les cinq booléens partent fermés et s’inversent seuls. Le détail du calcul reste ouvert si la section technique se ferme. Les compteurs ne prétendent pas 0 pendant une lecture à venir, non lue ou incomplète. Dix bascules et trois changements de photo laissent la décision, la note et les appartenances inchangées. Sans photo, Mots-clés, Collections et Personnes sont absents et les commandes techniques restent. À deux photos, la ligne Collections est absente et le menu groupé « Ajouter la sélection à une collection… » reste |
| `InspectorLayoutTests` | Quatre en-têtes de même hauteur, colonne 340 pt, titre « Détails techniques », plus de carte. Lignes fermées sans les trois phrases vides. « +N » ouvre les mots-clés. Une pastille filtre sans déplier. « + » ouvre le sélecteur manuel et laisse la section fermée. « Tirages » déjà contenante est inactive. « Nouvelle collection… » est là. « Ajouter un mot-clé » et « Associer une personne » sont absents. « + » et « +N » font au moins 28 × 28 pt. Le mot-clé long et le nom long restent dans la colonne. La grille garde le focus au changement de photo. Le bouton d’étoile refuse d’être premier répondeur |
| `PeopleLayoutTests` (41 noms) | Section fermée, le document d’aperçu n’allonge pas. Section ouverte, les 41 noms allongent le document au-delà du seuil déjà écrit (`un nom + 40 × 20 pt`) et le panneau défile. Le clic vise le titre, pas le milieu de la ligne |
| `TechnicalReadingLayoutTests` | Les plafonds de largeur déjà tenus passent encore. Ils n’ont pas été abaissés |

## 2. Ce qui a été regardé

Captures de la fenêtre synthétique 1 020 × 640 (`makeKeyAndOrderFront`, bitmap puis `screencapture -l` si le fichier est plus riche). Bibliothèque temporaire de trois JPEG, aucun catalogue personnel, `Scripts/run-app.sh` non lancé. Ce ne sont pas les essais de la section 3. Fichiers dans `captures/` :

- `ferme-vide.png` : quatre lignes fermées. Détails techniques sans résumé. Mots-clés sans phrase. Collections 0 et « + ». Personnes 0, sans « + ».
- `ferme-rempli.png` : pastilles Lumière et Portrait. Collections 1 et « + ». Personnes 1.
- `ferme-plus-n.png` : une pastille tronquée et « +10 ». Collections 0 et « + ». Personnes 0.
- `ouvert-vide.png` : les quatre sections ouvertes. Mesures, « Aucun mot-clé », « Dans aucune collection. » et le « + » dans le contenu.
- `ouvert-rempli.png` : mesures, pastilles, collection Tirages, compteur de personnes.
- `etroit-long.png` : pastilles longues dans la colonne, nom « Anne-Claire de la Fontaine des Grands Boulevards » tronqué, « + » toujours sur la ligne Collections.
- `apres-changement.png` : après passage à `rempli.jpg`, Mots-clés et Collections restent ouverts, Détails techniques et Personnes restent fermés. Décision et note sont toujours au-dessus.

## 3. Essais non réalisés

Ces huit points de `quickstart.md` ne sont pas cochés :

1. Photo vide, lignes fermées, dans l’application lancée par `./Scripts/run-app.sh`.
2. Ouvrir puis refermer les quatre, et voir les phrases courtes quitter la ligne.
3. « +N » et une pastille, au clavier ou à la souris, sur une bibliothèque réelle.
4. Sélecteur de collections, collection intelligente absente, annulation de « Nouvelle collection… », ajout puis retrait sans changer la décision.
5. Trois photos avec deux sections ouvertes, puis relance : les quatre refermées.
6. Tab, anneau de focus visible, Espace ou Entrée sur « + » sans déplier.
7. Aucune photo, puis plusieurs photos, dans la fenêtre réelle.
8. Décision, étoiles, conflit de notes et passage à la photo suivante, refaits à la main.

VoiceOver, le rendu Retina jugé à l’œil et une photothèque réelle ne sont pas faits.
