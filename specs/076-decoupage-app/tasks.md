# Tasks: Découpage de `MediaHubCullingApp.swift`

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md)

## Phase 1: Caractérisation

- [x] T001 `PickWriteModelTests` : plusieurs décisions rapides sur une photo, le fichier porte la dernière ; verte sur le code d'avant

## Phase 2: Déplacements sans changement (US2)

- [x] T002 `AppAlerts.swift`, `AppModelStates.swift`, `AppModel.swift` ; `MediaHubCullingApp.swift` réduit au point d'entrée et à la fenêtre ; plafond des littéraux mis à jour

## Phase 3: File d'écriture des décisions (US1, US2)

- [x] T003 `PickWriteCoordinator` : époques, travaux, en cours, identité écrite, tâche, écriture d'une photo
- [x] T004 `AppModel` délègue ; propriétés et méthodes de file retirées

## Phase 4: Clôture

- [x] T005 Tests ciblés, passe complète, mesures, `verification.md`
- [x] T006 Contrôle manuel par l'auteur ([quickstart.md](quickstart.md))
- [x] T007 Après validation : README, commit local

## Dépendances

T001 → T002 → T003 → T004 → T005 → T006 → T007.
