# Données : calcul automatique

Pas de table nouvelle. Pas de colonne sur les décisions.

- Les lectures restent dans `ai_technical`, une par photo.
- L'attente et la demande en cours restent en mémoire, comme aujourd'hui. Rien à migrer pour « en cours ».
- L'interrupteur est une préférence booléenne de l'application, clé `automaticTechnicalReading`, défaut vrai. Il n'est pas une décision de tri et n'est pas dans le catalogue des photos.
- Une photo quittée n'efface pas sa ligne déjà enregistrée et n'en écrit pas une nouvelle.
- Un échec (`unsupported`, `deepColor`, `undetermined`, `unreadable`, `tooLarge`, `missing`, `changed`) bloque l'automatisme pour l'instantané déjà tenté, ou pour le fichier s'il correspond encore. Un échec « fichier changé » n'est pas relancé tant que la ligne de catalogue porte encore cette taille et cette date, même si le disque a divergé : sinon la tentative reviendrait en boucle. « Recalculer » reste possible à la main.
