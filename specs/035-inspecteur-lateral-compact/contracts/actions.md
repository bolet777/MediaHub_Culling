# Contrat : actions

Déplier ou replier ne sélectionne pas, ne décide pas, ne note pas, n’ajoute pas, ne retire pas, et n’écrit aucun fichier. Voir les transitions de [data-model.md](../data-model.md).

## Collections

Le « + » est présent sur l’en-tête, section ouverte ou fermée, dès que la ligne Collections est affichée. Libellé visible : « + ». Libellé accessible : « Ajouter à une collection ».

Il ouvre le sélecteur déjà livré :

- collections manuelles de la bibliothèque affichée, par nom ;
- une collection qui contient déjà la photo est marquée et inactive ;
- une collection intelligente n’est pas proposée ;
- « Nouvelle collection… » ouvre la feuille actuelle, qui ajoute la photo sélectionnée si le nom est accepté ;
- annuler la feuille ne crée rien.

Ce geste ne change pas `EtatDepliage.collectionsOpen`.

Le contenu ouvert liste les collections de la photo et le retrait de chacune. Il ne répète pas le « + » ni la phrase « Ajouter à une collection… ». Le retrait ne change pas le dépliage et ne change pas la vue.

Le menu « Ajouter la sélection à une collection… » du bloc de groupe n’est pas ce « + » et n’est pas modifié.

## Mots-clés

Pas de « + ». Pas de libellé « Ajouter un mot-clé ».

Une pastille, sur l’en-tête fermé ou dans le contenu ouvert, filtre la grille sur ce mot-clé. Elle ne déplie pas et ne replie pas. Provenance, aide et libellé accessible restent ceux d’aujourd’hui.

« +N » déplie seulement.

## Personnes

Pas de « + ». Pas de libellé « Associer une personne ».

Un nom ouvre la vue de cette personne. « Copier le nom » reste dans le menu contextuel. Aucun de ces gestes ne change le dépliage.

## Détails techniques

Pas de « + ».

Les commandes ouvertes gardent leur cible : la sélection entière, pas seulement la photo affichée. « Lire les indicateurs », « Recalculer les indicateurs », « Lecture en cours… » et « Annuler la lecture » gardent leurs phrases et leurs conditions. « Détails du calcul » reste un repliage intérieur, mémorisé par `EtatDepliage.calculationDetailsOpen`.

L’option « Calculer à la sélection » reste dans Options, hors de cette ligne.

## Zones non touchées

Décision d’une photo, décision de groupe, note, conflit de notes, passage à la photo suivante, ligne technique du bandeau de comparaison : mêmes commandes, mêmes effets, mêmes emplacements.
