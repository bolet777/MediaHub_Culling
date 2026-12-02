# Contrat : collections manuelles (barre latérale, bloc de la photo, affichage, gestion)

Interface utilisateur de la slice. Les textes sont **proposés** et se valident à la revue et à
l'essai ; les comportements sont ceux que les tests vérifient. La barre latérale, la feuille de nom et
la confirmation sont celles de la slice 004
(`specs/004-smart-collections/contracts/collections-barre-laterale.md`) : ce contrat dit seulement ce
qui s'y **ajoute** ou ce qui change. Le comportement des appartenances (identité, disparitions) est
dans [`appartenance-et-identite.md`](appartenance-et-identite.md).

## 1. Section « COLLECTIONS » (barre latérale)

- Sous la liste des bibliothèques, **au-dessus** de « COLLECTIONS INTELLIGENTES », pour la
  **bibliothèque affichée** seulement. Absente quand aucune bibliothèque n'est affichée.
- Titre en capitales discrètes, comme « BIBLIOTHÈQUES » : « COLLECTIONS ». À droite du titre, un
  bouton « + » (libellé d'accessibilité « Nouvelle collection »).
- Une ligne par collection manuelle, triée par nom (casse ignorée, ordre français) :
  - le nom, tronqué en fin de ligne s'il est long (une seule ligne) ;
  - à droite : le nombre de photos **présentes** (exact, jamais provisoire) ;
  - si des membres sont introuvables : un marqueur (icône d'avertissement) **en plus** du nombre,
    annoncé « n photos introuvables » à VoiceOver ; jamais la couleur seule.
- Ligne sélectionnée : celle de la collection **active** (surbrillance **et** état annoncé).
- Aucune collection : « Aucune collection. Sélectionnez une photo, puis « Ajouter à une
  collection… », ou créez-en une avec +. »
- Libellé d'accessibilité d'une ligne : « Collection À imprimer, 3 photos » (+ « , 1 photo
  introuvable »).
- **Disposition** : aucun `.fixedSize(horizontal: false, vertical: true)` ; la colonne garde sa largeur
  (200 à 300 pt) ; la section défile avec le reste de la barre latérale sans repousser le bouton
  « Ajouter un dossier ».
- Les collections intelligentes gardent leur section, inchangée (« COLLECTIONS INTELLIGENTES »).

## 2. Créer

### Depuis le bouton « + »

- Ouvre la feuille de nom de la 004 : titre « Nouvelle collection », champ « Nom » **vide et
  focalisé**, pas de ligne de règle, boutons « Annuler » et « Créer » (par défaut). Entrée crée,
  Échap annule.
- Création réussie : la feuille se ferme, la collection apparaît avec « 0 », **la vue ne change pas**
  (elle n'est pas affichée d'office), le clavier est rendu à la grille.

### Depuis une photo (« Nouvelle collection… » du menu d'ajout)

- Même feuille, même titre ; la photo sélectionnée au moment de l'ouverture est **capturée** (comme
  une décision capture sa photo). Valider crée la collection **et** y ajoute cette photo en **une
  transaction**. Si la photo a disparu entre-temps : rien n'est créé, message non modal.
- Nom vide, trop long ou déjà pris (manuelles **et** intelligentes) : la feuille **reste ouverte** avec le
  message de la 004 sous le champ ; rien n'est créé ni ajouté.
- Changement de bibliothèque pendant la feuille : elle se ferme sans rien créer.
- Pendant la feuille, les lettres sont du texte (aucune décision de tri) ; à la fermeture, le clavier
  revient à la grille.

## 3. Bloc « Collections » (panneau de droite)

- Placé sous « Votre décision » et au-dessus des mots-clés. **Absent** sans photo sélectionnée.
- Contenu :
  - une ligne par collection manuelle de la bibliothèque qui **contient** la photo : le nom (une seule
    ligne, tronqué) et un bouton « Retirer » (croix, libellé d'accessibilité « Retirer de la collection
    À imprimer ») ;
  - si aucune : « Dans aucune collection. » ;
  - une commande « Ajouter à une collection… », sous forme de menu.
- Menu d'ajout :
  - une entrée par collection manuelle de la bibliothèque affichée, triée par nom ; celles qui
    contiennent déjà la photo sont **cochées et inactives** ;
  - un séparateur, puis « Nouvelle collection… » ;
  - sans collection : seule « Nouvelle collection… » ;
  - **jamais** de collection intelligente, ni d'une autre bibliothèque.
- Choisir une collection : la photo y est ajoutée (une seule), le bloc et le nombre se mettent à
  jour, **la sélection et la vue ne changent pas**, le clavier est rendu à la grille.
- Retirer par la croix : la ligne disparaît, le nombre diminue, sans confirmation (réversible).
  Voir la section 5 pour la sélection quand la collection affichée est celle d'où l'on retire.
- Une photo dans un dossier **inaccessible** peut être ajoutée et retirée (catalogue seul).
- **Disposition** : le bloc s'étire dans le `ScrollView` du panneau, jamais au-delà ; noms tronqués sur
  une ligne ; aucune largeur minimale imposée par un nom long ; 41 collections dont une photo membre
  ne changent ni la taille minimale de la fenêtre ni les colonnes.
- Pas de raccourci clavier d'ajout ni de retrait (FR-013).

## 4. Afficher une collection

- Clic sur la ligne : la grille montre **exactement** les photos membres présentes dans la
  bibliothèque, dans l'ordre de la bibliothèque. La collection devient **active** ; le filtre par mot-clé
  et la collection intelligente éventuels sont remplacés (vue exclusive). Le clavier est rendu à la
  grille.
- Même sélection, même aperçu, mêmes pastilles de décision, mêmes flèches, mêmes touches de décision et
  même avance automatique qu'ailleurs. Une photo sélectionnée qui n'est pas membre est désélectionnée,
  sans en choisir une autre (règle de la 003).
- Barre au-dessus de la grille (celle de la 004, sa propre forme) : « Collection : À imprimer · 3 photos
  sur 29 », boutons « Quitter la collection » et « Retirer de la collection » (actif seulement avec une
  photo sélectionnée).
- Collection vide : la grille vide dit « Cette collection est vide. Sélectionnez une photo dans la
  bibliothèque, puis « Ajouter à une collection… ». », « Quitter la collection » proposé ; la collection
  n'est jamais supprimée d'office.
- « Quitter la collection », un clic sur la bibliothèque affichée, « Retirer le filtre », le choix d'un
  mot-clé ou d'une collection intelligente : la vue quitte la collection ; la sélection est conservée si
  sa photo est visible.
- Changer de bibliothèque : plus de collection active.
- Annonce vocale au changement : « Collection À imprimer. 3 photos sur 29. » / « Collection quittée. 29
  photos. ».
- **Membres introuvables** : voir [`appartenance-et-identite.md`](appartenance-et-identite.md), section 4 (message sous la
  barre).

## 5. Retirer de la collection affichée : sélection, aperçu, clavier

Quand la collection affichée est celle d'où la photo **sélectionnée** est retirée (croix du bloc ou
« Retirer de la collection » de la barre) :

1. la photo quitte la grille, le nombre diminue ;
2. la sélection passe à la **photo suivante de la grille**, à défaut la **précédente**, à défaut
   **aucune** ; l'aperçu suit la sélection ;
3. le clavier est rendu à la grille (flèches et `P` `R` `X` `U` opérationnelles aussitôt) ;
4. l'option « Passer à la photo suivante » n'intervient pas ; aucune décision n'est écrite.

Quand la photo retirée n'est **pas** celle de la collection affichée (autre vue, ou retrait depuis le bloc
d'une autre collection), la sélection et la vue ne changent pas.

Une photo qui quitte la collection **sans geste** (actualisation, disparition) laisse la sélection et
l'aperçu **vidés** sans en choisir une autre (règle de la 003).

## 6. Renommer et supprimer

- Menu contextuel de la ligne : « Renommer… » (feuille de la 004, titre « Renommer la collection »,
  champ pré-rempli) et « Supprimer… ». Actions d'accessibilité équivalentes.
- Renommer ne change que le nom ; garder son nom ou n'en changer que la casse est permis ; mêmes refus
  et messages que la création (unicité entre manuelles et intelligentes).
- Supprimer : `confirmationDialog` « Supprimer la collection « À imprimer » ? », message **« Seul le
  regroupement est supprimé. Les photos ne sont ni supprimées ni déplacées ; leurs décisions et leurs
  autres collections sont conservées. »**, boutons « Supprimer » (destructif) et « Annuler ».
  Annuler ne change rien.
- Supprimée : la ligne disparaît ; si elle était affichée, toute la bibliothèque revient (sélection
  conservée si visible) ; les appartenances de cette collection ont disparu, celles des autres sont
  intactes. Recréer une collection de même nom donne une collection vide.

## 7. Erreurs et garanties

- Aucune alerte modale d'erreur ; messages non modaux (bannière de la 003, `keywordError`) : « La
  photo n'a pas pu être ajoutée à la collection : … Rien n'a été modifié. » ; « … retirée … » ;
  « La collection n'a pas pu être enregistrée : … Rien n'a été créé. »
- Aucun fichier écrit dans un dossier de photos, aucune photo copiée, déplacée ni supprimée.
- Aucune ligne de `cull_decision` ni de `src_*` modifiée par ces commandes.
- Aucune collection vide laissée par un échec de « créer et ajouter ».

## 8. Accessibilité et clavier

- Feuille, menu, bloc, croix, confirmation : libellés complets ; le message d'erreur de la feuille est
  annoncé.
- Le menu contextuel de la ligne et les actions d'accessibilité donnent les mêmes commandes.
- Après toute commande qui ne laisse pas de feuille ouverte, le clavier de la grille est opérationnel
  aussitôt (`requestGridFocus`) ; pendant une feuille ou une confirmation, les lettres sont du texte et
  le focus n'est pas rendu à la grille.
