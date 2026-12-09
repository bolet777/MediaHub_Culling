# Contrat : Paquet de modèle importé

## Local uniquement

- Les fichiers `.mlmodelc` (image + texte), manifest d’empreinte et ressources tokenizer résident dans le bundle de l’application **ou** dans un répertoire importé par l’utilisateur (mécanisme UI = slice future ; v1 peut exiger bundle dev/local uniquement).
- **Aucun** `URLSession`, téléchargement Sparkle, ni extraction réseau au démarrage de l’indexation.

## Vérification

À l’ouverture du pipeline d’encodage :

1. Manifeste `msiglip-image-fp16-bundle-manifest.json` présent ; `modelBundleFingerprint` = SHA256 du fichier manifeste.
2. Présence + SHA256 de chaque artefact listé **avant** `MLModel` ; échec → pas de chargement (aucun réseau).
3. Core ML chargement échoué → `modelUnavailable` + journal.

## Comportement si manquant

- Indexation ne démarre pas l’encodeur réel ; les lignes restent `pending` ou passent `unsupported` avec raison `modelMissing`.
- Les tests utilisent un `SemanticImageEncoding` injecté (mock).

## Texte (hors indexation image slice 041)

- L’encodeur texte est requis seulement pour les tests de cohérence espace vectoriel optionnels ; la slice 041 peut ne charger que l’encodeur **image** pour l’indexation.
- Le tokenizer reste versionné dans `VectorSpace` même si non exécuté en 041.

## Licences

- NOTICE application : Pillow (prétraitement), conditions du checkpoint mSigLIP (voir model card HF).
- Poids **non** versionnés dans Git.