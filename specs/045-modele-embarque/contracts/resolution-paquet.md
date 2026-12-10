# Contrat : résolution de la racine du paquet actif

## Ordre de priorité (du plus fort au plus faible)

1. **Override développement** — `MEDIAHUB_SEMANTIC_MODEL_ROOT` non vide : utiliser ce dossier ; sauter embarqué et import pour l'indexation et la recherche. Comportement actuel conservé pour opt-in tests.

2. **Remplacement utilisateur** — Si `SemanticModelStore.activePackage()` retourne un paquet dont la vérification 042 réussit (et couplage v2), utiliser `active.rootURL`.

3. **Embarqué** — Si `Bundle.main` contient `SemanticModelBundle` avec marqueur d'intégrité valide (voir garde runtime), utiliser cette URL.

4. **Sinon** — `productionUnconfigured()` / `noModel` ou `invalid` selon cause.

## Règles

- **Une** racine active ; pas de fusion de tokenizer embarqué + image importée.
- L'encodeur texte, l'encodeur image et le tokenizer MUST provenir du **même** `rootURL`.
- `SemanticIndexingServices.configured(bundleRoot:)` MUST être appelé avec la racine résolue au démarrage et après import / rétablissement.

## Rétablissement

Action utilisateur « Rétablir le modèle fourni avec l'application » :

- Supprime le paquet sous `SemanticModel/` (comme retrait 042).
- Repasse la source active à **embarqué** sans redémarrer (si possible) ou au prochain `refresh`.

## UI

| Source active | Libellé suggéré (réglages) |
|---|---|
| embedded | « Modèle fourni avec l'application » |
| userReplacement | « Modèle remplaçant (importé) » |
| developmentOverride | (non affiché en production) |