# Tasks: Écriture de note allégée

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md)

## Phase 1: Mesure

- [x] T001 `NoteWriteMeasureTests` ; mesure avant consignée ([research.md](research.md))

## Phase 2: Constat et analyse (US1)

- [x] T002 Analyse des segments par `memchr` ; constat à une analyse par côté, pixels déduits, décodage retiré
- [x] T003 Test : un constat refuse toujours un scan, une image auxiliaire ou une métadonnée modifiés ; le champ `pixels` suit

## Phase 3: Lectures (US3)

- [x] T004 Note lue depuis les octets sans fichier temporaire
- [x] T005 Empreinte sans condensat côté application ; `ecrire` compare aux octets lus
- [x] T006 Conclusion sur les octets confirmés

## Phase 4: Sauvegarde (US2)

- [x] T007 Tests : aucune sauvegarde après une écriture vérifiée ou un original remis ; gardée après une coupure et si la remise échoue ; rouges
- [x] T008 Effacement dans `ecrireUnePhoto` ; verts
- [x] T009 Retrait de la restauration manuelle et de ses tests

## Phase 4 bis: Revue de l'auteur

- [x] T013 Sabotage dans une copie jetable : sans effacement après une écriture vérifiée, les nouveaux tests échouent
- [x] T014 Message d'échec : emplacement de la copie gardée quand l'original n'est pas remis (FR-009)

## Phase 5: Clôture

- [x] T010 Mesure après ; passe complète ; `verification.md`
- [x] T011 Contrôle manuel par l'auteur ([quickstart.md](quickstart.md), copies seulement)
- [x] T012 Après validation : README, commit local

## Dépendances

T001 → T002 → T003 ; T002 → T004 → T005 → T006 ; T006 → T007 → T008 → T009 → T010 → T011 → T012.
