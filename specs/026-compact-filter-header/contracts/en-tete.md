# Contrat — En-tête et panneau

Ce que la personne voit. Les transitions sont dans [brouillon.md](brouillon.md).

## En-tête fermé

Deux lignes lorsqu’aucun message d’état n’a de texte et qu’aucune pastille n’est appliquée.

1. Nom de la bibliothèque, tronqué, puis le compteur actuel. À droite, « Collection intelligente… » seulement si l’enregistrement actuel est offert. Nom accessible : « Enregistrer comme collection intelligente… ».
2. « Rechercher un fichier… », extensible, puis « Filtres ».

Le compteur, la découverte, la lecture, la synchronisation, l’indisponibilité et l’actualisation gardent leurs phrases et n’occupent une ligne que s’ils ont un texte.

Pastilles : une par condition appliquée, libellés actuels, sous les deux lignes. Absentes si aucune. « Tout effacer » à côté, même portée qu’aujourd’hui.

Pas de bouton Trier. Pas de bouton Affichage.

À fenêtre large, la recherche et « Filtres » tiennent sur une ligne. À 1 020 pt de large, ils peuvent passer à la ligne. Rien ne sort de la fenêtre. La taille minimale reste 1 020 × 640.

La vue agrandie et la comparaison retirent ce bloc sans laisser de vide. Au retour, il revient.

## Bouton Filtres

Badge = nombre de pastilles appliquées. Masqué à zéro. Un brouillon ne le change pas. L’état actif reprend le cuivre et la pêche déjà utilisés.

## Panneau

Ancré sous le bouton, opaque, ombre légère, fond de carte déjà en usage. Titre « Filtrer les photos ».

Sections, dans l’ordre, lisant le brouillon :

| Section | Fermée | Ouverte |
|---|---|---|
| Décision | « Toutes les décisions », ou les noms choisis dans l’ordre actuel | Conserver, À revoir, Rejeter, Sans décision, plusieurs possibles |
| Étoiles | « Toutes les notes », ou le titre du choix | Sans note, Au moins 1 à 5 étoiles, À vérifier, un seul, retrait déjà existant |
| Mots-clés | « Tous les mots-clés », ou le chemin | Liste actuelle : recherche de liste, hiérarchie, comptes, un chemin, descendants |
| Autres filtres | Repliée. Un format choisi reste visible sur le titre | Formats aujourd’hui proposés, plusieurs possibles |

« Toutes les décisions », « Toutes les notes » et « Tous les mots-clés » ne sont pas des valeurs enregistrées.

Pied : « Enregistrer comme collection intelligente… » aux mêmes conditions que le bouton d’en-tête, puis « Appliquer », puis « Fermer ».

Le cadre de la grille ne change pas entre panneau fermé et panneau ouvert.

## Dialogue

Texte exact : « Des modifications de filtres ne sont pas encore appliquées. Quels critères souhaitez-vous enregistrer ? »

Choix : « Appliquer puis enregistrer », « Enregistrer les critères appliqués », « Annuler ».

Même dialogue depuis les deux boutons. Absent si le brouillon est identique ou s’il n’y a pas de session.

## Hors de ce contrat

Les barres de collection, de personne, de période, de note latérale et de mot-clé ordinaire restent leurs textes actuels. Elles ne deviennent pas des pastilles.
