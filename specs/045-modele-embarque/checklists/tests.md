# Checklist exigences : tests et doubles

**Purpose** : Qualité des exigences de testabilité (slice 045)  
**Created** : 2026-12-10

## Requirement Completeness

- [ ] CHK001 FR-010 interdit-il explicitement toute dépendance au paquet ~720 Mo dans `swift test` par défaut ? [Completeness, Spec §FR-010]
- [ ] CHK002 Les exigences préservent-elles `MEDIAHUB_SEMANTIC_MODEL_ROOT` comme seul chemin opt-in paquet réel (liste tests existants 042/043) ? [Consistency, tests/README.md]
- [ ] CHK003 Un hôte `testingSetSemanticModelStore` / `productionUnconfigured` est-il mentionné comme non-régression AppModel ? [Coverage, Spec §Q4]

## Requirement Clarity

- [ ] CHK004 La distinction fixture mini-paquet (Support) vs `.vendor` réel est-elle claire dans plan/tasks ? [Clarity, plan § Tests]
- [ ] CHK005 Les tests script (`EmbedSemanticModelScriptTests`) sont-ils bornés à ne pas exécuter un embed 720 Mo en CI ? [Clarity, tasks T006]

## Measurability

- [ ] CHK006 Les mesures M2–M5 précisent-elles qu'aucune assertion de durée n'est requise en CI ? [Measurability, measures.md Notes]