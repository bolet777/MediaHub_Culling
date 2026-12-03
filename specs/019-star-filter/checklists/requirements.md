# Checklist — spécification 019

Contrôle du texte, mis à jour le 2026-12-03 après les deux précisions et la commande de reprise. Ce n'est pas la validation manuelle de l'application.

- [x] Les scénarios distinguent la note de fichier, la note Culling, l'effacement, la lecture impossible et la contradiction.
- [x] Le filtre dit quelle note il utilise : la note affichée.
- [x] « Sans note », un zéro de fichier et un effacement Culling sont définis. Une absence ancienne n'est pas un effacement. `-1`, une note invalide, contradictoire ou illisible entre dans « À vérifier ».
- [x] Une étoile effacée dans Culling ne revient pas tant que la valeur externe est la même.
- [x] Un changement externe sous une intention est un conflit, sans écriture.
- [x] Les notes et les décisions de la slice 018 restent en place.
- [x] Les vues existantes s'excluent. Pas de collection intelligente, pas de constructeur de filtres.
- [x] L'écriture est spécifiée et tenue hors de la livraison. Aucune phrase ne promet une écriture universelle.
- [x] Le succès d'écriture futur exige une relecture. L'échec n'est pas un succès.
- [x] Pixels, autres métadonnées, noms, mots-clés et HDR sont des conditions de remplacement.
- [x] La sandbox et la constitution ne sont pas modifiées. L'amendement est un texte proposé.
- [x] Les essais d'écriture futurs sont limités à des copies temporaires, après accord.
- [x] Le dossier recopié est une observation, pas un jeu de tests.
- [x] `./Scripts/run-app.sh` reste la commande d'ouverture.
- [x] Les cinq décisions de lecture sont acceptées. L'écriture reste bloquée. « Reprendre la note du fichier » retire l'intention sans écrire.
