# Plan — écrire en changeant les étoiles

**Statut**: close le 2026-12-04. Validation manuelle distincte des tests : [verification.md](verification.md). `rate` programme l'écriture d'un JPEG déjà autorisé. Le panneau accepté pour le bon dossier poursuit l'intention qui vient d'être posée. Annulation ou autre dossier : note locale seulement. `releaseNote` n'écrit pas. HEIC et PNG restent locaux.

## Ce qui est repris de la 021

JPEG dont la structure est déjà acceptée, sauvegarde hors du dossier, remplacement atomique, vérification par deux lectures de l'application, restauration qui n'écrase pas une modification externe, même identifiant de photo, signet d'écriture distinct. ExifTool reste hors du fonctionnement livré.

## File d'attente

Une file sérialisée, la même coordination que la découverte et l'indexation. Une écriture à la fois. La cible est copiée au geste : identifiant, dossier, chemin, état du catalogue, et identité légère du fichier (`stat`, pas le condensat). Avant le remplacement, cette référence est comparée à la photo actuelle du catalogue et au fichier. Au moindre écart, rien n'est écrit. La sélection peut bouger ensuite.

Pour une photo, une demande qui n'a pas encore remplacé les octets est remplacée par la dernière intention. Une écriture dont le remplacement a commencé va au bout. L'intention posée pendant cette écriture repart ensuite sur le fichier que cette écriture vient de produire, pas sur un fichier arrivé d'ailleurs. Un abandon, un groupe ou l'annulation du groupe retire les demandes concernées qui n'ont pas encore remplacé les octets. Ce retrait ne défait pas un remplacement déjà fait.

## Échec et annulation

L'échec est enregistré sur cette photo (`failed` et sa raison), y compris un accès ou une lecture impossible avant le remplacement. La photo suivante n'efface pas cette ligne. `cull_rating` et `cull_rating_clear` ne sont pas retirés par l'échec. Aucun essai ne repart tout seul. L'annulation retire la demande qui n'a pas encore remplacé les octets, ou restaure la sauvegarde de la dernière écriture vérifiée si le fichier est encore celui qui a été écrit.

## Autorisation

Le signet d'écriture déjà mémorisé sert pour les gestes suivants. S'il manque, le choix du dossier déjà parcouru est demandé. S'il est accepté pour ce dossier, l'intention figée du geste est écrite. Annuler ou choisir un autre dossier laisse la note locale. Le signet de lecture n'est pas réécrit.

## Formats

HEIC, PNG et les autres formats déjà refusés ne sont pas mis en file. La ligne garde « Ce format est refusé. » La note locale reste. Cette slice ne prépare pas de voie pour eux.

## Hors de cette slice

Pas de lot, pas d'écriture au lancement, pas de synchronisation du dossier, pas de sidecar. Le bouton « Écrire dans le fichier » de la 021 peut rester comme reprise manuelle. Il ne devient pas le seul chemin une fois cette slice livrée : le changement d'étoiles suffit pour un JPEG autorisé.
