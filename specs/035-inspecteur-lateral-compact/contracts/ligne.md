# Contrat : ligne de section

Quatre lignes, dans cet ordre, sous la décision et la note, pour une photo sélectionnée : Détails techniques, Mots-clés, Collections, Personnes.

## Forme

Une ligne, hauteur minimale 32 pt, mêmes espacements et le même alignement vertical pour les quatre.

| Zone | Contenu | Geste |
|---|---|---|
| Repliage | chevron puis titre, un seul bouton | inverse l’état de cette section |
| Résumé | rien, pastilles, « +N », compteur ou phrase courte | selon [resumes.md](resumes.md) |
| Commande | « + » seulement sur Collections | selon [actions.md](actions.md) |

Le résumé et la commande sont en dehors du bouton de repliage. Les activer ne change pas l’état, sauf « +N », qui ouvre Mots-clés.

Le « + » et « +N » ont une zone cliquable d’au moins 28 × 28 pt. Le focus est visible. Le bouton de repliage annonce le titre et l’état ouvert ou fermé.

Séparateur discret entre les lignes. Pas d’encadré autour de Détails techniques. Texte ivoire. Cuivre ou pêche seulement pour le chevron déjà teinté, les valeurs d’indicateurs, les avis et la marque d’avertissement. `Theme.swift` n’est pas modifié : les couleurs existantes suffisent.

## Largeur

La colonne reste à 340 pt et la fenêtre minimale à 1 020 × 640. Un libellé trop long est tronqué. Le chevron, « +N » s’il existe, le compteur et le « + » restent visibles.

## Clavier

Ordre : repliage, éléments du résumé de gauche à droite, « + » s’il existe, puis le contenu ouvert. Tant que la grille est le premier répondeur, les raccourcis déjà livrés ne changent pas. Un changement de photo ne donne pas le focus à ces lignes.

Décision, note, conflit et options ne deviennent pas focalisables.

## Absences

Sans photo : pas de ligne Mots-clés, Collections ni Personnes. Le titre « Détails techniques » et les commandes de lecture déjà présentes dans cet état restent.

Deux photos ou plus : pas de ligne Collections. Le menu du bloc de groupe reste. Les trois autres lignes décrivent la photo principale.
