# Vérification : écrire en changeant les étoiles

**Date** : 2026-12-04. **Statut** : close. La validation manuelle est la section suivante. Elle est distincte des tests. Pas de nouvelle passe pour cette clôture. Pas de push.

## Tests

Passe complète du 2026-12-04 après ces corrections, statut 0, journal `/tmp/culling-022-review.log` : **1 434 tests** (MediaHubCullingTests 607, CullingMediaTests 485, CullingCoreTests 342), **43 ignorés**, 0 échec.

La passe précédente, `/tmp/culling-022-full.log`, **1 428 tests**, ne couvre pas ces corrections. Avant correction, les nouveaux essais échouaient : le JPEG remplacé recevait 4, l'écriture suspendue tournait sur le fil d'interface, le groupe et la reprise laissaient écrire l'ancienne note, le dossier accepté n'écrivait pas, et l'accès ou la lecture impossible ne laissaient pas d'échec sur la photo.

Les essais ajoutés pour cette revue, sur catalogues et JPEG temporaires :

- Un JPEG remplacé pendant que `FileActivitySerializer` retient l'écriture : les octets du nouveau fichier restent, la note locale reste, l'échec « fichier changé » est sur cette photo. Le condensat n'est pas pris sur le fichier de remplacement.
- Une écriture suspendue : le remplacement synchrone n'est pas sur le fil d'interface. Pendant l'attente, 2 puis 4 et un changement de sélection. Le fichier visé finit à 4, l'autre est intact, la file ne repart pas seule.
- Un groupe, son annulation, et une reprise pendant l'attente retirent l'écriture qui n'a pas encore remplacé les octets. Le groupe n'est pas écrit.
- Le panneau accepté pour le bon dossier écrit l'intention qui vient d'être autorisée. Un autre dossier, ou Annuler, laisse la note locale. Le signet de lecture n'est pas réécrit.
- Un accès refusé et un fichier illisible avant le remplacement laissent un échec sur cette photo. La note locale reste. La photo suivante n'efface pas cet échec et ne relance pas l'écriture.

## Validation manuelle, le 2026-12-04

Cyril confirme que les cinq contrôles passent. Cette confirmation est distincte des **1 434 tests** (43 ignorés, 0 échec) ci-dessus.

1. Le premier 4, après autorisation du bon dossier, est écrit dans le fichier.
2. Poser 2, puis 4, se fait sans nouvelle confirmation. Le fichier finit à 4.
3. Sans note retire l'étoile du fichier. La note locale reste.
4. Le PNG reste local.
5. Noter un groupe n'écrit aucun fichier.

Aucun autre essai n'est rapporté. La restauration suspendue, le HDR, les images auxiliaires et les originaux ne font pas partie de cette confirmation.

## Limites

JPEG dont la structure est prise en charge seulement. HEIC, PNG et les JPEG refusés par la préservation restent locaux. Le contrôle du PNG dit qu'il reste local ; il ne l'ouvre pas à l'écriture. Un seul SOS ne valide ni le HDR ni une image auxiliaire.

Un abandon, un groupe ou l'annulation du groupe empêche une écriture qui n'a pas encore remplacé les octets. Un remplacement déjà fait n'est pas défait par cet abandon. La restauration explicite remet la sauvegarde seulement si le fichier est encore celui qui a été écrit. Ce cas « déjà remplacé, puis abandon » n'est pas intercepté au milieu de `replaceItemAt` : le test de reprise après une écriture terminée laisse le fichier tel qu'il a été écrit. Cette restauration n'a pas été tenue suspendue, ni à la main ni dans un essai dédié.

La slice est close avec ces réserves.
