# Quickstart : Tri et modes d'affichage

Essai manuel, distinct des tests automatisés. Données synthétiques seulement. Aucune bibliothèque personnelle. Ne pas lancer `Scripts/install-app.sh`. Ne rien copier dans `/Applications`.

L'application s'ouvre avec `./Scripts/run-app.sh` sur un dossier de démonstration déjà prévu par les scripts existants, ou sur un dossier temporaire fabriqué pour l'essai. Les originaux de cet essai sont des copies jetables.

Préalable : la slice est implémentée. Tant qu'elle ne l'est pas, cet essai ne se fait pas.

## 1. Sens, recherche et filtre

1. Ouvrir une bibliothèque synthétique d'au moins une dizaine de photos, dans plusieurs dossiers, avec deux noms qui ne diffèrent que par la casse.
2. Poser une recherche et un filtre qui laissent plusieurs photos.
3. Noter la première et la dernière photo, et le compteur.
4. **Trier → Décroissant.** Le compteur est le même. La première photo est l'ancienne dernière. Le menu marque Décroissant.
5. **Trier → Croissant.** L'ordre de départ revient.
6. Répéter dans une collection, sur une personne et sur une période, si la bibliothèque d'essai en a.

Attendu : seul l'ordre change. Les photos hors écran suivent le même sens (les atteindre au clavier, pas seulement regarder la première rangée).

## 2. Liste et retour aux vignettes

1. **Affichage → Liste.** Lignes compactes : vignette, nom, étoiles, décision.
2. Cliquer, ⌘-cliquer, ⇧-cliquer sur une photo hors de la première écran, ⌘A.
3. Poser une étoile et une décision. Ouvrir la vue agrandie, puis revenir : la liste, la sélection et le sens sont là.
4. Glisser la sélection sur une collection manuelle. La déposer sur une collection intelligente doit être refusé, et les fichiers ne bougent pas.
5. **Affichage → Vignettes.** La grille reprend sa densité. La sélection est la même.

## 3. Mémoire

1. Choisir Décroissant et Liste.
2. Quitter, rouvrir, afficher une autre bibliothèque synthétique s'il y en a une.
3. Le sens et le mode sont ceux choisis. Une installation qui n'a jamais choisi montre Croissant et Vignettes.

## 4. Limites

1. Réduire la fenêtre à sa plus petite taille. Les boutons restent entiers et cliquables. Une ligne montre encore vignette, nom, étoiles et décision.
2. Filtrer jusqu'à zéro photo. Changer le sens et le mode. La zone reste vide. Les menus montrent le choix.
3. Au clavier : atteindre **Trier**, ouvrir, Échap (rien ne change), choisir l'autre sens, flèches, ⌘A.
4. VoiceOver, si l'essai le couvre : nom des boutons, choix en cours, contenu d'une ligne. Sinon, le noter comme non fait.

## 5. Ce que les tests automatisés couvrent à part

À lancer pendant l'implémentation, pas à la place de l'essai ci-dessus :

```bash
swift test --filter LibraryOrderTests
swift test --filter LibraryPresentationModelTests
swift test --filter LibraryListTests
swift test --filter FilterBarLayoutTests
```

Une seule passe `swift test` et un `swift build` à la fin de la slice. Les répéter seulement si une modification ou un échec le justifie.

Le cas des 20 000 chemins et l'absence de décodage complet sont des tests, pas un défilement dans une vraie photothèque. L'essai manuel ne les remplace pas, et ils ne remplacent pas l'essai manuel.

## Non vérifié par cet essai

- Une photothèque personnelle.
- Le rendu VoiceOver, s'il n'a pas été fait au point 4.
- Les budgets de cache au-delà de ce que les tests de la slice 031 ont déjà mesuré : cette slice ne les change pas, elle ne les remesure pas.
