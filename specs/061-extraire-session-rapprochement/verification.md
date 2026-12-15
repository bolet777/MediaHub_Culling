# Vérification : 061 Extraire la session de rapprochement

**Date** : 2026-12-14

**Statut** : close le 2026-12-14 ; validation manuelle réussie ; clôture automatisée verte ; commit local dédié.

## 1. Périmètre réalisé

- `RelocationModel` est `@MainActor` et observable.
- Il possède l’avis, l’aperçu, la feuille, l’undo, les propositions, totaux, brouillon, recherche, pages, limites par candidat, tâche et subscription de rapprochement.
- Une génération de session et l’identifiant de bibliothèque gardent chaque publication asynchrone.
- `AppModel` conserve la découverte générale, `FileObserving`, le bypass du dossier suspect, l’adoption du volume et le focus de grille.
- `RelocationSheet`, `RelocationProposalViews`, les bannières et la ligne latérale observent directement `RelocationModel`.
- Aucun algorithme, schéma, requête métier, identité de photo, texte visible ou API publique n’a été ajouté.

## 2. Caractérisation ajoutée

`RelocationProposalModelTests.testChangingLibraryWhileProposalCalculationIsHeldDropsTheFirstSessionResult` :

- crée deux bibliothèques et dossiers temporaires ;
- ouvre une proposition et son brouillon dans la première ;
- retient déterministement le calcul de propositions ;
- change réellement de bibliothèque ;
- libère puis attend explicitement la fin de l’ancien calcul ;
- vérifie feuille, brouillon, recherche, avis, propositions et aperçu vides dans la seconde ;
- vérifie l’empreinte inchangée du premier dossier.

L’attente repose sur une barrière d’acteur, sans pause arbitraire.

## 3. Tests automatisés

### Modèles de rapprochement

Commande :

```bash
swift test --filter 'RelocationModelTests|RelocationProposalModelTests|RelocationLimitsModelTests'
```

Résultat après extraction : **25 tests exécutés, 0 échec**.

Comprend 13 `RelocationProposalModelTests`, dont la nouvelle caractérisation du changement de bibliothèque.

Le checkpoint de fondation `swift build` a également réussi.

### Catalogue et règles

Commande :

```bash
swift test --filter 'RelocationCatalogTests|RelocationProposalRulesTests|RelocationLimitsCatalogTests'
```

Résultat : **36 tests exécutés, 0 échec**.

### Découverte et undo prudent

Commande :

```bash
swift test --filter 'RelocationDiscoveryTests|RelocationProposalDiscoveryTests'
```

Résultat : **55 tests exécutés, 0 échec**.

### Localisation

Commande :

```bash
swift test --filter 'LocalizationLiteralCeilingTests|LocalizationCatalogTests|PhaseTwoLocalizationTests'
```

Résultat final : **18 tests exécutés, 0 échec**.

Le premier passage a signalé que le nouveau `RelocationModel.swift`, ainsi que trois fichiers déjà présents à zéro littéral visible, n’étaient pas inscrits dans `localization-literal-ceiling.json`. Ils sont désormais tous contraints à un plafond explicite de zéro. Aucun nouveau texte visible n’a été introduit.

### Clôture complète

Commandes exécutées après validation manuelle, puis répétées uniquement après échec et correction :

```bash
swift build
./Scripts/test.sh full
```

- `swift build` final : réussi.
- `CullingCoreTests` : 492 tests, 0 sauté, 0 échec.
- `CullingMediaTests` : 778 tests, 62 sautés, 0 échec.
- `MediaHubCullingTests` : 1 123 tests, 19 sautés, 0 échec.
- Résumé global final : **2 312 réussis, 81 sautés, 0 échec** ; profil `full` : **OK**.

Le premier passage avait révélé 17 anciennes caractérisations non alignées sur la règle étoile → « Conservée » de la slice 060, dont la vérification indiquait que la passe complète n’avait pas été faite. Elles ont été corrigées sans changer le code applicatif. Le passage suivant a isolé un test d’annulation sémantique dépendant d’une pause arbitraire de 5 ms ; il est désormais synchronisé sur la phase d’encodage. La passe finale est entièrement verte.

## 4. Vérifications structurelles

- Zéro `@ObservedObject var model: AppModel` dans `RelocationSheet.swift` et `RelocationProposalViews.swift`.
- Les occurrences de tâche, subscription, pages et brouillons de rapprochement sont dans `RelocationModel.swift`, pas dans `AppModel`.
- Les contrôles ciblés du quickstart sont verts ; la caractérisation de changement de bibliothèque vérifie aussi l’empreinte inchangée du dossier temporaire.
- `git diff --check` : réussi.
- Diagnostics IDE sur les fichiers modifiés : aucun.

## 5. Données et fichiers

Les tests utilisent des catalogues et dossiers synthétiques temporaires. Aucun original, sidecar, catalogue digiKam ni bibliothèque personnelle n’est ouvert.

La nouvelle caractérisation compare l’empreinte du premier dossier avant et après le résultat tardif : aucune écriture.

## 6. Essai manuel

Validation manuelle explicitement rapportée par l’utilisateur le 2026-12-14 : **réussie**.

Préparation disponible :

- dossiers synthétiques : `/tmp/culling-demo-relocation-061-20261214` et `/tmp/culling-demo-relocation-061b-20261214` ;
- empreintes de référence : mêmes chemins suffixés par `.ref` ;
- copie isolée : `.build/app-test/MediaHubCulling.app` ;
- identifiant et catalogue séparés : `com.mediahub.MediaHubCulling.test`.

Parcours concerné dans `quickstart.md` :

1. ouvrir la feuille ;
2. charger une page supplémentaire ;
3. annuler une proposition ;
4. fermer pendant un calcul ;
5. changer de bibliothèque pendant une proposition.

Cette validation reste distincte des tests automatisés. Les détails geste par geste n’ont pas été consignés au-delà de la réussite rapportée ; le rendu VoiceOver reste donc une limite ouverte.

## 7. Limites et clôture

- Le rendu réel et VoiceOver ne sont pas validés par les tests hors écran.
- La compilation et la passe complète de clôture sont vertes.
- La validation manuelle est acquise ; la slice est close.
