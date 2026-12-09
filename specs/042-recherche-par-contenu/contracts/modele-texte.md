# Contrat : paquet de modèle (tour de texte), import et chargement

Complète [le contrat de la 041](../../041-indexation-semantique-locale-persistante/contracts/modele-importe.md). Le texte de la 041 disait : « mécanisme UI = slice future ». C’est cette slice.

## Disposition d’un paquet importable

```text
<dossier choisi>/
├── msiglip-image-fp16-bundle-manifest.json      # celui de la 041, octets inchangés
├── msiglip-text-fp16-bundle-manifest.json       # nouveau, voir data-model.md
├── <modèle d’image compilé>.mlmodelc/…          # artefacts listés par le manifeste d’image
├── <modèle de texte compilé>.mlmodelc/…         # artefacts listés par le manifeste de texte
└── tokenizer/                                   # dossier empreint du manifeste de texte
    ├── tokenizer.json                           # artefact listé (≈ 16 Mo)
    └── tokenizer_config.json                    # artefact listé (swift-transformers)
```

Aucun poids ni aucun fichier de vocabulaire n’est dans Git. Le paquet est **produit hors de l’application** ([quickstart.md](../quickstart.md), section B).

## Local uniquement

- Le sélecteur de dossier est le seul accès au disque de l’utilisateur. Le dossier est lu, jamais modifié.
- Aucun `URLSession`, aucune résolution de nom, aucun téléchargement. Le test d’entitlements de la 041 reste en vigueur, et un test de source vérifie que les fichiers ajoutés par la 042 ne référencent ni `URLSession`, ni `NWConnection`, ni `NWPathMonitor`.

## Vérification à l’import (dans cet ordre, arrêt au premier refus)

1. **Forme du dossier** : manifestes présents, JSON valides, `manifestVersion = 1`.
2. **Confinement** : tout `relativePath` est relatif, sans `..`, sans composant vide ; tout fichier réel et tout lien symbolique **résolu** reste dans le dossier (même règle que `SemanticModelBundle.confinedArtifactURL`). Refus nommé : `artifactPathNotConfined`.
3. **Image** : `SemanticModelBundle.load(from:expectedSpace:)` de la 041 réussit (empreinte du manifeste = empreinte de l’espace, empreinte de chaque artefact, arbre du `.mlmodelc` complet).
4. **Couplage** : `pairedImageVectorSpaceID`, `modelRevision`, `dimension`, `normalization` du manifeste de texte égalent ceux de l’espace actif ; `weightPrecision = fp16`. Refus nommé : `pairingMismatch`.
5. **Texte** : SHA-256 de chaque artefact du `.mlmodelc` de texte et du tokenizer, arbre du `.mlmodelc` complet.
6. **Espace disque** : au moins 1,2 × la taille du paquet disponible sous Application Support ; sinon refus `insufficientDisk` (rien n’est copié).
7. **Copie** vers `SemanticModel/.staging-<uuid>/` avec relecture des empreintes **après** copie (pas de lien dur, pas de clonage qui partagerait les octets avec la source).
8. **Chargement d’essai** de la tour de texte depuis le dossier d’attente : formes d’entrée et de sortie vérifiées (`input_ids` `int32` `[1, 64]` ; sortie `[1, 768]` ou `[768]`, `float16`/`float32`).
9. **Contrôle de fidélité** : pour chaque entrée de `selfCheck`, découper le texte, encoder, normaliser, comparer au vecteur attendu : cosinus ≥ `minCosine`. Échec → `selfCheckFailed`. Ce contrôle détecte un tokenizer, un modèle ou un couplage faux, indépendamment des empreintes.
10. **Promotion** : renommage atomique du dossier d’attente vers `SemanticModel/<packageID>/`, puis retrait de l’ancien paquet **après** succès. Un échec avant cette étape laisse l’ancien paquet intact.

L’import est annulable avant l’étape 10. Au relancement, un `.staging-*` est supprimé sans être lu.

## États de disponibilité (publiés par l’application)

| État | Quand | Message court |
|---|---|---|
| `noModel` | Aucun paquet sous `SemanticModel/` et variable de développement absente | « Aucun modèle importé. » |
| `ready` | Paquet présent, chargé sans erreur par `SemanticModelBundle.load` | — |
| `invalid(reason)` | Paquet présent mais vérification échouée au lancement (disque altéré, empreinte différente) | « Le modèle importé est endommagé. Importez-le de nouveau. » |
| `importing(step)` | Import en cours | « Vérification… », « Copie… », « Contrôle du texte… » |

Au lancement, la vérification de l’image est celle de la 041 ; celle du texte vérifie les empreintes **sans** charger Core ML (le chargement a lieu à la première requête).

## Raisons de refus, en mots simples

| Raison interne | Texte affiché |
|---|---|
| `manifestMissing` / `manifestInvalid` | « Ce dossier ne contient pas un paquet de modèle complet. » |
| `artifactMissing` / `compiledModelTreeIncomplete` | « Il manque un fichier du modèle. » |
| `artifactHashMismatch` / `manifestFingerprintMismatch` | « Un fichier du modèle ne correspond pas à son empreinte. Il est peut-être endommagé. » |
| `artifactPathNotConfined` / `compiledModelSymlinkEscape` | « Le paquet contient un chemin qui sort du dossier. Il n’est pas importé. » |
| `vectorSpaceMismatch` / `pairingMismatch` | « Ce modèle ne correspond pas à l’analyse déjà faite sur vos photos. » |
| `insufficientDisk` | « Il n’y a pas assez de place pour copier le modèle (n Mo nécessaires). » |
| `selfCheckFailed` | « Le modèle de texte ne donne pas les résultats attendus. » |
| `modelLoadFailed` | « Le modèle ne peut pas être chargé sur cet ordinateur. » |

Aucun texte ne contient un chemin complet de l’utilisateur ni une trace brute.

## Retrait

« Retirer le modèle » supprime `SemanticModel/<packageID>/`. L’index `ai_` et ses vecteurs restent intacts ; la recherche passe à `noModel` ; l’analyse n’est plus lançable.

## Chargement de la tour de texte

- Une seule instance, `computeUnits = .cpuOnly` (comme l’encodeur d’image de la 041, mesures du POC), une file d’exécution dédiée.
- Chargée à la première requête, libérée après 300 s d’inactivité (horloge injectable pour les tests) ; libérée aussi au retrait du modèle, au changement de paquet, et sur demande d’annulation si le chargement est en cours.
- Sortie validée : dimension 768, valeurs finies, norme 1 ± 0,01 après normalisation de l’application (si `embedding` brut, normalisation L2 en `Float`). Sinon `invalidOutput`.
- Concurrence : une requête à la fois ; une nouvelle requête annule la précédente avant de commencer.

## Licences

`Resources/NOTICE-SemanticIndexing.txt` reçoit une section « tour de texte et vocabulaire » (conditions du point de contrôle, licence du vocabulaire SentencePiece). Si le repli T009 est appliqué : Apache-2.0 de `swift-transformers` et de ses dépendances résolues. Le modèle n’est pas embarqué ; la licence de **diffusion** reste ouverte (réserve de la 041).
