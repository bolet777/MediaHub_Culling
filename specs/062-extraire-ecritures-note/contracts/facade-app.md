# Contrat : façade entre l’application et le coordinateur de notes

## Principe

`NoteWriteCoordinator` possède la file et la tâche. Il ne possède ni les notes affichées, ni les accords, ni les vues. La façade est interne au module. Elle n’est pas une API publique et elle n’est pas un coordinateur générique de métadonnées.

## Création

`AppModel` crée un coordinateur lorsque son catalogue s’ouvre, et le conserve pour sa durée de vie. Il reçoit :

- le `Catalog` déjà ouvert ;
- l’accès bibliothèque déjà ouvert ;
- l’observateur de fichiers déjà utilisé pour l’identité légère ;
- le dossier de sauvegarde déjà calculé ;
- une fermeture de résultat ;
- une fermeture d’activité de la tâche.

Les fermetures capturent `AppModel` faiblement.

## Entrées de l’application

L’application appelle le coordinateur seulement depuis un geste ou une reprise déjà existants :

- déposer une écriture ou une restauration ;
- retirer une écriture pas commencée ;
- abandonner les écritures pas commencées d’une liste de photos, ce qui avance leur époque ;
- demander si une photo est en cours, en attente, ou déjà engagée pour la même valeur ;
- lister les écritures de notes encore présentes pour une bibliothèque, afin de désactiver ;
- arrêter à la fermeture de l’application.

L’application construit l’intention avec les données qu’elle a déjà. Le coordinateur ne parcourt pas `photos`, la sélection ni la portée.

## Sorties vers l’application

### Résultat

La fermeture reçoit le résultat, la cible et la valeur éventuelle. `AppModel` en tire uniquement :

- le message et le diagnostic visible ;
- l’enregistrement d’échec ou le souvenir d’une note pas encore écrite ;
- le décompte du bilan de groupe ou de couple ;
- l’effacement du message quand le résultat est un succès hors groupe.

### Activité

La fermeture reçoit le démarrage d’une tâche, qui incrémente `fileWriteLaunches` et pose `fileWriteInFlight`, puis l’inactivité, qui retire `fileWriteInFlight`. Ces deux propriétés restent celles que les tests et l’interface lisent déjà.

## Effets qui restent dans l’application

- choisir le dossier, refuser un mauvais dossier, reconnaître un signet inutilisable ;
- activer ou désactiver les notes, les décisions et les mots-clés, chacun à part ;
- préparer l’accès avant le premier dépôt, y compris la reprise des notes en attente après un accord ;
- traduire les messages et publier le bilan par membre d’un couple ;
- enregistrer la note locale, la note lue et l’état d’écriture par les observations catalogue existantes ;
- rendre le focus à la grille aux moments où c’est déjà le cas.

## Effets interdits

- donner `AppModel` au coordinateur ;
- faire observer le coordinateur par une vue SwiftUI ou AppKit ;
- vider la file ou avancer les époques dans `select(libraryID:)` ;
- élargir en bloc les membres privés d’`AppModel` pour qu’un autre fichier les lise ;
- déplacer `RatingFileWrite`, la file de décisions ou la file de mots-clés ;
- ajouter une publication observable pour la file elle-même.

## Rétention

`AppModel` possède le coordinateur. Les fermetures ne possèdent pas `AppModel`. `shutDown()` annule la tâche de notes puis celle des décisions, comme la fermeture le fait déjà dans cet ordre.
