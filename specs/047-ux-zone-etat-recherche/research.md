# Research : zone d'état recherche par contenu (état du code)

**Date** : 2026-12-11  
**Périmètre lu** : `ContentSearchText.swift`, `FilterBar.swift` (`ContentSearchResultHeader`, détails, limites), `LibraryWindow.swift` (en-tête), `ContentSearchStatePanel.swift`, `ContentSearchAnalysisPresentation.swift`, `ContentSearchDetailsFormatting.swift`, `ContentSearchSettingsRow.swift`, `ContentSearchPanelPresentation.swift`, `ContentWeakMatchPolicy.swift` / `ContentSearchWeakMatchText`.

## Synthèse chiffrée

| Métrique | Avant (047, code actuel) | Après (047, cible spec) |
|----------|--------------------------|-------------------------|
| **Messages / actions visibles en parallèle** (recherche active, scénario « tout s'affiche ») | **jusqu'à 14** lignes ou blocs distincts sous le champ (voir §2) | **1** ligne principale (~24–28 pt) + **0–1** bandeau prioritaire (erreur, faible 046) |
| **Entrées d'inventaire** (textes + actions listés ci-dessous) | **52** | **28** conservées ou reformulées ; **14** déplacées ; **10** fusionnées/supprimées de la zone |
| **Hauteur typique zone** (recherche active, 1 020 × 640) | **~120–160 pt** (mesure layout 042 : `ContentSearchLimitsLayoutTests` + empilement VStack spacing 6) | **~24–28 pt** hors bandeau ; bandeau faible/erreur **≤ 56 pt** |
| **Redondances** (même fait ≥ 2 fois) | couverture + « non analysées » + ligne analyse + legacy × 3 + migration ailleurs | **1** formulation par fait (contrat 044/046 préservé) |

## 1. Cartographie actuelle (emplacement)

```
[En-tête bibliothèque]
  FilterSearchField (Nom | Contenu)
  ContentSearchStatePanel          ← si mode Contenu, pas de recherche partante (carte ~80–120 pt)
  Bannière migration 045           ← si mode Contenu + notice
  FilterChips (+ Tout effacer)     ← pastille Contenu ici
  ContentSearchResultHeader        ← si recherche active (empilement vertical)
    statusLine (préparation / classement / troncature / échec)
    bandeau faible 046
    coverageLine (résumé + legacy + HStack actions)
    ContentSearchAnalysisStatusRow
    bouton Limites
```

La **047** fusionne pastille + résumé + état analyse + actions sur **une** ligne ; déplace limites, migration, « 200 de plus », détail feuille → popover ; bandeau 046 inchangé en **priorité**.

## 2. Inventaire exhaustif

Légende **famille** : Modèle · Résumé · Analyse · Qualité résultat · Aide · Navigation  
Légende **destination 047** : Ligne · Bandeau · Popover Détails · Réglages · Pied grille · Champ recherche · Supprimé zone · Inchangé hors zone

| ID | Texte / libellé actuel (source) | État / déclencheur | Action | Famille | Destination 047 |
|----|--------------------------------|--------------------|--------|---------|-----------------|
| M01 | « Une copie du même modèle est encore sur cet ordinateur… » (`Settings.redundantNotice` / `migrationNotice`) | Mode Contenu + `contentSearchMigrationNotice == .redundantImport` | Lire ; retirer via Réglages | Modèle | **Réglages** (+ indicateur discret accès Réglages) ; **supprimé zone** |
| M02 | « Un ancien modèle importé est encore… » (`differentPackageNotice`) | `.importedPackageLeftInPlace` | Retirer ancien modèle (Réglages) | Modèle | **Réglages** ; **supprimé zone** |
| M03 | Message reimport 045 (`reimportUserMessage` via `.reimportRequired`) | Migration reimport | Remplacer modèle (Réglages) | Modèle | **Réglages** ; **supprimé zone** |
| C01 | « Contenu : {description} ✕ » (`Chip.title`) | `isContentSearchActive` | Retirer pastille | Navigation | **Ligne** (inchangé, même ligne que résumé) |
| C02 | « Contenu : {description entière}. Retirer. » (a11y chip) | idem | idem | Navigation | **Ligne** |
| S01 | « Préparation du modèle… » | `contentSearch == .preparing` | — | Résumé | **Ligne** (seul message principal, spinner) |
| S02 | « Classement des photos analysées… » / attente exploration (`gridStatus`, `rankingInProgress`) | `.searching` | — | Résumé | **Ligne** (transitoire) |
| S03 | « Description raccourcie… » (`truncatedDescription`) | résultat + `query.truncated` | — | Aide | **Ligne** suffixe discret ou **Popover** si troncature seule |
| S04 | « La recherche n'a pas abouti. » / message encode (`readableFailure`, `encodeFailure`) | `.failed` | Nouvelle requête | Qualité | **Bandeau** remplaçant la ligne |
| R01 | « {n} plus proches · {E} analysées sur {T} dans cette vue » (`Header.truncated`) | couverture `shown < eligible` | — | Résumé | **Ligne** (fragment milieu) |
| R02 | « {E} classées… » / « Toutes les {T}… » (`Header.allRanked`) | `shown >= eligible` | — | Résumé | **Ligne** |
| R03 | « · {N} non analysées » (`Header.notAnalyzed`) | `T−E > 0` + pas `suppressesLowShare` | — | Résumé | **Supprimé zone** (fusion couverture faible / détail popover) |
| R04 | « Analyse sur l'ancienne recette — à refaire » + explication + comptes legacy (`Legacy.*`, `legacyHeaderLines`) | `legacyRecipe > 0` dans couverture | — | Analyse | **Popover Détails** (en-tête popover) |
| W01 | « Aucune photo ne ressort nettement… » + sous-texte (`WeakMatch.banner*`) | `matchStrength == .weak` et E/T ≥ 20 % | « Afficher quand même » | Qualité | **Bandeau** (priorité sur résumé, 046 inchangé) |
| W02 | « Afficher quand même » | idem | `setContentSearchShowDespiteWeakMatch` | Qualité | **Bandeau** |
| W03 | « Afficher 200 de plus » | `displayWindow.canShowMore` | `showMoreContentSearchResults` | Navigation | **Pied grille** |
| D01 | « Détails » | couverture / analyse | ouvre feuille | Navigation | **Popover Détails** (ancre bouton) |
| D02 | Lignes « {raison} : {n} » (`DetailsFormatting.rows`) | feuille détails ouverte | — | Analyse | **Popover Détails** |
| D03 | État analyse répété dans feuille + boutons pause | feuille | pause/reprise/analyser | Analyse | **Popover** (+ **Ligne** pour pause/reprise rapide) |
| A01 | « Modèle de recherche non prêt. » (S0) | `ContentSearchAnalysisPresentation.modelUnavailable` | Réglages (lien) | Modèle | **Bandeau** bloquant (remplace zone) |
| A02 | « Bibliothèque indisponible — analyse impossible. » (S1) | bibliothèque offline | — | Analyse | **Ligne** ou **Bandeau** si seul message |
| A03 | « Analyse non lancée — {N} photos restantes » (S2) | idle + restant > 0 | « Analyser » | Analyse | **Fusionné** avec couverture faible → voir A12 |
| A04 | « L'analyse démarre dans {s} s » / « Démarrage automatique prévu » (auto) | auto-start 044 | Annuler auto | Analyse | **Ligne** + action « Annuler » |
| A05 | « Analyse en cours — {X} sur {N}. ~ETA » (`runningProgress`) | running | Pause | Analyse | **Ligne** (snippet court) + **Pause** sur ligne |
| A06 | « Analyse en pause — {X} sur {N} » (utilisateur) | pausedByUser | Reprendre | Analyse | **Ligne** + **Reprendre** |
| A07 | « Analyse en pause — {raison}… » / « Analyse ralentie… » (système) | `systemCondition` | Reprendre quand même | Analyse | **Ligne** + action |
| A08 | « Analyse terminée — toutes les photos de cette vue sont prêtes. » (S6 long) | complete | — | Analyse | **Ligne** : « Analyse terminée » (court) |
| A09 | « Analyse terminée » (`Analysis.finished`) | idem (affiché ailleurs potentiel) | — | Analyse | **Ligne** |
| A10 | « Mettre en pause » / « Reprendre » / « Reprendre quand même » + a11y | états running/pause | API pause 044 | Analyse | **Ligne** |
| A11 | « Analyser » / « Analyser les photos qui ne le sont pas encore » | `showsAnalyzeButton` | `startSemanticIndexing` | Analyse | **Ligne** (avec couverture faible fusionnée) |
| A12 | « Seulement {p} % de vos photos sont analysées : la plupart ne peuvent pas apparaître. » (`lowShareMessage`) | E/T < 20 % (**texte prêt, UI non branchée**) | Analyser | Analyse | **Ligne** fusion S2+couverture ; **pas** avec bandeau 046 |
| F01 | « {n} photos analysées depuis · Actualiser » (`Header.newlyAnalyzed`) | nouveau vecteurs depuis requête | `refreshContentSearchFromCorpus` | Résumé | **Ligne** lien discret « Actualiser » |
| F02 | « Actualiser » (`refreshButton`) | idem | idem | Résumé | **Ligne** |
| L01 | « Limites » + feuille titre + 6 puces (`Limits.*`) | toujours en recherche active | ouvre feuille | Aide | **Champ** icône ⓘ (même feuille) |
| P01 | Titres/corps panneau carte (`Panel.*` : noModel, verifying, importing, analyzePlaceholder, etc.) | `contentSearchPanelPresentation != nil` | Import, analyser bib, annuler… | Modèle / Analyse | **Inchangé** sous champ tant que **pas** de recherche active ; erreurs bloquantes **remplacent** zone si conflit |
| P02 | « En attente de l'exploration… » + compteur photos (`analysisWaitingForExploration`) | exploration + indexation | Annuler analyse | Analyse | **Ligne** quand recherche active ; **carte** si pas de recherche |
| T01 | « Tout effacer » (filtres, `FilterBarText.clearAll`) | pastilles multiples | `clearAllFilters` | Navigation | **Ligne** à droite (recherche contenu) ; chip row garde effacement filtres |
| G01 | « Résultat atténué » (a11y grille) | weak + pas showDespite | — | Qualité | **Inchangé** (grille, hors zone) |
| — | `smartCollectionBlocked`, inspecteur JPEG, tri Proximité | hors zone d'état | — | — | **Inchangé hors périmètre** |
| — | Indicateur analyse global pied inspecteur / barre latérale 044 | hors en-tête recherche | — | Analyse | **Inchangé** |

### Actions uniquement (sans texte propre)

| ID | Action actuelle | Déclencheur | Destination 047 |
|----|-----------------|-------------|-----------------|
| X01 | `clearAllFilters` via chip row | filtres actifs | **Ligne** « Tout effacer » retire contenu ; chip row pour autres filtres |
| X02 | Pause / Annuler auto / confirmation « Reprendre quand même » | 044 | **Ligne** ; dialogue confirmation conservé |

## 3. Écarts code ↔ 046/044 déjà tranchés (ne pas rouvrir)

- Priorité **E/T < 20 %** sur bandeau faible : logique dans `ContentSearchWeakMatchPresentation.make` ; message `lowShareMessage` à afficher sur la **ligne** (047).
- Interdiction simultanée faible couverture + « non lancée » : `suppressesLowShareAndNotAnalyzedLines` + fusion 047.
- Pause/reprise sur la ligne : déjà partiellement dans `ContentSearchAnalysisStatusRow` ; 047 compresse dans une seule `HStack` avec pastille.

## 4. Risques relevés (research)

| Risque | Note |
|--------|------|
| `ContentSearchChromeTests` / `KeywordLayoutTests` | Toute `fixedSize` verticale interdite sur textes flexibles (commentaire `ContentSearchStatePanel`) |
| VoiceOver « un seul élément » 042 vs enfants interactifs ligne | Contrat 047 : conteneur `contain` + sous-éléments focalisables (Détails, Pause) |
| Popover Détails + feuille Limites | Deux surfaces ; Limites = même feuille qu'aujourd'hui |
| Dynamic Type | Troncature ellipses ; actions secondaires basculent dans menu Détails sous seuil largeur |

## 5. Décisions ouvertes (voir spec § Clarifications)

Voir [spec.md](spec.md) — max 3 questions bloquantes avec recommandation.