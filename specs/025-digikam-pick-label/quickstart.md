# Essai : décision dans l'image

Lancer `./Scripts/run-app.sh`. Utiliser une **copie** ou un dossier jetable, jamais les originaux.

1. Ouvrir une bibliothèque déjà triée. Les décisions sont là tout de suite. Une ligne « Vérification des décisions dans les images… » peut apparaître, puis disparaître. La grille reste utilisable.
2. Sur un JPEG, « Conserver ». Si le dossier n'est pas encore autorisé, « Enregistrer dans l'image » demande le même dossier. Relire le fichier dans digiKam : `PickLabel` vaut 3, les étoiles n'ont pas bougé.
3. Dans digiKam, passer la même photo à Rejeter (`1`), puis « Actualiser » ici. La photo devient Rejeter. Si les deux côtés ont divergé, le panneau montre les deux choix et « Voir » amène au conflit. Rien n'est tranché seul.
4. Une décision locale sans champ dans l'image reste. « Enregistrer dans l'image » l'écrit. « Sans décision » écrit `0`, il ne retire pas le champ.
5. Un PNG ou un HEIC dit que le format n'est pas modifié. Un échec d'écriture propose « Réessayer ».
