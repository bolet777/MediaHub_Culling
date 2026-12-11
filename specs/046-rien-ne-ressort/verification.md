# Vérification slice 046 — dire quand rien ne ressort

## Automatisé (shell propre, sans `MEDIAHUB_*`)

```bash
swift build
swift test
swift test --filter ContentWeakMatchPolicyTests
swift test --filter ContentSearchWeakMatch
./Scripts/run-app.sh --build
```

| ID | Preuve | Statut |
|----|--------|--------|
| V-46-01 | `ContentWeakMatchPolicyTests` | OK (doubles scores) |
| V-46-02 | `ContentSearchWeakMatchModelTests` (E/T &lt; 20 %) | OK |
| V-46-03 | `ContentSearchWeakMatchTextTests` | OK |
| V-46-04 | `ContentSearchWeakMatchModelTests` (« Afficher quand même ») | OK |
| V-46-05 | `ContentSearchWeakMatchGridTests` | OK |
| V-46-08 | `ContentSearchNoWriteTests` (chemins existants) | inchangé |
| V-46-10 | `ContentWeakMatchMeasuresOptInTests` | opt-in séparé |

## Comportements requête courte / vide (US4)

| Cas | Comportement attendu |
|-----|---------------------|
| Champ vide + Entrée | Aucune recherche lancée (042) |
| Requête très courte (1–2 tokens) | Classement + politique τ_s sur s₁ ; pas de score affiché |
| Description tronquée | Bandeau raccourci 042 inchangé ; détection sur scores du classement |

## Manuel ([checklists/essai-manuel.md](checklists/essai-manuel.md))

- Requête négative (ex. « éléphant ») sur vue ≥ 20 % analysée → bandeau + atténuation.
- Requête positive (ex. « plage ») → pas de bandeau faible.
- « Afficher quand même » → opacité normale, ordre inchangé.
- Couverture &lt; 20 % → message analyse, pas « rien ne ressort ».
- E &gt; 200 → « Afficher 200 de plus ».
- VoiceOver : bandeau + bouton.

## Calibration

Constantes **provisoires** dans `ContentWeakMatchPolicy` — revalidation Librairie_Amateur obligatoire avant production finale ([measures.md](measures.md) M4).