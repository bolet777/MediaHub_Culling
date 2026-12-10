# Research : Modèle embarqué (slice 045)

**Date** : 2026-12-10  
**Statut** : décisions de design ; preuves build/runtime **à exécuter à l'implémentation** (mesures M1–M4).

## 1. Emplacement source hors Git

| Décision | Détail |
|---|---|
| Variable | `MEDIAHUB_SEMANTIC_MODEL_SOURCE` — chemin absolu ou relatif au repo vers un **dossier paquet** (même disposition que [042 modele-texte.md](../042-recherche-par-contenu/contracts/modele-texte.md)). |
| Défaut proposé | `.vendor/semantic-msiglip-paquet-v2/` à la racine du dépôt (parent de `.build/`, nettoyable, **non** effacé par `swift package clean`). |
| Populer | Copie du paquet v2 déjà validé (ex. sortie de `ajouter-manifeste-texte.py` sur le compile POC) vers `.vendor/…` ; ou lien documenté depuis un dossier équipe partagé hors repo. |
| `.gitignore` | Ajouter `.vendor/semantic-msiglip-paquet-v2/` (ou `.vendor/` entier) pour éviter commit accidentel. |

**Alternatives écartées** : garder uniquement `.build/culling-042-paquet-demo` (effacé trop souvent) ; submodule Git LFS (contredit « pas de poids dans Git »).

## 2. Disposition dans le `.app`

```text
MediaHubCulling.app/Contents/Resources/SemanticModelBundle/
├── msiglip-image-fp16-bundle-manifest.json
├── msiglip-text-fp16-bundle-manifest.json
├── <image>.mlmodelc/
├── <texte>.mlmodelc/
├── tokenizer/
│   ├── tokenizer.json
│   └── tokenizer_config.json
└── SemanticModelBundle.integrity.json   # marqueur généré au build (voir §4)
```

- Pas de recompilation Core ML à l'exécution : `.mlmodelc` déjà compilés.
- `Bundle.main.url(forResource:withExtension:subdirectory:)` ou chemin fixe documenté pour le code Swift.

**Signature / sandbox** : les ressources font partie du bundle signé avec `--options runtime` (comme aujourd'hui). Core ML lit les modèles en lecture seule dans le bundle ; comportement attendu aligné sur les apps Apple embarquant des `.mlmodelc` (à confirmer par M4 : lancement sandbox + premier `MLModel` load).

## 3. Étape scripts (build)

Réutiliser la logique d'empreinte existante (`SemanticModelBundle`, `SemanticTextBundle`) via un **petit outil shell ou Swift CLI** invoqué par les deux scripts :

1. Résoudre `SOURCE="${MEDIAHUB_SEMANTIC_MODEL_SOURCE:-$ROOT/.vendor/semantic-msiglip-paquet-v2}"`.
2. Refuser si absent, manifeste manquant, ou `pairedImageVectorSpaceID` ≠ v2.
3. Vérifier **tous** les SHA-256 listés dans les deux manifestes (image + texte + tokenizer).
4. `rsync -a` (ou `ditto`) vers `$STAGE_APP/Contents/Resources/SemanticModelBundle/`.
5. Re-vérifier empreintes **sur la copie de staging** (détecte erreur de copie).
6. Écrire `SemanticModelBundle.integrity.json` :
   - `packageID` = SHA-256 octets du manifeste texte (comme import 042)
   - `imageManifestSHA256`, `textManifestSHA256`
   - `artifactManifestDigest` = SHA-256 d'un fichier canonique listant `relativePath=hash` trié (évite relire 720 Mo au runtime si on fait confiance au marqueur)
   - `buildReference` = même valeur que `CullingBuildReference` dans Info.plist (rempli après, ou horodatage script — **à aligner en implémentation**)
7. Poursuivre pipeline existant (icône, `codesign`, etc.).

**Ce que le build garantit** : le `.app` livré contient un paquet **byte-exact** par rapport à la source vérifiée au moment du build.

## 4. Intégrité au runtime (sans re-hasher 720 Mo)

### Stratégie recommandée (deux niveaux)

| Niveau | Quand | Travail | Garantit |
|---|---|---|---|
| **A — Build** | Assemblage `.app` | Hash complet de tous les artefacts manifestés + marqueur signé dans le bundle | Paquet copié intact **à la sortie usine** |
| **B — Lancement** | `SemanticModelLaunch` / nouveau `EmbeddedSemanticPackageGuard` | Si `Application Support/MediaHubCulling/semantic-integrity-cache.json` contient `(bundleBuildRef, packageID, artifactManifestDigest)` **identiques** au marqueur embarqué → **confiance** sans relire les gros fichiers | Lancement rapide après premier succès sur cette version |
| **B′ — Premier lancement ou mismatch** | Build ref changée, cache absent, ou digest différent | Re-parcourir **uniquement** les fichiers listés dans les manifestes et comparer SHA (coût ~lecture 720 Mo **une fois** par version installée) puis mettre à jour le cache | Détecte corruption post-install, erreur de copie locale rare, ou remplacement manuel du `.app` |

**Ne garantit pas** : attaque sur disque contournant la signature du `.app` (macOS + Gatekeeper supposés) ; corruption **après** cache sans changement de build ref (fenêtre faible — accepter ou forcer B′ périodique, **hors scope** sauf exigence future).

**Alternative écartée** : hash 720 Mo à **chaque** lancement — inacceptable UX.

**Alternative partielle** : spot-check aléatoire de N fichiers — complément possible mais pas substitut au premier B′.

### Cohérence avec import utilisateur

- Paquet **importé** : conserver la politique 042 (empreintes au lancement **sans** Core ML texte ; self-check à l'import).
- Paquet **embarqué** : pas de copie Application Support par défaut → pas de double vérification identique à l'import sauf B′ initial.

## 5. Résolution de la source active

Ordre strict :

1. `MEDIAHUB_SEMANTIC_MODEL_ROOT` (développement / opt-in tests)
2. `SemanticModelStore.activePackage()` si l'utilisateur a fait « Remplacer le modèle… »
3. `Bundle.main` → `Resources/SemanticModelBundle`

`SemanticIndexingServices.configured(bundleRoot:)` reçoit l'URL racine résolue.

## 6. Migration

| Situation | Comportement |
|---|---|
| Import existant, **même** `packageID` que l'embarqué | Utiliser embarqué ; option de **supprimer** la copie Application Support redondante (tâche polish, pas obligatoire au jour 1) ; vecteurs v2 servis |
| Import existant, **autre** `packageID`, même espace v2 | Embarqué sert par défaut ; vecteurs v2 **conservés** ; l'import reste sur disque jusqu'à retrait |
| Import v1 (legacy recipe) | Inchangé 043 : `reimportRequired` jusqu'à paquet v2 |
| Remplacement explicite post-045 | Import gagne jusqu'à rétablissement |

## 7. Licences (relevé — **BLOQUANT-L1**)

| Artefact | Source étude | Redistribution embarquée |
|---|---|---|
| Poids image + texte mSigLIP | `google/siglip-base-patch16-256-multilingual`, rév. `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6` [M3] | Apache-2.0 **déclaré** sur la fiche HF — [05-ressources-licences-risques.md](../../docs/05-recherche-semantique/05-ressources-licences-risques.md) §6.1 |
| `tokenizer.json` | Fichiers HF du même checkpoint | Même fiche [M3] ; pour SigLIP2 l'étude note « Gemma » à vérifier — **pour mSigLIP M3, relire la carte HF 8952a4e** avant texte NOTICE définitif |
| Prétraitement Pillow | Code MIT/HPND emprunté | Déjà dans NOTICE |
| swift-transformers | Uniquement si repli tokenizer | Apache-2.0 ; **non embarqué** si tokenizer Swift natif (chemin actuel) |

**Obligations Apache-2.0 (résumé non juridique)** : inclure texte de licence, mention de modification (conversion Core ML FP16), attribution. **BLOQUANT-L2** : quels fichiers exacts dans `Resources/` et écran Réglages.

**Différence 042 → 045** : l'application **redistribue** les poids ; la section 6.3 de l'étude (« avec l'import explicite, l'application ne redistribue aucun poids ») **ne s'applique plus**.

## 8. Tests

| Couche | Stratégie |
|---|---|
| Scripts | Assertion présence étape copie ; dry-run échec source absente |
| Swift unitaire | `EmbeddedSemanticPackageGuard` avec mini-paquet fixture (< 1 Mo) dans `Tests/Support/` |
| AppModel | `testingSetSemanticModelStore`, `productionUnconfigured`, paquet mock |
| Opt-in | Conserver `MEDIAHUB_SEMANTIC_MODEL_ROOT` ; ajouter éventuellement test « bundle embarqué réel » derrière variable |

## 9. Risques

| Risque | Mitigation |
|---|---|
| Taille `.app` +720 Mo | Accepté ; mesure M1 ; install/time machine |
| Build CI sans paquet | Échec explicite ou skip **uniquement** `app-test` — documenter |
| L1/L2 non clos | Réserve release ; pas de claim « distribuable » en verification |
| Double source confusion | Contrat résolution + UI rétablissement |
| Cache intégrité stale | Invalider sur changement `CullingBuildReference` |