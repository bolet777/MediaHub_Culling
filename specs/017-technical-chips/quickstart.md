# Démonstration : chips techniques

**Date** : 2026-12-03. Slice close le même jour. Les cinq gestes ci-dessous ne sont pas consignés comme exécutés. L'accord de clôture ne les détaille pas. Ils ne sont pas des tests automatisés et ne prouveraient pas que les mots sont justes sur le plan photographique.

Lancement habituel, et seulement celui-là :

```bash
./Scripts/run-app.sh
```

Même application, même catalogue. Aucune variable d'environnement. Aucun autre bundle. Les photos déjà ouvertes suffisent. Ne pas préparer un dossier à part pour ces gestes. Ne pas parcourir une photothèque pour ajuster les mots : les coupures sont celles de `chips-v1`.

## Cinq gestes

1. Ouvrir une photo dont les indicateurs sont déjà là. Quatre chips : Netteté, Luminosité, Tons sombres, Tons clairs. Aucun chiffre brut sur ces lignes. La phrase « Description des mesures, pas un verdict. » est visible. Ouvrir « Détails du calcul » : les quatre nombres, la formule, les paramètres, « Affichage chips-v1. »
2. Lire la chip Netteté. Elle dit « Non évaluée », ou « Indisponible » si la mesure manque. Elle ne dit pas « Excellente » ni « Floue ». Le détail d'une mesure présente dit « Indice technique disponible ; qualification de netteté non disponible dans cette version ».
3. Lire Luminosité, Tons sombres et Tons clairs. Les mots sont « Plutôt sombre », « Intermédiaire », « Plutôt claire », « Aucun », « Peu », « Modérés » ou « Nombreux ». Le détail parle du niveau des codes, des seuils 29 et 225, et du pourcentage. Il ne parle pas d'une exposition réussie ni d'un extrême perdu.
4. Lancer un calcul, ou afficher une lecture qui ne correspond plus au fichier, ou une photo en erreur ou en limite. Le message d'état est visible. Les chips de caractéristiques ne montrent pas l'ancienne lecture comme actuelle.
5. Vérifier l'absence de ligne « Doublons » et d'étoiles sous les vignettes. Une décision déjà posée est toujours la même. Réduire la fenêtre jusqu'à sa taille minimale : elle ne s'élargit pas à cause des chips. Si une comparaison est ouverte, le résumé technique ne montre pas la variance.

Les variantes HEIC, le HDR et un fichier remplacé sans changer de sélection ne sont pas exigés par ces gestes. S'ils sont déjà sous les yeux, le geste 1 et le geste 4 les couvrent sans les déclarer tous vérifiés.
