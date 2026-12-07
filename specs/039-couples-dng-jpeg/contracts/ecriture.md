# Contrat : écriture par membre

Le DNG est hors écriture. Les accords de notes, de décisions et de mots-clés ne changent pas. Activer l’un n’active pas les autres. Aucun sidecar n’est créé ni modifié. Le regroupement, la séparation et le changement de représentation n’ouvrent aucun fichier en écriture.

## Qui peut être écrit

| Membre | Note | Décision `PickLabel` | Mot-clé |
|---|---|---|---|
| JPEG déjà pris en charge par la règle actuelle | comme aujourd’hui, si l’accord de cette catégorie existe | comme aujourd’hui, JPEG à un paquet XMP standard, si l’accord des décisions existe | comme aujourd’hui, si l’accord des mots-clés existe |
| DNG | jamais dans le fichier | jamais dans le fichier | jamais dans le fichier |
| JPEG refusé aujourd’hui (structure, format, conflit) | reste dans Culling, raison déjà livrée | inchangé | inchangé |

`dng` n’est pas ajouté aux extensions que ces trois écritures acceptent.

## Bilan

`WriteOutcome.members` a une ligne par fichier visé.

| Situation | Texte |
|---|---|
| JPEG écrit, DNG seulement dans Culling | « JPEG écrit · DNG : dans Culling uniquement » |
| JPEG refusé ou sans accord, DNG dans Culling | le refus déjà prévu pour le JPEG, puis « DNG : dans Culling uniquement » |
| Les deux seulement dans Culling | aucun des deux n’est dit écrit |

Le couple n’est pas dit « écrit » lorsque seul le JPEG l’est.

## Octets

Après une note, une décision, un mot-clé, un regroupement, une séparation, une découverte ou un relancement, l’empreinte du fichier DNG est celle d’avant. Aucun fichier nouveau n’apparaît à côté du couple. Un sidecar déjà présent n’est pas réécrit par cette slice.

Le JPEG écrit change seulement dans les limites de l’exception déjà en vigueur pour ce geste. Un JPEG qui aurait été écrit hors d’un couple l’est encore de la même façon.
