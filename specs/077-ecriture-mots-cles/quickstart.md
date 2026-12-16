# Quickstart : contrôle manuel de 077

Sur des **copies** seulement. Cette slice ne change aucun comportement. Le contrôle vérifie que l'écriture des mots-clés dans les fichiers marche comme avant.

## Préparation

1. Copier quelques JPEG dans un dossier jetable, par exemple `~/Desktop/culling-077/`.
2. Lancer l'application isolée : `./Scripts/run-app.sh --isolated`.

## Les 4 étapes

1. **Activation** : ajouter le dossier jetable, sélectionner une photo, ouvrir le sélecteur de mots-clés et ajouter un mot-clé. Le dialogue d'activation a le même texte ; accepter.
2. **Fichier** : le bilan dit « 1 écrits, 0 en attente, 0 en échec. ». Avec `exiftool -XMP-dc:Subject` sur la copie, le mot-clé est là.
3. **Groupe** : sélectionner deux photos et ajouter un autre mot-clé. Le bilan compte les deux ; les deux copies le portent.
4. **Refus** : sur une autre bibliothèque de copies, ajouter un mot-clé et refuser l'activation. L'association reste dans Culling, le fichier n'est pas modifié, la demande ne revient pas au mot-clé suivant.

## Hors contrôle (couvert par les tests)

- Ajouts rapides, dont un répété : `KeywordWriteActivationTests.testQuickAddsWriteEachKeywordOnceAndLeaveTheOtherPhoto`.
- Désactivation en cours de passe, reprise après redémarrage : `KeywordWriteActivationTests`.
