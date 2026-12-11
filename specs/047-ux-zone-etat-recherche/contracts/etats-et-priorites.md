# Contrat : états et priorités — zone d'état recherche

Étend [interface 042](../../042-recherche-par-contenu/contracts/interface.md), [état analyse 044](../../044-analyse-arriere-plan/contracts/etat-analyse.md), [interface 046](../../046-rien-ne-ressort/contracts/interface.md).

## 1. Principe

À tout instant, l'utilisateur perçoit **un message principal** dans la zone (ligne ou bandeau). Les combinaisons suivantes sont **autorisées** ou **interdites**.

## 2. Ordre de priorité (décroissant)

| Rang | Condition | Présentation | Masque |
|------|-----------|--------------|--------|
| P0 | Erreur recherche `.failed` ou encode | Bandeau unique + action (réessayer / effacer) | Toute la ligne nominale |
| P0b | S0 modèle indisponible **bloquant** | Bandeau + un bouton Réglages | Ligne + pastille optionnelle masquée si espace critique |
| P1a | E/T < 20 % (`lowSharePercent` non nil) en résultat | **Ligne** message fusion + Analyser | Résumé proximité ; bandeau 046 ; snippet « X non analysées » |
| P1b | Bandeau weak 046 (E/T ≥ 20 %, `matchStrength == .weak`, pas showDespite) | **Bandeau** 046 | Résumé proximité sur ligne ; pas second bandeau couverture |
| P2 | États analyse S1–S5 actifs (voir tableau) | Snippet **sur la ligne** + boutons pause/reprise/analyser | Doublon long S6 « toutes les photos prêtes » si résumé présent → utiliser « Analyse terminée » court |
| P3 | Résumé proximité (R01/R02) | Fragment milieu ligne | — |
| P4 | Transitoires S01/S02 classement | Spinner + court libellé | Autres fragments |

**Héritage 046** : tant que P1a actif, `ContentSearchWeakMatchPresentation` ne montre pas de bandeau (déjà en code).

## 3. États analyse sur la ligne (mapping 044)

| ID | Affichage ligne (priorité P2) | Boutons sur ligne | Dans popover Détails aussi |
|----|------------------------------|-------------------|----------------------------|
| S0 | *(P0b bandeau, pas ligne)* | Ouvrir réglages | oui |
| S1 | « Bibliothèque indisponible — analyse impossible. » | — | oui |
| S2 | *(fusion P1a si E/T < 20 %, sinon)* « Pas encore {N} photos analysées dans cette vue » + Analyser | Analyser | comptes détail |
| S2' | Auto-start : « L'analyse démarre dans {s} s » | Annuler | oui |
| S3 | « Analyse en cours — {X} sur {N} » (ETA omise sur ligne si largeur étroite) | Pause | ETA complète |
| S4 | « Analyse en pause — {X} sur {N} » | Reprendre | oui |
| S5 | Pause/ralenti système (texte 044) | Reprendre quand même | avertissement |
| S6 | « Analyse terminée » | — | comptes |

## 4. Combinaisons autorisées sur **une** ligne

| Résumé P3 | Snippet analyse P2 | Actions |
|-----------|-------------------|---------|
| oui | S6 court | Détails, Tout effacer, (Actualiser si offert) |
| oui | S3/S4/S5 | Pause/Reprendre*, Détails |
| non (P1a) | message fusion | Analyser, Détails |
| non (transitoire) | S01/S02 | — |

\* « Reprendre quand même » remplace Reprendre si pause système.

## 5. Combinaisons interdites

| Interdit | Raison |
|----------|--------|
| Bandeau 046 + message P1a couverture | 046 BQ-046-4 |
| « · N non analysées » + snippet S2/S3 sur même ligne | 044 § Interdictions |
| Résumé proximité + bandeau 046 simultanés visibles | 047 : résumé masqué |
| Deux bandeaux empilés | un seul principal |
| Limites inline + ⓘ champ | doublon |
| Feuille Détails + popover Détails | remplacement |
| Migration 045 dans en-tête + ligne active | 047 décision |
| « Analyse terminée — toutes les photos… » long + résumé complet | redondant → court |

## 6. Popover Détails (contenu obligatoire)

1. Titre « Détails de l'analyse et de la couverture »
2. Lignes comptées (`ContentSearchDetailsFormatting.rows`)
3. En-tête legacy si applicable
4. État analyse texte **complet** (peut inclure ETA)
5. Boutons Pause/Reprendre/Analyser (miroir ligne)
6. Liens : « Limites de la recherche… », « Réglages d'analyse… »

## 7. Pied de grille

- **Afficher 200 de plus** : visible ssi `canShowMore` ; jamais dans la ligne d'état.

## 8. Réglages / migration

- Notices `redundantImport` / `importedPackageLeftInPlace` : **Réglages > Avancé** seulement.
- Indicateur discret (Q-047-2) : badge sur accès Réglages tant que copie redondante détectée.