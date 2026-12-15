# Contrat : résultat structuré

## Principe

`DirectFileWriteExecution` continue de produire `DirectFileOutcome`. Le coordinateur ne le réinterprète pas. Il met à jour sa file, puis remet le même résultat à la façade.

## Cas

### Abandon (`skipped`)

Produit quand l’époque a avancé ou quand l’accord des notes a été retiré avant le remplacement des octets.

- la file libère le travail en cours ;
- aucun rebase ;
- la façade ne pose ni message d’échec ni enregistrement d’échec ;
- les octets déjà remplacés par un travail antérieur restent.

### Refus (`refused`)

Produit avant l’appel qui remplace ou restaure les octets : accès, fichier absent, format déjà filtré par la façade, changement externe, lecture impossible, signet inutilisable.

- la file ne reprend pas une autre identité ;
- la façade enregistre l’échec sur la photo d’origine et montre le diagnostic déjà prévu ;
- un signet qui ne s’ouvre plus reste le marqueur interne actuel, pas un texte technique affiché ;
- dans un groupe, le membre est compté dans le bilan et le message individuel est omis, comme aujourd’hui.

### Terminé (`completed`)

Le remplacement ou la restauration a été tenté.

- sans échec : la façade retire le message d’échec hors groupe, et le coordinateur rebase l’écriture encore en attente de la même photo si l’identité de fichier correspond encore ;
- avec échec : la façade enregistre et annonce selon les règles actuelles, sans rebase ;
- le diagnostic technique éventuel reste associé à la photo d’origine ;
- la relecture qui décide du succès reste dans le chemin média actuel.

## Rebase

Le rebase est un effet de file, appliqué par le coordinateur.

Il reprend l’identité produite par cette écriture seulement si l’intention en attente vise encore la même photo, la même bibliothèque, le même chemin et la même identité de fichier que le travail terminé, et si cette identité est encore celle du fichier. Une modification externe n’est pas adoptée.

La façade reçoit l’identité produite dans le résultat, pour le diagnostic et l’enregistrement déjà assurés par l’exécution. Elle ne modifie pas la file.

## Fin de tâche

Quand la file n’a plus de travail et que la tâche se termine, le coordinateur signale l’inactivité. La façade remet `fileWriteInFlight` à faux. Si une intention a été déposée pendant la dernière fin de boucle, une nouvelle tâche peut démarrer, comme aujourd’hui, et le compteur de lancements suit ce démarrage.

Un résultat de la bibliothèque quittée ne devient pas la note locale, la note lue ni l’enregistrement affiché de la bibliothèque suivante. L’enregistrement catalogue reste celui de la photo citée dans l’intention.

## Interdit

- présenter un refus ou un abandon comme une note écrite ;
- appliquer le rebase à une autre photo ;
- laisser `AppModel` muter `pending` ou `active` ;
- créer un format de résultat parallèle pour les décisions ou les mots-clés.
