# Verification: Règle unique de relecture

## Passe complète (T010, 2026-12-15)

`./Scripts/test.sh full` : CullingCoreTests 502 (0 échec), MediaHubCullingTests 1209 (19 sautés, 0 échec), CullingMediaTests 797 (62 sautés, 1 échec). L'échec (`RatingMetadataReadTests`) attendait encore une note lue dans un fichier annexe ; test mis à jour, CullingMediaTests relancé seul : 797, 62 sautés, 0 échec. **Total : 2508 tests, 2427 réussis, 81 sautés, 0 échec.**

## Preuve par le contrôle C (062)

Une première version comparait la date du fichier à l'heure du geste. `testANewerNoteWrittenElsewhereWhileTheWriteIsHeldWins` l'a mise en défaut : la photo n'avait jamais été lue, Culling n'avait pas de note de référence et écrivait 4 ★ sur la note 1 ★ posée ailleurs. La règle finale compare l'identité du fichier au geste (voir [research.md](research.md)).

## Tests nouveaux

- `RatingSyncCatalogTests` : note locale en attente qui cède à un fichier qui bouge ; note écrite puis changée qui cède ; note locale qui reste si le fichier ne bouge pas ; effacement en attente qui cède ; propriété « jamais `conflict` » (SC-001) ; migration v21 ; annexe ignoré.
- `NotesWriteActivationTests` : note posée ailleurs pendant l'attente → gardée, adoptée, sans échec ni message (US2.2) ; autre changement pendant l'attente → gardé, note écrite (US2.1) ; changement ailleurs avant le geste → le geste est écrit (US2.3).
- `FileWriteModelTests` : fichier remplacé pendant l'attente → ses octets et sa note restent, sans échec ; annexe ni lu ni réécrit.
- `FileRatingRulesTests` : l'image l'emporte sur l'annexe ; un annexe illisible ne rend pas la note « à vérifier ».

## Tests mis à jour

`RatingSyncCatalogTests`, `FileRatingRulesTests`, `RatingMetadataReadTests`, `RelocationCatalogTests` et `PeriodIndexTests` (21 migrations), `NoteCompactStatusTests`, `InspectorNoteStatusTests`, `InspectorNoteMenuTests` (entrée réduite), `DecisionPresentationTests` (carte de différence retirée), `CoreModelL10nTests` (phrase de conflit retirée), `FileWriteModelTests`.

## Localisation

20 clés orphelines retirées (carte de différence, résolution, phrase de conflit, « Reprendre la note du fichier »). Aucune clé nouvelle.

## Reste

- `cull_rating_clear` et `cull_rating_sync` gardés (dernière note de fichier vue) ; fusion proposée pour l'audit.
- `MetadataReader.readSidecarRating` n'est plus appelé par l'application (testé seul).
- Mots-clés et personnes des fichiers annexes toujours lus (hors périmètre ; question à l'auteur).
- Restauration et sauvegarde inchangées (073).

## Contrôle manuel (T011)

Réussi le 2026-12-15 par l'auteur ([quickstart.md](quickstart.md), copies seulement).
