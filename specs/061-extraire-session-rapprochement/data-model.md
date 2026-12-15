# Data Model: Session de rapprochement

Cette slice n’ajoute aucune donnée persistée. Elle redistribue la propriété de l’état applicatif existant.

## RelocationModel

Sous-modèle observable, confiné à l’acteur principal, créé avec le `Catalog` déjà ouvert par l’application.

### État possédé

- **Contexte actif** : identifiant de bibliothèque optionnel et génération de session.
- **Disponibilité des gestes** : valeur dérivée du contexte applicatif courant ; elle ne donne aucun accès direct à `AppModel`.
- **Avis** : bilan de rapprochement ou raison pour laquelle la découverte n’a rien retiré.
- **Aperçu** : historique et mises à part de la bibliothèque active, avec totaux exacts.
- **Présentation de feuille** : ouverte/fermée, refus d’annulation, identifiant en attente de confirmation.
- **Propositions** : groupes chargés, total exact et ensemble complet des départs qui ont au moins un candidat.
- **Confirmation** : aperçu figé, choix de décision, choix de note et refus éventuel.
- **Recherche** : départ, requête, résultats, total, limite et chemin affiché.
- **Pagination** : pages d’historique, mises à part, groupes, candidats par départ et recherche.
- **Ressources de cycle de vie** : tâche de calcul de propositions et subscription d’aperçu.

### État calculé

- Photos mises à part chargées sans proposition.
- Total exact de ces photos.
- Possibilité d’afficher davantage pour chaque liste.
- Possibilité de confirmer un brouillon après résolution de tous ses conflits.

### Invariants

1. Une seule bibliothèque est active au plus.
2. Une publication asynchrone n’est acceptée que si son identifiant de bibliothèque et sa génération correspondent au contexte actif.
3. Sans bibliothèque active : aperçu vide, feuille fermée, aucun brouillon, aucune recherche, aucune tâche ni subscription.
4. Fermer la feuille abandonne brouillon, recherche et confirmation d’annulation, mais ne modifie pas le catalogue.
5. Changer de bibliothèque termine la session complète, annule la tâche et libère la subscription avant l’activation suivante.
6. Une nouvelle requête de recherche repart de la première page.
7. Les pages ne font que croître jusqu’au total ; elles ne rendent aucune entrée inaccessible.
8. Une proposition ou une recherche n’applique jamais de rapprochement sans geste explicite.

## RelocationSessionContext

Valeur interne décrivant le contexte dans lequel les résultats peuvent être publiés.

### Champs

- `libraryID` : bibliothèque affichée.
- `generation` : jeton renouvelé à chaque activation ou terminaison.
- `canMutate` : état courant fourni par la façade, équivalent à la garde applicative existante.

### Validation

- `libraryID` doit correspondre à la bibliothèque donnée aux requêtes et subscriptions.
- `generation` doit être capturée avant tout travail asynchrone et revérifiée au retour.
- `canMutate` doit être relu au moment du geste, jamais figé à l’ouverture du brouillon.

## RelocationDraft

Valeur existante de confirmation.

### Champs conservés

- aperçu catalogue et empreinte de ce qui était montré ;
- choix de décision optionnel ;
- choix de note optionnel ;
- refus de confirmation optionnel.

### Transitions

`absent` → `préparé` → `choix complet` → `appliqué` → `absent`

Sorties prudentes :

- `préparé` ou `choix complet` → `absent` par annulation, fermeture ou changement de bibliothèque ;
- `choix complet` → `refusé/rechargé` si les données ont changé ;
- aucune transition n’écrit avant `appliqué`.

## RelocationSearch

Valeur existante de rattachement manuel.

### Transitions

- ouverture depuis une photo mise à part ;
- changement de requête : limite remise à la taille initiale ;
- page suivante : même requête, limite augmentée ;
- choix d’un résultat : recherche supprimée, brouillon créé ;
- annulation, fermeture ou changement de bibliothèque : supprimée sans écriture.

## RelocationApplicationEffect

Sortie interne et fermée du sous-modèle vers la façade applicative. Ce n’est ni une API publique ni un protocole générique.

### Cas nécessaires

- rendre le focus à la grille ;
- adopter explicitement l’identité du volume puis relancer l’actualisation existante ;
- relancer l’actualisation existante en ignorant une fois la garde du dossier suspect ;
- présenter une erreur applicative existante lorsqu’une opération échoue.

### Exclusions

- aucune mutation directe de sélection, photos affichées, collections, décisions ou notes ;
- aucun transport d’un objet `AppModel` ;
- aucun effet générique arbitraire.

## Données persistées

Inchangées :

- observations de fichiers ;
- départs et historique de rapprochement ;
- veto ;
- décisions, notes et appartenances.

Aucune migration, table, colonne, sérialisation ou règle de catalogue n’est créée ou modifiée.
