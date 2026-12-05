# Contrat — Transitions du brouillon

Complète [en-tete.md](en-tete.md). Les fonctions pures couvrent les lignes sans catalogue. La résolution du mot-clé et l’écriture d’une collection restent dans le modèle, avec les gardes ci-dessous.

## Invariants

1. Tant que la session est ouverte ou tenue, `filters` ne reçoit pas le brouillon.
2. Les pastilles, le badge et `combinationToSave` lisent `filters`.
3. Abandonner ne modifie pas `filters`.
4. Appliquer écrit les quatre champs et conserve `filters.name`.
5. Un échec de résolution du mot-clé n’écrit aucun des quatre champs.
6. Retirer une pastille, tout effacer et changer le nom écrivent d’abord `filters`, puis terminent la session. Un appliquer ultérieur n’existe plus pour ce brouillon.
7. Ouvrir le dialogue ou la feuille de nom ne termine pas la session.
8. Échap du dialogue et « Annuler » réaffichent le panneau avec le même brouillon.
9. Après « Appliquer puis enregistrer », annuler la feuille laisse les critères appliqués. Aucune collection n’est créée.
10. Après « Enregistrer les critères appliqués », annuler la feuille réaffiche le brouillon et laisse `filters` inchangé.
11. Un enregistrement réussi efface les pastilles comme aujourd’hui et termine la session. Le brouillon ne les recrée pas.
12. Si « Appliquer puis enregistrer » produit une combinaison non enregistrable, `filters` reste la combinaison appliquée et la feuille ne s’ouvre pas.

## Focus

| Issue | Focus |
|---|---|
| Panneau ouvert | Dans le panneau |
| Abandon | Bouton Filtres |
| Appliquer | Grille |
| Dialogue ou feuille | Le dialogue ou la feuille, pas la grille |

`requestGridFocus` ne s’exécute pas pendant une session ouverte, un dialogue, ou une feuille déjà gardée aujourd’hui.

## Recherche

Le champ de nom ignore le brouillon. Entrée ou Échap dans ce champ, session absente : le texte reste, le clavier revient à la grille. Session ouverte : entrer dans le champ applique le nom, termine la session, le texte reste.
