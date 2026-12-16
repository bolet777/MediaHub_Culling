# Quickstart : contrôle de 078

Slice de tests seulement : l'application ne change pas, il n'y a rien à vérifier à l'écran.

## Contrôle proposé

1. Lire les deux tests :
   - `Tests/MediaHubCullingTests/PickWriteModelTests.swift`, `testNextDecisionFollowsTheFileThisQueueWroteWhenItCouldNotBeObserved` ;
   - `Tests/MediaHubCullingTests/KeywordWriteActivationTests.swift`, `testAPhotoAlreadyBeingWrittenIsNotWrittenAgainByASecondPass`.
2. Les lancer :

   ```bash
   swift test --filter 'PickWriteModelTests|KeywordWriteActivationTests'
   ```

3. Vérifier que `git diff --stat` ne touche aucun fichier de `Sources/`.
