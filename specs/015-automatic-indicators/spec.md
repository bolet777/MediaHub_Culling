# Feature Specification: Affichage et calcul automatiques des indicateurs

**Feature Branch**: `015-automatic-indicators`

**Created**: 2026-12-03

**Status**: Close le 2026-12-03. Validation manuelle de l'utilisateur le même jour : les cinq contrôles passent (affichage immédiat des résultats existants, calcul après stabilisation de la sélection, priorité de l'analyse explicite, absence de relance en boucle après limitation, désactivation persistante de l'automatisme). Ce retour est distinct des tests. Il ne couvre pas les variantes HEIC ou HDR, ni un fichier changé sans changement de sélection. Réserves dans [verification.md](verification.md). Commit local, aucun push. La slice 016 n'est pas commencée.

**Input**: User description: "Montrer tout de suite un indicateur déjà valide, et calculer en arrière-plan quand il manque ou qu'il est périmé, sans analyser toutes les photos traversées ni gêner une lecture explicite."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Voir tout de suite ce qui est déjà lu (Priority: P1)

La personne sélectionne une photo dont la lecture est encore valide. Les quatre lignes apparaissent immédiatement. Rien n'est recalculé.

**Why this priority**: C'est le cas le plus fréquent après la première lecture, et il ne doit rien coûter.

**Independent Test**: Une ligne valide, fichier inchangé, mêmes conditions : l'affichage se fait sans nouvelle demande. Le journal de test ne compte aucun décodage.

**Acceptance Scenarios**:

1. **Given** une lecture valide, **When** la photo devient la photo principale, **Then** les nombres s'affichent et aucun calcul ne part.
2. **Given** une autre photo sans lecture, **When** la personne y passe, **Then** les nombres de la photo précédente ne restent pas affichés à sa place.

---

### User Story 2 - Calculer après un temps d'arrêt (Priority: P1)

Si la lecture manque ou ne correspond plus au fichier, un calcul part seulement après que la sélection s'est stabilisée. Un défilement rapide ne lance pas une analyse par photo traversée.

**Why this priority**: Sans regroupement, parcourir la grille lirait des centaines de fichiers.

**Independent Test**: Dix changements de photo principale en moins que le délai n'en laissent qu'un seul calcul, celui de la dernière photo restée en place.

**Acceptance Scenarios**:

1. **Given** une photo sans lecture et l'automatisme actif, **When** elle reste la photo principale au-delà du délai, **Then** une seule analyse part et les lignes s'affichent à la fin.
2. **Given** un défilement qui ne s'arrête pas, **When** les photos défilent, **Then** celles qui n'ont fait que passer ne sont pas analysées.
3. **Given** une lecture qui ne correspond plus au fichier, **When** la photo reste principale, **Then** les anciens nombres ne sont pas montrés comme actuels, puis un calcul part.

---

### User Story 3 - Ne pas gêner la demande explicite (Priority: P1)

En sélection multiple, l'automatisme ne concerne que la photo principale. Le bouton lit ou recalcule le groupe, jusqu'à douze, comme aujourd'hui. Une demande automatique ne remplace pas une demande groupée en cours.

**Why this priority**: Le bouton de la slice 013 est déjà validé. L'automatisme ne doit pas le défaire.

**Independent Test**: Une lecture groupée en cours va au bout des photos demandées. L'automatisme ne les retire pas de la demande et n'écrit pas une autre photo par-dessus.

**Acceptance Scenarios**:

1. **Given** trois photos sélectionnées, **When** l'automatisme est actif, **Then** seule la photo principale peut être calculée automatiquement. Les deux autres gardent leur état.
2. **Given** une analyse automatique en cours, **When** la personne lance « Lire les indicateurs » sur le groupe, **Then** l'analyse automatique s'arrête sans écrire la photo abandonnée, et le groupe est lu.
3. **Given** une lecture groupée en cours, **When** la photo principale change, **Then** aucune analyse automatique ne démarre avant la fin du groupe.

---

### User Story 4 - Erreur, relance, interrupteur (Priority: P2)

Une erreur n'est pas relancée toute seule. Après une relance de l'application, les lectures enregistrées reviennent et le travail interrompu ne reprend pas. Un interrupteur coupe l'automatisme sans toucher aux décisions.

**Why this priority**: Une boucle sur un fichier illisible ou un calcul impossible à arrêter rendrait l'outil inutilisable.

**Independent Test**: Un échec enregistré ne produit pas une seconde tentative tant que le fichier et la demande explicite ne changent pas. L'interrupteur coupé laisse le bouton explicite actif.

**Acceptance Scenarios**:

1. **Given** une lecture en échec pour ce fichier, **When** la photo reste principale, **Then** le message reste et aucun nouveau calcul automatique ne part.
2. **Given** l'application relancée, **When** la même bibliothèque s'ouvre, **Then** une lecture valide réapparaît et une analyse interrompue ne reprend pas d'elle-même.
3. **Given** l'interrupteur coupé, **When** la personne change de photo, **Then** rien n'est calculé automatiquement. Le bouton explicite fonctionne encore. Les décisions ne changent pas.

---

### Edge Cases

- Vue agrandie : elle montre la photo déjà sélectionnée. L'automatisme suit cette photo, pas la précédente ni la suivante.
- Comparaison : chaque volet montre la lecture enregistrée de sa photo, ou l'absence. Un seul calcul automatique, celui de la photo active. L'autre volet n'est pas mis en file.
- Photo quittée avant la fin : pas d'écriture pour elle. Les nombres ne s'affichent pas sur la nouvelle photo. Une lecture plus ancienne déjà enregistrée pour la photo quittée reste en place.
- Une seule analyse automatique à la fois. Une seule demande en attente : la dernière photo principale stabilisée. Les demandes plus anciennes sont abandonnées.
- Fichier devenu trop grand, illisible ou d'un type refusé : un échec, puis plus de relance automatique pour ce fichier tant qu'il n'a pas changé.
- L'interrupteur coupé pendant un calcul automatique annule ce calcul sans l'écrire.
- Décisions, collections, mots-clés, personnes : jamais écrits par cet automatisme.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Une lecture valide déjà enregistrée DOIT s'afficher dès que la photo est montrée, sans recalcul.
- **FR-002**: Les nombres d'une photo NE DOIVENT JAMAIS être affichés sur une autre.
- **FR-003**: Une lecture absente ou périmée DOIT être calculée en arrière-plan seulement après stabilisation de la photo principale.
- **FR-004**: Un défilement rapide DOIT regrouper les demandes. Les photos seulement traversées ne sont pas analysées.
- **FR-005**: Il DOIT y avoir au plus une analyse automatique active et au plus une demande en attente.
- **FR-006**: Après un échec enregistré pour le même fichier, l'automatisme NE DOIT PAS relancer.
- **FR-007**: En sélection multiple, l'automatisme DOIT se limiter à la photo principale. Le bouton explicite DOIT continuer à couvrir le groupe (une à douze) et le recalcul.
- **FR-008**: Une demande automatique NE DOIT PAS remplacer ni interrompre une lecture groupée explicite. L'explicite a la priorité : elle annule l'automatique en cours sans écrire la photo abandonnée.
- **FR-009**: Une photo quittée avant la fin du calcul NE DOIT PAS être écrite. L'annulation ne supprime pas une lecture plus ancienne déjà enregistrée.
- **FR-010**: La vue agrandie et la comparaison DOIVENT montrer la lecture de la photo affichée. La comparaison ne lance pas une seconde analyse pour l'autre volet.
- **FR-011**: Un interrupteur simple DOIT pouvoir couper l'automatisme. Coupé, les lectures enregistrées restent visibles et le bouton explicite reste disponible. Ce réglage n'est pas une décision de tri.
- **FR-012**: Les décisions et les appartenances NE DOIVENT PAS être modifiées.
- **FR-013**: Après relance de l'application, les lectures enregistrées reviennent. Une analyse interrompue ne reprend pas toute seule.

### Key Entities

- **Lecture enregistrée** : celle de la slice 013, éventuellement étendue par la slice 014. Valide seulement si le fichier et les conditions sont encore ceux de la lecture.
- **Demande automatique** : une photo principale, un délai, au plus une en cours et une en attente. Pas une décision.
- **Interrupteur** : préférence de l'application, pas une colonne du catalogue photo. Activé par défaut.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Revenir sur une photo déjà lue n'ajoute aucun décodage.
- **SC-002**: Dix photos traversées en moins que le délai ne produisent aucun calcul ; la photo sur laquelle on s'arrête en produit un seul.
- **SC-003**: Une lecture de trois photos lancée à la main se termine pour ces trois photos même si la sélection bouge pendant ce temps.
- **SC-004**: Après une erreur, aucun second calcul automatique n'est compté pour le même fichier.
- **SC-005**: Avec l'interrupteur coupé, un changement de photo n'écrit rien. Les décisions d'avant sont intactes.

## Assumptions

- Délai de stabilisation : 400 ms après le dernier changement de photo principale. Les photos vues moins longtemps ne partent pas.
- L'automatisme est activé par défaut. L'interrupteur le coupe.
- Photo principale : la dernière de l'ordre de sélection, celle que l'aperçu montre déjà. Dans la comparaison, c'est la photo du volet actif.
- Formats : JPEG et PNG. HEIC et HEIF seulement pour les cas admis par la slice 014, avec son identifiant de paramètres. Une limite `deepColor` ou un `unsupported` n'est pas relancée automatiquement.
- Une lecture dont l'identifiant de paramètres n'est plus celui prévu pour ce type de fichier est traitée comme périmée : nombres non montrés comme actuels, un calcul après stabilisation.
- Écrire une photo abandonnée est refusé, même si le calcul s'est terminé après le départ : pas d'écriture si la photo principale n'est plus celle-là au moment d'enregistrer.
- Le bouton « Recalculer les indicateurs » reste la seule relance après un échec ou pour forcer un groupe.
- Cette slice ne change pas les formules.
