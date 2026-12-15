# Research: Règle unique de relecture

## 1. Où naît le conflit aujourd'hui

`RatingSyncRules.reconcile` (CullingCore) rend `conflict` dans trois cas : pas d'accord enregistré mais note de fichier qui a bougé pendant qu'une note locale diverge ; accord enregistré, note locale **et** note de fichier changées depuis ; note locale en attente (`pendingFileCode`) et note de fichier qui a encore bougé. La note de fichier seule qui change est déjà adoptée (`adopt`).

`DirectFileWriteExecution.write` refuse (`externalChange`, échec annoncé) tout fichier dont la taille, la date ou l'inode diffère de celle du clic, même si la note du fichier n'a pas changé.

## 2. Décisions

- **Relecture** : les trois cas `conflict` deviennent `adopt` (la note de fichier vue maintenant est la plus récente que Culling connaisse). Les jetons illisibles, contradictoires, rejetés ou non pris en charge gardent `hold` (inchangé).
- **Pas d'heure de clic à la relecture** : la date du fichier dans `src_asset` peut être en retard sur la lecture ; une règle par dates y serait fragile. La relecture adopte toujours une note de fichier qui a changé. Le cas « clic sur une note périmée, écriture désactivée » est accepté (spec, cas limites).
- **Écriture** : `DirectFileTarget` porte, en plus de l'identité légère du geste, la note de fichier connue au geste (`baseNoteCode`). L'identité du geste ne refuse plus l'écriture : elle dit seulement si le fichier a changé depuis. La note du fichier est relue dans la session d'écriture (`RatingFileWrite.relectureApplication`) ; l'identité actuelle sert au contrôle avant remplacement.
- **Pas d'heure de geste** : une première version comparait la date du fichier à l'heure du geste. Le contrôle C (062) l'a mise en défaut : une photo jamais lue n'a pas de note de référence, et Culling écrivait sur la note posée ailleurs. L'identité du geste suffit : fichier inchangé ⇒ le geste est le dernier changement ; fichier changé et note différente ou inconnue ⇒ la note du fichier est plus récente.
- **Écritures successives** : après une écriture réussie, l'intention en attente pour la même photo prend comme note de référence celle que Culling vient d'écrire (`rebasePendingWrite(writtenNoteCode:)`).
- **Abandon silencieux** : nouvelle issue `DirectFileOutcome.superseded(FileRatingRead)` ; l'application l'enregistre par `Catalog.adoptFileRatings`, qui adopte la note lisible même sans lecture précédente (`RatingSyncRules.adopting`).
- **Second essai** : `externalChange` rendu par la transaction (fichier changé entre préparation et remplacement) relance une fois la relecture et l'écriture.
- **Fichiers annexes** : `ExternalRatingRules.external(from:)` ne lit que l'image ; `sourcesContradict` disparaît ; les lecteurs (`DisplayedMetadataRead`, `KeywordIndexer`) ne lisent plus la note des annexes. Les mots-clés et personnes des annexes restent lus (hors périmètre, question ouverte).
- **Tables gardées** : `cull_rating_clear` et `cull_rating_sync` portent la dernière note de fichier vue ; c'est elle qui dit « a changé ». Les fusionner serait une migration de stockage sans effet visible : proposé pour l'audit.
- **Restauration et sauvegarde** : inchangées (073).
