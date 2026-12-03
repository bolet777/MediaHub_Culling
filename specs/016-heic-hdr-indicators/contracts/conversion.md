# Contrat : rendu d'analyse r2

Branché le 2026-12-03, slice close le même jour. Il ne remplace pas les identifiants JPEG, PNG, ni ceux des HEIC ou HEIF fixes déjà admis. Une version de système absente de la liste essayée refuse avant le décodage. La liste est `AnalysisRenderPolicy` ; l'étendre ne change pas les formules. Aujourd'hui elle contient seulement macOS 26.7.3. Cette extension, avant diffusion ou mise à niveau du système, est un suivi non commencé.

La sonde v1, qui posait la luminance à faux et fermait les nombres dès qu'une carte était présente, reste un constat antérieur. Ce n'est plus l'objectif.

## Entrée

Image fixe dont le type décodé est `public.heic` ou `public.heif`, et dont le conteneur contient une seule image. Plusieurs images s'arrêtent avant le rendu : ce n'est pas appelé une séquence sans un fait de groupe. L'index documenté pour une image HEIF est `CGImageSourceGetPrimaryImageIndex`. Il n'est pas utilisé pour produire des nombres tant que les autres images du conteneur n'ont pas un rôle établi.

Une profondeur absente ou illisible, une carte indéterminée, un type absent, une orientation illisible ou une source incomplète s'arrêtent avant, sans nombre. Une carte seulement présente ne s'arrête pas.

## Options demandées

Elles sont inscrites dans l'identifiant, avec la version de macOS. Les demander ne prouve pas qu'ImageIO les a appliquées.

- vignette toujours créée, grand côté 1 600 ;
- orientation par la vignette, une seule fois ;
- flottants refusés ;
- demande de décodage SDR ;
- élargissement vers le HDR non demandé ;
- correction de luminance fondée sur la carte : demandée vraie lorsque la clé existe. Sur le système observé, elle existe. La branche sans clé, documentée pour macOS 14, n'a pas été exécutée.

Le dessin suivant est un contexte sRGB, 8 bits, fond blanc, sans interpolation et sans second redressement. `CISystemToneMap`, `CIToneMapHeadroom`, `kCIImageToneMapHDRtoSDR` et `imageByApplyingGainMap` ne font pas partie de cette chaîne.

## Sortie acceptée

Le bitmap ImageIO, avant le dessin, a 8 bits par composante, aucune composante flottante, et pas de transfert Rec. 2100. Le dessin produit alors le seul tampon lu par la formule déjà livrée. Les quatre nombres portent l'identifiant r2 du système qui a rendu. Ils décrivent ce tampon, pas une scène HDR.

## Sortie refusée

Tout autre bitmap : aucun nombre. Le message est celui de la cause, dans [messages.md](messages.md). Une profondeur annoncée au-dessus de 8 bits qui reste au-dessus de 8 bits après la demande en fait partie. H2 est dans ce cas pour cette livraison.

## Environnement

L'identifiant contient la version de macOS parce que le rendu peut en dépendre. Deux passages identiques sur une machine n'établissent pas l'égalité avec une autre version, ni avec une autre machine. Le build observé est écrit dans le compte rendu ; il n'est pas réutilisé comme preuve pour un autre build.

## Ce qui ne bouge pas

Les octets du fichier. Les décisions. Les appartenances. La tenue d'un échec déjà enregistré pour le même fichier : pas de nouvel essai automatique. Le bouton explicite peut relire.
