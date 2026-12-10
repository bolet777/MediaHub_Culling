# Checklist exigences : distribution et build embarqué

**Purpose** : Qualité des exigences — pas vérification d'implémentation  
**Created** : 2026-12-10  
**Ownership** : le reviewer coche `[x]` quand le critère d'écriture des exigences est satisfait.

## Requirement Completeness

- [ ] CHK001 Les chemins exacts dans le bundle (`SemanticModelBundle`, marqueur) sont-ils figés dans [Spec §FR-001] et [contracts/paquet-embarque.md] ? [Completeness]
- [ ] CHK002 La variable `MEDIAHUB_SEMANTIC_MODEL_SOURCE` et son défaut `.vendor/…` sont-ils documentés pour le développeur sans ambiguïté ? [Clarity, quickstart § A]
- [ ] CHK003 Les conditions d'échec build (source absente, SHA, paquet non v2) sont-elles toutes listées avec substance de message ? [Completeness, contracts/build-embed.md]
- [ ] CHK004 Les contraintes « aucun autre changement » sur `run-app.sh` / `install-app.sh` sont-elles rappelées à côté des exigences d'embed ? [Consistency, Spec §FR-002]

## Requirement Clarity

- [ ] CHK005 La stratégie d'intégrité distingue-t-elle clairement ce que garantissent le build, le cache, et la vérification B′ ? [Clarity, research §4]
- [ ] CHK006 L'ordre de priorité dev / import / embarqué est-il sans trou (pas de quatrième source implicite) ? [Clarity, contracts/resolution-paquet.md]
- [ ] CHK007 Les libellés utilisateur pour modèle endommagé vs build dev sans embed sont-ils distingués ? [Clarity, Spec §Q3]

## Scenario Coverage

- [ ] CHK008 Les exigences couvrent-elles install fraîche, migration import v2, et import v1 legacy ? [Coverage, contracts/migration.md]
- [ ] CHK009 Le scénario « remplacement puis rétablissement » précise-t-il que l'index `ai_` reste intact ? [Coverage, Spec US4]
- [ ] CHK010 Le cas `run-app.sh --isolated` / CI sans paquet a-t-il une exigence explicite ou une réserve documentée ? [Gap, Spec Edge Cases]

## Non-Functional / Mesures

- [ ] CHK011 [measures.md](../measures.md) définit-il M1–M6 avec méthode de capture pour chaque ligne ? [Measurability]
- [ ] CHK012 Les objectifs de taille ~720 Mo et impact disque utilisateur (duplication Application Support) sont-ils traités dans les exigences ? [Coverage, research §9]

## Licence (gate release)

- [ ] CHK013 **BLOQUANT-L1** : la spec interdit-elle de prétendre « diffusion publique OK » sans validation juridique ? [Traceability, Spec §BLOQUANT-L1]
- [ ] CHK014 **BLOQUANT-L2** : les mises à jour NOTICE attendues sont-elles listées sans inventer un texte légal complet ? [Completeness, FR-009]

## Notes

- Items CHK013–CHK014 : gate release ; l'implémentation technique peut progresser en parallèle avec réserve `verification.md`.