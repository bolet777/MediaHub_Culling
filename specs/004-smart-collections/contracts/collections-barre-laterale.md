# Contrat : collections intelligentes (barre latérale, création, affichage, gestion)

Interface utilisateur de la slice. Les textes sont **proposés** et se valident à la revue
et à l'essai ; les comportements sont ceux que les tests vérifient. Le filtre par mot-clé
(slice 003, `specs/003-photo-keywords/contracts/filtre-mots-cles.md`) n'est pas modifié :
une collection **applique** son filtre.

## 1. Section « Collections intelligentes » (barre latérale)

- Sous la liste des bibliothèques, pour la **bibliothèque affichée** seulement. Absente quand
  aucune bibliothèque n'est affichée.
- Titre en capitales discrètes comme « BIBLIOTHÈQUES » : « COLLECTIONS INTELLIGENTES ».
- Une ligne par collection, triée par nom (casse ignorée, accents conservés) :
  - ligne 1 : le nom, tronqué en fin de ligne s'il est long ;
  - ligne 2 : la règle en clair, « Mot-clé : Lieux › Architecture », tronquée de la même façon ;
  - à droite : le nombre de photos ; **provisoire** pendant une découverte ou une lecture
    (« 8… », annoncé « provisoire » à VoiceOver) ; absent pour une règle non reconnue.
- Règle non reconnue : ligne 2 = « Règle non reconnue » ; la ligne n'est pas cliquable pour
  afficher, mais peut être renommée et supprimée.
- Ligne sélectionnée : celle de la collection **active** (surbrillance **et** état annoncé,
  jamais la couleur seule).
- Aucune collection : une ligne de texte discrète « Aucune collection. Filtrez par mot-clé,
  puis choisissez « Enregistrer comme collection… ». »
- Libellé d'accessibilité d'une ligne : « Collection intelligente Architecture, règle : mot-clé
  Lieux › Architecture, 8 photos » (ou « …, nombre provisoire »).
- **Disposition** : aucun `.fixedSize(horizontal: false, vertical: true)` ; la colonne garde sa
  largeur (200 à 300 pt) ; la hauteur de la section défile avec la liste des bibliothèques ou
  dans sa propre zone, sans repousser le bouton « Ajouter un dossier ».

## 2. Création : « Enregistrer comme collection… »

- Bouton dans la barre de filtre, sur **sa propre ligne** sous la capsule « Filtre : … · Retirer le filtre » (écart constaté à la relecture T029 : une seule ligne ne tenait pas à la largeur minimale de la fenêtre). Offert **seulement** quand un
  filtre par mot-clé est actif **et** que la vue n'est pas déjà une collection.
- Ouvre une **feuille** : titre « Nouvelle collection intelligente », champ « Nom » pré-rempli
  (dernier composant du chemin, par exemple « Architecture »), ligne de règle en lecture seule
  « Règle : Mot-clé : Lieux › Architecture », boutons « Annuler » et « Créer » (par défaut).
  Le champ a le focus à l'ouverture ; Entrée crée, Échap annule.
- Nom vide, trop long ou déjà pris : la feuille **reste ouverte** et affiche le message sous le
  champ (« Ce nom est déjà utilisé dans cette bibliothèque. » / « Le nom ne peut pas être vide. » /
  « 80 caractères au plus. »). Rien n'est créé.
- Création réussie : la feuille se ferme, la collection est **active** (barre « Collection : … »),
  le clavier est rendu à la grille.
- Échec du catalogue : la feuille se ferme, message non modal « La collection n'a pas pu être
  enregistrée : … » (bannière des mots-clés), rien de fait à moitié.
- Changement de bibliothèque pendant la feuille : elle se ferme sans créer.

## 3. Afficher une collection

- Clic sur la ligne : applique le filtre de sa règle (remplace un filtre actif ou une autre
  collection), la collection devient active, le clavier est rendu à la grille.
- La grille, l'ordre, la sélection, les pastilles, l'avance automatique et la mention de
  résultat partiel ou potentiellement incomplet sont **ceux du filtre**.
- Barre au-dessus de la grille : « Collection : Architecture · 8 photos sur 29 » (+ mentions du
  filtre : « résultat partiel, lecture en cours », « Résultat potentiellement incomplet… »),
  bouton « Quitter la collection ». Pas de bouton « Enregistrer… » dans cet état.
- « Quitter la collection », clic sur la bibliothèque affichée dans la barre latérale, ou
  « Retirer le filtre » : toute la bibliothèque, sélection conservée si sa photo est visible.
- Choisir un mot-clé dans la liste ou cliquer un mot-clé du bloc : filtre ordinaire, collection
  plus active, collection inchangée.
- Collection vide (règle valide, 0 photo) : grille vide avec « Aucune photo ne porte plus ce
  mot-clé. », « Quitter la collection » proposé ; la collection n'est pas supprimée.
- Annonce vocale au changement : « Collection Architecture. 8 photos sur 29. » / « Collection
  quittée. 29 photos. ».
- Changer de bibliothèque : plus de collection active.

## 4. Renommer

- Menu contextuel de la ligne : « Renommer… ». Même feuille que la création (titre « Renommer la
  collection », champ pré-rempli du nom actuel, bouton « Renommer »). Mêmes refus et messages.
- Ne change que le nom. Garder le même nom, ou ne changer que la casse du sien, est permis.
- Action d'accessibilité équivalente sur la ligne.

## 5. Supprimer

- Menu contextuel : « Supprimer… ». Confirmation (`confirmationDialog`) : titre « Supprimer la
  collection « Architecture » ? », message « Les photos, leurs décisions et leurs mots-clés ne sont
  pas touchés. », boutons « Supprimer » (destructif) et « Annuler ».
- Confirmée : la collection disparaît ; si elle était active, toute la bibliothèque revient
  (sélection conservée si visible).
- Annuler : rien ne change.
- Action d'accessibilité équivalente sur la ligne.

## 6. Erreurs et garanties

- Aucune alerte modale d'erreur ; messages non modaux (bannière de la slice 003).
- Aucun fichier n'est écrit dans un dossier de photos ; aucune photo copiée ou déplacée.
- Aucune ligne de `cull_decision` ni de `src_*` n'est modifiée par ces commandes.
- Une collection dont la règle n'est pas reconnue n'est jamais évaluée ni réécrite.

## 7. Accessibilité et clavier

- Feuille : champ, boutons et message d'erreur ont des libellés ; le message d'erreur est annoncé.
- Menu contextuel et actions d'accessibilité donnent les mêmes commandes.
- Après une commande qui ne laisse pas de feuille ouverte, le clavier de la grille (flèches,
  `P` `R` `X` `U`) est opérationnel aussitôt. Pendant une feuille ouverte, les lettres sont du texte
  (garde de la slice 002 pour les feuilles).
