# Quickstart : Rechercher des photos semblables

**Statut** : slice non implémentée. Ce guide valide la fonction une fois livrée. Il sert aussi à juger l’utilité des premiers résultats ; il ne sert pas à régler un seuil ou à noter le modèle.

## Prérequis

- macOS 14+ et le dépôt à son emplacement courant ;
- l’espace mSigLIP actif et le parcours d’analyse de contenu existant opérationnels ;
- aucun poids supplémentaire, aucune nouvelle dépendance ;
- un petit dossier de copies, pas une photothèque personnelle.

## A. Vérifications automatisées

Pendant le développement :

```bash
cd /Volumes/Photos/_DevTools/MediaHub_Culling
swift test --filter SimilarPhoto
swift test --filter PhotoGridContextMenu
swift test --filter 'ContentRanking|ExactScan'
```

À la clôture, après les tests ciblés :

```bash
./Scripts/test.sh full
swift build
```

Résultats attendus : toutes les preuves V-01 à V-26 de [contracts/validation.md](contracts/validation.md) sont vertes ; aucune variable de modèle réel n’est nécessaire ; les attentes asynchrones sont bornées.

## B. Préparer un petit dossier d’essai

Utiliser des copies dans un dossier de laboratoire, jamais une photothèque personnelle sans accord :

- 4 à 8 variantes d’une même scène : rafale, cadrages proches, orientation ou exposition légèrement différente ;
- 2 à 4 photos de chacun de quelques sujets nettement différents ;
- si possible, un couple JPEG+DNG ;
- assez peu de fichiers pour connaître visuellement le contenu du dossier.

Faire analyser ce dossier avec le parcours d’analyse de contenu existant. Pour vérifier le message d’index partiel, conserver ensuite une copie du dossier où quelques fichiers ne sont pas encore analysés.

## C. Essai court dans la fenêtre

Lancer l’application :

```bash
./Scripts/run-app.sh
```

1. Ouvrir le dossier d’essai et activer un ou deux filtres simples.
2. Sur une variante de la scène, ouvrir le menu contextuel et choisir « Rechercher des photos semblables ».
3. Vérifier la pastille « Semblables à : [nom] » et l’absence de la photo de référence dans le résultat.
4. Regarder seulement les premiers résultats : les autres variantes de la scène devraient être utiles avant les sujets différents. Consigner ce qui surprend, sans proposer encore de seuil ni de réglage.
5. Sélectionner et parcourir plusieurs résultats : la référence affichée dans la pastille ne doit pas changer.
6. Refaire l’essai depuis une vignette différente alors qu’une sélection multiple existe : seule la vignette cliquée doit devenir la nouvelle référence.
7. Partir d’une recherche texte qui ne montre qu’une partie du dossier, puis lancer la recherche par photo : des candidates admissibles hors de ce résultat texte doivent pouvoir apparaître ; les autres filtres restent appliqués.
8. Retirer la pastille : la même vue et les autres filtres restent en place.
9. Sur l’index partiel, vérifier que l’interface dit que seules les candidates déjà analysées sont comparées.
10. Sur une référence non analysée, vérifier le message et le renvoi vers l’analyse existante ; aucune analyse ne doit démarrer seule.
11. Si le couple JPEG+DNG est groupé, vérifier qu’il apparaît comme une seule entrée et suit le vecteur du JPEG.

Résultat attendu : aucun score, aucun seuil repris de la recherche texte, aucun bouton « Afficher davantage » et au plus 30 entrées. Le dossier de copies ne reçoit aucun fichier nouveau et ses images ne sont pas modifiées.

## D. Questions d’utilité

À la fin seulement, noter brièvement :

- Les premières places regroupent-elles les variantes attendues de la scène ?
- Les sujets différents arrivent-ils assez tard pour que le parcours aide au tri ?
- Une référence différente produit-elle un ordre visiblement cohérent ?
- L’indication d’index partiel évite-t-elle de croire que toute la vue a été comparée ?

Cet essai précède toute proposition de réglage. Ne pas déduire d’un petit dossier un seuil général, une pondération ou une garantie de qualité.

## E. Preuves à consigner séparément

Dans `verification.md`, distinguer :

1. tests automatisés sur vecteurs et catalogues synthétiques ;
2. essai graphique réalisé par une personne avec le dossier de copies ;
3. utilité ressentie des premiers rangs ;
4. VoiceOver, performance à grande échelle et autres limites non vérifiées.
