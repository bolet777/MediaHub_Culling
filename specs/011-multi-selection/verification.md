# Vérification : Sélection multiple et actions groupées

**Date** : 2026-12-02. **Statut** : **close le 2026-12-02**. Tests automatisés faits (§ « Tests automatisés »). **Cinq contrôles manuels réalisés et réussis par l'utilisateur le 2026-12-02** (§ « Validation manuelle de l'utilisateur »), à distinguer des tests : ils ne les remplacent pas et ne comptent pas dans leurs totaux. Commit local dédié, aucun push.

## Tests automatisés

Une passe `swift test`, 0 échec :

| Cible | Tests | Sautés |
|---|---|---|
| `MediaHubCullingTests` | 520 | 2 |
| `CullingMediaTests` | 326 | 28 |
| `CullingCoreTests` | 282 | 0 |
| **Total** | **1 128** | **30** |

Avant la slice : 1 041 tests, 26 sautés. La slice en ajoute **87**. Les quatre sauts nouveaux sont des tests sur demande (mesure M1–M3, export `--selection`). Aucune assertion d'une suite existante n'a été affaiblie. La passe complète couvre les suites citées par T002 (grille, décisions, vue agrandie, comparaison, collections, transitions).

Compilation de l'application : réussie. Copie isolée reconstruite : `.build/app-test/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling.test`. Aucune installation dans `/Applications`.

## Mutations

Trois mutations, sur une copie jetable dans `/tmp` (sans `.build` ni `.git`, supprimée ensuite). Le dossier de travail n'a pas été modifié : SHA-256 de `Sources`, `Tests`, `Scripts`, `specs` et `Package.swift` avant et après : `9330bd4c1394498fd9b99d15223603c3842db8a2810674c2575b2ac3d64b970f`.

| Mutation | Ce qu'elle casse | Détectée par |
|---|---|---|
| G01 | la cible est relue après `beforeGroupWrite` | `GroupActionModelTests.testTheTargetIsFixedWhenTheSelectionChangesBeforeTheWrite` |
| G02 | `setDecisions` écrit chaque photo dans sa propre transaction | `GroupDecisionTests.testAFailureMidwayLeavesEveryRowUntouched` |
| G03 | `afterViewChange` conserve les photos non affichées | `SelectionModelTests.testViewChangesKeepOnlyThePrimaryAndRefreshKeepsTheIntersection` |

Aucune n'a survécu. Aucun test n'a été ajouté après coup pour les faire échouer.

## Mesure

`CULLING_SELECTION_MEASURE` n'était pas défini. M1, M2 et M3 ont été **sautées**. Aucune durée n'est assertée. L'écriture groupée reste **synchrone**, seuil documenté 100 ms (`research.md`, section 6).

## Ce que les tests ne vérifient pas

- Le rendu réel, la couleur, VoiceOver, les échelles d'écran non entières.
- Les sélections de plus de 20 000 photos, au-delà du test de mesure (non lancé).
- De vraies photos.
- ⌘Z quand le focus n'est pas la grille. Le menu Édition consulte le gestionnaire du premier répondeur. Un champ de saisie a le sien : ⌘Z n'annule pas le groupe. Le bouton **Annuler** appelle directement le gestionnaire du modèle. C'est le chemin explicite (`research.md`, section 8).
- ⌘A et ⌘Z ne sont pas interceptés dans un champ de saisie. Le contrôle manuel devait confirmer l'ordre réel du menu ; l'utilisateur n'a pas rapporté ce détail (voir la validation manuelle ci-dessous).

## Validation manuelle de l'utilisateur (2026-12-02)

**Réalisée par l'utilisateur le 2026-12-02 et rapportée comme réussie, cinq contrôles sur cinq.** Elle est **séparée des tests automatisés** et ne les remplace pas. Les contrôles, tels que l'utilisateur les a énoncés :

1. sélection multiple ;
2. décisions groupées et annulation ;
3. ajout aux collections sans doublons ;
4. transitions entre vues ;
5. traitement d'une photo disparue.

**Aucun détail, aucune mesure ni capture** n'a été communiqué : rien n'est ajouté ici. En particulier, aucun compteur ni message précis n'est attribué à l'utilisateur. La procédure suivie et les compteurs attendus sont dans `quickstart.md` ; ce sont les **attentes de la procédure**, pas des relevés de l'utilisateur. Le chemin d'annulation utilisé (bouton ou ⌘Z), l'ordre réel du menu Édition pour ⌘A et ⌘Z, et la largeur de fenêtre essayée n'ont pas été rapportés : ils ne sont pas présentés comme constatés.

**Réserves conservées** (voir aussi « Ce que les tests ne vérifient pas ») :

- **Mesure à 20 000 photos non faite** : M1, M2 et M3 sautées (`CULLING_SELECTION_MEASURE` absent) ; aucune durée n'est mesurée ni promise. L'écriture groupée reste synchrone (seuil documenté 100 ms, `research.md`, section 6, non vérifié à cette échelle).
- Sélections de plus de 20 000 photos, VoiceOver, échelles d'écran non entières, vraies photos, rendu réel et couleur au-delà de ce que l'utilisateur a regardé.
- ⌘Z quand le focus n'est pas dans la grille : le bouton « Annuler » est le chemin explicite.
- Fenêtre inactive : couverte par test seulement.
