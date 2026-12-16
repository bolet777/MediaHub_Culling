# Quickstart : contrôle manuel de 076

Sur des **copies** seulement. Cette slice ne change aucun comportement. Le contrôle vérifie que l'application se lance et que l'écriture des décisions dans les fichiers marche comme avant.

## Préparation

1. Copier quelques JPEG dans un dossier jetable, par exemple `~/Desktop/culling-076/`.
2. Lancer l'application isolée : `./Scripts/run-app.sh --isolated`.

## Les 4 étapes

1. **Lancement** : la fenêtre s'ouvre comme avant, avec la barre de titre, la barre latérale et la grille. Les dialogues d'activation ont toujours le même texte.
2. **Écrire une décision** : ajouter le dossier jetable et activer l'écriture des décisions quand l'application le demande. Conserver une photo, puis la rejeter. Avec digiKam ou `exiftool -XMP-digiKam:PickLabel`, la copie porte la dernière décision.
3. **Annuler** : ⌘Z. La décision précédente revient dans l'application et dans le fichier.
4. **Changer de bibliothèque** pendant une série de décisions, puis revenir : aucun message d'erreur, et la grille est cohérente.

## Hors contrôle (couvert par les tests)

- Plusieurs décisions rapides sur une photo : `PickWriteModelTests.testRapidDecisionsOnOnePhotoLeaveTheLastOneInTheFile`.
- Décision de groupe et annulation : `PickWriteModelTests`.
