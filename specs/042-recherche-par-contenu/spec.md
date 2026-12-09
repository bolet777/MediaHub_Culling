# Feature Specification : Chercher par contenu dans l’interface

**Feature Branch** : `042-recherche-par-contenu` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created** : 2026-12-09

**Status** : **Spécifiée, planifiée, tâches écrites (2026-12-09)** ; aucune ligne de code applicatif écrite. Slice « 1b » de [07-slices-possibles.md](../../docs/05-recherche-semantique/07-slices-possibles.md).

**Input** : Passer en mode « Contenu », valider une description, obtenir une grille classée par proximité, dans la vue courante et avec les filtres déjà en place. L’index sur lequel la recherche s’appuie est celui de la [slice 041](../041-indexation-semantique-locale-persistante/spec.md), clôturée avec réserves le 2026-12-09.

**Références** : [docs/05-recherche-semantique/](../../docs/05-recherche-semantique/README.md) (surtout [04](../../docs/05-recherche-semantique/04-fonctionnement-et-experience.md) §§ 2, 7, 9), [039-couples-dng-jpeg](../039-couples-dng-jpeg/spec.md) (entrées présentées), [024-combinable-filters](../024-combinable-filters/spec.md) et [026-compact-filter-header](../026-compact-filter-header/spec.md) (filtres et en-tête), [034-sort-display-modes](../034-sort-display-modes/spec.md) (tri), [verification de la 041](../041-indexation-semantique-locale-persistante/verification.md).

## Point de départ vérifié dans le code (2026-12-09)

La 041 livre un index, pas un parcours. Avant d’écrire cette spécification, ce qui existe a été relu dans `Sources/`. Trois manques empêchent d’« essayer » la recherche, et la slice doit les combler : sans eux, la recherche ne serait qu’une couche technique sans résultat visible (constitution, principe I).

| Constat | Détail | Conséquence pour la 042 |
|---|---|---|
| L’indexation n’est lancée par aucun geste de l’interface | `AppModel.startSemanticIndexing` existe mais n’est appelée par aucune vue. L’application de production est construite avec `SemanticIndexingServices.productionUnconfigured()` : aucun modèle, aucun encodeur. | Il faut un moyen visible de fournir le modèle et de lancer l’analyse (US2, US3). |
| Aucun encodeur de texte ni découpage en jetons dans `Sources/` | Seul l’encodeur d’**image** (`CoreMLSemanticImageEncoder`) est dans le dépôt. Le découpage en jetons n’existe que dans le prototype hors dépôt de l’étape 3 (il y dépend de `swift-transformers`). L’espace vectoriel de la 041 porte `tokenizerRevision = none-indexation-image-only`. | Il faut une tour de texte complète (jetons + Core ML) **sans changer l’espace d’image** : changer son identité obligerait à réanalyser toute la photothèque ([research.md](research.md) R2). |
| Aucune lecture en bloc des vecteurs | L’API de la 041 sert un vecteur à la fois (`servedEmbeddingRecord`). | Il faut une lecture en bloc **qui applique les mêmes garanties** de péremption et de visibilité (US4). |
| `FilterCriteria` et la barre de filtres ne connaissent que le nom | Le champ de l’en-tête filtre par nom à chaque frappe. | Un second mode de champ, une pastille et une entrée « Proximité » dans « Trier » (US1). |

Ce que la 041 garantit déjà et que la 042 réutilise sans le refaire : fichier `ai_` séparé, un vecteur actif au plus par photo et par espace, exclusion des vecteurs périmés, couple DNG+JPEG encodé par le JPEG, annulation et reprise, aucun réseau (aucun droit `network.client`).

## Clarifications

### Session 2026-12-09

Décisions prises par l’agent, conformément à la constitution (« trancher les choix courants »). Chacune est motivée dans [research.md](research.md) et peut être renversée avant l’implémentation.

- Q : Comment l’utilisateur fournit-il le modèle ? → A : **Import explicite d’un dossier de paquet** (tour d’image + tour de texte), choisi par le sélecteur de dossier, vérifié par empreintes puis **copié** dans Application Support. Aucun téléchargement. Contrat : [contracts/modele-texte.md](contracts/modele-texte.md).
- Q : L’import change-t-il l’espace vectoriel de la 041 ? → A : **Non.** Le manifeste d’image est inchangé octet pour octet. La tour de texte a **son propre manifeste**, qui déclare l’espace d’image qu’elle sert. Aucun vecteur déjà calculé n’est invalidé.
- Q : D’où vient le découpage en jetons ? → A : **Écrit dans l’application**, validé par égalité exacte avec des identifiants de référence ; **porte de décision en début de slice**. Repli prévu si la porte échoue : `swift-transformers` 1.4.0 épinglé, limité à la cible média. [contracts/tokenizer.md](contracts/tokenizer.md).
- Q : Quand la recherche part-elle ? → A : **À Entrée**, en mode « Contenu ». Jamais à la frappe. Pas de détection automatique du mode.
- Q : Combien de résultats ? → A : **Les 200 entrées les plus proches**. « Afficher davantage » appartient à la slice 4 de [07](../../docs/05-recherche-semantique/07-slices-possibles.md).
- Q : Score affiché ? plancher « aucun résultat convaincant » ? → A : **Aucun score** nulle part (grille, inspecteur, infobulle). **Aucun plancher** : la liste est toujours montrée, libellée « classées par proximité ». Le plancher s’étalonne ailleurs (slice 4).
- Q : Comment l’analyse démarre-t-elle ? → A : **Par un bouton explicite**, pour la bibliothèque affichée. Aucun démarrage automatique (cohérent avec la 041). Progression visible, annulation possible. La recherche est disponible dès les premiers vecteurs.
- Q : Le résultat bouge-t-il quand l’analyse avance ? → A : **Non.** Une mention propose « Actualiser ». La sélection ne change jamais d’elle-même.
- Q : Recherche par contenu et collection intelligente ? → A : **Non enregistrable** dans cette slice. L’action est indisponible pendant une recherche par contenu, avec la raison.
- Q : Bibliothèque trop grande ? → A : plafond de **130 000 vecteurs** en mémoire (≈ 190 Mio en FP16). Au-delà, la recherche est refusée avec un message ; les mesures et l’optimisation sont la slice 6.
- Q : Recherche à l’intérieur d’une vue qui comporte des couples DNG+JPEG ? → A : le classement porte sur les **entrées présentées** ; le fichier analysé d’un couple est le JPEG. [contracts/classement.md](contracts/classement.md).

### Questions bloquantes

Aucune. Les marqueurs de clarification sont à zéro ; les décisions ci-dessus relèvent de l’implémentation ou de réglages proposés par l’étude.

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Décrire une photo et obtenir une grille classée (Priority: P1)

L’utilisateur passe le champ de l’en-tête en mode « Contenu », tape une description (« chien sur une plage »), valide par Entrée. La grille montre les photos les plus proches de cette description, de la plus proche à la moins proche, **dans la vue courante** (bibliothèque, collection, personne, période, note, règle) **et avec les filtres déjà actifs** (décision, étoiles, mot-clé, nom, format). Une pastille « Contenu : chien sur une plage » rappelle la recherche ; la retirer rend la grille d’avant.

**Why this priority** : c’est le plus petit parcours encore absent. Sans lui, l’index de la 041 n’a aucun usage.

**Independent Test** : bibliothèque temporaire de photos synthétiques avec vecteurs écrits à la main dans le fichier sémantique, encodeur de texte remplacé par un double déterministe qui fait correspondre une description à une direction connue. Valider la description : l’ordre de la grille est celui des produits scalaires, coupé à 200, départagé par chemin. Aucun poids de modèle n’est utilisé.

**Acceptance Scenarios** :

1. **Given** un modèle prêt et des photos analysées, **When** l’utilisateur choisit « Contenu », tape une description et valide par Entrée, **Then** la grille affiche les entrées par proximité décroissante, au plus 200, avec la pastille « Contenu : … » et l’entrée « Proximité » cochée dans « Trier ».
2. **Given** une vue « collection manuelle » et un filtre « Rejeter », **When** la recherche est validée, **Then** seules les photos de la collection **et** rejetées reçoivent un rang ; aucune photo hors de ce résultat ne revient pour compléter les 200.
3. **Given** une recherche active, **When** l’utilisateur retire la pastille (ou « Tout effacer »), **Then** l’ordre précédent revient, la vue reste affichée, la sélection est conservée si la photo est encore affichée.
4. **Given** une recherche active, **When** l’utilisateur choisit « Croissant » ou « Décroissant » dans « Trier », **Then** les **mêmes** entrées (celles du résultat classé) se rangent par chemin ; « Proximité » les reclasse. La préférence de tri enregistrée n’est pas modifiée.
5. **Given** le mode « Nom » (défaut), **When** l’utilisateur tape, **Then** le comportement actuel est inchangé : filtre à la frappe, aucune requête de contenu.
6. **Given** une description vide ou faite d’espaces, **When** Entrée est pressée, **Then** rien ne se lance et la recherche active, s’il y en a une, est conservée.
7. **Given** une recherche active, **When** l’utilisateur change de vue ou de filtre, **Then** le classement est recalculé pour le nouveau résultat avec la **même** description (sans nouvel encodage de texte) ; au changement de bibliothèque, la recherche s’arrête, comme les filtres.

---

### User Story 2 — Mettre le modèle à disposition, sans réseau (Priority: P1)

Sans modèle installé, le mode « Contenu » ouvre un panneau sobre : ce que fait la fonction, la taille du modèle, « Importer un modèle… ». L’utilisateur désigne un dossier de paquet ; l’application le vérifie, le copie, et la fonction devient disponible. Rien ne se lance seul, rien ne sort de la machine.

**Why this priority** : sans cet import, la fonction est invisible dans l’application de production. Le contrat de la 041 renvoyait explicitement ce point à « la recherche, ou juste avant ».

**Independent Test** : paquets synthétiques (manifestes valides, artefacts factices) dans un dossier temporaire : import accepté ; paquet altéré, incomplet, couplage d’espace faux, lien symbolique sortant : refusé avec une raison en mots simples ; l’ancien modèle reste intact après un refus.

**Acceptance Scenarios** :

1. **Given** aucun modèle, **When** l’utilisateur choisit « Contenu », **Then** le panneau d’invitation s’affiche (fonction, taille, import). Aucune analyse, aucun encodage, aucun accès réseau n’est lancé.
2. **Given** un dossier de paquet valide, **When** l’import va au bout, **Then** le paquet est copié sous Application Support, les deux manifestes sont vérifiés, un contrôle de fidélité du texte réussit, et l’état passe à « prêt ».
3. **Given** un paquet invalide (artefact manquant ou altéré, manifeste illisible, espace d’image différent, tour de texte qui ne correspond pas à la tour d’image, chemin qui sort du dossier), **When** l’import est tenté, **Then** il est refusé **avant** toute copie définitive, avec une raison lisible, et l’état précédent est inchangé.
4. **Given** un import en cours, **When** l’utilisateur annule ou ferme l’application, **Then** aucun paquet partiel n’est utilisable au relancement (le dossier d’attente est ignoré puis nettoyé).
5. **Given** un modèle importé, **When** l’utilisateur le retire (réglage), **Then** les fichiers sont supprimés, la recherche active s’arrête, **l’index et les vecteurs sont conservés**.
6. **Given** n’importe quel moment de ces parcours, **Then** aucun `URLSession`, aucun téléchargement, aucun droit réseau n’est ajouté ; le contrôle d’entitlements de la 041 reste vert.

---

### User Story 3 — Lancer l’analyse, voir la couverture, rafraîchir (Priority: P1)

Depuis le même panneau et l’en-tête du résultat, l’utilisateur lance « Analyser le contenu des photos » pour la bibliothèque affichée, voit « 1 240 sur 12 430 », peut annuler, et peut déjà chercher sur ce qui est analysé. L’en-tête dit toujours la couverture : « 200 plus proches · 8 200 photos analysées sur 12 430 dans cette vue ». Quand de nouvelles photos sont analysées après la requête, une mention propose « Actualiser » ; le résultat affiché ne bouge pas avant.

**Why this priority** : sans un déclencheur visible, rien n’est indexé ; sans la couverture, un résultat partiel ressemble à un résultat complet.

**Independent Test** : encodeur d’image déterministe de la 041, indexeur piloté par le test : démarrer, observer la progression, interroger à mi-parcours, finir ; vérifier que la grille ne bouge pas avant « Actualiser ».

**Acceptance Scenarios** :

1. **Given** un modèle prêt et aucune photo analysée, **When** l’utilisateur choisit « Contenu », **Then** le panneau propose « Analyser le contenu des photos de cette bibliothèque » ; aucune analyse ne démarre seule.
2. **Given** l’analyse en cours, **When** l’utilisateur valide une description, **Then** la recherche porte sur les vecteurs valides déjà écrits et l’en-tête annonce « n photos analysées sur N dans cette vue ».
3. **Given** un résultat affiché et de nouvelles photos analysées depuis, **When** l’analyse avance, **Then** la grille, la sélection et l’ordre ne changent pas ; une mention « k photos analysées depuis · Actualiser » apparaît ; « Actualiser » relance le **même** classement avec la même description et conserve la sélection si la photo est encore affichée.
4. **Given** des fichiers de la vue qui ne sont pas analysés, **When** une recherche par contenu est active, **Then** l’en-tête dit « 37 fichiers de cette vue ne sont pas analysés » avec leurs raisons comptées (en attente, non pris en charge, échec) ; ils restent visibles partout ailleurs et **jamais** dans un résultat par contenu.
5. **Given** une analyse en cours, **When** l’utilisateur change de bibliothèque affichée, **Then** l’analyse est annulée comme dans la 041 ; la recherche par contenu s’arrête.
6. **Given** une bibliothèque hors ligne dont les vecteurs concordent encore, **When** la recherche est validée, **Then** les entrées analysées sont classées et leur état « indisponible » reste visible ; aucune analyse n’est tentée.

---

### User Story 4 — Un classement honnête : jamais un vecteur périmé, jamais un score (Priority: P2)

Le résultat ne contient que des photos dont le vecteur est **servi** au sens de la 041 : espace actif, photo présente, bibliothèque visible, taille et date du fichier concordantes. Aucun nombre de similarité n’est affiché ; les mots sont ceux de la proximité. L’interface dit ce que la fonction ne sait pas faire.

**Why this priority** : c’est ce qui sépare une aide au tri d’un faux oracle.

**Independent Test** : fichier remplacé sur disque après l’analyse (taille ou date différente) : la photo ne figure pas dans le résultat et est comptée « à réanalyser » ; une photo dont le vecteur appartient à un autre espace ne figure pas ; un DNG de couple ne reçoit jamais le score du JPEG.

**Acceptance Scenarios** :

1. **Given** un vecteur dont l’empreinte ne concorde plus (fichier modifié), **When** la recherche est validée, **Then** l’entrée n’est pas éligible, n’est pas classée, est comptée « à réanalyser ».
2. **Given** un couple DNG+JPEG regroupé dont le JPEG a un vecteur servi, **When** la recherche est validée, **Then** le couple est **une** entrée, classée avec le score du JPEG, comptée pour une place parmi les 200 ; l’inspecteur dit « calculée sur le JPEG ». Le DNG n’a pas de ligne propre.
3. **Given** un couple affiché séparément, **When** la recherche est validée, **Then** seule l’entrée JPEG est éligible ; l’entrée DNG n’est pas classée et est comptée « sans vecteur propre ».
4. **Given** n’importe quel résultat, **Then** aucun pourcentage, aucun nombre de similarité, aucun des mots « probabilité », « confiance », « certitude », « reconnu », « identifié », « correspond » n’apparaît dans l’interface de cette fonction (contrôle automatique des textes).
5. **Given** une description d’un type connu pour être mal traité (négation, nombre, nom propre, texte dans l’image, date), **When** le résultat s’affiche, **Then** une note repliable « Limites de la recherche par contenu » est disponible depuis l’en-tête du résultat ; elle liste les six limites de [04](../../docs/05-recherche-semantique/04-fonctionnement-et-experience.md) § 8.
6. **Given** une description plus longue que ce que le modèle accepte (64 jetons), **When** elle est validée, **Then** elle est tronquée **et l’interface le dit**.

---

### User Story 5 — La grille classée se comporte comme n’importe quelle grille (Priority: P2)

Sélection simple et multiple, décisions `P R X U`, étoiles, avance automatique, ⌘A, glisser vers une collection manuelle, aperçu, vue agrandie, comparaison : tout fonctionne sur le résultat classé comme sur une grille ordinaire. La recherche ne crée ni mot-clé, ni note, ni décision, et n’écrit nulle part ailleurs que dans la mémoire.

**Why this priority** : la slice doit s’insérer dans l’application, pas la dupliquer.

**Independent Test** : tests de grille de la même famille que `KeywordGridTests` : flèches bornées au résultat, décisions sur la bonne photo, avance qui s’arrête à la fin du résultat classé, ⌘A sélectionne les entrées du résultat.

**Acceptance Scenarios** :

1. **Given** un résultat classé, **When** l’utilisateur décide une photo (`R`, `X`…) et que l’avance automatique est active, **Then** la sélection avance à l’entrée **suivante du classement** et s’arrête à la dernière.
2. **Given** un résultat classé, **When** l’utilisateur sélectionne tout (⌘A), **Then** la cible est l’union des fichiers des entrées du résultat, sans doublon, sans les photos écartées.
3. **Given** une recherche par contenu active, **When** l’utilisateur ouvre « Collection intelligente… », **Then** l’action est indisponible avec la raison « La recherche par contenu ne s’enregistre pas comme collection intelligente » ; enlever la pastille la rend de nouveau disponible.
4. **Given** n’importe quelle recherche, **Then** les octets des photos, les lignes de `cull_decision`, `cull_rating`, des tables de mots-clés et du fichier `ai_` sont identiques avant et après (comparaison par empreinte).
5. **Given** un nom saisi en mode « Nom » et une description validée en mode « Contenu », **When** les deux sont actifs, **Then** le nom **filtre**, la description **classe** ; ils n’ont pas de score commun ; les deux ont leur pastille.

---

### User Story 6 — Qualification sur modèle réel (Priority: P3, hors tests automatisés par défaut)

Une checklist séparée guide des essais avec le vrai paquet mSigLIP, des requêtes en français et en anglais, sur des **copies** de photos de laboratoire. Elle ne remplace aucun test automatisé et ne prouve pas la qualité sur la photothèque personnelle.

**Why this priority** : les tests automatiques utilisent des doubles ; seule cette checklist met le vrai modèle, le vrai tokenizer et de vraies images en face.

**Independent Test** : `verification.md` distingue ce qui a été essayé avec le vrai modèle de ce qui ne l’a été qu’avec des doubles.

**Acceptance Scenarios** :

1. **Given** le paquet réel et le corpus de validation de 32 images de l’étape 2, **When** les requêtes de référence sont posées, **Then** les rangs obtenus dans l’application concordent avec la référence Python (voir [contracts/validation.md](contracts/validation.md), V-18).
2. **Given** une photothèque personnelle, **Then** aucun essai n’est fait sans accord explicite (principe VI).

---

### Edge Cases

- **Modèle importé mais incohérent avec l’espace actif** (autre révision, autre dimension, autre normalisation) : refusé à l’import ; au relancement, un paquet devenu invalide est dit « modèle indisponible » et ne charge rien.
- **Aucune photo analysée dans la vue** : message dédié, aucune grille vide silencieuse ; la grille d’avant reste affichée.
- **Résultat plus petit que 200** : toutes les entrées éligibles sont montrées ; le texte ne dit pas « 200 ».
- **Égalité de score** : départage par chemin croissant (ordre catalogue), toujours le même.
- **Deux requêtes rapprochées** : la plus récente l’emporte ; un résultat plus ancien qui finit après n’est jamais publié.
- **Modèle de texte absent de la mémoire** (premier appel, ou déchargé après inactivité) : l’en-tête dit « Préparation du modèle… » ; l’annulation est possible.
- **Mémoire** : au-delà de 130 000 vecteurs servis pour la bibliothèque affichée, la recherche est refusée avec un message ; elle ne grandit pas sans limite.
- **Fichier remplacé pendant la requête** : le contrôle d’empreinte se fait sur le catalogue courant au moment de la publication ; une entrée devenue périmée est écartée.
- **Bibliothèque retirée pendant une requête** : la requête est annulée, rien n’est publié.
- **Photo sélectionnée qui n’est plus dans le résultat classé** : la sélection est vidée, jamais remplacée par une autre (règle existante).
- **Photo sélectionnée avant la recherche et encore dans le résultat** : elle reste sélectionnée.
- **Vue « note » ou « règle »** : recherche permise (elles sont des vues comme les autres).
- **Description en français avec accents composés ou décomposés** : même résultat (référence tokenizer).
- **Exécution d’un test de la suite complète** : aucun poids, aucun téléchargement, aucune lecture d’une bibliothèque réelle.

## Requirements *(mandatory)*

### Functional Requirements

| ID | Exigence |
|---|---|
| FR-001 | Le champ de recherche de l’en-tête a deux modes, **Nom** et **Contenu**. Nom est le mode par défaut et son comportement est inchangé. Le mode se lit autrement que par la couleur (texte du sélecteur et de l’invite). Invites : Nom « Rechercher un fichier… », Contenu « Décrire ce que montre la photo… ». Le mode n’est pas détecté automatiquement. |
| FR-002 | En mode Contenu, la recherche part **à Entrée**, sur une description non vide après retrait des espaces de bord. Aucune requête à la frappe. Échap rend le clavier à la grille et conserve la recherche active. |
| FR-003 | Une recherche validée est une pastille « Contenu : description » retirable seule et par « Tout effacer ». La retirer rétablit l’ordre précédent ; la vue reste affichée. |
| FR-004 | La recherche s’applique **dans la vue courante et avec les filtres**, par ET : le résultat de la vue et des filtres est calculé d’abord, puis classé. Un fichier exclu par un filtre n’est jamais ramené pour compléter la liste. |
| FR-005 | Le classement porte sur les **entrées présentées** ([039](../039-couples-dng-jpeg/contracts/publication.md)). Une entrée est éligible si elle a un vecteur **servi** (même règle que `servedEmbeddingRecord` de la 041 : espace actif, photo présente, bibliothèque visible, empreinte concordante, vecteur valide). Un couple regroupé est classé avec le vecteur de son JPEG ; un DNG de couple n’a jamais de ligne ni de score propres. |
| FR-006 | Ordre : proximité décroissante ; à égalité, chemin croissant selon l’ordre du catalogue. Coupe : les **200** meilleures entrées, ou toutes s’il y en a moins. |
| FR-007 | Aucun score, pourcentage ou nombre de similarité n’est affiché. Mots permis : proche, proximité, « classées par proximité avec la description ». Mots interdits : probabilité, confiance, certitude, reconnu, identifié, correspond. |
| FR-008 | Le résultat est **figé** après validation. Une analyse qui avance ne le modifie pas ; une mention « Actualiser » apparaît. La sélection ne change jamais d’elle-même. Changer de vue ou de filtre recalcule le classement pour le nouveau résultat avec la même description, sans réencoder. Changer de bibliothèque arrête la recherche. |
| FR-009 | « Trier » reçoit l’entrée « Proximité », cochée tant qu’une recherche par contenu est active. « Croissant » et « Décroissant » restent disponibles sur le **même** résultat. « Proximité » n’est pas persistée ; la préférence enregistrée (`librarySortDirection`) n’est pas modifiée. À la fin de la recherche, l’ordre précédent revient. |
| FR-010 | Le modèle s’obtient par **import explicite** d’un dossier de paquet. Vérification des deux manifestes, des empreintes de tous les artefacts avant tout chargement Core ML, du couplage d’espace et d’un contrôle de fidélité du texte. Copie atomique sous Application Support. Un refus laisse l’état précédent intact. Contrat : [contracts/modele-texte.md](contracts/modele-texte.md). |
| FR-011 | L’import et la recherche n’ouvrent aucune connexion réseau et n’ajoutent aucun droit réseau. Le manifeste d’image de la 041 et l’espace `msiglip-8952a4e-pillow-bicubic-v1-fp16-768` ne changent pas. |
| FR-012 | Un panneau d’état couvre : pas de modèle, modèle invalide ou indisponible, modèle prêt sans photo analysée, analyse en cours, bibliothèque trop grande, bibliothèque hors ligne. Chaque état dit **pourquoi** et **ce qu’on peut faire**. [contracts/interface.md](contracts/interface.md). |
| FR-013 | L’analyse se lance par un geste explicite pour la bibliothèque affichée, avec progression et annulation. Aucun démarrage automatique. La recherche est possible dès les premiers vecteurs. |
| FR-014 | L’en-tête du résultat dit la couverture (« k plus proches · E photos analysées sur T dans cette vue ») et le nombre de fichiers non analysés avec leurs raisons comptées. |
| FR-015 | Les actions existantes (sélection, décisions, notes, avance automatique, ⌘A, glisser, aperçu, vue agrandie, comparaison) fonctionnent sur le résultat classé. L’avance automatique suit le classement et s’arrête à la dernière entrée. |
| FR-016 | Pendant une recherche par contenu, « Enregistrer comme collection intelligente » est indisponible, avec sa raison. |
| FR-017 | La recherche **n’écrit rien** : aucun fichier de photo, aucun sidecar, aucune ligne de `catalog.sqlite` ni du fichier `ai_`. Elle ne crée ni mot-clé, ni note, ni décision. |
| FR-018 | Le travail d’encodage du texte, de lecture des vecteurs et de balayage est hors du fil d’interface, annulable, et sa publication est protégée contre les résultats périmés (génération). |
| FR-019 | Mémoire : la matrice résidente est bornée à 130 000 vecteurs ; le modèle de texte est chargé à la première requête et **déchargé après inactivité** ; l’encodeur d’image de la 041 n’est pas gardé pour la recherche. Dépasser le plafond refuse la recherche avec un message. |
| FR-020 | Une description plus longue que 64 jetons est tronquée et l’interface le dit. |
| FR-021 | Les tests automatisés n’utilisent ni poids, ni téléchargement : encodeur de texte et découpage remplacés par des doubles ; un test opt-in avec le paquet réel est séparé ([tests/README.md](../../tests/README.md)). |
| FR-022 | Les fichiers **HEIC** et **HEIF** (comparaison d’extension insensible à la casse) sont analysés comme le JPEG : même décodage ImageIO et **même recette de prétraitement** mSigLIP (`pillow-bicubic-v1`) ; l’identité d’espace d’image, le manifeste image de la 041 et le schéma `ai_` restent inchangés. **DNG seul**, TIFF, GIF et WebP restent refusés avec raison stable `encoder-refuses-*`. |

### Key Entities

Détail : [data-model.md](data-model.md). **Aucune table nouvelle**, aucune migration de `catalog.sqlite` ni du fichier `ai_`.

- **ContentQuery** : description validée, éventuellement tronquée, et son vecteur de requête.
- **TextModelBundle** : tour de texte importée (manifeste, tokenizer, modèle compilé), couplée à l’espace d’image actif.
- **SearchCorpus** : instantané en mémoire des vecteurs servis d’une bibliothèque, avec leur empreinte.
- **RankedEntry** : entrée présentée, rang, fichier analysé, provenance « calculée sur le JPEG ».
- **CoverageReport** : entrées totales, éligibles, non éligibles par raison.
- **ContentSearchState** : état observable (inactif, préparation, en cours, résultat, refus).

### Non-Functional & Budgets

Valeurs **proposées**, à **mesurer** et non assertées par la suite de tests ([measures.md](measures.md) à créer à la clôture). Les mesures de l’étape 3 (3 600 vecteurs, Mac 64 Gio) sont une indication, pas un budget.

| ID | Sujet | Proposé | Indication déjà connue | À mesurer |
|---|---|---|---|---|
| NFR-001 | Requête à chaud (texte déjà chargé), 30 000 entrées | ≤ 150 ms jusqu’à la grille | 4,6 ms à 3 600 vecteurs (POC) ; 10 ms de balayage synthétique à 100 000 | bibliothèque réelle, Mac 8 Gio |
| NFR-002 | Première requête (chargement du modèle de texte) | message « Préparation du modèle… » si > 300 ms | ~1,8 s à 3 600 vecteurs avec compilation (POC) | modèle déjà compilé dans l’import |
| NFR-003 | Matrice résidente | ≤ 190 Mio à 130 000 vecteurs (FP16) | 154 Mio à 100 000 | RSS réel, machine 8 Gio |
| NFR-004 | Pic mémoire texte + matrice | ≤ 1 Gio ajouté | ~1,06 Go mesuré (POC, 3 600 vecteurs, processus isolé) | **non démontré dans l’application** |
| NFR-005 | Déchargement du modèle de texte après inactivité | 300 s | baisse du pic **non démontrée** | profil Instruments |
| NFR-006 | Fil d’interface | écart maximal du fil principal comparable à la 012 | — | pendant requête et analyse |

### Out of Scope (cette slice)

- Plancher de score, message « aucune photo ne ressort nettement », « Afficher davantage » (slice 4).
- Score affiché, pourcentage, indice (omis volontairement).
- Pause explicite, suspension sur chaleur ou batterie, liste des fichiers non analysés avec raison détaillée par fichier, réanalyse des fichiers modifiés, purge des orphelins (slice 2).
- DNG seul (slice 3). TIFF, GIF, WebP restent comptés « non pris en charge ».
- **Réserve d’orientation (mesure, pas de correction en production)** : le prétraitement mSigLIP ne tient pas compte de l’orientation EXIF ; les photos tournées sont encodées telles que stockées sur disque. L’impact est mesuré par le diagnostic opt-in (cosinus entre vecteur brut et vecteur « redressé » uniquement dans le test). Une correction exigerait un **nouvel espace d’image** et une réindexation complète ; décision reportée.
- Changement de modèle, second paquet, bascule (slice 5).
- Matrice en 8 bits, fichier projeté en mémoire, index approché, bibliothèques de plus de 130 000 vecteurs (slice 6).
- File d’analyse de plusieurs bibliothèques (slice 7).
- Photos semblables à une photo, collection intelligente par contenu, reconnaissance de personnes ou de caractères, mots-clés proposés par IA ([07](../../docs/05-recherche-semantique/07-slices-possibles.md) § 4).
- Modèle **embarqué** dans l’application et licence de diffusion du modèle : non clos (voir la 041).
- Mesure mémoire sur Mac 8 Gio, essais sur photothèque personnelle sans accord.
- Toute écriture dans un dossier de photos.

## Success Criteria *(mandatory)*

1. Depuis l’application avec un paquet de modèle importé, on peut passer en mode « Contenu », valider une description et obtenir une grille classée, **sans toucher à une variable d’environnement** (essai manuel, checklist [checklists/recherche.md](checklists/recherche.md)).
2. Pour tout jeu de vecteurs synthétiques à classement connu, l’ordre affiché est exactement l’ordre attendu (score décroissant, chemin croissant), coupé à 200, avec la vue et les filtres appliqués avant le classement (tests automatisés).
3. Aucun vecteur périmé, d’un autre espace, d’une bibliothèque masquée ou d’une photo absente n’apparaît dans un résultat ; la lecture en bloc et la lecture unitaire de la 041 donnent les mêmes décisions sur un jeu de cas mixtes.
4. Les cinq situations de couple de [04](../../docs/05-recherche-semantique/04-fonctionnement-et-experience.md) § 2 donnent les classements, comptages et provenances attendus.
5. La recherche n’écrit aucun octet dans les photos, `catalog.sqlite` ni le fichier `ai_` (empreintes avant/après).
6. Aucun texte de la fonction ne contient un mot interdit ni un nombre de similarité (contrôle automatique).
7. Le résultat affiché ne bouge pas quand l’analyse avance ; « Actualiser » le met à jour sans changer la sélection.
8. Le découpage en jetons donne les identifiants de référence **exactement** (porte T008) ; sinon le repli est appliqué et documenté.
9. `verification.md` sépare : tests automatisés avec doubles, essais avec le vrai paquet, essais graphiques par une personne, limites non vérifiées (Mac 8 Gio, photothèque personnelle, VoiceOver, licences de diffusion).
10. Sur une bibliothèque temporaire mêlant JPEG, HEIC valide, DNG seul et TIFF : le HEIC est encodé ; le compteur « non pris en charge » du panneau Détails reflète uniquement DNG et TIFF ; l’invariant `E + Σ = T` reste vrai ; une ligne HEIC anciennement `unsupported` (raison `encoder-refuses-heic`) est ré-analysée sans effacer l’index.

## Assumptions

- Le paquet de modèle est **produit hors de l’application** à partir du prototype de l’étape 2 (modèles Core ML compilés, FP16) ; un script documenté ajoute le manifeste de texte ([quickstart.md](quickstart.md)). Aucun poids n’entre dans Git.
- La puce est Apple Silicon, macOS 14 au moins (décisions de cadrage du 2026-12-08). Les Mac Intel ne sont pas visés.
- La bibliothèque cible est de quelques dizaines de milliers de photos ; 100 000 est un horizon, 130 000 un plafond de cette slice.
- Le calcul de proximité est un produit scalaire de vecteurs normalisés ; le classement est exact (balayage), pas approché.
- Le français et l’anglais sont servis par le modèle multilingue ; aucune traduction.
- La slice ne modifie ni `FilterCriteria`, ni le catalogue, ni le fichier `ai_`, ni les scripts d’installation existants (la présence de la NOTICE dans le `.app` reste à constater).
- Les réserves de la 041 (T012, T017, T019, T021–T023, T033–T034, T038, T040, licences de diffusion, charge sur 8 Go) ne sont pas levées par cette slice ; elle ne les aggrave pas et les rappelle dans `verification.md`.
