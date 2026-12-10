# Data model : modèle embarqué

## Entités logiques

### EmbeddedSemanticPackage

| Champ | Type | Règles |
|---|---|---|
| `bundleResourceURL` | URL | `…/Contents/Resources/SemanticModelBundle/` ; lecture seule |
| `packageID` | String (64 hex) | SHA-256 du fichier manifeste texte (octets) ; **identique** à `SemanticModelStoredPackage.packageID` import |
| `pairedImageVectorSpaceID` | String | MUST = `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768` |
| `integrityMarker` | `SemanticModelBundle.integrity.json` | Généré au build ; voir ci-dessous |

**Contrainte** : ne jamais écrire dans `bundleResourceURL` à l'exécution.

### SemanticModelBundle.integrity.json

| Champ | Règles |
|---|---|
| `schemaVersion` | `1` |
| `packageID` | Empreinte manifeste texte |
| `imageManifestSHA256` | Octets manifeste image |
| `textManifestSHA256` | Octets manifeste texte |
| `artifactManifestDigest` | Hash d'une liste canonique `path=sha256` pour tous les artefacts des deux manifestes |
| `appBuildReference` | Aligné `CullingBuildReference` (Info.plist) après assemblage |

### SemanticIntegrityCache (Application Support)

Fichier : `MediaHubCulling/semantic-integrity-cache.json` (nom à figer en implémentation).

| Champ | Règles |
|---|---|
| `appBuildReference` | Dernière ref validée |
| `packageID` | Dernier paquet embarqué validé |
| `artifactManifestDigest` | Copie du marqueur |
| `verifiedAt` | ISO8601 |

**Transition** : créé après vérification B′ réussie ; invalidé si build ref ou digest change.

### ActiveSemanticPackageSource (énumération)

| Cas | `rootURL` | Persistance |
|---|---|---|
| `developmentOverride` | `MEDIAHUB_SEMANTIC_MODEL_ROOT` | Non |
| `userReplacement` | `Application Support/…/SemanticModel/<packageID>/` | Oui (042) |
| `embedded` | Bundle Resources | Oui (dans `.app`) |

**Invariant** : une seule source active pour `SemanticIndexingServices` et encodeur texte.

### ContentSearchModelAvailability (évolution)

États 042 conservés. Ajouts / ajustements :

| État | Condition |
|---|---|
| `ready` | Paquet actif vérifié (embarqué ou import) |
| `noModel` | **Réservé** : build dev sans embed **et** sans override **et** sans import (ne doit pas arriver en `.app` release nominal) |
| `invalid` | Vérification intégrité échouée ou manifeste illisible |
| `embeddedUnavailable` | (optionnel) Ressource bundle absente — build cassé ou bundle test isolé |

### MigrationUserState

| Champ | Signification |
|---|---|
| `hadImportedPackage` | Bool |
| `importedPackageID` | Optionnel |
| `embeddedPackageID` | Depuis marqueur |
| `vectorsV2Count` | Depuis index |

**Règle** : si `importedPackageID == embeddedPackageID` → pas d'invalidation vecteurs ; import redondant ignoré pour le runtime.

## Relations avec l'existant

```
SemanticModelStore (042)     →  userReplacement seulement
SemanticModelLaunch          →  orchestration + intégrité
SemanticIndexingServices     →  bundleRoot résolu
SemanticIndex / ai_          →  inchangé ; espace v2 servi
```

## Fichiers disque (résumé)

| Chemin | Contenu |
|---|---|
| `.vendor/semantic-msiglip-paquet-v2/` | Source build (hors Git) |
| `.app/.../SemanticModelBundle/` | Paquet embarqué |
| `~/Library/.../SemanticModel/<id>/` | Import remplacement (inchangé) |
| `semantic-integrity-cache.json` | Cache lancement |