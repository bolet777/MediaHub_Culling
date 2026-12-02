# Contrat : comparaison de deux photos (slice 010)

**Statut** : préparé le 2026-12-02, aucun code. Les textes sont ceux d'un futur `CompareText` (pur, testé **comme texte**, jamais écouté avec VoiceOver). La vue agrandie de la 009 garde son propre contrat (`specs/009-photo-viewer/contracts/vue-agrandie.md`) ; on ne le répète pas.

## 1. Gestes et touches

Toutes les touches passent par **la garde** de `DecisionShortcut` (la vue qui porte le clavier est le premier répondeur, fenêtre principale active, aucune feuille ni panneau modal, une photo sélectionnée) ; `C`, `Z`, Tab, Échap, Espace **ne répètent pas** ; les flèches répètent.

| Contexte | Touche / geste | Effet |
|---|---|---|
| Grille | `C` | marque / retire la marque / ouvre la comparaison (spec, FR-001) |
| Grille | Échap | retire la marque, s'il y en a une ; sinon aucun effet |
| Vue agrandie (009) | `C` | idem sur la photo affichée ; la vue se ferme **seulement** à l'ouverture de la comparaison |
| Comparaison | `Tab`, `Maj + Tab` | active l'autre volet |
| Comparaison | `←`, `→` | remplace la photo **active** par la précédente / suivante de la grille affichée, **en sautant** la photo de l'autre volet ; s'arrête aux extrémités |
| Comparaison | `↑`, `↓` | aucun effet |
| Comparaison | `Z` | ajusté ↔ 100 % **du volet actif** |
| Comparaison | `Maj + ←→↑↓` | déplace l'image du volet actif à 100 % de 64 points ; sans effet si ajusté |
| Comparaison | `P` `R` `X` `U` | décision sur la photo **active** ; **aucune avance** |
| Comparaison | `Échap`, `Espace`, « Retour à la grille » | sortie vers la grille, **photo active sélectionnée et visible**, clavier à la grille |
| Comparaison | `C` | aucun effet |
| Comparaison | clic sur un volet inactif | l'active, **rien d'autre** |
| Comparaison | double-clic sur un volet | l'active, puis bascule **son** zoom |
| Comparaison | glisser, molette, trackpad, Maj + flèches | déplacent le volet **actif seulement** (affichage seulement) ; sur un volet inactif : **sans effet** |

**Garanties de non-effet sur l'inactive** : aucune touche ci-dessus ne modifie le niveau, la position, l'image ni la décision de la photo inactive, **sans exception** : glisser, molette et zoom d'un volet inactif sont sans effet (décision de l'utilisateur, v1) ; la décision ne part sur une photo qu'**après** que l'utilisateur l'a activée.

## 2. Textes

| Élément | Texte |
|---|---|
| Bandeau de marque (grille) | « Photo à comparer : *nom*. Sélectionnez-en une autre et appuyez sur C. Échap annule. » |
| Bandeau de marque (vue agrandie) | « À comparer : *nom*. Allez à une autre photo et appuyez sur C. » |
| Barre de la comparaison | « Comparaison » · bouton « Retour à la grille » · aide « Tab : changer de photo active · ← → : remplacer la photo active · Z : 100 % · Échap : retour » |
| En-tête d'un volet | *nom* (tronqué au milieu) · « n sur N » · décision · niveau · dimensions |
| Étiquette de l'active | « Active » (symbole + texte + cadre épais) |
| Étiquette de l'inactive | aucune ; accessibilité : « photo inactive » |
| Option d'avance (panneau de droite) | la case est **grisée**, avec « Inactif pendant la comparaison » ; la valeur n'est pas modifiée |
| Refus de budget | « 100 % indisponible pour cette photo : *n* millions de pixels, plus *m* déjà chargés pour l'autre photo, dépassent les *t* millions disponibles pour deux photos. Repassez l'autre photo en mode ajusté (Z), puis réessayez. » (pixels de la photo arrondis **vers le haut**, déjà chargés **vers le haut**, total **vers le bas**) |
| Refus de taille (une photo seule) | texte de la 009 : « 100 % indisponible : image trop grande (*n* millions de pixels, limite *m* millions). » |
| Chargement | « Chargement de la pleine résolution… » (009) ; l'image ajustée **n'est pas agrandie** |
| Photo inactive retirée de la liste | « Cette photo n'est plus dans la liste. » |
| Illisible, indisponible, disparue | textes de la 009, dans le volet |
| `Z` inactif | « Cette photo n'a pas de pleine résolution à afficher. » (009) |

**Mots interdits** (testés) : « meilleure », « gagnante », « recommandée », « net », « flou », « netteté vérifiée », « qualité », « HD ». La comparaison **ne dit jamais** quelle photo garder.

## 3. États d'un volet

| État | Affichage | Zoom `Z` | Décision (si active) | Remplacement |
|---|---|---|---|---|
| ajusté | image ajustée, « Ajusté : n % » | oui | oui | oui |
| chargement 100 % | image ajustée **non agrandie**, « Chargement de la pleine résolution… » | annule | oui | oui |
| 100 % | pleine résolution à l'échelle 1 pixel pour 1 pixel physique, « 100 % » | retour ajusté | oui | oui |
| refus de taille / de budget | image ajustée, texte chiffré, **jamais** d'aperçu agrandi sous « 100 % » | dit pourquoi | oui | oui |
| illisible | espace réservé + texte | inactif, le dit | oui | oui |
| indisponible | vignette en cache **atténuée** (jamais l'original) | inactif, le dit | oui | oui |
| disparue (fichier) | « Ce fichier ne peut pas être affiché. Il reste dans la liste. » | inactif, le dit | oui | oui |
| retirée de la liste (inactive) | « Cette photo n'est plus dans la liste. » | inactif | impossible (elle n'est plus une photo du catalogue : `Tab` et le clic **n'activent pas** ce volet) | impossible ; le volet **reste** avec son texte jusqu'à la sortie (Échap) ; l'autre volet, actif, continue normalement (décisions, `Z`, flèches) |

Aucune alerte, aucune écriture dans le catalogue, **dans aucun cas**. L'autre volet n'est **jamais** affecté par l'état d'un volet.

## 4. Mémoire (rappel du contrat)

| Garantie | Valeur |
|---|---|
| Plafond d'une photo | 100 Mpx pondérés (009) |
| Budget partagé des deux pleines résolutions | **100 Mpx pondérés au total**, vérifié **avant** décodage |
| Décodages de pleine résolution simultanés | **1** (limiteur commun) |
| Éviction silencieuse | **jamais** : refus chiffré |
| Réservation d'un décodage annulé | rendue **à sa fin réelle** |
| À la sortie ou au remplacement | demandes annulées, images libérées, réservations rendues |
| Préchargement | **aucun** |

## 5. Disposition

Les volets ont des **largeurs égales**. Au minimum de la fenêtre (1 020 × 640 points), un volet mesure ≈ 215 points : en-tête sur deux lignes au plus, nom **tronqué au milieu**, aucune superposition, boutons du panneau de droite accessibles. Le rendu réel n'est **pas** vérifié par les tests (limite déclarée).
