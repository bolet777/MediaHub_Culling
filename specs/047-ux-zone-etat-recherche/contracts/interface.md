# Contrat : interface — ligne d'état et textes finaux (047)

Source unique des chaînes : `ContentSearchText.swift` (mise à jour lors de l'implémentation). Mots interdits : `ContentSearchText.forbiddenWords` inchangé (042 §8). **Exception** : le pourcentage du message de **couverture d'analyse** (P1a) est autorisé ; il ne décrit pas une proximité.

## 1. Structure de la ligne unifiée

Ordre gauche → droite :

1. **Pastille** Contenu (existant, max 260 pt)
2. **Segment principal** (un seul style, ellipses au milieu si besoin)
3. **Actions** : Pause | Reprendre | Reprendre quand même | Analyser | Actualiser | Détails ▾ | Tout effacer

- Police : 12,5 pt secondaire (`Theme.textSecondary`) ; pastille inchangée.
- Cibles : ≥ 28 pt ; boutons `buttonStyle(.plain)` pêche comme aujourd'hui.
- **Pas** de `fixedSize(vertical: true)` sur textes flexibles (régression chrome).

## 2. Textes finaux — segment principal

| Clé / usage | Français final |
|-------------|----------------|
| Résumé tronqué | « {S} plus proches sur {E} » — **retirer** « analysées sur {T} dans cette vue » de la ligne (détail dans popover) |
| Résumé complet petit E | « {E} classées par proximité sur {T} » |
| Résumé E = T | « Les {T} {unité} de cette vue sont classées » |
| S6 ligne | « Analyse terminée » |
| S3 ligne | « Analyse en cours — {X} sur {N} » |
| S4 ligne | « Analyse en pause — {X} sur {N} » |
| S5 ligne | Reprendre textes 044 `systemPaused` / `throttledWithReason` **sans** dupliquer X/N si déjà dans snippet court |
| S1 | « Bibliothèque indisponible — analyse impossible. » |
| S2 fusion / faible couverture | « Seulement {p} % des photos de cette vue sont analysées pour la recherche. » |
| S2' auto | « L'analyse démarre dans {s} s » ou « Démarrage automatique prévu » |
| Transitoire préparation | « Préparation du modèle… » |
| Transitoire classement | « Classement des photos analysées… » |
| Troncature requête | « Description raccourcie pour le modèle. » (ligne ou popover) |
| Échec | « La recherche n'a pas abouti. » |

**Vocabulaire interdit dans la zone** : « restantes », « non analysées » (remplacer par popover : « pas encore analysées », « en attente d'analyse »).

## 3. Boutons et actions

| Bouton | Libellé | VoiceOver |
|--------|---------|-----------|
| Détails | « Détails » | « Détails de l'analyse et de la couverture » |
| Tout effacer (ligne) | « Tout effacer » | « Tout effacer la recherche par contenu » |
| Pause | « Mettre en pause » | « Mettre l'analyse en pause » |
| Reprendre | « Reprendre » | « Reprendre l'analyse » |
| Reprendre quand même | inchangé 044 | inchangé 044 |
| Analyser | « Analyser » | « Lancer l'analyse des photos pas encore analysées dans cette vue » |
| Actualiser | « Actualiser » | « Actualiser le classement après de nouvelles analyses » |
| Limites (ⓘ) | — | « Limites de la recherche par contenu » |
| Bandeau Réglages | « Ouvrir les réglages » | « Ouvrir les réglages pour le modèle de recherche » |
| Afficher 200 de plus | inchangé 046 | inchangé 046 (pied grille) |
| Afficher quand même | inchangé 046 | inchangé 046 |

## 4. Popover Détails

- Titre fenêtre / a11y premier focus : « Détails de l'analyse et de la couverture »
- Lignes comptes : « {libellé raison} : {n} » (libellés `ContentSearchText.Details.*` mis à jour : « pas encore analysées » pour pending agrégé)
- Lien 1 : « Limites de la recherche… » → feuille Limites existante
- Lien 2 : « Réglages d'analyse… » → Réglages section Avancé (focus auto-analyse)
- Fermeture : Échap, clic extérieur, bouton « Fermer »

## 5. Champ recherche — ⓘ Limites

- Icône `info.circle` à droite du brouillon, avant la croix d'effacement brouillon.
- Visible en mode **Contenu** uniquement (pas Nom).
- Action : même feuille `ContentSearchLimitsSheet`.

## 6. Tabulation (ordre focus)

1. Champ recherche (mode segment, champ, ⓘ, effacer brouillon)
2. Pastille Contenu (si présente)
3. Première action ligne (Pause ou Analyser selon état)
4. Actions ligne suivantes gauche → droite
5. **Détails** (ouvre popover → focus à l'intérieur selon HI)
6. Grille

Le pied inspecteur et la barre latérale inchangés.

## 7. Largeur réduite (< 900 pt)

- Segment principal : `lineLimit(1)`, troncature **tail** sur le milieu (résumé) ; conserver pastille + au moins une action (Détails).
- Actions débordantes : menu « Détails ▾ » inclut Pause, Actualiser, Analyser (sous-menu).
- Bandeau 046 : sous-texte sur 2 lignes max (existant).

## 8. Dynamic Type

- Jusqu'à **Large** : hauteur ligne ≤ 32 pt.
- Au-delà : autoriser 2 lignes **uniquement** pour segment principal ; actions restent sur ligne 2 alignées à droite.

## 9. Bandeaux (hors ligne)

| Bandeau | Texte | Bouton unique |
|---------|-------|---------------|
| Erreur recherche | message échec | « Tout effacer » ou « Réessayer » (réutiliser encode retry = nouvelle validation) |
| Modèle bloquant | « Le modèle de recherche n'est pas prêt. » | « Ouvrir les réglages » |
| 046 | inchangé | « Afficher quand même » |

## 10. Non-régression textuelle

- Tous les textes exposés restent dans `allUserFacingStrings`.
- Tests `ContentSearchTextTests` / weak match / 044 mis à jour pour nouveaux libellés **sans** assouplir mots interdits.