# Contract: Parcours d'une bibliothèque

Contrat observable de la fenêtre. Pas d'interface réseau. Les états de
données sont ceux de [data-model.md](../data-model.md).

## Fenêtre

Trois zones : barre latérale (section Bibliothèques), grille, aperçu.
Aucune commande de collection, de personne, de filtre, de décision ou
d'analyse n'est présentée comme utilisable.

| État visible | Condition | Ce que la personne voit |
|---|---|---|
| Accueil | Aucune bibliothèque | Invitation à choisir un dossier. Grille vide expliquée |
| Parcours | `Bibliotheque.state = online` | Nom, compteur des photos trouvées, vignettes qui s'ajoutent |
| Dossier vide | `online` et zéro photo acceptée | Bibliothèque conservée, message « aucune photo prise en charge » |
| Absente | `Bibliotheque.state = missing` | Bibliothèque conservée, message d'absence, photos en indisponible |
| Inaccessible | `Bibliotheque.state = inaccessible` | Bibliothèque conservée, message de refus d'accès, pas une grille vide |
| Aperçu | Photo `present` sélectionnée | Image reconnaissable et nom de fichier |
| Illisible | Photo `unreadable` sélectionnée | Placeholder distinct et nom de fichier |
| Indisponible | Photo `unavailable` sélectionnée | Message d'indisponibilité, pas de plantage |

Annuler le panneau de choix ne change aucun état.

Choisir un dossier déjà retenu par `Bibliotheque.lastPath` ne crée pas une
deuxième bibliothèque.

## Découverte

Entrée : une bibliothèque `online` et le dossier qu'elle autorise à lire.
Sortie, fichier par fichier :

| Résultat | Effet |
|---|---|
| Photo acceptée | Upsert `present`, compteur et grille mis à jour |
| Fichier ignoré | Aucune ligne. RAW, sidecar, caché, autre extension |
| Fichier illisible | Upsert `unreadable`, la découverte continue |
| Annulée | Les lignes déjà écrites restent. Pas d'écriture dans le dossier |
| Dossier devenu illisible | `Bibliotheque.state` passe à `missing` ou `inaccessible`, photos `unavailable` |

À la fin d'une découverte complète et non annulée d'une bibliothèque
`online`, toute photo dont le fichier n'a pas été revu est supprimée.

## Relancement

Entrée : les bibliothèques stockées. Pour chacune, résoudre l'accès conservé
dans `Bibliotheque.bookmark`.

| Résolution | État |
|---|---|
| Dossier lisible | `online`, découverte relancée |
| Introuvable | `missing` |
| Refus de lecture | `inaccessible` |

La mémoire de ces états n'est pas un fichier du dossier de photos.
