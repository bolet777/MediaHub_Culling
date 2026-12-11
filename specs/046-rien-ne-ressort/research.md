# Research — slice 046 « rien ne ressort »

**Date** : 2026-12-10  
**Statut** : décisions de conception documentées ; **seuil numérique non figé** (attente measures.md + étiquettes).

## 1. Contexte code (2026-12-10)

| Zone | Comportement actuel | Impact 046 |
|------|---------------------|------------|
| `ContentRanking.rank` | Produit scalaire, top `min(E,200)`, scores dans `RankedEntry.score` | Source des features pour détection |
| `ContentSearchState.result` | Publie `CoverageReport`, jamais les scores | Verdict `weak`/`clear` doit vivre dans l’état UI |
| [contracts/classement 042](../042-recherche-par-contenu/contracts/classement.md) | Coupe 200, ordre total | Inchangé ; fenêtre d’affichage ≥ 200 possible |
| [contracts/interface 042](../042-recherche-par-contenu/contracts/interface.md) | En-tête proximité, pas de plancher | Extension bandeau + boutons |
| 044 `ContentSearchAnalysisPresentation` | Bloc couverture unifié | Priorité message si E/T < 20 % |

## 2. Variantes de règle candidates (à trancher par mesure)

Chaque variante consomme la **distribution des scores** sur les entrées classées (au plus 200 premières, ou E si inférieur). Notation : s₁ ≥ s₂ ≥ … ≥ s_k, k = min(E, 200).

| ID | Règle | Idée | Risque faux « rien » | Risque faux « quelque chose » |
|----|--------|------|----------------------|-------------------------------|
| **C-A1** | **Absolu** : s₁ < τ_abs | τ_abs calibré sur quantile des s₁ de requêtes **négatives** étiquetées (v2) | Faible si τ bien calibré | Élevé si requêtes positives hétérogènes |
| **C-A2** | **Absolu conservateur** : s₁ < τ_abs ET s₁ < médiane(s₁ \| négatives) − marge | Réduit faux « rien » | Modéré | Modéré |
| **C-R1** | **Écart 1–10** : (s₁ − s₁₀) < τ_gap | Plateau en tête → faible | Élevé sur scènes homogènes (plage, neige) | Faible sur négatives plates |
| **C-R2** | **Ratio** : s₁ / s_med < τ_ratio | Courbe plate | Modéré | Modéré |
| **C-R3** | **Coude** : rang minimal r où s_r − s_{r+1} > τ_step | Détecte rupture | Sensible au bruit | Bon sur négatives lisses |
| **C-H1** | **Hybride (recommandé)** : faible si **s₁ < τ_abs** OU **(E≥10 et s₁−s₁₀ < τ_gap)** | Combine signal global et séparation | À mesurer | À mesurer |
| **C-H2** | **Hybride strict** : faible seulement si **s₁ < τ_abs ET s₁−s₁₀ < τ_gap** | Plus conservateur (moins de bandeaux) | Plus de faux « quelque chose » | Plus de faux « rien » |
| **C-Z** | **z-score requête** : z₁ = (s₁−μ_q)/σ_q sur **tous** les scores éligibles ; faible si z₁ < τ_z | Réduit faux « rien » sur scènes homogènes (plage, neige) | Dépend de μ_q/σ_q stables sur la vue |
| **C-ZH** | C-Z **OU** (E≥10 et z₁−z₁₀ < τ_z_gap) | Comme C-H1 mais en espace z | À mesurer vs C-Z seul |
| **C-S** | **SigLIP** : p₁ = σ(exp(logit_scale)·s₁ + logit_bias) ; faible si p₁ < τ_p | Seuil sur échelle d’entraînement HF | τ_p à calibrer ; voir calibration-sigmoid-msiglip.md |

**Recommandation BQ-046-1** : retenir **C-H1** si measures.md montre un meilleur compromis FPR/FNR que les autres ; sinon **C-H2** si trop de bandeaux sur positifs. **Complément 2026-12-10** : comparer **C-Z / C-ZH / C-S** sur TestMediaHubCulling avant de trancher (chevauchement s₁ observé).

### Repli E < 10

Si E < 10 : ne pas appliquer C-R* ; utiliser **C-A1** seul ou forcer `clear` (documenter le choix dans measures.md ligne « petit E »).

## 3. Interaction couverture d’analyse

| Condition | Message principal | Bandeau « rien ne ressort » |
|-----------|-------------------|---------------------------|
| E = 0 | Panneau / refus 042 | Non |
| E/T < **0,20** | « Seulement X % des photos de cette vue sont analysées… » (044) | **Interdit** |
| E/T ≥ 0,20 et `weak` | En-tête proximité habituel + bandeau | Oui |
| E/T ≥ 0,20 et `clear` | En-tête habituel | Non |

**Recommandation BQ-046-4** : seuil **20 %** (aligné avec la proportion observée ~6 % lors du bug « chien », et marge pour ne pas bloquer la détection sur vues quasi complètes).

## 4. Interface

### Bandeau

- Texte proposé (BQ-046-2) : « Aucune photo ne ressort nettement pour cette requête. »
- Sous-texte optionnel (une phrase max) : « Les photos ci-dessous sont les plus proches de votre description. »
- Bouton primaire : « Afficher quand même » — retire l’atténuation (D-03).

### Atténuation

- Opacité grille ~0,55 (à ajuster en essai manuel) ; bandeau pleine opacité.
- Pas de masquage des cellules (sélection et flèches inchangées).

### « Afficher 200 de plus »

- Visible si `displayedCount < min(E, displayedCount + 200)` avec `displayedCount` initial 200.
- Ne déclenche pas nouvel encodage texte ni nouveau balayage si le classement complet jusqu’à la nouvelle limite est déjà en mémoire ; sinon une extension de k dans `ExactScan` (implémentation) sans changer l’ordre des entrées déjà classées.

## 5. Requêtes sans texte exploitable

| Cas | Comportement |
|-----|----------------|
| Vide / espaces | Pas de recherche (042) |
| Ponctuation seule | Tokenizer → vecteur quasi constant ; mesures rapportent taux `weak` |
| 1 mot court FR | Autorisé ; risque sémantique ambigu (mer, mer…) — étiquettes utilisateur |
| Troncature 64 tokens | Détection sur vecteur post-troncature ; mention UI existante |

## 6. Protocole de mesure (opt-in)

### Variables

| Variable | Rôle |
|----------|------|
| `MEDIAHUB_REAL_LIBRARY_ROOT` | Racine bibliothèque (lecture seule) |
| `MEDIAHUB_SEMANTIC_MODEL_ROOT` | Paquet modèle |
| `MEDIAHUB_REAL_LIBRARY_LABELS` | Fichier JSON `{ "requête": ["chemin relatif", …] }` — **validation Cyril obligatoire** |

### Bibliothèques

1. **Court terme** : `/Users/cyril/Pictures/TestMediaHubCulling` — outillage, scripts, premières courbes.
2. **Décision finale** : `/Volumes/Photos/Photos/Librairie_Amateur` — **ne pas conclure** avant analyse v2 **complète** de la bibliothèque.

### Jeu de requêtes (cible ~30–50)

- **Positives** (étiquettes) : chien, plage, voiture, bébé, gâteau d'anniversaire, neige, …
- **Négatives** : éléphant, hélicoptère, pizza (si absent), …
- **Ambiguës / longues** : phrases descriptives, négation ignorée (limites 042)

### Sorties measures.md (par requête)

- E, T, k affiché
- s₁, s₂, s₁₀, s₅₀, s₂₀₀ (ou s_E), médiane, écart-type sur le top-k
- Verdict chaque candidat C-A1…C-H2
- Agrégats FPR/FNR par famille de requête

### Tests automatisés

- `ContentWeakMatchPolicyTests` : scores synthétiques, pas de Core ML.
- `ContentWeakMatchMeasuresOptInTests` (**nouveau**, opt-in) : écrit `.build/slice046-weak-match-measures.log` et sections mesures.

## 7. Décisions reportées à l’implémentation

- **Production provisoire (T004)** : **C-S en cosinus** — `weak` si `s₁ < 0,085` (`calibrationRevision` `046-provisoire-2026-12-11`) ; équivalence sigmoïde documentée, constantes HF **non** importées dans l’app.
- **Écartées** : **C-H1** (FNR plage/neige — gap₁₋₁₀ ≈ 0,0065–0,0082), **C-Z** / **C-ZH** (chevauchement z plage/éléphant) — voir measures.md M3e/M3f.
- Emplacement source : `CullingMedia/ContentWeakMatchPolicy.swift`.
- Revalidation **Librairie_Amateur** complète avant figer définitivement τ_s.

## 8. Risques

| Risque | Mitigation |
|--------|------------|
| Faux « rien » sur positives visuelles homogènes | Hybride + validation étiquettes |
| Utilisateur croit qu’il n’y a pas de chien alors que 6 % analysé | Règle E/T < 20 % |
| 044 et 046 se contredisent en texte | Contrat interface : hiérarchie des messages |
| Mesure prématurée sur Librairie partielle | PORTE tasks T001 + analyse complète |