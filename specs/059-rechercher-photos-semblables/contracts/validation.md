# Contrat de validation : matrice de preuves

Toutes les preuves automatisées utilisent des vecteurs, catalogues et dossiers temporaires. Aucun poids de modèle, aucune photothèque personnelle et aucun délai arbitraire.

| ID | Garantie | Preuve prévue | Exigences |
|---|---|---|---|
| V-01 | Ordre exact sur directions synthétiques, égalités stables | `SimilarPhotoRankingTests` | FR-006, FR-010, SC-001 |
| V-02 | Référence exclue avant couverture et classement | `SimilarPhotoRankingTests` | FR-010 |
| V-03 | Coupe à 30, moins de 30, zéro candidate | `SimilarPhotoRankingTests` | FR-010, SC-001 |
| V-04 | Invariant `eligible + Σ = entriesInView`, référence non comptée | `SimilarPhotoRankingTests` | FR-014, SC-006 |
| V-05 | Contrôleur : deux recherches finies dans le désordre, seule la dernière publie | `SimilarPhotoSearchControllerTests` | FR-016, SC-008 |
| V-06 | Retrait de pastille pendant calcul empêche toute publication | `SimilarPhotoSearchControllerTests` | FR-013, FR-016 |
| V-07 | Changement de bibliothèque annule et invalide | `SimilarPhotoSearchControllerTests` | FR-016, SC-008 |
| V-08 | Référence résolue uniquement par `servedEmbeddingRecord` de l’espace actif | `SimilarPhotoSearchModelTests` | FR-006, FR-007, SC-002 |
| V-09 | Vecteurs anciens, périmés, invalides, masqués ou non concordants exclus | `SimilarPhotoRankingTests`, tests de péremption existants | FR-007, SC-002 |
| V-10 | Revalidation de la référence après remplacement pendant le calcul | `SimilarPhotoSearchModelTests` | FR-016 |
| V-11 | Aucun appel à l’encodeur/tokenizer de texte | `SimilarPhotoSearchModelTests` avec doubles compteurs | FR-009 |
| V-12 | Menu contextuel passe l’identité de la cellule cliquée | `PhotoGridContextMenuTests` | FR-001, FR-002 |
| V-13 | Sélection multiple et photo principale différentes n’influencent pas la référence | `PhotoGridContextMenuTests`, `SimilarPhotoSearchModelTests` | FR-002, SC-003 |
| V-14 | Couple groupé classé une fois avec le JPEG | `SimilarPhotoRankingTests`, `ContentRankingCoupleTests` | FR-008 |
| V-15 | DNG séparé sans vecteur propre refusé comme référence/candidate | `SimilarPhotoSearchModelTests` | FR-008, FR-015 |
| V-16 | Pastille affiche le nom, se retire seule et conserve vue/filtres | `SimilarPhotoSearchModelTests`, test de présentation | FR-013, SC-005 |
| V-17 | Vue et filtres appliqués avant le classement | `SimilarPhotoSearchModelTests` | FR-004, SC-004 |
| V-18 | Recherche texte précédente ne borne pas les candidates à sa page | `SimilarPhotoSearchModelTests` | FR-005, SC-004 |
| V-19 | Texte → photo et photo → texte sont mutuellement exclusifs | `SimilarPhotoSearchModelTests` | FR-005 |
| V-20 | Changement de filtre reclasse avec le même vecteur de référence | `SimilarPhotoSearchModelTests` | FR-003 |
| V-21 | Préférence de tri de bibliothèque inchangée après entrée/sortie | `SimilarPhotoSearchModelTests` | FR-013 |
| V-22 | Couverture partielle et zéro candidate ont les textes attendus, sans score | `SimilarPhotoSearchTextTests` | FR-011, FR-014 |
| V-23 | Référence absente : état dédié, action ouvre le parcours existant, zéro analyse lancée | `SimilarPhotoSearchModelTests` | FR-015, SC-007 |
| V-24 | Clés fr/en complètes, aucun littéral visible, accessibilité de la pastille | `LocalizationCatalogTests`, `SimilarPhotoSearchTextTests` | FR-019 |
| V-25 | Photos, sidecars, lignes `src_*`, `cull_*` et `ai_*` inchangés | `SimilarPhotoSearchNoWriteTests` | FR-018 |
| V-26 | Commandes ciblées, `./Scripts/test.sh full` et `swift build` verts | journaux de clôture | tous |

## Protections critiques

La péremption et les générations sont couvertes par V-05 à V-10 avec des doubles déterministes, des fins contrôlées dans le désordre et des assertions précises. Aucune mutation n’est prévue : ces risques ne font pas partie des catégories auxquelles la constitution réserve les mutations ciblées.

## Essais graphiques séparés

Le parcours court est dans [quickstart.md](../quickstart.md). Il vérifie dans la vraie fenêtre :

- présence et cible du menu contextuel ;
- lisibilité de la pastille et des messages partiels ;
- référence fixe pendant la navigation ;
- utilité des premiers rangs sur quelques variantes d’une scène et quelques sujets différents ;
- absence de démarrage automatique de l’analyse.

Ces observations ne sont ni des tests automatisés ni une preuve générale de qualité du modèle. VoiceOver réel, Tab réel et performance sur une grande photothèque restent déclarés séparément s’ils ne sont pas exécutés.
