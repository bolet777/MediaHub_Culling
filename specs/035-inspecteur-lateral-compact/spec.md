# Feature Specification: Inspecteur latéral compact

**Feature Branch**: `035-inspecteur-lateral-compact` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-07

**Status**: Draft

**Input**: Uniformiser et compacter les quatre sections de l’inspecteur droit (Détails techniques, Mots-clés, Collections, Personnes), d’après les captures jointes et `Maquette/droite.png`, sans retirer une fonction existante et sans en inventer.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Reconnaître quatre sections alignées (Priority: P1)

La personne parcourt l’inspecteur droit et trouve quatre sections de même tenue : un chevron, un titre, puis, seulement quand il y a quelque chose à résumer, un résumé, et un bouton d’ajout seulement là où l’ajout existe déjà. Plusieurs sections peuvent rester ouvertes en même temps. Passer à une autre photo ne les referme pas.

**Why this priority**: Sans cette ligne commune, les résumés et les gestes n’ont pas de place stable. Le grand encadré des indicateurs est le principal écart visuel.

**Independent Test**: Avec une photo sélectionnée, les quatre en-têtes ont la même hauteur, le même alignement et les mêmes séparateurs. Ouvrir Détails techniques et Mots-clés, puis changer de photo : les deux restent ouverts, les deux autres restent fermés. Aucun encadré ne distingue plus les détails techniques.

**Acceptance Scenarios**:

1. **Given** une photo sélectionnée, **When** la personne regarde l’inspecteur sous la décision et la note, **Then** elle voit, dans cet ordre, « Détails techniques », « Mots-clés », « Collections » et « Personnes ». Chaque en-tête est une ligne : chevron à gauche, titre, résumé s’il y en a un, commande d’ajout à droite s’il y en a une.
2. **Given** ces quatre lignes, **When** on les compare, **Then** elles partagent la même hauteur, les mêmes espacements, le même alignement vertical et la même taille de chevron et de commande. Le style reste le sombre chaud déjà en place : texte ivoire, accent cuivre ou pêche seulement là où l’application l’utilise déjà, séparateurs discrets. L’encadré arrondi qui entourait les indicateurs techniques a disparu.
3. **Given** les quatre sections fermées, **When** la personne ouvre deux d’entre elles, **Then** les deux restent ouvertes ensemble. Ouvrir la troisième ne referme pas les précédentes.
4. **Given** un mélange de sections ouvertes et fermées, **When** la personne passe à la photo suivante ou précédente, y compris depuis la grille, la vue agrandie ou la comparaison, **Then** chaque section garde son état. Le contenu affiché devient celui de la nouvelle photo.
5. **Given** l’application quittée puis rouverte, **When** l’inspecteur réapparaît, **Then** les quatre sections sont fermées. Cet état n’est pas une donnée de la photo ni du catalogue.

---

### User Story 2 - Lire le résumé sans ouvrir (Priority: P1)

La personne voit, sans déplier, s’il y a des mots-clés, des collections ou des personnes. Elle ne confond pas une absence réelle avec une lecture encore en cours.

**Why this priority**: Le gain de place vient des lignes fermées. Un résumé faux (« 0 » alors que la lecture n’est pas finie) ferait perdre une distinction déjà tenue.

**Independent Test**: Une photo à six mots-clés, aucune collection et aucune personne, lecture terminée : la ligne Mots-clés montre des pastilles sur une seule ligne puis « +N », Collections et Personnes montrent 0. Une photo pas encore lue ne montre pas ces zéros ni « Aucun mot-clé ».

**Acceptance Scenarios**:

1. **Given** la section Détails techniques fermée, **When** la personne lit sa ligne, **Then** elle ne voit que le chevron et « Détails techniques ». Pas de résumé, pas de bouton d’ajout, même si des indicateurs existent déjà.
2. **Given** une lecture de mots-clés terminée avec plusieurs mots-clés, **When** la section est fermée, **Then** les premiers mots-clés apparaissent en pastilles sur une seule ligne, dans l’ordre déjà affiché aujourd’hui. Ce qui ne tient pas est remplacé par une pastille « +N », N étant le nombre restant. Le nombre de pastilles visibles dépend de la largeur libre. Une pastille trop longue pour la ligne est tronquée ; « +N » reste visible dès qu’au moins un mot-clé est masqué.
3. **Given** tous les mots-clés tiennent sur la ligne, **When** la section est fermée, **Then** il n’y a pas de pastille « +N ».
4. **Given** une lecture terminée sans mot-clé et sans réserve d’incomplétude, **When** la section est fermée, **Then** la ligne ne porte ni pastille, ni « +N », ni la phrase « Aucun mot-clé ».
5. **Given** des collections manuelles qui contiennent la photo, ou aucune, **When** la section est fermée et qu’une seule photo est sélectionnée, **Then** la ligne montre le nombre, y compris 0. Elle ne montre pas « Dans aucune collection. ».
6. **Given** une lecture de personnes terminée, avec des noms ou vraiment aucun, **When** la section est fermée, **Then** la ligne montre le nombre de personnes nommées, y compris 0. Elle ne montre pas « Aucune personne inscrite ».
7. **Given** des mots-clés ou des personnes pas encore lus, impossibles à lire, ou lus de façon incomplète sans élément affichable, **When** la section est fermée, **Then** la ligne reprend la phrase courte déjà utilisée pour cet état (« Mots-clés pas encore lus », « Aucun mot-clé lu », « Personnes non lues », « Aucune personne lue », et les phrases de lecture en cours ou à venir). Elle ne la remplace pas par un silence ni par 0.
8. **Given** des mots-clés ou des personnes affichés et, en plus, un avertissement de lecture déjà existant, **When** la section est fermée, **Then** le résumé (pastilles ou nombre) reste, accompagné d’une marque discrète. Le paragraphe complet de l’avertissement est dans la section ouverte, pas sur la ligne.

---

### User Story 3 - Agir sans inventer de fonction (Priority: P1)

La personne ouvre une section et retrouve les commandes qu’elle a déjà. Le « + » des collections ouvre l’ajout actuel. Les mots-clés et les personnes n’ont pas d’ajout : la maquette en montre un, le produit ne le crée pas.

**Why this priority**: Compacter ne doit ni retirer un retrait, un filtre ou une navigation, ni écrire une association qui n’existe pas.

**Independent Test**: Fermée, la ligne Collections ouvre le sélecteur d’ajout en un geste, sans se déplier. Une pastille de mot-clé filtre sans déplier. « +N » déplie. Aucun bouton « Ajouter un mot-clé » ni « Associer une personne » n’existe. Déplier ne change ni la note, ni la décision, ni les appartenances.

**Acceptance Scenarios**:

1. **Given** une section ouverte, **When** la personne lit son contenu, **Then** elle retrouve tous les éléments et toutes les commandes déjà disponibles pour cette photo : indicateurs, détails du calcul, lecture et annulation ; pastilles de mots-clés, provenances et avertissements ; collections de la photo et retraits ; personnes, provenances, zones sans nom, régions non retenues et avertissements.
2. **Given** une section ouverte et vide après une lecture ou une recherche d’appartenance réellement vide, **When** la personne lit le contenu, **Then** la phrase courte actuelle reste (« Aucun mot-clé », « Dans aucune collection. », « Aucune personne inscrite », ou la variante qui dit que la lecture est incomplète). Aucun mode d’emploi permanent n’est ajouté.
3. **Given** la section Mots-clés fermée avec une pastille « +N », **When** la personne active « +N », **Then** la section s’ouvre et montre tous les mots-clés. « +N » ne filtre pas la grille et n’ouvre pas d’ajout. Il disparaît de l’en-tête une fois la section ouverte, puisque la liste complète est en dessous.
4. **Given** une seule photo sélectionnée, **When** la personne active le « + » de Collections, section ouverte ou fermée, **Then** le sélecteur actuel s’ouvre aussitôt. La section ne change pas d’état à cause de ce geste. Le sélecteur propose les collections manuelles de la bibliothèque, marque et désactive celles qui contiennent déjà la photo, refuse les collections intelligentes, et propose « Nouvelle collection… » selon les règles actuelles.
5. **Given** ce sélecteur, **When** la personne choisit une collection ou « Nouvelle collection… », **Then** le résultat est celui d’aujourd’hui : ajout sans doublon, ou feuille de création qui ajoute la photo si le nom est accepté. Annuler ne crée rien.
6. **Given** les sections Mots-clés et Personnes, **When** la personne cherche un bouton d’ajout, **Then** il n’y en a pas. Aucune commande « Ajouter un mot-clé » ni « Associer une personne » n’est affichée. Ces fonctions n’existent pas dans le produit ; cette slice ne les crée pas.
7. **Given** une pastille de mot-clé, **When** la personne l’active, section ouverte ou fermée, **Then** la grille est filtrée sur ce mot-clé, comme aujourd’hui. La section ne change pas d’état.
8. **Given** un nom de personne, **When** la personne l’active, **Then** la vue de cette personne s’ouvre, comme aujourd’hui. Le menu contextuel « Copier le nom » reste. La section ne change pas d’état.
9. **Given** une collection affichée dans la section ouverte, **When** la personne retire la photo, **Then** seule cette appartenance est retirée, comme aujourd’hui. La section reste ouverte.
10. **Given** les détails techniques ouverts, **When** la personne demande une lecture, un recalcul ou une annulation, **Then** ces commandes gardent leur effet actuel, y compris le fait que le bouton porte sur la sélection entière. Ouvrir ou fermer la section ne lance ni n’annule une lecture. « Détails du calcul » reste un second repliage, à l’intérieur, et son état suit la même mémoire que les sections pendant le changement de photo.
11. **Given** n’importe quelle section, **When** la personne l’ouvre ou la ferme, **Then** la photo sélectionnée, la décision, la note, les conflits de note, les appartenances, les mots-clés, les personnes et les fichiers restent inchangés.

---

### User Story 4 - Atteindre les commandes dans un panneau étroit (Priority: P2)

La personne utilise le clavier, un lecteur d’écran ou une fenêtre minimale. Les titres, les pastilles longues et le « + » restent atteignables, et un geste ne déclenche pas le geste voisin.

**Why this priority**: La compacité ne doit pas fusionner les zones ni rendre les commandes invisibles. Le parcours principal des trois premières histoires reste utilisable à la souris sans celle-ci.

**Independent Test**: À la largeur minimale actuelle, avec un mot-clé plus long que la ligne et vingt autres mots-clés, « +N » et le « + » des collections restent visibles et activables au clavier. Activer l’un ne déplie ni ne replie, sauf « +N » et le chevron.

**Acceptance Scenarios**:

1. **Given** le clavier sur la grille, **When** la personne passe d’une commande d’en-tête à la suivante, **Then** l’ordre est : repliage de la section, puis pastilles ou « +N » s’ils sont présents, puis « + » s’il est présent, puis le contenu ouvert. Le focus est visible. Le repliage annonce ouvert ou fermé.
2. **Given** le focus sur le « + », une pastille, un retrait ou une commande de lecture, **When** la personne l’active, **Then** seule cette commande agit. Le repliage ne change pas, sauf si la commande est le chevron, le titre de la section, ou « +N ».
3. **Given** le focus dans l’inspecteur, **When** la personne tape un raccourci de décision ou de note, **Then** ce raccourci ne s’applique pas en plus de la commande focalisée. Quand le focus est sur la grille, ces raccourcis restent ceux d’aujourd’hui.
4. **Given** un changement de photo, **When** la personne n’a pas déplacé le focus dans l’inspecteur, **Then** le focus ne s’y place pas tout seul.
5. **Given** la fenêtre à sa largeur minimale actuelle et la colonne d’aperçu à sa largeur actuelle, **When** un titre, un mot-clé, un nom de collection ou un nom de personne est très long, **Then** le texte se tronque, le chevron, le nombre ou « +N », et le « + » des collections restent visibles et activables. La largeur minimale de la fenêtre ne grandit pas.
6. **Given** les libellés accessibles, **When** une commande d’ajout existe, **Then** le « + » des collections s’appelle « Ajouter à une collection ». Les libellés « Ajouter un mot-clé » et « Associer une personne » ne sont pas créés, faute d’action correspondante. « +N » s’appelle par le nombre de mots-clés masqués et dit qu’il déplie la section.

---

### Edge Cases

- Aucune photo sélectionnée : la colonne de droite et son séparateur sont absents. Ni message vide, ni icône, ni « Lire les indicateurs », ni « Calculer à la sélection ». La grille ou la liste occupe la largeur libérée. Dès qu’une sélection existe, l’inspecteur revient à 340 pt. Les sections dépliées et la préférence de calcul sont celles d’avant le masquage. Une photo sélectionnée mais indisponible garde l’inspecteur et son état d’erreur. Rien n’est sélectionné à sa place.
- Deux photos ou plus : le bloc de décision de groupe reste à sa place et garde son propre ajout à une collection. La section Collections d’une seule photo reste absente. Mots-clés, Personnes et Détails techniques décrivent la photo principale, sous la forme compacte. Le bouton de lecture continue de porter sur toute la sélection.
- Collection intelligente : elle n’apparaît pas dans le sélecteur d’ajout et ne compte pas dans le nombre de la ligne Collections. Le refus actuel d’y déposer une photo ne change pas.
- Photo déjà dans la collection choisie : l’entrée reste visible, marquée et inactive, comme aujourd’hui.
- Aucune collection manuelle dans la bibliothèque : le « + » ouvre quand même le sélecteur, qui propose « Nouvelle collection… » comme aujourd’hui.
- Lecture qui arrive après l’affichage : le résumé passe de la phrase d’attente aux pastilles ou au nombre, sans reprendre le résumé de la photo précédente.
- Avertissement sans aucun mot-clé ou aucune personne : la phrase courte d’incomplétude tient la ligne fermée. Le 0 n’est pas affiché.
- Mots-clés et avertissement ensemble : pastilles, marque discrète, texte complet seulement une fois ouvert.
- « +N » égal à 1 : la pastille affiche « +1 » et reste distincte du « + » d’ajout.
- Section ouverte : l’en-tête garde le chevron, le titre, le nombre des collections ou des personnes, et le « + » des collections. Les pastilles et « +N » quittent l’en-tête pour ne pas doubler la liste. Le « + » n’est pas répété dans le contenu.
- Fenêtre basse : le défilement actuel de l’inspecteur continue d’atteindre les sections ouvertes.
- Vue agrandie ou comparaison : l’inspecteur droit reste. La ligne technique déjà affichée dans la comparaison, hors de ces quatre sections, ne change pas.
- Changement de bibliothèque : l’état ouvert ou fermé appartient à la fenêtre, pas à la bibliothèque ni à la photo. Masquer la colonne quand la sélection est vide ne le remet pas à fermé. Il n’est pas relu depuis le catalogue et disparaît à la fin du processus.
- Décision, note, conflit « Notes différentes », passage à la photo suivante et calcul automatique à la sélection : mêmes emplacements, mêmes libellés, mêmes effets. La maquette plus large qui redessine ces zones n’est pas appliquée.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: L’inspecteur d’une photo sélectionnée MUST présenter, sous la décision et la note, quatre sections dans cet ordre : Détails techniques, Mots-clés, Collections, Personnes.
- **FR-002**: Chaque section MUST avoir un en-tête d’une ligne : chevron à gauche, titre, résumé éventuel, commande d’ajout éventuelle à droite. Les quatre en-têtes MUST partager hauteur, espacements, alignement et taille de commande.
- **FR-003**: Le style MUST rester le sombre chaud existant, texte ivoire, accent cuivre ou pêche limité aux accents déjà utilisés, séparateurs discrets. L’encadré qui isolait les indicateurs techniques MUST disparaître.
- **FR-004**: Le titre visible de la première section MUST être « Détails techniques ». Les commandes « Lire les indicateurs », « Recalculer les indicateurs », « Lecture en cours… » et « Annuler la lecture » MUST garder leurs phrases. Le second repliage MUST garder le titre « Détails du calcul ».
- **FR-005**: Plusieurs sections MUST pouvoir rester ouvertes ensemble. Leur état MUST être indépendant, MUST survivre au changement de photo et au masquage de la colonne, et MUST revenir à fermé au prochain lancement. Il MUST NOT être enregistré dans le catalogue ni suivi avec la photo.
- **FR-006**: Ouvrir ou fermer une section MUST NOT modifier la sélection, la décision, la note, les appartenances, les mots-clés, les personnes, ni aucun fichier.
- **FR-007**: Détails techniques fermés MUST montrer uniquement le chevron et le titre. La section ouverte MUST montrer l’état, les indicateurs, l’avertissement de lecture, les détails du calcul et les commandes de lecture déjà existants. L’ouvrir MUST NOT lancer une lecture. La fermer MUST NOT annuler une lecture en cours.
- **FR-008**: Mots-clés fermés, quand des mots-clés sont affichés, MUST montrer des pastilles sur une seule ligne, puis « +N » pour le reste. N et le nombre de pastilles visibles MUST s’adapter à la largeur. L’ordre MUST être l’ordre déjà utilisé. « +N » MUST déplier la section, MUST NOT filtrer, et MUST rester distinct d’un bouton d’ajout.
- **FR-009**: Collections et Personnes MUST montrer un compteur discret, y compris 0, quand ce compteur est vrai. Le compteur de collections MUST compter seulement les collections manuelles qui contiennent la photo. Le compteur de personnes MUST compter les personnes nommées de la photo. Un état pas encore lu, non lu ou incomplet MUST garder sa phrase courte actuelle au lieu du compteur 0 ou d’un silence.
- **FR-010**: Les phrases « Aucun mot-clé », « Dans aucune collection. » et « Aucune personne inscrite » MUST NOT occuper la ligne fermée. Elles MAY rester, inchangées et courtes, dans le contenu ouvert.
- **FR-011**: Le contenu ouvert MUST conserver les actions déjà disponibles : filtrer par un mot-clé, ouvrir la vue d’une personne, copier son nom, retirer la photo d’une collection, lire ou annuler les indicateurs, ouvrir les détails du calcul.
- **FR-012**: Le bouton « + » MUST apparaître seulement pour Collections, avec le libellé accessible « Ajouter à une collection ». Il MUST ouvrir le sélecteur existant sans exiger que la section soit ouverte et sans changer son état. Le sélecteur MUST continuer à distinguer collections manuelles et intelligentes, à désactiver une collection déjà contenante, et à proposer « Nouvelle collection… ».
- **FR-013**: Aucun bouton d’ajout MUST être ajouté aux Mots-clés ni aux Personnes. Les libellés « Ajouter un mot-clé » et « Associer une personne » MUST NOT être affichés. L’absence de ces fonctions MUST rester visible dans la spécification et le plan.
- **FR-014**: Activer « + », une pastille, « +N », un nom, un retrait ou une commande de lecture MUST NOT déclencher aussi le repliage, sauf pour le chevron, le titre de section et « +N », dont le rôle est le repliage.
- **FR-015**: Les commandes de ces quatre sections MUST être atteignables au clavier, avec un focus visible, un état ouvert ou fermé annoncé, et une zone cliquable assez grande pour être visée dans la ligne compacte. Un titre ou un libellé long MUST se tronquer sans masquer le chevron, le résumé de débordement ni le « + ».
- **FR-016**: Sans photo sélectionnée, et avec plusieurs photos sélectionnées, le comportement actuel MUST rester : message et commandes techniques sans les trois autres sections dans le premier cas ; bloc de groupe et absence de la section Collections d’une seule photo dans le second. Les zones de notation, de décision et de conflit MUST rester inchangées.

### Key Entities

- **État de dépliage** : ouvert ou fermé pour chacune des quatre sections, plus l’état de « Détails du calcul ». Indépendants les uns des autres. Mémoire de l’inspecteur pendant qu’il est affiché. Pas une propriété de la photo. Absent du catalogue. Fermé au lancement.
- **Résumé de mots-clés** : préfixe des mots-clés déjà ordonnés qui tient sur une ligne, et nombre masqué. Le nombre masqué est nul quand tout tient. La pastille « +N » n’existe que si ce nombre est au moins 1.
- **Compteur de collections** : nombre entier, zéro compris, des collections manuelles qui contiennent la photo sélectionnée. Absent quand la section Collections d’une seule photo est absente.
- **Compteur de personnes** : nombre entier, zéro compris, des personnes nommées, seulement quand la lecture est terminée et que l’absence n’est pas une lecture incomplète.
- **Statut de lecture** : phrase courte déjà définie pour l’attente, l’échec ou l’incomplétude. Il remplace le compteur ou les pastilles quand un nombre ou un vide sans réserve serait faux.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sur une photo sélectionnée, les quatre en-têtes ont la même hauteur, à un point près, et les indicateurs techniques ne sont plus dans un encadré distinct.
- **SC-002**: Avec au moins six mots-clés dont un plus long que la ligne, la section fermée reste sur une seule ligne : au moins une pastille ou sa forme tronquée, et « +N » visible, à la largeur minimale actuelle de la fenêtre.
- **SC-003**: Après un aller-retour sur trois photos, chaque section est dans l’état ouvert ou fermé choisi avant le déplacement. Après un relancement, les quatre sont fermées.
- **SC-004**: Dix ouvertures et fermetures n’écrivent aucune décision, aucune note, aucune appartenance et aucun fichier, et ne changent pas la photo sélectionnée.
- **SC-005**: Le « + » des collections ouvre le sélecteur en un geste depuis la section fermée. Les sections Mots-clés et Personnes n’ont aucun bouton d’ajout.
- **SC-006**: Une section fermée et réellement vide n’affiche pas « Aucun mot-clé », « Dans aucune collection. » ni « Aucune personne inscrite ». La même section ouverte affiche encore la phrase courte correspondante.
- **SC-007**: Sans souris, une personne peut déplier une section, activer « +N » et ouvrir le sélecteur de collection. Le focus de chaque commande est visible, et l’état ouvert ou fermé est annoncé.
- **SC-008**: Les contrôles d’absence de sélection et de sélection multiple retrouvent les mêmes présences et absences qu’avant cette slice, en dehors de la forme compacte des sections qui restent affichées.

## Assumptions

- La capture qui montre « Indicateurs techniques », « Aucun mot-clé », « Dans aucune collection. » et « Aucune personne inscrite » est l’interface actuelle. La capture aux pastilles, au « +N » et aux compteurs, ainsi que `Maquette/droite.png`, décrivent la disposition visée. Le texte de la demande tranche dans ce sens. La légende qui inverserait ces deux rôles n’est pas suivie.
- `Maquette/droite.png` redessine aussi la décision, la note, le conflit, le passage automatique à la photo suivante et des préférences. Ces zones sont hors de cette slice. Seules les quatre sections le sont.
- Le « + » dessiné à droite de Mots-clés et de Personnes n’est pas implémenté. Aucune écriture de mot-clé ni d’association de personne n’existe. Le signaler remplace l’invention d’une fonction.
- Le compteur 0 des personnes n’est affiché que pour une lecture terminée sans réserve. Les autres états gardent leur phrase, pour ne pas contredire « Aucune personne lue » et « Personnes non lues ».
- L’état ouvert ou fermé dure le temps de la fenêtre, y compris quand la colonne est masquée et pendant un changement de bibliothèque. Il ne survit pas à un relancement et n’est pas une préférence.
- « Détails du calcul » partage cette mémoire. Le refermer n’est pas exigé quand on ferme « Détails techniques » : il se retrouve tel quel à la réouverture de la section.
- La colonne d’aperçu et la taille minimale de la fenêtre restent celles d’aujourd’hui.
- La marque discrète d’un avertissement, à côté de pastilles ou d’un nombre, reprend un symbole déjà utilisé pour une information ou une limite. Elle ne rédige pas un nouveau texte.
- Les essais automatisés et les captures prévus par la demande sont décrits dans le plan et le guide d’essai. Ils utilisent des données temporaires. Les captures ne remplacent pas un essai fait par une personne.
- Aucune branche git n’est créée pour cette spécification. Aucun commit, aucun envoi, aucune installation dans `/Applications`. Les scripts de lancement et d’installation ne changent pas.
