# Quickstart : Navigation par années et mois

> **État au 2026-12-02 : close. Vous avez déclaré réussis les cinq contrôles ci-dessous le même jour** (résultat consigné dans `verification.md`, section 5, sans détail supplémentaire). Les nombres ci-dessous sont ceux de `research.md`, section 11 ; les tests les vérifient sur la fixture. L'agent n'émet aucune touche ni clic système, ne lance pas l'application et n'installe rien. Les fixtures prouvent **uniquement les cas qu'elles contiennent** : ce que vous verrez ne dit rien de la forme réelle de vos dossiers.

## Préparer (depuis la racine du projet)

```bash
Scripts/demo-library.sh --years                 # crée /tmp/culling-demo-years (29 photos synthétiques)
Scripts/run-app.sh                              # copie isolée de l'application (rien dans /Applications)
```

Si `/tmp/culling-demo-years` existe déjà, le script **refuse** sans rien supprimer : donnez-lui un autre chemin (`Scripts/demo-library.sh --years /tmp/culling-demo-years-2`). Dans l'application : « Ajouter un dossier… », choisissez ce dossier, attendez la fin de la lecture.

Le dossier ne contient que des images minuscules inventées. Aucune de vos bibliothèques n'est concernée.

> **Choisissez le dossier parent, celui qui contient les années** (`Photos/` qui contient `2023/`, `2024/`…), pas un dossier d'année : si vous choisissez `Photos/2024`, les mois `01`, `02`… sont les premiers niveaux, donc « Hors structure ». L'application ne devine jamais l'année d'après le nom du dossier choisi.

## Les cinq contrôles (à faire à la main, par vous)

1. **Arbre, nombres, ordre.** Sous la ligne de la bibliothèque (29), l'arbre montre, dans cet ordre (les années de la plus récente à la plus ancienne) : **2160 (1)**, **2024 (11)**, **2023 (11)**, **2022 (2)**, **1080 (1)**, **Hors structure (3)**. Dépliez 2024 : **Mars 8**, **Novembre 1**, **Sans mois 2** (les mois du calendrier, janvier d'abord). Dépliez 2023 : **Janvier 3**, **Juillet 6**, **Sans mois 2**. Aucune ligne pour septembre 2023 (dossier vide) ni pour juin 2024 (fichiers non pris en charge). 1 + 11 + 11 + 2 + 1 + 3 = 29 = le nombre de l'en-tête. **2160** et **1080** sont des dossiers de la démonstration dont le nom est quatre chiffres : ils sont classés comme des années, c'est voulu (classement par nom de dossier, pas jugement de date).
2. **Choisir un mois, une année, un reste.** Cliquez **Mars** (2024) : la grille montre **8** photos (dont celles des sous-dossiers `Export/Retouchees`) ; la barre dit « Période (dossiers) : mars 2024 · 8 photos sur 29 ». Cliquez **2024** : **11**. Cliquez **Sans mois** (2024) : **2**. Cliquez **Hors structure** : **3**. Survolez la barre : l'infobulle précise que la période vient des **dossiers**, pas de la date de prise de vue.
3. **Sélection, décision, retour.** Sélectionnez une photo de **Juillet** (2023), cliquez **Mars** (2024) : la sélection et l'aperçu se vident. Dans Mars, sélectionnez une photo, appuyez **P** (conserver) : la pastille apparaît ; cliquez **2024** : la photo reste sélectionnée. Cliquez **Toute la bibliothèque** (ou la ligne de la bibliothèque) : **29** photos, la photo est toujours sélectionnée, sa pastille est là.
4. **Une seule vue à la fois.** Avec « Mars » (2024) affiché, sélectionnez une photo, puis dans le panneau de droite « Nouvelle collection… » (la photo y est rangée) : la collection devient la vue ; la barre de la période disparaît, la ligne « Mars » n'est plus surlignée, la grille montre 1 photo. Cliquez de nouveau **Mars** : la période remplace la collection (8 photos). Rien d'autre n'est changé : vos décisions et la collection sont intactes. (Les images de démonstration n'ont ni mot-clé ni personne : ces deux autres vues sont couvertes par les tests.)
5. **Actualisation et relance.** Dans un terminal : `Scripts/demo-library.sh --years-refresh /tmp/culling-demo-years`. Dans l'application : **Actualiser (⌘R)**. L'arbre devient **2160 (1)**, **2025 (1)** (nouvelle année, au-dessus de 2024), **2024 (14)** : **Mars 9**, **Avril 2** (nouvelle ligne, entre Mars et Novembre), **Novembre 1**, **Sans mois 2** ; **2023 (11)**, **2022 (2)**, **1080 (1)**, **Hors structure (3)** ; l'en-tête dit **33**. Si une période était affichée, elle l'est encore. Quittez l'application (⌘Q) et relancez la copie : la bibliothèque est entière (33), les années de l'arbre sont **repliées**, vos décisions sont là.

Résultat à noter : réussi ou pas pour chacun des cinq, **avec vos propres mots**. Ce que vous constatez est consigné **à part** des tests, dans `verification.md`, comme pour les slices précédentes.

## Ce que ce contrôle ne dit pas

Il ne dit rien de la **forme réelle de vos dossiers** (`AAAA-MM`, `AAAA/MM-Nom`, `AAAA/AAAA-MM-JJ` sont **hors structure** ou **sans mois** par la règle stricte), ni de la **performance** sur plusieurs dizaines de milliers de photos (mesure T006, séparée), ni de la **disposition** dans toutes les largeurs de fenêtre (tests hors écran, puis votre regard), ni d'un **volume externe** débranché (couvert par un test sur dossier temporaire déplacé).
