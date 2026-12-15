# Contrat : intention immuable

## Principe

`AppModel` décide si un geste peut déposer une intention. `NoteWriteCoordinator` reçoit une valeur déjà figée. Il ne relit ni la sélection, ni les notes affichées, ni les dialogues.

## Contenu d’une écriture

- identité de la photo et de sa bibliothèque ;
- chemin relatif et racine canonique ;
- identité légère du fichier au geste : numéro, taille, date fine, taille et date catalogue ;
- valeur demandée : 1 à 5, ou absence ;
- époque de note capturée à ce dépôt ;
- droit considéré à ce dépôt : les notes étaient autorisées pour cette bibliothèque.

L’intention ne contient pas le condensat du fichier. Ce condensat continue d’être calculé seulement dans le travail détaché, après la correspondance légère.

## Contenu d’une restauration

- identité de la photo et de sa bibliothèque ;
- chemin relatif ;
- aucune valeur de note et aucune époque.

La façade ne dépose une restauration que dans les cas déjà prévus : sauvegarde vérifiée, ou écriture déjà en cours. Sinon elle demande le retrait de l’écriture pas commencée.

## Ce que le coordinateur fait au dépôt

- remplace l’intention en attente de la même photo ;
- ne dépose pas une écriture de même valeur si elle est déjà en attente ou déjà sortie de la file ;
- lance la tâche de drainage s’il n’y en a pas déjà une ;
- signale à la façade qu’une tâche vient de démarrer, pour les indicateurs existants.

## Relectures avant remplacement

Le droit figé et l’époque figée ne sont pas une autorisation suffisante.

1. Si l’époque courante diffère, le résultat est un abandon.
2. Si le fichier ou la ligne catalogue ne correspondent plus à l’identité figée, et qu’aucune décision écrite par l’application n’explique ce fichier, le résultat est un refus pour changement externe.
3. Après l’attente de la sonde d’essai, les deux contrôles sont refaits.
4. Si l’accord des notes n’est plus vrai dans le catalogue, le résultat est un abandon, et la façade se souvient que la note locale reste à écrire.
5. Seulement ensuite le remplacement des octets est tenté, hors du thread d’interface.

Une nouvelle note seule ne passe pas par l’abandon : elle redépose la valeur avec la même époque. Un groupe, son annulation, un abandon d’intention ou une désactivation avancent l’époque avant tout nouveau dépôt.

## Interdit

- construire l’intention dans une vue ;
- déclencher un dépôt depuis une observation, une ouverture, une actualisation ou un changement de sélection ;
- faire avancer l’époque lors d’un changement de bibliothèque ;
- élargir ce contrat aux décisions ou aux mots-clés.
