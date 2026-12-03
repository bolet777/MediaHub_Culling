# Plan : affichage et calcul automatiques

**Date** : 2026-12-03. **Statut** : **close le 2026-12-03**. Validation manuelle limitée dans [verification.md](verification.md). Commit local, aucun push. La slice 016 n'est pas commencée.

## Résumé

Afficher une lecture valide sans la refaire. Calculer la photo principale, après 400 ms, quand la lecture manque ou est périmée. Une analyse automatique, une attente. Le bouton de groupe reste prioritaire. Un interrupteur coupe l'automatisme. Les décisions ne bougent pas.

## Pourquoi après le HEIC

La slice 014 est close. Un HEIC ou HEIF fixe admis passe par la lecture déjà livrée, avec son identifiant de paramètres. `deepColor`, `undetermined` et `unsupported` sont des échecs : l'automatisme ne les relance pas pour le même instantané. Les formules ne changent pas.

## Structure visée

- Préférence `automaticTechnicalReading`, défaut vrai, même style que `advanceAfterDecision`. Pas une colonne de catalogue.
- Horloge de 400 ms sur l'identifiant de la photo principale. Chaque changement remet l'horloge à zéro et remplace l'unique attente.
- L'écriture automatique réutilise la lecture existante (vignette, formules, identifiants). Pas de nouvelle formule.
- Avant d'écrire : la photo est encore la principale, le fichier correspond, la demande n'a pas été annulée, aucune lecture explicite n'a pris la place.
- L'affichage reste celui du panneau actuel, photo par photo.

## Tests prévus

Ciblés, au moment de l'implémentation :

- cache valide : zéro recalcul ;
- résultat périmé : nombres masqués, un calcul, pas les anciens chiffres sur la photo suivante ;
- changements rapides : une seule analyse pour la photo restante ;
- explicite pendant automatique, et automatique pendant explicite ;
- aucune écriture de décision ni d'appartenance ;
- échec : pas de seconde tentative ;
- relance : la ligne revient, le travail en mémoire ne reprend pas ;
- interrupteur coupé : aucun calcul.

Pas de campagne de mutations. Passe complète et compilation isolée faites le 2026-12-03, voir [verification.md](verification.md).

## Démonstration

Cinq gestes dans `quickstart.md`. **Réalisés par l'utilisateur le 2026-12-03**, avec le seul constat du [verification.md](verification.md), section 5. Ce constat ne couvre pas les variantes HEIC ou HDR, ni un fichier changé sans changement de sélection.

## Arrêt

Slice close. Commit local dédié. Aucun push. La slice 016 ne commence pas ici.
