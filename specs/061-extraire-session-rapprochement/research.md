# Research: Extraire la session de rapprochement

## 1. Frontière du sous-modèle

**Decision**: `RelocationModel` possède tout état temporaire ou observé propre au rapprochement : avis, aperçu catalogue, présentation de feuille, annulation, propositions, totaux, identifiants proposés, brouillon, recherche, pages, limites par candidat, tâche de calcul et subscription.

**Rationale**: ces éléments sont regroupés aujourd’hui dans `AppModel` et constituent la session autonome identifiée par l’audit. Les laisser dans `AppModel` derrière des extensions ne transférerait ni la responsabilité ni le cycle de vie.

**Alternatives considered**:

- Déplacer uniquement les méthodes dans `AppModel+Relocation.swift` : rejeté, l’état resterait possédé par `AppModel`.
- Créer un objet de présentation sans tâche ni subscription : rejeté, le cycle de vie resterait partagé.
- Déplacer aussi la découverte de bibliothèque et `FileObserving` : rejeté, la découverte sert plusieurs domaines et dépasse le périmètre 061.

## 2. Création et dépendance au catalogue

**Decision**: `AppModel` crée un unique `RelocationModel` lorsque son `Catalog` s’ouvre avec succès et le conserve pour sa durée de vie. Le sous-modèle reçoit le catalogue par initialisation ; aucun setter public de catalogue ni remplacement spéculatif.

**Rationale**: le catalogue est déjà ouvert dans l’initialisation d’`AppModel`. L’injection explicite permet au sous-modèle de posséder ses observations sans rendre `AppModel.catalog` public ou mutable.

**Alternatives considered**:

- Catalogue optionnel modifiable après création : rejeté, ajoute un état invalide durable.
- Nouveau catalogue ouvert par le sous-modèle : rejeté, duplique le cycle de vie et les ressources.
- Service générique de requêtes : rejeté, abstraction non demandée et sans second usage.

## 3. Cycle de vie par bibliothèque

**Decision**: le sous-modèle expose des entrées internes concrètes pour activer une bibliothèque, terminer le contexte courant, recevoir le bilan d’une découverte terminée et s’arrêter. Chaque activation porte une génération de session ; toute publication asynchrone vérifie à la fois l’identifiant de bibliothèque et cette génération.

**Rationale**: le code actuel vérifie l’identifiant de bibliothèque pour la tâche et la subscription. Une génération couvre aussi une réactivation de la même bibliothèque, une fermeture/reprise et le remplacement d’une session par une autre.

**Alternatives considered**:

- Vérifier seulement `libraryID` : insuffisant lors d’une relance de la même bibliothèque.
- Conserver une session par bibliothèque : hors périmètre et contraire à la remise à zéro actuelle.
- S’appuyer seulement sur `Task.cancel()` : insuffisant, une opération catalogue synchrone détachée peut terminer après l’annulation.

## 4. Façade vers l’application

**Decision**: utiliser des fermetures internes étroites, nommées selon les effets existants : savoir si un geste mutateur est permis, demander l’actualisation après adoption d’un volume ou bypass du dossier suspect, et rendre le focus à la grille. Les erreurs visibles continuent de passer par le mécanisme applicatif actuel sans exposer l’état privé en écriture.

**Rationale**: ces effets dépendent de la découverte, du focus ou de la bannière générale et ne doivent pas être absorbés par le sous-modèle. Des fermetures faibles évitent un cycle de rétention entre `AppModel` et son sous-modèle.

**Alternatives considered**:

- Donner `AppModel` au sous-modèle : rejeté, recrée le couplage et ouvre tout l’état.
- Introduire un protocole public de coordinateur : rejeté, aucune API publique ni abstraction générique n’est justifiée.
- Déplacer toute l’actualisation dans `RelocationModel` : rejeté, la découverte et l’indexation ne sont pas propres au rapprochement.

## 5. Observation par les vues

**Decision**: toutes les vues dont la responsabilité est le rapprochement reçoivent et observent `RelocationModel`, y compris la feuille, ses panneaux, les bannières et la ligne de barre latérale. `LibraryWindow` peut continuer d’observer `AppModel` pour la fenêtre générale, mais passe le sous-modèle aux vues concernées.

**Rationale**: sinon les changements de session continueraient d’invalider les vues via l’objet global et le critère d’acceptation ne serait pas atteint.

**Alternatives considered**:

- Garder les bannières sur `AppModel` : rejeté, leurs avis, totaux et actions sont de l’état propre au rapprochement.
- Utiliser `EnvironmentObject` global : rejeté, masque la dépendance et élargit sa portée.
- Copier des valeurs dans les vues : rejeté, créerait deux sources de vérité.

## 6. Effets d’une confirmation sur la bibliothèque

**Decision**: conserver les mutations dans `Catalog`. Les observations existantes de photos, décisions, notes et collections continuent d’actualiser `AppModel`. Le sous-modèle n’envoie un effet explicite que pour les gestes qui relancent déjà la découverte (`Utiliser ce volume`, `Retirer quand même`) et pour le focus de grille.

**Rationale**: une façade qui transmettrait toutes les données du catalogue dupliquerait les subscriptions existantes et élargirait la slice.

**Alternatives considered**:

- Recharger systématiquement la bibliothèque après chaque confirmation : rejeté, changement de comportement et travail supplémentaire.
- Modifier directement les dictionnaires d’`AppModel` : rejeté, contourne les observations catalogue et expose l’état privé.

## 7. Test de changement de bibliothèque

**Decision**: ajouter une caractérisation ciblée avec deux bibliothèques temporaires. La première doit avoir une proposition et un brouillon ; un calcul de propositions est maintenu ou retardé, puis la seconde bibliothèque est sélectionnée avant sa fin. Le test vérifie fermeture, remise à zéro, absence de publication tardive et absence d’écriture.

**Rationale**: `RelocationProposalModelTests.testClosingTheSheetOrChangingLibraryDropsTheDraftWithoutWritingAnything` ne change actuellement pas de bibliothèque malgré son nom ; il ne couvre que `closeRelocations()`. Le risque cité par l’audit n’est donc pas déjà couvert.

**Alternatives considered**:

- Renommer seulement le test : rejeté, le risque demeure.
- Ajouter plusieurs variantes de concurrence : rejeté, non justifié pour cette extraction ; une caractérisation déterministe suffit.

## 8. Tests et clôture

**Decision**: ne pas modifier les règles ni les suites `CullingMedia` de découverte. Adapter les trois suites modèle à la nouvelle propriété de l’état et exécuter les suites catalogue associées sans changer leurs assertions. Aucune mutation. Un parcours manuel vérifie seulement ce que les tests hors écran ne prouvent pas.

**Rationale**: la constitution exige des essais proportionnés. Les transactions, veto, conflits, pagination réelle et protections de fichiers sont déjà couverts ; cette slice change la propriété et le cycle de vie, pas ces règles.

**Alternatives considered**:

- Rejouer les campagnes de mutations de la slice 008 : rejeté, coûteux et sans règle modifiée.
- Ajouter des tests de structure sur les noms privés : rejeté, les tests doivent observer les sorties ; la vérification d’architecture finale peut rechercher les dépendances de vues et les propriétés résiduelles.

## 9. Aucun point à clarifier

Le périmètre, le propriétaire cible, la façade autorisée, les exclusions et la stratégie de tests sont déterminés par la demande, l’audit et la constitution. Aucun choix produit bloquant ne reste ouvert.
