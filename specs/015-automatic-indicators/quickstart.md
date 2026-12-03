# Démonstration : calcul automatique

**Date** : 2026-12-03. **Réalisés par l'utilisateur le 2026-12-03.** Le constat, et seulement lui, est dans [verification.md](verification.md), section 5 : affichage immédiat des résultats existants, calcul après stabilisation de la sélection, priorité de l'analyse explicite, absence de relance en boucle après limitation, désactivation persistante de l'automatisme. Il ne couvre pas les variantes HEIC ou HDR, ni un fichier changé sans changement de sélection.

Lancement habituel, et seulement celui-là :

```bash
./Scripts/run-app.sh
```

Même application, même identifiant, même signature, même catalogue. Aucune variable d'environnement. Aucun autre bundle. Les photos déjà ouvertes suffisent. Un dossier temporaire n'est pas demandé. Le HEIC n'est pas exigé : JPEG ou PNG déjà lus, ou jamais lus, conviennent.

La case s'appelle « Calculer à la sélection ». Elle est cochée tant qu'elle n'a pas été enregistrée autrement. Le délai est inférieur à une seconde : s'arrêter sur une photo, pas seulement la traverser.

## Cinq gestes

1. Rester sur une photo déjà lue : les quatre lignes sont là tout de suite. Passer sur une photo sans lecture : les chiffres de la précédente n'y sont pas. Après un court arrêt, ses lignes apparaissent seules.
2. Traverser plusieurs photos sans s'arrêter, puis s'arrêter sur une jusqu'à ce que ses lignes apparaissent. Revenir tout de suite sur une photo seulement traversée : ce défilement ne lui a pas écrit de lecture.
3. Sélectionner trois photos. Lancer « Lire les indicateurs » ou « Recalculer les indicateurs ». La lecture du groupe va au bout, jusqu'à douze photos. Une décision déjà posée est toujours là. L'automatisme ne remplace pas ce groupe.
4. Sur une photo qui affiche déjà une erreur ou une limite (fichier illisible, format refusé, profondeur ou HDR) : rester dessus. Rien ne recommence tout seul. Le bouton permet encore un recalcul explicite. Ne pas répéter ce geste en boucle. S'il n'y a pas une telle photo, passer ce geste.
5. Décocher « Calculer à la sélection ». Changer pour une photo non lue : pas de calcul. Les lectures déjà enregistrées restent visibles en y revenant. Le bouton explicite lit encore la photo choisie. Relancer avec `./Scripts/run-app.sh` : les lectures enregistrées sont là, une analyse qui n'avait pas fini ne reprend pas d'elle-même, et la case reste dans l'état laissé.

Comparer deux photos déjà lues, ou ouvrir la vue agrandie, peut se glisser dans le geste 1 : chaque vue montre la photo affichée. Ce n'est pas un sixième geste. En comparaison, seul le volet actif est calculé automatiquement.

Remplacer un fichier pour l'invalider n'est pas un de ces gestes.
