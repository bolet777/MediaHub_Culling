# Feature Specification: Collections manuelles

**Feature Branch**: `005-manual-collections`

**Created**: 2026-12-01

**Status**: **Close le 2026-12-01** (US1 à US4) : 486 tests automatisés verts ; **sept contrôles manuels réalisés et réussis par l'utilisateur le même jour**, distincts des tests ; **le scénario facultatif des fichiers disparus (`--vanish`) n'a pas été essayé à la main** ([verification.md](verification.md)). Commit local dédié, aucun push.

**Input**: User description : « Je peux créer une collection manuelle, y ajouter des photos de ma bibliothèque, les retrouver et les retirer sans déplacer ni dupliquer les originaux. » Périmètre : création d'une collection vide avec un nom ; section « Collections » distincte des collections intelligentes ; ajout de la photo sélectionnée à une collection, avec création possible à cette occasion ; retrait d'une photo ; renommage et suppression avec confirmation ; compteur et persistance après relance ; une photo dans plusieurs collections, sans doublon dans une même collection ; collections limitées à une bibliothèque. Une photo à la fois, ni sélection multiple ni glisser-déposer. Retirer une photo ne supprime pas le fichier et ne modifie pas sa décision ; supprimer une collection ne supprime que son regroupement. Identité : voir `research.md`, section 2.

Cette slice suit la **004** (collections intelligentes, close le 2026-12-01) dont elle réutilise le nom, la feuille de nom, le menu contextuel, la confirmation, la table `cull_collection` (`kind = 'manual'`, déjà prévu) et la barre latérale. Elle est la première à **stocker des photos dans une collection** : c'est ce qui rend l'identité des photos décisive (`research.md`, section 2).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ranger une photo dans « À imprimer » et la retrouver (Priority: P1)

L'utilisateur sélectionne une photo. Dans le panneau de droite, un bloc « Collections » propose
« Ajouter à une collection… ». Le menu liste les collections de la bibliothèque et une entrée
« Nouvelle collection… » : il la choisit, tape « À imprimer », valide. La collection est créée
**et** contient la photo. Une ligne « À imprimer · 1 » apparaît dans la section « COLLECTIONS » de la
barre latérale, distincte de « COLLECTIONS INTELLIGENTES ». Il ajoute deux autres photos par le même
menu. Il clique la ligne : la grille montre ses trois photos, avec la sélection, l'aperçu, les
pastilles de décision, les flèches et les touches de tri habituels. La collection est là au
relancement, avec ses trois photos. Il peut aussi créer une collection **vide** par le bouton « + »
de l'en-tête de la section.

**Why this priority**: c'est l'usage demandé : regrouper à la main et retrouver. Essayable seule :
elle ne demande ni retrait, ni renommage, ni suppression.

**Independent Test**: sur les fixtures temporaires, créer « À imprimer » depuis une photo, y ajouter
deux autres photos, cliquer la ligne : trois photos, nombre « 3 » ; relancer (nouveau modèle sur le
même catalogue) : même collection, mêmes trois photos ; décisions et dossier de photos inchangés.

**Acceptance Scenarios**:

1. **Given** une photo sélectionnée et aucune collection manuelle, **When** l'utilisateur ouvre « Ajouter à une collection… », **Then** le menu propose « Nouvelle collection… » (et rien d'autre à cocher) ; les collections **intelligentes** ne sont jamais proposées.
2. **Given** « Nouvelle collection… » choisie depuis une photo, **When** l'utilisateur tape un nom valide et valide, **Then** la collection est créée et contient cette photo, en une seule opération ; la vue ne change pas (la collection n'est pas affichée d'office).
3. **Given** la collection créée, **When** elle apparaît dans la barre latérale, **Then** la ligne, dans la section « COLLECTIONS » (au-dessus de « COLLECTIONS INTELLIGENTES »), montre son nom et « 1 » ; le bloc « Collections » de la photo montre « À imprimer ».
4. **Given** une collection existante et une autre photo sélectionnée, **When** l'utilisateur choisit la collection dans le menu, **Then** la photo y est ajoutée, le nombre augmente, et le bloc « Collections » de la photo montre la collection.
5. **Given** une photo déjà dans la collection, **When** le menu est ouvert, **Then** la collection y est cochée et **inactive** ; aucun doublon ne peut être créé.
6. **Given** des collections manuelles, **When** l'utilisateur clique une ligne, **Then** la grille montre **exactement** les photos membres de la bibliothèque, dans l'ordre de la bibliothèque, avec les mêmes sélection, aperçu, pastilles, flèches, touches de décision et avance automatique qu'ailleurs ; une barre dit « Collection : À imprimer · 3 photos sur 29 » avec « Quitter la collection ».
7. **Given** une collection active, **When** l'utilisateur choisit « Quitter la collection », clique la bibliothèque, ou choisit un filtre par mot-clé ou une collection intelligente, **Then** la vue quitte la collection ; une photo sélectionnée visible reste sélectionnée.
8. **Given** le bouton « + » de l'en-tête, **When** l'utilisateur crée une collection vide, **Then** elle apparaît avec « 0 » ; l'ouvrir montre une grille vide qui explique comment la remplir.
9. **Given** un nom vide, d'espaces, trop long ou déjà pris dans la bibliothèque (collections manuelles **et** intelligentes, casse ignorée), **When** l'utilisateur valide, **Then** rien n'est créé ni ajouté, un message non modal l'explique et la feuille reste ouverte.
10. **Given** des collections, **When** l'application est relancée, **Then** elles sont là avec leur nom, leurs photos et leur nombre, sans relecture de fichiers.
11. **Given** des collections dans la bibliothèque A, **When** l'utilisateur affiche la bibliothèque B, **Then** elles ne sont pas montrées et ne sont pas proposées dans le menu.
12. **Given** la feuille de nom ouverte, **When** l'utilisateur tape des lettres (P, R, X, U…), **Then** elles sont du texte : aucune décision de tri n'est déclenchée ; à la fermeture, le clavier revient à la grille.

---

### User Story 2 - Retirer une photo ; une photo dans plusieurs collections (Priority: P2)

L'utilisateur retire une photo d'une collection, depuis le bloc « Collections » de la photo (croix de
la ligne) ou par « Retirer de la collection » dans la barre de la collection affichée. Le fichier et la
décision de la photo ne bougent pas ; elle reste dans la bibliothèque et dans ses autres
collections. Une photo peut appartenir à plusieurs collections ; jamais deux fois à la même.

**Why this priority**: sans retrait, une erreur de rangement est définitive. Elle suppose la story 1.

**Independent Test**: sur les fixtures, avec des décisions enregistrées, mettre une photo dans deux
collections, la retirer d'une : elle reste dans l'autre, sa décision et son fichier sont identiques,
les lignes de décision sont identiques à l'octet près.

**Acceptance Scenarios**:

1. **Given** une photo dans deux collections, **When** l'utilisateur la retire de l'une, **Then** elle n'est plus dans celle-là et reste dans l'autre ; sa décision, son fichier et ses mots-clés sont inchangés.
2. **Given** une collection affichée et la photo sélectionnée, **When** l'utilisateur choisit « Retirer de la collection », **Then** la photo quitte la grille de la collection, le nombre diminue, et la **sélection passe à la photo suivante de la grille (à défaut la précédente, à défaut aucune)** ; l'aperçu suit ; le clavier est rendu à la grille. L'option « Passer à la photo suivante » (décisions) n'intervient pas.
3. **Given** la bibliothèque entière affichée et la photo sélectionnée, **When** l'utilisateur retire la photo d'une collection par le bloc, **Then** la photo reste affichée et sélectionnée ; seule la ligne du bloc disparaît.
4. **Given** la dernière photo d'une collection retirée, **When** la collection est affichée, **Then** elle reste, à 0, avec la grille vide explicative ; rien n'est supprimé en silence.
5. **Given** une photo déjà membre, **When** l'utilisateur tente de l'ajouter à nouveau (autre chemin d'appel), **Then** rien ne change : ni doublon, ni erreur, ni nouvelle date.
6. **Given** un retrait, **When** on compare avant et après, **Then** les lignes de `cull_decision` et `src_asset`, les mots-clés lus et le dossier de photos sont identiques.
7. **Given** une photo retirée, **When** l'utilisateur veut l'y remettre, **Then** il le peut par le même menu (le retrait est réversible, donc sans confirmation).
8. **Given** une collection affichée dont la photo suivante a été sélectionnée après un retrait, **When** une décision est ensuite enregistrée avec l'avance automatique, **Then** l'avance suit la grille de la collection (comme dans toute grille affichée).

---

### User Story 3 - Renommer et supprimer une collection sans toucher aux photos (Priority: P3)

L'utilisateur renomme une collection ou la supprime, depuis le menu contextuel de sa ligne.
Supprimer une collection **supprime uniquement son regroupement** : ni fichier, ni photo de la
bibliothèque, ni décision, ni mot-clé, ni appartenance à une autre collection.

**Why this priority**: gérer ses collections est nécessaire ; créer, ranger et retirer (P1, P2)
donnent déjà la valeur.

**Independent Test**: collections avec photos et décisions ; renommer, puis supprimer l'une : les
photos et décisions sont identiques à l'octet près, l'autre collection garde ses photos, le dossier
est inchangé.

**Acceptance Scenarios**:

1. **Given** une collection, **When** l'utilisateur choisit « Renommer… » et valide un nouveau nom, **Then** seul son nom change ; ses photos et son nombre restent ; le nom survit au relancement.
2. **Given** un nom vide ou déjà pris (collections manuelles et intelligentes), **When** l'utilisateur valide, **Then** le renommage est refusé avec un message non modal et l'ancien nom reste ; ne changer que la casse de son propre nom est permis.
3. **Given** « Supprimer… », **When** la confirmation s'ouvre, **Then** elle dit que **seul le regroupement disparaît** : les photos ne sont ni supprimées ni déplacées, leurs décisions et leurs autres collections sont conservées ; l'annuler ne change rien.
4. **Given** la suppression confirmée, **When** on compare avant et après, **Then** `cull_decision`, `src_asset`, les mots-clés lus et le dossier sont identiques ; les appartenances de la collection supprimée ont disparu et celles des autres collections sont intactes.
5. **Given** la collection supprimée était affichée, **When** la suppression est confirmée, **Then** toute la bibliothèque revient, la sélection est conservée si sa photo y est.
6. **Given** les mêmes photos, **When** l'utilisateur recrée une collection de même nom, **Then** elle est vide (rien ne revient de l'ancienne).

---

### User Story 4 - Photo disparue, dossier inaccessible, fichier remplacé : rien de réattribué, rien de caché (Priority: P4)

Quand une photo rangée disparaît (fichier supprimé, déplacé ou renommé hors de l'application), la
collection **ne la perd pas en silence et ne la confond avec aucun autre fichier**. Le
membre est conservé comme **introuvable** : il n'est pas compté ni affiché dans la grille ; la ligne
de la collection porte un marqueur ; la collection affichée dit combien de photos sont
introuvables, avec leur ancien chemin, et propose de les **oublier** (avec confirmation). Un
déplacement ou un renommage est vu comme « une photo disparue » **et** « un nouveau fichier » :
l'application **ne les rapproche pas** et le dit.

**Why this priority**: ce comportement est sûr **par construction** dès la story 1 (l'appartenance
suit l'identifiant interne de la photo, jamais le chemin ; un identifiant supprimé n'est jamais réutilisé,
donc un fichier recréé n'hérite d'aucune appartenance) ; cette story
ajoute le signalement et l'action « Oublier ». Elle suppose la story 1.

**Independent Test**: collection de photos des fixtures ; supprimer un fichier, en renommer un,
en réécrire un en place dans le dossier temporaire ; actualiser : la photo réécrite est toujours
membre ; la supprimée et la renommée sont introuvables (nombre diminué, marqueur, message avec leur
ancien chemin) ; le fichier renommé, nouveau, n'est dans aucune collection ; recréer un fichier au
chemin d'une photo supprimée ne le rend membre de rien.

**Acceptance Scenarios**:

1. **Given** une photo membre dont le fichier est supprimé, **When** une découverte complète de la bibliothèque a lieu (actualisation, relancement), **Then** la photo quitte la grille et le nombre ; le membre est conservé **introuvable** ; la ligne porte un marqueur ; la collection affichée montre un message nommant l'ancien chemin.
2. **Given** la même photo ensuite **recréée** au même chemin, **When** la découverte suivante a lieu, **Then** c'est une **nouvelle** photo : elle n'est **dans aucune collection** ; l'ancien membre reste introuvable. L'appartenance n'est jamais réattribuée.
3. **Given** un fichier membre **renommé ou déplacé** hors de l'application, **When** la découverte a lieu, **Then** l'ancien membre est introuvable et le nouveau fichier est une nouvelle photo, hors collection ; le message dit qu'**aucun rapprochement n'est fait** et que l'on peut ajouter le nouveau fichier à la main.
4. **Given** un fichier membre **réécrit en place** (même chemin, taille ou date différentes), **When** la découverte a lieu, **Then** c'est la même photo : elle reste membre (limite d'identité déclarée : un fichier remplacé par une photo différente au même chemin reste membre, comme pour les décisions).
5. **Given** un dossier introuvable ou inaccessible, **When** la bibliothèque est affichée, **Then** les collections, leurs membres et leurs nombres viennent du catalogue ; les photos s'affichent comme indisponibles (slice 001) ; **aucun** membre n'est dit introuvable à cause de cela ; ajouter, retirer, renommer et supprimer restent possibles (catalogue seul).
6. **Given** des membres introuvables, **When** l'utilisateur choisit « Oublier » et confirme, **Then** seules ces appartenances sont supprimées ; annuler ne change rien ; photos, décisions et autres appartenances sont intactes.
7. **Given** une découverte interrompue ou incomplète (dossier illisible en cours de route), **When** elle se termine, **Then** aucun membre n'est devenu introuvable à cause d'elle (la suppression des photos absentes n'a lieu qu'après une découverte complète : slice 001).
8. **Given** une collection avec des introuvables, **When** l'application est relancée, **Then** ils sont toujours signalés, sans relecture de fichiers.

---

### Edge Cases

- **Nom** : mêmes règles que la slice 004 (espaces de bord retirés, NFC, 1 à 80 caractères, casse ignorée, accents conservés) ; l'unicité vaut **par bibliothèque, toutes collections confondues** (une manuelle et une intelligente ne peuvent pas porter le même nom). Doublon refusé, sans suffixe automatique.
- **Photo sans bibliothèque** ou bibliothèque sans photo : le bloc « Collections » est absent sans photo sélectionnée.
- **Photo sélectionnée dont le dossier est inaccessible** : on peut l'ajouter à une collection et l'en retirer (catalogue seul), comme on peut lui donner une décision (slice 002).
- **Collection active et changement de bibliothèque** : plus de collection active ; la feuille et la confirmation ouvertes sont fermées sans rien faire.
- **Collection active et actualisation** : la grille suit le catalogue ; une photo membre qui disparaît quitte la grille ; si elle était sélectionnée, la sélection et l'aperçu sont vidés sans en choisir une autre (comme pour le filtre : aucun geste de l'utilisateur).
- **Collection supprimée pendant qu'une autre vue est active** : la vue active n'est pas touchée.
- **Beaucoup de collections ou de membres** : la liste défile, l'ordre est alphabétique (casse ignorée, ordre français) ; performances non mesurées.
- **Plusieurs collections portant une même photo** : le bloc « Collections » de la photo les liste toutes, une ligne chacune, tronquées sur une ligne.
- **Échec d'écriture dans le catalogue** (créer, ajouter, retirer, renommer, supprimer, oublier) : message non modal, rien de fait à moitié (créer-et-ajouter est atomique), grille et décisions inchangées.
- **Création depuis une photo qui disparaît entre-temps** : la création et l'ajout échouent ensemble, avec un message ; aucune collection vide n'est laissée à la place.
- **Nom proposé** : aucun (une collection vide n'a pas de mot-clé d'où le tirer) ; le champ est vide et focalisé.
- **Collection manuelle et mot-clé** : une collection manuelle ne dépend d'aucun mot-clé ; elle n'est pas affectée par la lecture ni l'actualisation des mots-clés.

## Requirements *(mandatory)*

### Functional Requirements

**Section, création, noms**

- **FR-001**: La barre latérale DOIT montrer, sous la liste des bibliothèques et **au-dessus** de « Collections intelligentes », une section « COLLECTIONS » des collections **manuelles** de la bibliothèque affichée, triées par nom (casse ignorée). Chaque ligne DOIT montrer le nom, le nombre de photos et un état d'accessibilité clair (jamais la couleur seule). Sans collection, la section DOIT dire comment en créer une.
- **FR-002**: Un bouton « + » de l'en-tête de la section DOIT créer une collection vide par une feuille de nom (celle de la slice 004, sans nom proposé). La collection créée n'est pas affichée d'office.
- **FR-003**: Les noms DOIVENT suivre les règles de la slice 004 ; l'unicité DOIT valoir par bibliothèque entre collections manuelles **et** intelligentes. Un nom refusé DOIT l'être par un message non modal, sans rien écrire, la feuille restant ouverte.

**Ajouter**

- **FR-004**: Quand une photo est sélectionnée, le panneau de droite DOIT montrer un bloc « Collections » : les collections manuelles qui contiennent la photo (une ligne chacune) et une commande « Ajouter à une collection… » dont le menu liste les collections manuelles de la bibliothèque (celles qui contiennent déjà la photo : cochées, inactives) et « Nouvelle collection… ». Sans photo sélectionnée, le bloc est absent.
- **FR-005**: Ajouter DOIT concerner **une photo à la fois**, n'écrire que l'appartenance dans le catalogue, et ne jamais créer de doublon : le couple (collection, photo) est unique.
- **FR-006**: « Nouvelle collection… » depuis une photo DOIT créer la collection **et** y ajouter la photo dans **une seule** transaction : tout ou rien.
- **FR-007**: Une photo DOIT pouvoir appartenir à plusieurs collections.
- **FR-008**: Une collection NE DOIT contenir que des photos de **sa** bibliothèque : l'ajout d'une photo d'une autre bibliothèque DOIT être refusé par le catalogue, et le menu ne propose que les collections de la bibliothèque affichée.

**Afficher**

- **FR-009**: Cliquer une collection DOIT montrer dans la grille **exactement** ses photos présentes dans le catalogue de la bibliothèque, dans l'ordre de la bibliothèque (chemin, casse ignorée), avec les mêmes sélection, aperçu, pastilles de décision, flèches, touches de décision et avance automatique qu'une grille de bibliothèque ; la barre DOIT dire « Collection : nom · n photos sur N » et proposer « Quitter la collection » et « Retirer de la collection » (photo sélectionnée).
- **FR-010**: La vue collection DOIT être **exclusive** : choisir une collection manuelle remplace le filtre par mot-clé ou la collection intelligente affichés, et inversement ; « Quitter la collection », un clic sur la bibliothèque, le retrait du filtre et le changement de bibliothèque ramènent toute la bibliothèque, la sélection étant conservée si sa photo y est.
- **FR-011**: Le nombre d'une collection DOIT être celui des membres dont la photo est dans le catalogue de la bibliothèque (le même ensemble que la grille), suivre les ajouts, retraits et découvertes sans autre geste, et être **exact** (jamais provisoire : il ne dépend d'aucune lecture de fichier).
- **FR-012**: Les collections et leurs appartenances DOIVENT survivre au relancement ; leurs nombres reviennent du catalogue sans relire un fichier.

**Retirer, renommer, supprimer**

- **FR-013**: Retirer une photo d'une collection (croix de la ligne du bloc, ou « Retirer de la collection » de la barre) NE DOIT modifier ni le fichier, ni la photo, ni sa décision, ni ses mots-clés, ni ses autres appartenances ; il est réversible donc sans confirmation. Aucune touche du clavier n'est associée au retrait, et aucune touche de suppression de fichier n'est suggérée.
- **FR-014**: Après le retrait de la photo sélectionnée d'une collection **affichée**, la sélection DOIT passer à la photo suivante de la grille (à défaut la précédente, à défaut aucune), l'aperçu DOIT suivre, le clavier DOIT revenir à la grille ; l'option d'avance après décision NE s'applique PAS. Retirer depuis une autre vue laisse la sélection telle quelle.
- **FR-015**: Renommer ne change que le nom. Supprimer DOIT demander une confirmation qui dit que seul le regroupement disparaît ; confirmée, elle supprime la collection et **uniquement ses appartenances**, jamais une photo, une décision, un mot-clé, un fichier ni une appartenance d'une autre collection ; si elle était affichée, toute la bibliothèque revient.
- **FR-016**: Créer, ajouter, retirer, renommer, supprimer, afficher ou oublier NE DOIVENT jamais écrire dans `cull_decision` ni dans les tables `src_` ; l'application NE DOIT écrire **aucun** fichier dans un dossier de photos.

**Identité, disparitions**

- **FR-017**: L'appartenance DOIT désigner la photo par son identifiant interne (`src_asset.id`), **jamais** par son chemin. Un identifiant supprimé n'est **jamais réutilisé** pour une nouvelle photo (`AUTOINCREMENT`, prouvé par test) : un membre dont la photo a disparu NE DOIT JAMAIS être rattaché à un autre fichier, y compris un nouveau fichier au même chemin. L'application ne fait **aucun rapprochement automatique**. **Limite déclarée** (FR-020) : un fichier **remplacé sur place** (même chemin, sans découverte entre les deux) garde son identifiant et donc ses appartenances, comme ses décisions ; l'application ne peut pas le distinguer d'une réécriture.
- **FR-018**: Une photo membre dont le fichier a disparu du catalogue (découverte complète) DOIT rester un membre **introuvable** : non comptée, non affichée dans la grille, signalée par un marqueur sur la ligne et, dans la collection affichée, par un message qui donne le nombre et l'ancien chemin et dit qu'**aucun rapprochement** n'est fait pour un fichier déplacé ou renommé ; jamais supprimée en silence.
- **FR-019**: L'utilisateur DOIT pouvoir **oublier** les membres introuvables d'une collection, avec une confirmation ; cela ne supprime que ces appartenances.
- **FR-020**: Une photo réécrite en place (même chemin) DOIT rester membre. Cette limite d'identité (un fichier remplacé par une photo différente au même chemin reste membre) DOIT être déclarée dans la vérification, comme pour les décisions.
- **FR-021**: Un dossier introuvable ou inaccessible NE DOIT rendre aucun membre introuvable ; collections, membres et nombres viennent du catalogue, les photos sont affichées comme indisponibles, et toutes les commandes restent possibles.

**Erreurs, accessibilité, disposition**

- **FR-022**: Un échec du catalogue DOIT être signalé par un message non modal, ne rien laisser à moitié fait, et laisser la grille et les décisions inchangées.
- **FR-023**: Toutes les commandes DOIVENT être utilisables au clavier et à VoiceOver (feuille, menus, bloc, actions d'accessibilité équivalentes au menu contextuel) ; pendant une feuille ou une confirmation, les lettres sont du texte et le focus n'est pas rendu à la grille ; après toute commande qui ne laisse pas de feuille ouverte, le clavier de la grille est opérationnel.
- **FR-024**: L'ajout de cette fonction NE DOIT PAS changer la taille minimale de la fenêtre ni les trois colonnes, même avec de nombreuses collections, des noms longs et une photo présente dans beaucoup de collections (régression de disposition de la slice 003).
- **FR-025**: Une **seule** table DOIT être ajoutée au catalogue ; aucune table existante ne DOIT être modifiée ; les collections intelligentes ne stockent toujours aucune photo.

### Key Entities *(include if feature involves data)*

- **Collection manuelle** : un nom, une bibliothèque, un type « manuelle ». Une ligne de `cull_collection` (slice 004) ; elle n'a pas de règle.
- **Appartenance** : le lien d'**une** photo (identifiant interne) à **une** collection manuelle, avec sa date d'ajout et une copie de contexte du chemin de la photo à l'ajout (pour expliquer un membre introuvable ; jamais lue pour rattacher quoi que ce soit). Unique par (collection, photo).
- **Membre introuvable** : une appartenance dont la photo n'existe plus dans le catalogue. Conservé, non compté, signalé, oubliable.
- **Vue collection** : l'état d'affichage où la grille montre les photos d'une collection ; exclusif avec le filtre par mot-clé et la collection intelligente.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur les 29 photos de fixtures, l'utilisateur crée « À imprimer » **et** y range une première photo en **4 gestes** (sélectionner, « Ajouter à une collection… », « Nouvelle collection… », nom + « Créer ») ; une photo suivante, en **3 gestes** (sélectionner, menu, collection).
- **SC-002**: Aucune appartenance en double n'est possible (couple unique), même par deux appels successifs ou concurrents ; une photo dans trois collections apparaît dans chacune, une fois.
- **SC-003**: Après relancement (nouveau modèle sur le même catalogue), collections, appartenances et nombres sont présents, et **0 fichier** est relu.
- **SC-004**: Après retrait d'une photo, suppression d'une collection et oubli de membres introuvables, `cull_decision`, `src_asset` et les tables de mots-clés sont **identiques à l'octet près**, les 29 photos sont présentes, et l'empreinte du dossier est identique.
- **SC-005**: La grille d'une collection, son nombre dans la barre latérale et le nombre de sa barre sont **le même ensemble** ; les photos sont dans l'ordre de la bibliothèque.
- **SC-006**: Une photo supprimée puis un fichier recréé au même chemin (découverte complète entre les deux) : le nouveau fichier n'est **dans aucune collection**, l'ancien membre est introuvable ; un fichier renommé : idem ; un fichier réécrit en place : toujours membre.
- **SC-007**: Les collections d'une bibliothèque ne sont jamais listées, comptées ni proposées pour une autre ; l'ajout d'une photo d'une autre bibliothèque est refusé.
- **SC-008**: Une seule table est ajoutée (`cull_member`) ; migrations `v1` à `v4`, `upsertPhotos`, `removePhotos`, `setDecision` inchangés.
- **SC-009**: La taille minimale de la fenêtre (640 pt) et les trois colonnes sont inchangées avec 41 collections aux noms longs, une photo dans 41 collections, le menu, la feuille, la confirmation et le message d'introuvables ouverts.
- **SC-010**: La procédure manuelle de l'utilisateur tient en **moins de 10 gestes** sur un dossier de démonstration préparé par **une** commande (`quickstart.md`).

## Assumptions

- Identité : l'identité d'une photo reste son chemin (slices 001 à 004) ; les photos disparues sont retirées du catalogue par la découverte, leurs décisions deviennent inertes ; la présente slice s'aligne sur ce comportement pour les appartenances, sans le modifier (`research.md`, section 2). Aucun rapprochement des déplacements et renommages : écart assumé avec `docs/02-architecture.md` (« Identité »), qui le prévoit pour plus tard.
- Une collection manuelle n'a ni ordre manuel, ni hiérarchie, ni icône, ni couleur : ses photos sont dans l'ordre de la bibliothèque. Le champ `position` de l'étude n'est pas créé (constitution IV).
- Une photo à la fois : ni sélection multiple, ni glisser-déposer (la grille n'a pas de sélection multiple).
- Les collections sont limitées à **une** bibliothèque ; l'élargir se fera par migration.
- Les mots-clés sont ceux de la slice 003 ; une collection manuelle n'y touche pas.
- La commande d'ajout vit dans le panneau de droite ; aucun raccourci clavier n'est ajouté dans cette slice.
