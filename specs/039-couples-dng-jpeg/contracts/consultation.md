# Contrat : consultation

## Représentation

Au premier affichage d’une session, et après recréation du modèle, `BrowseEntry.consulted` d’un couple est le JPEG. « Voir le JPEG » et « Voir le DNG » changent le fichier consulté sans changer `BrowseEntry.identity` ni la prise sélectionnée.

Le libellé visible dit « JPEG » ou « DNG », selon le fichier ouvert, dans l’inspecteur, la vue agrandie et la comparaison.

## Inspecteur

Pour une entrée seule, l’inspecteur reste celui déjà livré.

Pour un couple, sans ajouter une cinquième ligne permanente à l’inspecteur compact :

- le badge « DNG + JPG » ;
- les deux noms de fichiers ;
- le format et la disponibilité de chacun (`present`, illisible, indisponible, manquant) ;
- le format réellement consulté ;
- « Voir le JPEG », « Voir le DNG », « Afficher séparément ».

Quand `Couple.separated = 1` et que le candidat est encore éligible, chaque fichier du couple offre « Revenir au regroupement ».

## Échec du DNG

Si le fichier DNG ne produit pas d’image, « Voir le DNG », la vue agrandie et la comparaison montrent l’échec de ce fichier. L’image du JPEG n’y est pas utilisée. Le parcours groupé peut continuer à montrer le JPEG, avec le libellé JPEG.

Un DNG illisible reste dans la grille. Son état est celui d’un fichier illisible déjà livré, plus le badge si le couple est groupé.

## Ce qui n’est pas promis

Le libellé « DNG » signifie que le fichier ouvert est le DNG. Il ne promet pas un rendu développé du négatif. Un aperçu que le système tire du fichier DNG reste une consultation du DNG, pas du JPEG voisin. La qualité sur un vrai appareil se vérifie à part ([quickstart.md](../quickstart.md)).

## Accessibilité

Le badge, le format consulté et l’échec de décodage ont un libellé accessible, pas seulement une couleur. Les trois commandes ont un nom accessible égal à leur titre visible.
