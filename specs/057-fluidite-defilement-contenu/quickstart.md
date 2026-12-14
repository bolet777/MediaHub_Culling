# Parcours — défilement après « Contenu »

Build Release, la bibliothèque habituelle. Attendre que l'en-tête affiche le nombre de photos, sans « Exploration de la bibliothèque ».

1. Mode **Nom**. Défiler vers le bas sur plusieurs rangées, remonter, refaire le même trajet. Le défilement doit rester continu.
2. Mode **Contenu**. Lancer une recherche qui donne un résultat net et stable (par exemple `coiffeur`). Attendre que la ligne d'état ne tourne plus.
3. Défiler jusqu'en bas, remonter, refaire le trajet. Les deux sens doivent suivre le geste sans à-coup à chaque rangée, y compris au second passage.
4. Vérifier que le résultat n'a pas été amputé : ordre de pertinence, « Afficher 200 de plus » s'il y a davantage de photos, pastille de recherche, boutons d'action (sur une fenêtre large : « Analyser » et « Détails », pas un menu à la place).
5. Changer un peu la largeur de la fenêtre : la photo qui était en vue reste ancrée (slice 055).
6. Revenir en mode **Nom** et refaire le trajet du point 1.

Une fenêtre étroite, où les boutons ne tiennent plus, doit montrer « Détails ▾ ». Ce bouton ouvre le détail et les autres actions. Il ne doit pas réintroduire de saccade au défilement.
