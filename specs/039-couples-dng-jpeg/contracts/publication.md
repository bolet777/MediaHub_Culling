# Contrat : publication, filtres et cibles

## Entrée

`BrowseEntry.kind = couple` seulement si les deux membres sont dans le résultat courant et `Couple.separated = 0`.

Le résultat courant est l’intersection déjà livrée : vue (bibliothèque, période, personne, collection), recherche, et filtres (décision, étoiles, mot-clé, nom, format). Les formats d’une même catégorie restent en OU. Les catégories restent en ET.

Si un seul membre passe, `BrowseEntry.kind = single` pour celui-là. L’autre n’est pas une cible. La ligne `Couple` n’est pas effacée.

## Badge et ordre

L’entrée groupée montre « DNG + JPG », en plus du nom. Une entrée seule ne porte pas ce badge.

Le tri croissant place le couple à la position du chemin du JPEG. Le décroissant est l’inverse exact de la liste d’entrées.

## Compteur

| Résultat | Texte |
|---|---|
| Chaque entrée est un fichier, pas de filtre qui réduise | « n photos », comme aujourd’hui |
| Chaque entrée est un fichier, résultat plus petit que la bibliothèque | « n photos sur N », N = fichiers de la bibliothèque |
| Au moins un couple | « n prises de vue · m fichiers », puis « sur N » si N diffère de m |

n est le nombre d’entrées. m est le nombre de fichiers du résultat, avant regroupement visuel. Un couple compte une prise et deux fichiers. Aucun fichier n’est compté deux fois.

## Sélection

Sélectionner l’entrée groupée remplit `ActionTarget.photoIDs` avec les deux identités. L’identité stockée dans la sélection est celle du JPEG. Le DNG groupé n’est pas une seconde entrée sélectionnée.

⌘A sélectionne les entrées du résultat, puis la cible est l’union de leurs fichiers, sans doublon.

En affichage séparé, ou sur une entrée seule issue d’un filtre, la cible est le fichier de l’entrée.

Transitions, recalculées sur les entrées publiées :

- Regroupement, y compris « Revenir au regroupement » : si l’un ou l’autre membre était sélectionné, l’entrée groupée est sélectionnée et sa cible est les deux membres, parce que les deux sont dans le résultat. Sinon le couple n’est pas sélectionné.
- « Afficher séparément » : si le couple était sélectionné, les deux nouvelles entrées le sont et la principale reste le JPEG. Sinon aucune n’est ajoutée.
- Un filtre, une recherche, une période, une personne ou une collection qui ne garde qu’un membre : l’entrée restante reste sélectionnée si le couple l’était. L’identifiant exclu quitte la sélection et la cible. Il ne reste pas une cible implicite. Si le membre restant est le DNG, la sélection suit son identité. Si les deux sortent, cette sélection est vidée et aucune autre photo n’est choisie.
- « Voir le JPEG » et « Voir le DNG » ne changent ni l’entrée sélectionnée ni la cible.

Sans ces passages, le recalcul est l’intersection déjà livrée. Un changement de vue ne garde ensuite que la principale si elle est encore affichée.

Une action de note, de décision, de mot-clé, de collection ou de glisser utilise cette cible figée au déclenchement. Elle ne relit pas un membre écarté entre-temps pour l’y ajouter. Un membre disparu est annoncé, comme une photo disparue l’est déjà.

## Valeurs différentes

Si les deux membres n’ont pas la même note, la même décision ou les mêmes mots-clés, l’inspecteur du couple le montre comme une différence, avec le traitement déjà prévu pour une sélection multiple. Poser une nouvelle valeur sur l’entrée groupée écrit cette valeur sur les deux identités, dans Culling seulement à ce stade. Le regroupement lui-même n’écrit pas cette valeur.

## Collections et glisser

Déposer une entrée groupée sur une collection manuelle ajoute les deux identités, sans doublon si l’une est déjà membre. Une collection intelligente refuse le dépôt, comme aujourd’hui. Une collection qui ne contient qu’un des deux fichiers montre une entrée seule.

## Actions déjà destructives

Retirer d’une collection, oublier un membre introuvable, supprimer une collection, retirer une bibliothèque de la liste : la confirmation nomme les fichiers réellement visés. Aucune de ces actions ne supprime un fichier photo. Aucune commande nouvelle de suppression n’est ajoutée.
