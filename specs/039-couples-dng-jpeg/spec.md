# Feature Specification: Couples DNG+JPEG

**Feature Branch**: `039-couples-dng-jpeg` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-07

**Status**: Draft

**Input**: Une prise de vue livrée en DNG et en JPEG doit pouvoir se parcourir comme une seule entrée, sans perdre l’un ou l’autre fichier. Le diagnostic du 2026-12-07 ([diagnostic.md](diagnostic.md)) établit que le DNG n’apparaît pas parce que ce format n’est pas accepté à la découverte : il n’est ni filtré, ni regroupé, ni écarté par un échec de vignette.

## Clarifications

### Session 2026-12-07

- Q: Quand un filtre, une collection ou une recherche laisse passer un seul des deux fichiers, est-ce que l’entrée groupée cible encore les deux ? → A: Non. L’entrée groupée n’est publiée que si **les deux** membres font partie du résultat. Chaque fichier qui passe seul devient une entrée autonome pour la durée de ce résultat. La sélection d’une entrée groupée cible les deux membres, une seule fois. Une action ne reçoit pas un fichier absent du résultat. La relation de couple n’est pas défaite par le filtre.

Cette règle empêche le conflit entre « sélectionner le couple cible les deux » et « une action ne touche pas un membre exclu par le filtre ». L’autre lecture — garder le couple dès qu’un membre passe, puis modifier les deux ou n’en modifier qu’un sans le dire — est écartée.

- Q: Que devient la sélection quand on regroupe, qu’on sépare, ou qu’un filtre ne garde qu’un membre ? → A: Elle est recalculée sur les entrées publiées. L’identité d’un couple groupé est celle du JPEG : le DNG n’est pas une seconde entrée sélectionnée. Un fichier qui n’est plus dans le résultat sort de la sélection et de la cible. Il ne reste pas attaché en silence à l’entrée qui reste. Aucune autre photo n’est choisie à sa place.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Voir le DNG (Priority: P1)

En ouvrant un dossier, la personne voit chaque DNG, qu’il soit seul ou à côté d’un JPEG. Un DNG que l’application ne sait pas afficher reste dans la grille, avec un état explicite. Un JPEG illisible d’un format déjà accepté continue, comme aujourd’hui, d’être listé.

**Why this priority**: Sans cette entrée, le regroupement n’a rien à regrouper. C’est aussi la cause constatée de l’absence.

**Independent Test**: Dans un dossier temporaire, un couple `IMG_1001.DNG` + `IMG_1001.JPG`, un DNG seul `IMG_1002.DNG`, et un JPEG seul dans un autre dossier. Après découverte, les quatre fichiers sont des photos distinctes. Un DNG réduit à quelques octets reste listé comme illisible. Le dossier de photos n’est pas modifié.

**Acceptance Scenarios**:

1. **Given** un dossier qui contient `prise/IMG_1001.DNG`, `prise/IMG_1001.JPG`, `prise/IMG_1002.DNG` et `autre/IMG_1001.JPEG`, **When** la bibliothèque est découverte, **Then** les quatre fichiers sont quatre photos, et les deux DNG ne sont pas absents.
2. **Given** les mêmes fichiers nommés `.DNG`, `.JPG` et `.JPEG`, **When** la découverte relit le dossier, **Then** la casse de l’extension ne change pas le résultat.
3. **Given** un fichier `.dng` qui n’est pas une image, **When** la découverte se termine, **Then** il reste visible avec un état illisible, au même titre qu’un `.jpg` illisible.
4. **Given** un dossier qui ne contient qu’un `.cr2`, **When** la personne l’ouvre, **Then** ce RAW propriétaire n’est toujours pas une photo, et le message de dossier vide ne prétend plus que tout RAW, y compris le DNG, est refusé.
5. **Given** cette découverte, **When** on compare le dossier avant et après, **Then** aucun fichier n’a été créé, renommé, déplacé ou modifié.

---

### User Story 2 - Une prise de vue, une entrée (Priority: P1)

Quand un DNG et un JPEG sont la même prise, la grille et la liste n’en montrent qu’une entrée, avec un badge discret « DNG + JPG ». Le JPEG sert à parcourir. Un DNG seul ou un JPEG seul reste une entrée. Deux fichiers ne sont pas réunis seulement parce qu’ils ont la même heure, ni s’il y a plusieurs JPEG candidats, ni si les informations de prise de vue se contredisent.

**Why this priority**: C’est le parcours demandé. La personne trie une prise, pas deux fichiers jumeaux.

**Independent Test**: Un couple valide devient une entrée. Un DNG seul, un JPEG seul, le même nom dans un autre dossier, deux JPEG pour un DNG, et deux dates de prise de vue incompatibles restent des entrées séparées. Le badge et le compteur distinguent prises de vue et fichiers.

**Acceptance Scenarios**:

1. **Given** un seul DNG et un seul JPEG (`.jpg` ou `.jpeg`) dans le même dossier, avec le même nom sans extension, **When** aucune information de prise de vue disponible ne les contredit, **Then** la grille et la liste montrent une entrée, badgée « DNG + JPG », représentée d’abord par le JPEG.
2. **Given** un DNG sans JPEG, ou un JPEG sans DNG, **When** la personne parcourt la bibliothèque, **Then** chacun est une entrée autonome, sans badge de couple.
3. **Given** le même nom dans deux dossiers, **When** les fichiers sont découverts, **Then** ils ne forment pas un couple.
4. **Given** un DNG et deux JPEG de même nom dans le même dossier (par exemple `.jpg` et `.jpeg`), **When** le regroupement est évalué, **Then** aucun couple n’est créé.
5. **Given** deux fichiers de même nom dont les instants de prise de vue connus diffèrent de plus de 2 secondes, ou dont le numéro de boîtier connu, ou l’identifiant unique d’image connu, diffère, **Then** ils ne sont pas regroupés. Une information absente d’un côté n’est pas une contradiction. La même heure, sans le même dossier et le même nom, ne crée pas un couple.
6. **Given** dix fichiers seuls et un couple, **When** la personne lit le compteur, **Then** elle voit 11 prises de vue et 12 fichiers. Sans aucun couple dans le résultat, le libellé actuel en « photos » reste.
7. **Given** un couple déjà affiché, **When** la personne ne fait que le regrouper, **Then** aucun fichier n’est écrit.

---

### User Story 3 - Consulter le JPEG ou le DNG (Priority: P2)

Dans l’inspecteur, la personne voit les deux fichiers, leurs caractéristiques et leur disponibilité. Elle peut « Voir le JPEG », « Voir le DNG » et « Afficher séparément », puis revenir au regroupement. Le format réellement consulté est écrit. Si le DNG ne se décode pas, l’écran le dit et n’utilise pas le JPEG à la place. Changer de représentation ne change pas la prise sélectionnée.

**Why this priority**: Le badge ne suffit pas. Il faut savoir quel fichier est à l’écran, et pouvoir les séparer sans les perdre.

**Independent Test**: Sur un couple, passer du JPEG au DNG et revenir garde la même entrée sélectionnée. Un DNG illisible affiche l’échec, pas l’image du JPEG. « Afficher séparément » montre deux entrées ; « Revenir au regroupement » en remontrer une.

**Acceptance Scenarios**:

1. **Given** un couple sélectionné, **When** la personne ouvre l’inspecteur, **Then** elle voit les deux noms, le format de chacun, la disponibilité de chacun, et le format de l’image consultée.
2. **Given** le JPEG affiché, **When** elle choisit « Voir le DNG », **Then** l’image vient du fichier DNG, le libellé dit DNG, et la même entrée reste sélectionnée.
3. **Given** un DNG qui ne peut pas être décodé, **When** elle choisit « Voir le DNG », **Then** l’échec est indiqué. Le JPEG du couple n’est pas présenté comme l’aperçu de ce DNG. Le parcours du couple peut continuer à montrer le JPEG, libellé JPEG.
4. **Given** un couple, **When** elle choisit « Afficher séparément », **Then** les deux fichiers deviennent deux entrées, et « Revenir au regroupement » les réunit à nouveau sans déplacer les fichiers.
5. **Given** la vue agrandie ou la comparaison ouverte sur cette entrée, **When** la représentation change, **Then** la vue suit le fichier consulté. Un DNG illisible y montre l’échec, pas le JPEG.

---

### User Story 4 - Agir sur les fichiers vraiment visés (Priority: P2)

En affichage groupé, sélectionner l’entrée vise les deux membres. ⌘A et les actions groupées ne comptent pas un fichier deux fois. Une note, une décision ou un mot-clé nouveau posé sur le couple s’applique aux deux, dans Culling. Des valeurs déjà différentes restent visibles : la découverte et le regroupement ne les uniformisent pas. En affichage séparé, seules les entrées sélectionnées sont touchées. Un filtre qui écarte un membre l’écarte aussi de l’action.

**Why this priority**: Un couple qui compte deux fois, ou un filtre qui modifie un fichier caché, fausse le tri.

**Independent Test**: Un couple aux décisions différentes affiche la différence. Une nouvelle décision sur l’entrée groupée change les deux. Un filtre « JPEG » ne montre que le JPEG, et une décision dans ce résultat ne change pas le DNG. ⌘A sur un résultat qui mélange couples et fichiers seuls produit un ensemble de fichiers sans doublon.

**Acceptance Scenarios**:

1. **Given** un couple sans filtre, **When** la personne sélectionne l’entrée, **Then** la cible contient les deux fichiers, chacun une fois.
2. **Given** des notes, décisions ou mots-clés déjà différents, **When** le couple est découvert ou regroupé, **Then** les deux valeurs restent, et l’inspecteur les montre comme une différence.
3. **Given** cette différence, **When** la personne pose une nouvelle note, décision ou association de mot-clé sur l’entrée groupée, **Then** la nouvelle valeur est enregistrée localement pour les deux membres.
4. **Given** un filtre, une recherche, une période, une personne ou une collection qui ne retient qu’un membre, **When** le résultat s’affiche, **Then** ce membre est une entrée autonome. L’autre est absent. Une action ne le modifie pas.
5. **Given** un filtre de format qui retient à la fois JPEG et DNG, et des membres qui passent aussi les autres critères, **When** le couple est affiché, **Then** l’entrée est groupée et l’action vise les deux.
6. **Given** l’affichage séparé, **When** la personne modifie un seul fichier sélectionné, **Then** l’autre fichier garde ses valeurs.
7. **Given** ⌘A ou une action groupée, **When** le résultat contient un couple et des fichiers seuls, **Then** chaque fichier visé est compté une fois. Le compte annoncé ne double pas le couple.
8. **Given** une sélection, **When** on regroupe, on affiche séparément, ou un filtre ne garde qu’un membre, **Then** la sélection suit les entrées publiées. Un fichier sorti du résultat n’y reste pas comme cible implicite. Aucune autre photo n’est sélectionnée à sa place.

---

### User Story 5 - Écrire le JPEG, laisser le DNG dans Culling (Priority: P2)

Les capacités d’écriture déjà accordées pour le JPEG restent. Le DNG n’est pas écrit. Une note, une décision ou un mot-clé posé sur le DNG reste dans Culling, avec un état explicite. Le bilan nomme chaque membre. Le couple n’est jamais annoncé comme entièrement écrit si seul le JPEG l’est. Le regroupement n’écrit rien. Aucun sidecar n’est créé, le DNG n’est pas converti, et les métadonnées ne sont pas recopiées d’un fichier vers l’autre.

**Why this priority**: Étendre l’écriture au DNG serait une autre décision. Un bilan trop large ferait croire que le négatif a été modifié.

**Independent Test**: Sur un couple, avec l’écriture des notes déjà autorisée pour la bibliothèque, poser une note écrit le JPEG selon les règles actuelles et laisse le DNG octet pour octet, sans sidecar. Le bilan dit que le JPEG est écrit et que le DNG reste dans Culling. Sans accord d’écriture, les deux restent dans Culling et aucun fichier ne change.

**Acceptance Scenarios**:

1. **Given** un JPEG déjà pris en charge et son DNG groupé, **When** la personne enregistre une note, une décision ou un mot-clé que l’accord actuel permet d’écrire, **Then** seul le JPEG peut être modifié, et seulement dans les limites déjà livrées.
2. **Given** le même geste, **When** le bilan s’affiche, **Then** il distingue les membres. Si seul le JPEG est écrit, le texte dit que le JPEG est écrit et que le DNG reste dans Culling. Il ne dit pas que le couple est écrit.
3. **Given** un DNG, **When** la valeur change dans Culling, **Then** l’état local est explicite. Le fichier DNG reste identique, octet pour octet.
4. **Given** un simple regroupement, une séparation, un changement de représentation ou une découverte, **When** on compare le dossier, **Then** aucun original n’a changé et aucun sidecar n’a été créé.
5. **Given** un JPEG refusé par les règles d’écriture actuelles, **When** le couple reçoit une note, **Then** ce JPEG reste local pour la raison déjà prévue, et le DNG reste local. Rien n’est annoncé comme écrit.

---

### User Story 6 - Garder le reste du parcours (Priority: P3)

L’arrivée, la disparition ou l’indisponibilité d’un membre ne fait pas perdre les données de l’autre. Les collections, le glisser-déposer, la navigation, le tri et le changement de bibliothèque continuent. La relation et le choix « afficher séparément » survivent à la recréation du modèle. Une action déjà destructive nomme les fichiers qu’elle touche. Aucune suppression de fichier n’est ajoutée.

**Why this priority**: Le couple ne doit pas casser les parcours déjà livrés, ni effacer le travail fait sur un fichier quand l’autre manque.

**Independent Test**: Noter le JPEG, faire arriver le DNG ensuite : la note du JPEG reste, le DNG n’hérite pas. Retirer le DNG : le JPEG, sa note et ses collections restent. Rouvrir le catalogue : le couple et la séparation choisie sont encore là. Déposer le couple sur une collection manuelle ajoute les deux fichiers, sans doublon.

**Acceptance Scenarios**:

1. **Given** un JPEG déjà noté, décidé, associé à un mot-clé et rangé dans une collection, **When** le DNG du même nom arrive plus tard et que le couple se forme, **Then** ces données du JPEG restent. Le DNG n’en reçoit pas une copie.
2. **Given** un couple, **When** le DNG disparaît, devient indisponible ou illisible, **Then** le JPEG reste une entrée avec ses données. Le membre manquant est indiqué. Rien n’est transféré ni effacé sur le JPEG.
3. **Given** un sidecar `nom.xmp` déjà retenu par le JPEG, **When** le DNG du couple apparaît, **Then** ce sidecar reste celui du JPEG. Il n’est pas rattaché au DNG et il n’est pas recopié.
4. **Given** « Afficher séparément », **When** le modèle est recréé sur le même catalogue, **Then** les deux fichiers restent séparés jusqu’à « Revenir au regroupement ». Les notes et les décisions sont les mêmes.
5. **Given** un couple dans le résultat, **When** la personne le glisse vers une collection manuelle, **Then** les deux fichiers sont ajoutés, une fois chacun. Une collection qui ne contient qu’un membre montre ce fichier seul.
6. **Given** le tri croissant puis décroissant, une période, une personne, une recherche et un changement de bibliothèque, **When** la personne navigue, **Then** ces parcours restent ceux déjà livrés, appliqués aux entrées publiées. L’autre bibliothèque ne montre pas ce couple.
7. **Given** une action existante qui retire une appartenance ou oublie un membre introuvable, **When** elle vise un couple, **Then** elle nomme les fichiers réellement concernés. Aucune commande nouvelle ne supprime un fichier photo.

---

### Edge Cases

- Extensions `.dng`, `.DNG`, `.jpg`, `.JPG`, `.jpeg`, `.JPEG`, y compris mélangées dans un même couple.
- Même nom, dossiers différents ; même dossier, noms qui ne diffèrent que par la casse ou par la forme Unicode du texte.
- Un DNG et deux JPEG ; deux DNG et un JPEG ; trois fichiers de même nom dont aucun couple n’est évident.
- Instant de prise de vue, numéro de boîtier ou identifiant d’image contradictoires ; l’un des deux fichiers sans ces informations ; heures identiques dans deux dossiers.
- DNG ou JPEG qui arrive après l’autre ; membre supprimé, renommé, indisponible, ou illisible.
- Notes, décisions et mots-clés déjà différents, puis une valeur nouvelle posée sur le couple, puis affichage séparé.
- Filtre de format, de note, de décision ou de mot-clé qui exclut un seul membre ; filtre qui laisse passer les deux ; résultat vide.
- ⌘A, sélection mélangée, glisser-déposer, collection qui ne contient qu’un membre.
- Écriture JPEG réussie, JPEG refusé, accord d’écriture absent : le DNG reste inchangé dans tous ces cas.
- Recréation du modèle, changement de bibliothèque, tri inverse.
- Confirmation d’une action existante qui retire ou oublie : les noms annoncés sont ceux des fichiers touchés.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: L’application DOIT accepter un fichier `.dng` comme photo, quelle que soit la casse de l’extension, au même titre que `.jpg` et `.jpeg`. Un DNG seul et le DNG d’un couple DOIVENT apparaître. Les RAW propriétaires restent exclus.
- **FR-002**: Un fichier accepté que l’application ne peut pas décoder DOIT rester listé, avec un état illisible explicite. Ce refus NE DOIT PAS le retirer du résultat.
- **FR-003**: Le catalogue DOIT conserver deux fichiers et deux identités. Le couple est une relation réversible entre ces identités. Il NE DOIT PAS déplacer, renommer, fusionner ni supprimer un fichier.
- **FR-004**: Un couple automatique n’est proposé que dans la même bibliothèque et le même dossier, pour un même nom sans extension, avec exactement un DNG et exactement un JPEG (`.jpg` ou `.jpeg`). Plusieurs candidats JPEG ou DNG : pas de couple automatique.
- **FR-005**: Les informations de prise de vue disponibles servent de veto, pas de clé. Deux instants connus écartés de plus de 2 secondes, ou deux numéros de boîtier connus différents, ou deux identifiants uniques d’image connus différents, empêchent le couple. Une information manquante n’est pas une contradiction. La même heure, sans le même nom et le même dossier, ne rapproche pas. L’heure de modification du fichier n’est ni une clé ni un veto.
- **FR-006**: L’entrée groupée DOIT porter le badge « DNG + JPG » et utiliser le JPEG comme représentation initiale du parcours. Le format du fichier réellement consulté DOIT être affiché. « Voir le JPEG », « Voir le DNG », « Afficher séparément » et « Revenir au regroupement » DOIVENT exister. Changer de représentation DOIT garder l’entrée sélectionnée.
- **FR-007**: Si le DNG ne peut pas être décodé, l’application DOIT le dire. Elle NE DOIT PAS présenter le JPEG séparé comme l’aperçu de ce DNG. L’entrée peut continuer à montrer le JPEG, libellé comme JPEG.
- **FR-008**: L’entrée groupée n’est publiée que si ses deux membres font partie du résultat (filtres, recherche, période, personne, collection). Sinon, chaque membre présent est une entrée autonome. La relation reste. Sélectionner l’entrée groupée cible les deux membres, chacun une fois. ⌘A et les actions groupées ne comptent pas un membre deux fois. Une action NE DOIT PAS modifier un membre absent du résultat. En affichage séparé, l’action concerne les fichiers sélectionnés. La sélection suit les entrées publiées. Au regroupement, y compris « Revenir au regroupement », si l’un ou l’autre membre était sélectionné, l’entrée groupée est sélectionnée et sa cible est les deux membres, parce que les deux sont dans le résultat ; sinon le couple n’est pas sélectionné. « Afficher séparément » : si le couple était sélectionné, les deux nouvelles entrées le sont et la principale reste le JPEG ; sinon aucune n’est ajoutée. Un résultat qui ne garde qu’un membre laisse cette entrée sélectionnée si le couple l’était, retire l’identifiant exclu de la sélection et de la cible, et, si le membre restant est le DNG, suit son identité. Si les deux sortent, cette sélection est vidée sans photo de remplacement. « Voir le JPEG » et « Voir le DNG » ne changent ni l’entrée sélectionnée ni la cible. La cible d’un geste est figée au déclenchement : un filtre ultérieur n’y ajoute pas un membre exclu.
- **FR-009**: Une nouvelle note, décision ou association de mot-clé sur l’entrée groupée s’applique localement aux deux membres. Des valeurs préexistantes différentes restent visibles. La découverte et le regroupement ne les recopient pas d’un fichier à l’autre.
- **FR-010**: Quand le nombre de prises de vue affichées diffère du nombre de fichiers du résultat, le compteur DOIT dire les deux. S’il existe déjà un total de bibliothèque (« sur N »), il reste. Quand chaque entrée est un fichier, le libellé « photos » actuel reste.
- **FR-011**: L’écriture n’est pas étendue au DNG. Les accords et les capacités actuels du JPEG restent. Le regroupement, la séparation et le changement de représentation n’écrivent rien. Aucun sidecar n’est créé. Le DNG n’est pas converti. Les métadonnées ne sont pas recopiées d’un membre vers l’autre. Les octets du DNG restent identiques.
- **FR-012**: Le bilan d’un geste d’écriture DOIT être donné par membre. « JPEG écrit · DNG : dans Culling uniquement » est le bilan quand seul le JPEG a été écrit. Le couple NE DOIT PAS être annoncé comme entièrement écrit dans ce cas. Une valeur du DNG qui reste dans Culling DOIT avoir un état explicite.
- **FR-013**: L’arrivée, la disparition ou l’indisponibilité d’un membre NE DOIT PAS faire perdre les notes, décisions, mots-clés ni collections de l’autre. Un sidecar de nom `nom.xmp` déjà retenu par le JPEG le reste quand le DNG du couple apparaît ; il n’est pas rattaché au DNG.
- **FR-014**: Collections, glisser-déposer, navigation, tri et changement de bibliothèque restent disponibles sur les entrées publiées. Déposer un couple sur une collection manuelle ajoute les deux membres, sans doublon. Une collection qui ne contient qu’un membre montre ce fichier seul.
- **FR-015**: Le choix « afficher séparément » et la relation de couple DOIVENT survivre à la recréation du modèle. Au relancement, la représentation initiale d’un couple regroupé redevient le JPEG. Les données des deux membres sont celles qui étaient enregistrées.
- **FR-016**: Les confirmations des actions destructives déjà existantes DOIVENT nommer les fichiers réellement concernés. Cette slice N’AJOUTE PAS de suppression de fichier photo.
- **FR-017**: Les essais automatisés DOIVENT utiliser des fichiers et des catalogues temporaires. Ils DOIVENT couvrir les cas listés dans les scénarios ci-dessus, la persistance, l’écriture JPEG, l’état local du DNG, l’invariance des octets du DNG et l’absence de sidecar. Ils DOIVENT dire que des fichiers synthétiques ne prouvent pas le décodage d’un DNG d’appareil. Cet essai sur copies réelles temporaires reste nécessaire et distinct.

### Key Entities

- **Photo**: un fichier accepté, avec sa propre identité. Un DNG et un JPEG sont deux photos, même groupés.
- **Couple**: relation entre l’identité JPEG et l’identité DNG d’une même prise (même bibliothèque, même dossier, même nom). Réversible. Le choix « séparé » en fait partie et survit au relancement. La relation ne contient pas les notes ni les décisions : celles-ci restent sur chaque photo.
- **Entrée publiée**: une photo autonome ou un couple dont les deux membres sont dans le résultat. C’est ce que la grille, la liste, la sélection et les compteurs montrent.
- **Représentation**: le fichier consulté pour une entrée de couple, JPEG au départ et après un relancement, ou DNG après « Voir le DNG ». Elle ne change pas l’identité de l’entrée.
- **Cible d’action**: l’ensemble des photos réellement visées, sans doublon, limité au résultat publié.
- **Bilan d’écriture**: le résultat de chaque membre, écrit ou seulement dans Culling.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Dans un dossier temporaire contenant un couple, un DNG seul et un JPEG de même nom dans un autre dossier, les quatre fichiers sont retrouvés, et le couple valide forme une seule entrée de grille.
- **SC-002**: Sur 12 fichiers dont un couple valide, le compteur annonce 11 prises de vue et 12 fichiers. Un DNG illisible fait toujours partie de ce compte.
- **SC-003**: Parmi les cas « deux JPEG candidats », « dossiers différents », « instants écartés de plus de 2 secondes » et « même heure seule », aucun ne produit un couple automatique.
- **SC-004**: Changer de JPEG à DNG, ou l’inverse, laisse la même entrée sélectionnée. Un DNG illisible n’affiche pas l’image du JPEG à la place.
- **SC-005**: Avec un filtre qui ne laisse passer que le JPEG, une décision, une note ou un mot-clé nouveau modifie 0 champ du DNG. Sans filtre, le même geste modifie les deux enregistrements locaux, sans recopier les anciennes différences au moment du regroupement.
- **SC-006**: ⌘A puis une action groupée sur un résultat de 3 couples et 4 fichiers seuls vise 10 fichiers, chacun une fois.
- **SC-007**: Après écriture d’une note sur le couple, le bilan distingue le JPEG et le DNG, le fichier DNG a la même empreinte qu’avant, et aucun sidecar nouveau n’existe. Un JPEG qui aurait été écrit sans ce couple l’est encore selon les mêmes règles.
- **SC-008**: Après disparition du DNG, recréation du modèle, puis retour du fichier au même endroit, le JPEG a gardé sa note, sa décision, ses mots-clés et ses collections. Le choix « afficher séparément » est encore là.
- **SC-009**: Les essais sur fichiers synthétiques sont identifiés comme tels. Un essai de décodage sur de vrais DNG, en copies temporaires, reste une étape distincte et n’est pas déclaré fait par les seuls fichiers fabriqués.

## Assumptions

- Le nom sans extension se compare sans tenir compte de la casse ni de la forme Unicode décomposée, comme les noms déjà comparés pour les sidecars. `.jpg` et `.jpeg` sont deux JPEG : s’ils sont tous les deux présents, le couple n’est pas automatique.
- Deux secondes est l’écart au-delà duquel deux instants connus ne sont plus la même prise. L’application ne devine pas un fuseau horaire. Elle ne compare que des informations réellement présentes des deux côtés.
- « Afficher séparément » vaut pour ce couple, pas pour toute la bibliothèque. Au relancement, un couple non séparé se reparcourt par le JPEG.
- Le tri croissant ordonne les entrées. Le tri décroissant est l’inverse exact de cet ordre, comme aujourd’hui. Une entrée de couple prend la place de son JPEG.
- Les indicateurs techniques ne sont pas étendus au DNG. Un DNG qui ne peut pas les recevoir suit le refus déjà prévu pour un format non pris en charge, sans effacer ceux du JPEG.
- Les confirmations déjà existantes sont le retrait d’une collection, l’oubli d’un membre introuvable, la suppression d’une collection et le retrait d’une bibliothèque de la liste. Aucune ne supprime un fichier photo aujourd’hui ; cette slice ne leur ajoute pas ce pouvoir.
- Le rendu développé d’un négatif, distinct d’une image que le système sait afficher depuis le fichier DNG, n’est pas promis. Le libellé dit quel fichier est consulté. La qualité d’un DNG d’appareil se vérifie sur copies réelles, pas sur un JPEG renommé.

## Hors périmètre

- Écrire dans le DNG, créer ou modifier un sidecar, convertir le DNG, ou copier des métadonnées d’un fichier vers l’autre.
- Accepter les RAW propriétaires (CR2, CR3, NEF, ARW, RAF, ORF, RW2 et les autres).
- Grouper HEIC et JPEG, ou toute paire qui n’est pas DNG + JPEG.
- Ajouter une commande de suppression de fichier.
- Changer la navigation par dossiers d’années et de mois en une navigation par date de prise de vue.
- Réécrire l’étude d’architecture. L’écart est signalé dans le plan.
- Installer l’application, modifier les scripts, ou ouvrir des photos, catalogues ou caches personnels.
