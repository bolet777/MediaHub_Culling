# Contrat : automatisme

Complète la lecture explicite. Ne change pas ses textes ni ses formules.

## Déclenchement

Photo principale seulement. Délai 400 ms. Interrupteur actif. Pas de lecture explicite en cours. La lecture de cette photo manque, ou elle est périmée (fichier ou identifiant de paramètres). Un échec du même fichier n'est pas un manque.

## Priorité

1. Lecture explicite du groupe (une à douze), y compris « Recalculer ».
2. Analyse automatique de la photo principale.

L'explicite annule l'automatique sans écrire la photo en vol. L'automatique n'annule pas l'explicite. Pendant l'explicite, l'attente automatique est vidée.

## Abandon

Photo plus principale, interrupteur coupé, changement de bibliothèque, comparaison qui change de volet actif avant la fin : pas d'écriture de la photo quittée.

## Vues

L'aperçu, la vue agrandie et le volet actif montrent la lecture de leur photo. Le volet inactif montre la sienne ou l'absence, sans seconde analyse.

## Relance

Les lignes du catalogue reviennent. Le travail en mémoire ne reprend pas. Si la photo principale a encore besoin d'une lecture et que l'interrupteur est actif, le délai repart après l'ouverture.
