# Contrat : façade minimale entre rapprochement et application

## Principe

`RelocationModel` possède sa session mais ne possède ni la découverte générale, ni la sélection, ni la grille, ni les autres domaines d’`AppModel`.

La façade est interne au module, concrète et limitée aux effets ci-dessous. Elle ne devient pas une API publique et ne prend pas la forme d’un coordinateur générique.

## Entrées de l’application vers la session

- **Activer une bibliothèque** : identifiant seulement.
- **Terminer la bibliothèque courante** : avant de vider ou remplacer l’état affiché.
- **Mettre à jour la disponibilité des gestes** : équivalent observable de la garde actuelle `canRefresh`.
- **Publier le bilan d’une découverte terminée** : bibliothèque, génération/contexte et `RelocationSummary`.
- **Arrêter** : fermeture de l’application.

L’application ne copie pas les pages, propositions ou brouillons dans ses propres propriétés.

## Effets de la session vers l’application

### Focus de grille

Demandé après fermeture ou abandon d’un parcours lorsque le comportement actuel le fait déjà.

### Utiliser ce volume

La session :

1. vérifie qu’un avis de volume différent est actif et qu’un geste est permis ;
2. demande l’effet concret avec l’identité courante ;
3. l’application met à jour le volume par l’appel catalogue existant puis lance son actualisation existante ;
4. l’erreur éventuelle garde le message visible actuel.

### Retirer quand même

La session :

1. vérifie qu’un avis de dossier suspect est actif et qu’un geste est permis ;
2. demande l’effet concret ;
3. l’application pose son bypass pour une seule découverte puis lance l’actualisation existante.

### Erreur applicative

Les erreurs déjà affichées par la fenêtre générale conservent leurs textes et leur mécanisme. La façade n’autorise pas l’écriture arbitraire d’autres propriétés.

## Effets interdits

- lire ou modifier directement `selectedPhotoID`, `photos`, `displayedPhotos`, `decisions`, `ratings`, collections ou portées ;
- appeler une fermeture générique donnant accès à tout `AppModel` ;
- exposer `Catalog` ou les propriétés privées d’`AppModel` au-delà du module ;
- relancer une découverte après confirmation/refus/undo lorsque les subscriptions existantes suffisent ;
- créer une abstraction réutilisable hypothétique pour les slices suivantes.

## Rétention

Si les effets sont fournis par fermetures, elles capturent `AppModel` faiblement. `AppModel` peut posséder `RelocationModel` sans cycle de rétention.
