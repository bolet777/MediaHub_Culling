# Essai manuel : analyse réelle, avec et sans défilement (100 et 101)

Durée : 10 à 15 minutes. Couvre ce que le banc ne fait pas : la vraie analyse (encodeur, lectures), la vraie photothèque, le trackpad. Vérifie la cadence de l'avancement (100) et le comportement de la fenêtre après la 101.

Rien n'est vidé, rien n'est demandé en `sudo`. L'analyse écrit ses résultats dans le catalogue, comme d'habitude.

## Préparer

1. Construire la version à essayer en Release : `CULLING_CONFIGURATION=release ./Scripts/run-app.sh`. Elle utilise le catalogue habituel.
2. Il faut des photos **non encore analysées** pour voir une progression, au moins quelques centaines. Si « Librairie » est entièrement analysée, ajouter une petite bibliothèque d'essai : un dossier de copies de 300 à 1 000 photos, en lecture seule, case d'écriture décochée. Noter le choix.
3. Noter : bibliothèque, nombre de photos à analyser, écran (intégré ou externe, fréquence), alimentation.
4. Facultatif : Instruments, modèle « Time Profiler » (avec « Hitches » s'il est proposé), attaché au processus, enregistrement pendant les étapes 1 à 3.

## Étapes

| # | Geste | Attendu | Noter |
|---|---|---|---|
| 1 | Lancer l'analyse (« Analyser », ou attendre le départ automatique). Ne pas toucher la fenêtre pendant 20 s. | Le compteur d'avancement change environ deux fois par seconde, par pas de quelques photos ; il ne recule jamais. Le premier avancement s'affiche dès le départ. | Cadence perçue ; ressenti de la fenêtre au repos (curseur, survol). |
| 2 | Pendant l'analyse, défiler 10 s au trackpad en « Nom », vers le bas puis vers le haut. | Défilement régulier. | Fluide, saccadé (à quel moment), vignettes en retard. |
| 3 | Pendant l'analyse, rechercher « Contenu » (requête habituelle), puis défiler 10 s. | Ligne d'état et en-tête normaux ; défilement comparable à « Nom ». | Idem ; texte de la ligne d'état. |
| 4 | « Mettre en pause ». | L'état « en pause » s'affiche aussitôt. Le compteur ne bouge plus, même une demi-seconde après. | Délai perçu ; valeur affichée à la pause. |
| 5 | « Reprendre ». | L'analyse repart ; l'avancement s'affiche aussitôt, puis deux fois par seconde. | Délai perçu. |
| 6 | Annuler : « Annuler l'analyse » dans le panneau « Contenu » s'il est affiché. Sinon, changer de bibliothèque pendant l'analyse et noter ce que fait l'analyse. | Après l'annulation, l'état de repos s'affiche aussitôt et aucun compteur ne réapparaît. Une analyse relancée ensuite, ou celle d'une autre bibliothèque, ne montre jamais un nombre de l'ancienne. | Geste utilisé ; tout affichage tardif ou nombre venu de l'ancienne analyse. |
| 7 | Relancer et laisser finir (petite bibliothèque). | À la fin, le compte final (n sur n) et l'état terminé s'affichent sans délai ; la recherche « Contenu » trouve les nouvelles photos. | Durée totale ; état final affiché. |
| 8 | Après la fin, défiler 10 s en « Nom » puis en « Contenu ». | Comme au repos. | Ressenti. |

Pendant toute la séance : la barre d'outils garde sa disposition (champ de recherche, boutons, menu »), y compris en redimensionnant la fenêtre une fois et en ouvrant ou fermant la barre latérale.

## Rapporter

Pour chaque étape : conforme ou non, et ce qui a été vu. Joindre le `.trace` s'il a été enregistré. Un écart sur les étapes 4 à 7 (valeur tardive, état final en retard) est un défaut de la 100 ; une saccade aux étapes 2, 3 ou 8 se compare au relevé du banc ([measures.md](measures.md)).
