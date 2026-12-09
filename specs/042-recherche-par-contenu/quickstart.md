# Quickstart : Recherche par contenu dans l’interface

**Statut** : slice non implémentée. Ce document dit comment **vérifier** la slice une fois le code livré. Aucun poids de modèle dans Git ; aucune photothèque personnelle.

## Prérequis

- macOS 14+, Apple Silicon ; `swift build` / `swift test` / `./Scripts/run-app.sh` comme le dépôt.
- Un paquet de modèle produit **hors dépôt** (§ B).
- Un **dossier de laboratoire** de quelques dizaines de JPEG (copies), pas la photothèque.

## A. Tests automatisés (obligatoire à la clôture)

```bash
cd /Volumes/Photos/_DevTools/MediaHub_Culling
swift test --filter "MSigLIPTokenizer|SemanticText|SemanticModelStore|SemanticSearch|ExactScan|ContentRanking|ContentSearch"
```

Puis **une** passe complète `swift build` et `swift test` à la fin (constitution VI). Preuves attendues : V-01 à V-27 et M1 à M5 de [contracts/validation.md](contracts/validation.md).

**Porte du tokenizer (T008)** : avant la Phase 3, lancer `MSigLIPTokenizerGoldenTests`. Pour la version complète avec les corpus du prototype :

```bash
MEDIAHUB_SEMANTIC_MODEL_ROOT=/chemin/du/paquet \
  swift test --filter MSigLIPTokenizerGoldenTests
```

## B. Produire le paquet de modèle (hors application)

Le paquet contient déjà, d’après la 041, le manifeste d’image et les artefacts d’image. Il faut y ajouter la tour de texte :

1. Compiler la tour de texte du POC (étape 2) en Core ML FP16, entrée `input_ids` int32 `[1,64]`, sortie `embedding_normalise` ou `embedding`, à côté du manifeste d’image et du `.mlmodelc` image (comme le paquet démo de la 041).
2. Créer `tokenizer/` dans le paquet et y placer **`tokenizer.json`** et **`tokenizer_config.json`** (depuis le checkpoint mSigLIP étape 1). **Ne pas** copier ces fichiers à la racine du paquet.
3. Lancer l’outil (T035) sur une **copie** du paquet : il calcule les empreintes SHA-256, les vecteurs attendus des trois phrases de contrôle avec la référence Python et écrit `msiglip-text-fp16-bundle-manifest.json`.

```bash
python3 specs/042-recherche-par-contenu/outils/ajouter-manifeste-texte.py /chemin/du/paquet
```

Résultat attendu : le manifeste d’image **n’a pas changé d’un octet** (comparer son SHA-256 avant/après).

## C. Essai manuel dans la fenêtre

Suivre [checklists/recherche.md](checklists/recherche.md). En résumé :

1. Ouvrir l’application sur le dossier de laboratoire. Mode « Nom » par défaut ; le filtre par nom se comporte comme avant.
2. Passer en « Contenu » : le panneau « Chercher par ce que montre la photo » apparaît. **Importer un modèle…**, choisir le paquet ; suivre la progression ; essayer aussi un dossier incomplet (refus lisible, rien d’importé).
3. **Analyser le contenu des photos de cette bibliothèque** ; observer la progression ; **annuler** puis relancer (reprise).
4. Écrire « un canoë rouge sur un lac » puis Entrée : grille classée, pastille « Contenu : … », en-tête « k plus proches · E photos analysées sur T dans cette vue », « Proximité » cochée dans « Trier ».
5. Changer de vue (collection, période) et de filtre (étoiles) : le classement suit, sans « Préparation du modèle… » à chaque fois.
6. Pendant une analyse : le résultat ne bouge pas ; « Actualiser » apparaît, le sélectionner met à jour sans changer la sélection.
7. Retirer la pastille : l’ordre précédent revient ; « Croissant » / « Décroissant » reprennent la préférence enregistrée. Relancer l’application : la préférence n’a **pas** été modifiée par « Proximité ».
8. Dans une bibliothèque avec couple DNG+JPEG : une seule ligne, « Proximité calculée sur le JPEG » à l’inspecteur.
9. Vérifier dans le Finder : **aucun** fichier créé ou modifié dans le dossier de photos.
10. Désactiver le réseau (mode avion, ou pare-feu) : tout fonctionne.
11. Retirer le modèle dans Réglages : message de confirmation ; les photos analysées sont conservées ; la recherche redemande un import.

## D. Essai du modèle réel (opt-in)

```bash
MEDIAHUB_SEMANTIC_MODEL_ROOT=/chemin/du/paquet \
MEDIAHUB_SEMANTIC_CORPUS_IMAGES=/chemin/des/32-images \
  swift test --filter ContentSearchRealModelOptInTests
```

## E. Mesures

Remplir [measures.md](measures.md) (T036) : latence à chaud et à froid, mémoire résidente, pic, déchargement, écart du fil principal. Écrire **non mesuré** pour ce qui ne l’a pas été (Mac 8 Gio).
