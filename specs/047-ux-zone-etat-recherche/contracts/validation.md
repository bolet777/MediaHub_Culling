# Contrat : validation — slice 047

## 1. Tests de présentation (doubles)

Fichier cible : `ContentSearchStatusLinePresentationTests.swift` (ou extension de `ContentSearchAnalysisPresentationTests`).

Chaque ligne = état de [etats-et-priorites.md](etats-et-priorites.md) ; assertions :

| ID | Entrée simulée | Assert principal | Assert actions |
|----|----------------|------------------|----------------|
| V-047-01 | Résultat clear, S6, E/T 50 % | `primaryLine` = résumé court + « Analyse terminée » | Détails, Tout effacer |
| V-047-02 | S3 running | snippet en cours | Pause, Détails |
| V-047-04 | S4 user pause | snippet pause | Reprendre |
| V-047-05 | S5 system pause | snippet système | Reprendre quand même |
| V-047-06 | P1a E/T 6 % | **pas** de résumé proximité ; texte fusion | Analyser |
| V-047-07 | P1b weak banner | `showsPriorityBanner` ; résumé masqué | Afficher quand même (bandeau) |
| V-047-08 | P1a + weak scores | bandeau 046 **absent** | Analyser |
| V-047-09 | S0 | `replacesEntireZone` | un bouton Réglages |
| V-047-10 | `.failed` | bandeau erreur | une action |
| V-047-11 | Auto-start 30 s | texte countdown | Annuler |
| V-047-12 | Actualiser offert | lien Actualiser sur ligne | refresh appel mock |
| V-047-13 | `truncated` query | mention troncature | — |

VoiceOver : comparer `accessibilityLabel` ligne aux chaînes § interface.md (table boutons).

## 2. Tests hauteur / layout

Fichier : `ContentSearchStatusLineLayoutTests.swift` (hors écran 1 020 × 640).

| ID | Scénario | Assert |
|----|----------|--------|
| V-047-20 | États V-047-01,02,03,06,07 | hauteur `content-search-status-line` ≤ 28 pt (±4) |
| V-047-21 | Bandeau 046 | hauteur bandeau ≤ 56 pt ; ligne sous bandeau ≤ 28 pt |
| V-047-22 | Fenêtre 720 pt | pastille + Détails visibles ; pas de dépassement min height fenêtre (régression Chrome) |
| V-047-23 | ⓘ Limites | présent mode Contenu ; absent mode Nom |

Mutation : réintroduire `fixedSize(vertical:true)` sur texte ligne → **doit** faire échouer V-047-20 ou `ContentSearchChromeTests`.

## 3. Non-régression suites existantes

Après implémentation, **obligatoire vert** (filtres indicatifs) :

| Suite | Slice |
|-------|-------|
| `ContentSearchAnalysisPresentationTests` | 044 |
| `ContentSearchWeakMatchModelTests` / `GridTests` / `TextTests` | 046 |
| `ContentSearchDetailsFormattingTests` | 042 |
| `ContentSearchHeaderLayoutTests` | 042 (adapter marqueurs layout) |
| `ContentSearchChromeTests` | 042 |
| `ContentSearchTextTests` (mots interdits + nouveaux libellés) | 042/047 |
| `SemanticPauseResumeTests`, `SemanticAutoStartTests` | 044 |

Comportements **inchangés** (caractérisation avant refactor) :

- Priorité 046 couverture < 20 %
- `showDespiteWeakMatch` / atténuation
- `refreshContentSearchFromCorpus` remet atténuation
- Pause/reprise APIs

## 4. Essais manuels (checklist séparée)

[checklists/essai-manuel.md](checklists/essai-manuel.md) — VoiceOver non couvert par tests auto.

## 5. Critères d'acceptation slice

- [ ] Matrice V-047-01…13 verte
- [ ] V-047-20…23 verts
- [ ] Suites §3 vertes
- [ ] research.md métriques « après » vérifiées sur capture ou mesure layout