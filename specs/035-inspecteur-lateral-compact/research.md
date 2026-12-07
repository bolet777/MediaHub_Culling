# Recherche : Inspecteur latéral compact

Décisions prises pour [spec.md](spec.md). Aucune n’attend une clarification.

## 1. Quelle capture est la cible

**Decision**: la ligne compacte (chevron, titre, pastilles, « +N », compteurs, « + ») est la disposition visée. La capture avec l’encadré « Indicateurs techniques » et les phrases « Aucun mot-clé », « Dans aucune collection. » et « Aucune personne inscrite » est l’interface actuelle. `Maquette/droite.png` confirme la cible pour ces quatre lignes seulement.

**Rationale**: le code de `PhotoPreview`, `KeywordPanel`, `CollectionMembershipPanel` et `PersonPanel` correspond à la seconde description. Le texte de la demande décrit la première. La phrase qui inversait « existant » et « souhaitée » contredit le reste de la demande et la maquette ouverte.

**Alternatives considered**: suivre la légende des fichiers à la lettre et compacter vers l’encadré actuel. Rejeté : cela annulerait les exigences écrites.

## 2. Fonctions d’ajout réellement présentes

**Decision**: seul l’ajout à une collection manuelle existe, dans `CollectionMembershipPanel` (une photo) et dans `GroupActionPanel` (plusieurs). Aucune commande n’écrit un mot-clé ni n’associe une personne. Les « + » de la maquette sur Mots-clés et Personnes ne sont pas réalisés. Les libellés « Ajouter un mot-clé » et « Associer une personne » ne sont pas créés.

**Rationale**: la demande interdit d’inventer une fonction pour remplir la maquette. La constitution interdit une écriture de métadonnées sans décision explicite. Les slices 003 et 006 sont des lectures.

**Alternatives considered**: ajouter un « + » inerte. Rejeté : un bouton sans action est une fonction annoncée. Ouvrir le filtre ou la liste des personnes depuis ce « + ». Rejeté : ce n’est pas un ajout, et ces parcours existent déjà ailleurs.

## 3. Titre « Détails techniques »

**Decision**: `TechnicalCopy.title` devient « Détails techniques ». Les phrases des boutons et « Détails du calcul » restent. La ligne `summary` de la comparaison reste.

**Rationale**: la demande et la maquette nomment la section ainsi. Le contrat de la slice 017 figeait l’ancien titre et la carte. Cet écart est consigné dans [plan.md](plan.md). Le test de corpus de `TechnicalJobTests` vérifie des mots interdits, pas l’égalité avec l’ancien titre. « Détails techniques » n’ajoute aucun de ces mots.

**Alternatives considered**: garder « Indicateurs techniques » et n’changer que la forme. Rejeté : la demande nomme la section « Détails techniques », à ne pas confondre avec « Détails du calcul ».

## 4. Où vit l’état ouvert ou fermé

**Decision**: structure `EtatDepliage` tenue par `PhotoPreview`, au-dessus de `PreviewBody`. Pas de catalogue, pas de `UserDefaults`. Défaut : tout fermé, y compris `calculationDetailsOpen`. Changer de photo ne remet pas cet état à zéro. Relancer le processus le remet à fermé.

**Rationale**: `PreviewBody` a `.id(photo.id)`. Un `@State` à l’intérieur serait recréé à chaque photo, ce qui contredit la demande. `AppModel` mélangerait une préférence d’affichage avec le catalogue. La slice 007 mémorise l’arbre des périodes pour la session et le replie au relancement : même durée, autre surface.

**Alternatives considered**: un état par photo. Rejeté : la demande dit que l’état survit à la navigation, pas qu’il suit la photo. Une préférence persistante. Rejeté : rien ne le demande, et le relancement doit repartir fermé.

## 5. Compteur 0 et lectures incomplètes

**Decision**: Collections montre toujours le nombre, y compris 0, parce que l’appartenance n’est pas une lecture de fichier. Personnes montre le nombre, y compris 0, seulement pour une lecture terminée avec des noms, ou terminée sans nom et sans réserve. Sinon la phrase courte actuelle reste. Mots-clés : pastilles s’il y en a ; silence seulement pour « Aucun mot-clé » sans réserve ; sinon la phrase courte.

**Rationale**: les slices 003 et 006 interdisent de présenter une lecture à venir, échouée ou incomplète comme une absence. Afficher 0 dans ces cas serait cette confusion.

**Alternatives considered**: toujours 0, comme la maquette qui ne montre que le cas vide réussi. Rejeté : la maquette ne couvre pas les autres états, et les tests existants les distinguent.

## 6. « +N » et la largeur

**Decision**: fonction pure. Elle maximise le nombre de pastilles entières qui laissent la place à « +N » quand des mots-clés restent dehors. Un seul mot-clé trop long est montré entier au calcul (la vue le tronque) et ne produit pas « +N ». Au moins une pastille est prévue dès qu’il y a un mot-clé. L’ordre est celui de la photo.

**Rationale**: la demande veut une seule ligne et un nombre visible adapté à la largeur. Mesurer dans la vue et décider dans une fonction permet de tester sans fenêtre.

**Alternatives considered**: un nombre fixe de pastilles, par exemple deux comme la maquette (« Buildings », « darktable », « +4 »). Rejeté : la demande dit d’adapter le nombre à la largeur. Réserver une largeur fixe au « +N » avant de placer les pastilles. Retenu comme moyen du calcul, pas comme nombre fixe de pastilles.

## 7. Un seul ajout de collection

**Decision**: le « + » de l’en-tête est le menu existant. La ligne « Ajouter à une collection… » disparaît du contenu pour ne pas doubler la commande. Le contenu du menu ne change pas.

**Rationale**: deux commandes d’ajout divergeraient. Le geste demandé est le « + », section ouverte ou fermée.

**Alternatives considered**: garder la phrase dans le contenu ouvert et réserver le « + » à la section fermée. Rejeté : la ligne commune doit porter la commande dans les deux états.

## 8. Clavier

**Decision**: les commandes des quatre sections sont focalisables, dans l’ordre repliage, résumé, « + », contenu. Décision, note, conflit et options restent non focalisables. `PhotoGrid` n’est pas modifié : il n’agit que s’il est le premier répondeur. Aucun changement de photo ne donne le focus à l’inspecteur.

**Rationale**: aujourd’hui ces boutons sont `focusable(false)` pour laisser le clavier à la grille. La demande exige le clavier, le focus visible et des zones séparées. Rendre la grille sourde seulement quand elle n’a pas le focus est déjà le cas.

**Alternatives considered**: un mode clavier séparé. Rejeté : inutile. Rendre aussi les boutons de décision focalisables. Rejeté : ces zones sont hors slice.

## 9. Avertissement à côté du résumé

**Decision**: si des pastilles ou un compteur sont affichés et qu’un avis déjà existant les accompagne, une marque cuivre discrète est sur la ligne. Son libellé accessible reprend le texte déjà écrit. Le paragraphe complet reste dans la section ouverte. S’il n’y a pas de pastille ni de compteur, la phrase courte tient toute la ligne et la marque n’est pas ajoutée.

**Rationale**: replier ne doit pas faire disparaître le seul signe qu’une lecture est incomplète quand le résumé pourrait sembler complet.

**Alternatives considered**: toujours ouvrir la section quand un avis existe. Rejeté : la personne a fermé la section. Tout mettre dans le libellé accessible sans marque visible. Rejeté : l’avis ne serait plus vu sans lecteur d’écran.

## 10. Tests et captures

**Decision**: tests purs du résumé et du dépliage, tests de disposition à 1 020 × 640, captures opt-in `CULLING_INSPECTOR_SNAPSHOT`. VoiceOver n’est pas déclaré vérifié par les tests. Pas de mutation.

**Rationale**: principe VI. Les tests de disposition existants (`TechnicalReadingLayoutTests`, `PeopleLayoutTests`, `ManualCollectionLayoutTests`) plafonnent surtout `fittingSize`. Les raccourcir ne doit pas les faire échouer. Une assertion n’est réécrite que si la règle affichée a changé, et la vérification le dira.

**Alternatives considered**: captures lancées à chaque `swift test`. Rejeté : elles dépendent de l’écran et ne sont pas une assertion.

## 11. Hors de la maquette complète

**Decision**: décision, note, « Notes différentes », « Photo suivante automatique », « Préférences » et la ligne technique de la comparaison ne sont pas redessinés. Le bouton de lecture technique reste dans la section ouverte. L’option « Calculer à la sélection » reste sous Options.

**Rationale**: la demande le dit. `droite.png` mélange la cible de cette slice et d’autres zones.
