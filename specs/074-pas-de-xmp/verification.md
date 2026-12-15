# Vérification : Pas de XMP

## Mesure avant

Voir [research.md](research.md) : 73 `.xmp` rattachés dans le catalogue de l'auteur ; **67 photos** ont des mots-clés qui ne viennent que d'un `.xmp` (1 240 lignes, surtout `2025/04/`). Ces photos les perdront dans Culling à la prochaine lecture de la librairie. Les photos et les `.xmp` ne sont pas touchés.

## Tests rouges avant le changement (T001)

Les matrices de fixtures, passées en « image seule » avant tout changement du code, échouent sur le code d'avant : `KeywordIndexingTests.testEveryFixtureIsReadAsExpected` (16 échecs) et `PeopleIndexerTests.testEveryFixtureIsReadAsExpected`.

## Sabotage (T002)

Dans une copie jetable : la condition « une ligne `src_sidecar` rend la photo à relire » est retirée. Échouent :

- `NoSidecarReadTests.testAPhotoReadBefore074WithAnXMPIsReadOnceAndLosesItsXMPValues` (4 vérifications : pas de relecture, mot-clé et personne du `.xmp` restés) ;
- `KeywordCatalogTests.testAPhotoStillAttachedToAnXMPIsReadOnce`.

Copie supprimée ; dossier de travail inchangé.

## SC-001

`grep` dans `Sources` : plus de `readSidecar`, `SidecarMatcher`, `SidecarFile`, `SidecarObservation`, ni de test d'extension `"xmp"` dans la découverte. Les seuls `"xmp"` restants sont des préfixes d'espace de noms XMP dans les images.

## Passe complète (SC-004)

`./Scripts/test.sh full`, 2026-12-15 : **2 418 réussis, 82 sautés, 0 échec**. 15 tests de moins qu'en 073 : `SidecarMatchingTests` et les tests de lecture des `.xmp` sont retirés ; 3 tests sont ajoutés (`NoSidecarReadTests`, `KeywordCatalogTests.testAPhotoStillAttachedToAnXMPIsReadOnce`).

## Écarts

- Fixtures : les matrices gardent leurs `.xmp`, avec d'autres valeurs ; les valeurs attendues sont dans les images, ce qui garde les comptes des tests du modèle. Le GIF P29 perd « Éloïse » (2 → 1).
- Texte : le bilan d'actualisation dit « une image illisible » (fr, en) au lieu de « un fichier illisible (image ou sidecar) ».
- Démonstration des personnes (`PeopleLibraryFixtures.refreshForDemo`) : le nom « Sophie » est écrit dans l'image au lieu d'un `.xmp`.
- Restent, vides après relecture : `src_sidecar`, `in_sidecar`, les avis et libellés « sidecar », `src_file_rating.sidecar_*`, `KeywordWriteFailureKind.sidecarChanged`. Retrait dans une slice à part (migration).

## Contrôle manuel (T010)

Réussi le 2026-12-15 : l'auteur a fait les 5 étapes de [quickstart.md](quickstart.md) sur une copie.
