# Contrat : sélecteur

## Ouverture

Le « + » inverse `SelecteurMotsCles.isOpen`. À l’ouverture, `CibleAjout.photoIDs` et `CibleAjout.libraryID` sont copiés. `EtatDepliage.keywordsOpen` ne change pas. Sans photo sélectionnée, le bouton n’existe pas.

Dès que la cible compte au moins deux photos, le sélecteur dit ce nombre. Il ne dit pas qu’il suit la sélection courante si elle a changé : il suit la copie.

Fermeture : Échap, clic à l’extérieur, second « + », changement de bibliothèque. La saisie en cours n’est pas associée. Le focus revient au « + » après Échap.

## Aide

Une phrase discrète, visible tant que le sélecteur est ouvert, dit que l’ajout est enregistré dans Culling et qu’il n’est pas déjà inscrit dans les fichiers. Elle ne dit pas « écrit dans la photo » avant une vérification.

## Liste

La source est la liste de mots-clés de `CibleAjout.libraryID`, ancêtres de fichier compris, plus les mots-clés qui n’existent que par association locale dans cette bibliothèque. Aucune autre bibliothèque.

`SelecteurMotsCles.query` vide, ou réduit à des espaces : liste entière, pas de « Créer ». Sinon `KeywordListSearch.filter` : un composant contient le texte, casse et forme Unicode ignorées, accents conservés. L’ordre de la liste est conservé.

Chaque entrée montre le libellé complet (« Lieux › Architecture » pour un chemin). Un libellé tronqué à l’écran reste entièrement accessible.

| Situation sur la cible | Indication | Choix |
|---|---|---|
| `common` | déjà associé à toutes les photos ciblées | aucun nouvel enregistrement, le sélecteur reste ouvert |
| `partial` | associé à une partie | association aux photos de la cible qui ne l’ont pas |
| absent | aucune | association à toutes les photos de la cible encore présentes |

Le choix n’ôte aucun autre mot-clé. Le sélecteur reste ouvert. L’indication commun ou partiel est recalculée aussitôt après un ajout réussi. Un chemin hiérarchique est associé tel quel : mêmes composants, même `path_key`. Le filtre du parent retrouve ensuite la photo selon [persistance.md](persistance.md).

Si cet ajout fait sortir des photos du résultat filtré, `CibleAjout.photoIDs` ne change pas jusqu’à la fermeture du sélecteur. Les ajouts suivants de cette ouverture utilisent encore cette copie.

## Création

« Créer “…” » est la seule action de création. Elle n’est visible que si la liste filtrée est vide et que `NomSaisi.cleaned` n’est pas vide. Les guillemets contiennent `NomSaisi.cleaned`.

Confirmer écrit, dans une transaction : le mot-clé s’il n’existe pas, puis l’association aux photos de la cible encore présentes. Si `NomSaisi.comparisonKey` existe déjà, l’existant est associé et aucun second mot-clé n’est créé. L’orthographe déjà enregistrée n’est pas remplacée.

Un échec de transaction n’écrit rien de cette opération. Le message dit l’échec et ne dit pas que l’ajout a réussi. Le sélecteur peut rester ouvert. Les pastilles restent celles du dernier état enregistré.

Une photo manquante n’est pas comptée comme associée. Les autres de la même transaction le sont. Le message distingue les deux.

## Clavier

Le champ de recherche reçoit la frappe. Les raccourcis de décision et de note ne s’y ajoutent pas. Échap ferme. Le focus du « + », de « +N » et des pastilles est visible. L’ordre de tabulation est : repliage, pastilles ou « +N », « + », puis le sélecteur s’il est ouvert.
