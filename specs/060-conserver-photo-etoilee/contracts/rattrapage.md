# Contrat: rattrapage

## Commande

Menu Fichier : « Conserver les photos déjà étoilées… ». Désactivée lorsqu'aucune bibliothèque n'est visible. Absente du démarrage et de l'installation.

## Avant confirmation

`starKeepCatchUpCounts()` lit les bibliothèques `hidden = 0`, dans l'ordre du nom, et compte les photos admissibles. L'alerte affiche ce nombre pour chaque bibliothèque visible.

Si le total est zéro, le texte le dit, le bouton est OK, et rien n'est écrit.

Sinon le texte rappelle que seules les photos sans décision, à note connue de 1 à 5, passent à Conservée, et que les notes et les fichiers ne changent pas. Boutons : Conserver, Annuler.

## Écriture

`applyStarKeepCatchUp()` recalcule les photos admissibles dans la transaction d'écriture. Elle pose `keep` et ne modifie aucune note, aucun original, aucun sidecar, aucune ligne `cull_pick_sync`. Elle ne demande pas d'autorisation et n'arme pas la file des décisions.

Une photo décidée entre le décompte et l'écriture n'est plus admissible. Une seconde exécution, les critères n'étant plus remplis, change zéro photo.

Si des photos ont changé, la révision d'annulation de groupe avance, comme après une autre écriture de décision : une annulation de notation encore proposée ne s'applique plus.
