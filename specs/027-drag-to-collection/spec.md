# Glisser des photos vers une collection manuelle

**Date** : 2026-12-05. **Statut** : implémentée, non validée à la main.

Depuis la grille, glisser une photo vers une collection manuelle de la barre latérale y ajoute les photos transportées. Les fichiers ne sont ni copiés ni déplacés. Une collection intelligente n'accepte pas le dépôt.

## Comportement

- Une photo déjà sélectionnée emporte toute la sélection encore affichée, y compris hors écran.
- Une photo non sélectionnée devient la seule sélection et n'emporte qu'elle-même.
- Le résultat courant borne le transport : filtre, recherche, bibliothèque, collection, personne ou période. Une photo masquée n'est pas incluse.
- L'aperçu indique le nombre de photos transportées.
- La collection manuelle sous le pointeur est mise en évidence lorsqu'elle accepte le dépôt.
- Une collection intelligente, une autre bibliothèque ou une zone qui n'est pas une collection manuelle refuse, avec un signe et un texte.
- La barre latérale défile pendant le glissement pour atteindre une collection hors écran.
- Le dépôt ajoute. Une photo déjà membre n'est pas dupliquée. Les appartenances précédentes restent.
- Annuler le glissement n'écrit rien. Un échec d'enregistrement n'est pas présenté comme un ajout. L'écriture est celle de `addPhotos` : une transaction.

Les clics, ⌘-clic, ⇧-clic, ⌘A et la navigation restent ceux de la sélection multiple. L'écrivain de glissement de `NSCollectionView` reste vide : le glissement est une session séparée.
