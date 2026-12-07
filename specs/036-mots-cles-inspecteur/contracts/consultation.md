# Contrat : consultation

La section « Mots-clés » reste la deuxième des quatre lignes de la slice 035, sous la décision et la note. Chevrons, hauteur, séparateurs et palette ne changent pas. Le fond est le sombre chaud existant, le texte est ivoire, l’accent cuivre ou pêche reste limité aux marques déjà utilisées.

## Ligne

| Zone | Fermée | Ouverte |
|---|---|---|
| Chevron et titre « Mots-clés » | repliage, comme aujourd’hui | repliage, comme aujourd’hui |
| Résumé | pastilles de `PresenceMotCle` puis « +N » si `ResumeMotsCles.hiddenCount` ≥ 1, ou `LectureSelection` | aucun doublon des pastilles |
| Commande | « + », libellé accessible « Ajouter un mot-clé » | le même « + », pas une seconde commande dans le contenu |

« + » et « +N » sont deux contrôles. Chacun a une zone d’au moins 28 × 28 pt. Activer l’un n’active pas l’autre. « +N » met le dépliage à ouvert, ne filtre pas, n’ouvre pas le sélecteur. Une pastille filtre ce `pathKey` et ne change ni le dépliage ni le sélecteur.

Sans photo sélectionnée, la ligne n’est pas affichée. Le message « Aucune photo sélectionnée » reste l’explication accessible.

## Vides et lectures

| `LectureSelection.kind` | Fermé | Ouvert |
|---|---|---|
| `empty` | pas de pastille, pas de « +N », pas de « Aucun mot-clé » | « Aucun mot-clé » |
| `waiting` | phrase courte déjà utilisée pour l’attente | la même phrase |
| `failed` | phrase courte déjà utilisée pour l’échec | la même phrase |
| `mixed` | pastilles toutes `partial`, plus la phrase de lecture | les mêmes pastilles et la phrase |
| `ready` avec présences | pastilles | toutes les présences, une fois chacune |

Une marque d’avertissement déjà définie par la slice 035 reste à côté des pastilles. Elle ne remplace pas un statut d’attente. Les notices ouvertes (IPTC, sidecar, anomalie) restent les phrases actuelles.

## Commun et partiel

Une seule photo : pas de traitement partiel. Plusieurs photos : `coverage` = `common` utilise la pastille actuelle. `coverage` = `partial` utilise un contour, pas seulement une autre teinte, et son libellé accessible dit que le mot-clé ne couvre pas toute la sélection.

L’ordre est celui de `PresenceMotCle` (`pathKey` croissant). Un mot-clé de fichier et une association locale du même `pathKey` font une seule pastille. L’aide et le libellé disent la provenance de fichier déjà livrée, et « ajouté dans Culling » si une association existe. Si le fichier ne le porte plus, seule cette origine est dite. `SuiviMotCle.relation` se dit dans cette aide : en attente, vérifié, échec ou conflit. Il n’ajoute pas une pastille.

La section décrit la sélection affichée. Les détails techniques et les personnes continuent de décrire la photo principale. La ligne Collections d’une seule photo reste absente dès deux photos. Le menu « Ajouter la sélection à une collection… » reste dans le bloc de groupe.

## Largeur

Un libellé plus long que la place est tronqué. Le chevron, « +N » s’il est là, et « + » restent dans la colonne de 340 pt. La largeur minimale de la fenêtre ne change pas. Le libellé accessible et l’aide donnent le nom complet.
