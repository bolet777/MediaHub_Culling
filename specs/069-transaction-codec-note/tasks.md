# Tasks: Séparer transaction fichier et codec JPEG/XMP

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [contracts/ecriture-note.md](contracts/ecriture-note.md)

**Tests**: obligatoires. Caractérisation d'abord, verte sur l'ancien code.

## Phase 1: Setup — référence

- [x] T001 Exécuter le filtre de `quickstart.md` et relever l'inventaire public ; consigner dans `verification.md`

## Phase 2: Caractérisation (US3)

- [x] T002 [US3] `NoteWriteFormatSymmetryTests` : injections (préparation, relecture, avant/après remplacement, remplacement externe, lecture impossible, empreinte périmée, restauration) × JPEG/PNG/TIFF ; vert sur l'ancien code
- [x] T003 [US3] `NotesWriteActivationTests` : contrôle C de 062 (changement externe pendant l'écriture retenue avant remplacement) ; vert sur l'ancien code

## Phase 3: Découpage (US1, US2)

- [x] T004 [US2] `RatingFileWriteTypes.swift` : types publics
- [x] T005 [US2] `XMPNoteEditing.swift` : analyse et édition XMP de la note
- [x] T006 [US2] `JPEGNoteCodec.swift` : segments, paquet éditable, reconstruction, `JPEGStandardPacket`
- [x] T007 [US2] `NotePreservationCheck.swift` : constat de préservation
- [x] T008 [US2] `NoteFileTransaction.swift` : transaction ; `ecrire` et `restaurer` délèguent
- [x] T009 [US2] `NoteFileTransactionTests` (`@testable`) : sorties de la transaction sur octets quelconques, sans codec
- [x] T010 `swift build` + filtre après chaque étape ; plafond de localisation ; consigner

## Phase 4: Clôture

- [x] T011 SC-002 à SC-004 : inventaire, tailles, références croisées
- [x] T012 Mutation ciblée en copie jetable (SC-005) ; passe complète ; consigner
- [x] T013 Contrôle manuel par l'auteur sur copies temporaires (quickstart)
- [x] T014 Après validation : README, plan d'audit, deux commits locaux (tests de caractérisation puis découpage)

## Dépendances

T001 → T002-T003 → T004 → T005 → T006 → T007 → T008-T009 → T010-T011 → T012 → T013 → T014.
