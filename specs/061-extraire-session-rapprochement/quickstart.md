# Quickstart: valider l’extraction de la session de rapprochement

Tous les contrôles utilisent des catalogues et dossiers synthétiques temporaires. Ne pas ouvrir de photothèque personnelle.

## 1. Contrôles automatisés ciblés

```bash
swift test --filter 'RelocationModelTests|RelocationProposalModelTests|RelocationLimitsModelTests'
swift test --filter 'RelocationCatalogTests|RelocationProposalRulesTests|RelocationLimitsCatalogTests'
swift test --filter 'RelocationDiscoveryTests|RelocationProposalDiscoveryTests'
```

Attendu :

- aucune assertion métier retirée ou affaiblie ;
- changement de bibliothèque pendant une proposition couvert ;
- pagination, refus, undo prudent, annulation et résultats périmés verts ;
- aucune fixture réelle.

## 2. Contrôle de frontière

Vérifier dans le diff final :

- les vues listées dans [observation-vues.md](contracts/observation-vues.md) observent `RelocationModel`, pas `AppModel` ;
- `AppModel` ne déclare plus tâche, subscription, pages, limites de candidats, propositions, brouillon ou recherche de rapprochement ;
- `RelocationModel` possède et termine réellement ces ressources ;
- aucun accès `private` n’a été élargi en bloc ;
- aucune API publique ni abstraction générique n’a été ajoutée.

## 3. Parcours manuel court

Préparer uniquement un dossier de démonstration temporaire selon le mécanisme existant de la slice 008.

1. Ouvrir la feuille « Rapprochements ».
2. Vérifier l’historique, les mises à part et les propositions.
3. Charger une page supplémentaire avec « Afficher davantage ».
4. Examiner une proposition puis l’annuler ; vérifier qu’aucun rapprochement n’a été appliqué.
5. Lancer un calcul de propositions et fermer la feuille avant sa fin ; vérifier que la fenêtre reste utilisable et qu’aucun résultat tardif ne rouvre ou ne remplit la feuille.
6. Changer de bibliothèque pendant une proposition ; vérifier que le brouillon disparaît et qu’aucun élément de l’ancienne bibliothèque n’apparaît.
7. Revenir à la première bibliothèque ; vérifier que la session repart de l’état courant du catalogue.

Consigner ce parcours comme essai manuel, distinct des tests automatisés.

## 4. Invariance des fichiers

Avant et après le parcours, comparer l’empreinte du dossier temporaire. Attendu : mêmes originaux et sidecars, aucun fichier ajouté, supprimé, déplacé ou modifié par les gestes de rapprochement.

## 5. Clôture constitutionnelle

Après les tests ciblés et l’essai manuel :

```bash
swift build
./Scripts/test.sh full
```

Exécuter cette passe une seule fois, sauf échec ou modification ultérieure. Le compte rendu final doit distinguer :

- tests automatisés ;
- essai graphique réalisé par une personne ;
- limites non vérifiées ;
- vérification qu’aucun original ou sidecar réel n’a été utilisé.
