# Data Model: Coordination des écritures de note

Aucun schéma, aucune table et aucun champ catalogue ne changent. Les noms ci-dessous décrivent les valeurs déjà utilisées, et qui les possède après l’extraction.

## Intention de note

Valeur immuable déposée par `AppModel`. Elle reprend `DirectFileWork.write`.

| Constituant | Rôle | Règle |
|---|---|---|
| Identité de photo | `assetID`, chemin relatif, bibliothèque | Ne change pas après le dépôt |
| Identité de fichier | racine, numéro de fichier, taille, date fine, état catalogue au geste | Sert au refus de changement externe et au rebase |
| Valeur | étoiles 1 à 5, ou absence pour « Sans note » | Dernière valeur en attente pour cette photo |
| Droit considéré | accord des notes au moment du dépôt | Ne remplace pas la relecture de l’accord avant remplacement |
| Époque | entier par photo, capturé au dépôt | Comparé à l’époque courante avant remplacement |

Une restauration est l’autre travail possible : identité de photo et de bibliothèque, sans valeur de note et sans époque. Elle ne retire pas une sauvegarde ; elle demande de la remettre.

## File

Possédée par `NoteWriteCoordinator`. Le type reste `DirectFileWriteQueue`.

| État | Cardinalité | Transition |
|---|---|---|
| En attente | une entrée par photo | Dépôt : remplace l’entrée de la même photo. Abandon d’écriture : retire seulement une entrée `write`. |
| En cours | une photo, ou aucune | Prise de la plus petite identité en attente quand rien n’est en cours. Fin : libère l’emplacement, même si le résultat est un abandon ou un refus. |
| Valeur en cours | une valeur par photo sortie de la file | Posée au début d’une écriture, retirée à la fin. Sert à ne pas redéposer la même valeur. |

L’ordre de prise est l’ordre croissant des identités de photo, comme aujourd’hui. Deux photos gardent chacune leur intention.

## Époque

`FileWriteEpochs`, possédé par le coordinateur. Un compteur par photo, lu aussi depuis le travail détaché.

| Événement | Effet |
|---|---|
| Nouvelle note d’une seule photo | Aucun. L’époque capturée reste celle du remplacement déjà engagé. |
| Désactivation des notes, abandon d’intention, groupe, annulation de groupe | Avance d’une unité les photos concernées, puis retrait des écritures pas commencées. |
| Changement de bibliothèque ou de portée | Aucun. |
| Fermeture de l’application | La tâche est annulée et la file est vidée. Les époques n’ont plus d’effet observable. |

Une époque différente au moment du remplacement produit `skipped`. Ce résultat ne pose pas d’échec.

## Résultat

`DirectFileOutcome`, inchangé.

| Cas | Quand | Suite dans la file | Suite dans l’application |
|---|---|---|---|
| `skipped` | Époque avancée, ou accord des notes retiré, avant le remplacement des octets | Aucun rebase | Aucun message, aucun enregistrement d’échec |
| `refused` | Refus avant l’appel d’écriture ou de restauration | Aucun rebase | Diagnostic et enregistrement d’échec sur la photo d’origine |
| `completed` sans échec | Remplacement ou restauration menés | Rebase de l’intention `write` encore en attente si l’identité correspond encore au fichier produit | Message d’échec effacé hors groupe ; bilan de membre si un groupe est ouvert |
| `completed` avec échec | Remplacement tenté puis refusé ou restauré selon les règles actuelles | Aucun rebase | Diagnostic, enregistrement, bilan de membre |

Le rebase ne s’applique que si l’intention en attente vise encore la même photo, la même bibliothèque, le même chemin et la même identité de fichier que le travail qui vient de finir. Un fichier arrivé d’ailleurs ne devient pas la cible.

## Faits qui restent dans l’application

Ces valeurs ne sont pas déplacées dans le coordinateur.

| Fait | Rôle conservé |
|---|---|
| Note locale et effacement explicite | Intention Culling, distincte du fichier |
| Note lue | Lecture du fichier ou du sidecar, distincte de l’intention |
| Enregistrement d’écriture | En attente, vérifié ou échoué, distinct des deux notes |
| Signet d’écriture | Capacité d’ouvrir le dossier, distincte de chaque accord |
| Accords notes, décisions, mots-clés | Trois choix mémorisés séparément |
| Diagnostic visible, grand livre, bilan de couple | Présentation appliquée à partir du résultat, par membre pour un couple |

## Indicateurs dérivés

`fileWriteInFlight` et `fileWriteLaunches` restent lisibles sur `AppModel`, avec le même sens : une tâche de drainage de notes est active, et combien de tâches ont été lancées. Le coordinateur est la source ; la façade recopie ces deux signaux. « En cours » et « en attente » pour la photo sélectionnée sont lus sur la file au moment de l’affichage, sans seconde copie de la file.

## Relations explicitement hors modèle

- La file de décisions et ses époques.
- La file de mots-clés.
- Les règles de `RatingFileWrite` et les octets écrits.
- La session de rapprochement et sa génération de contexte.
