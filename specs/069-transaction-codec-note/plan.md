# Implementation Plan: Séparer transaction fichier et codec JPEG/XMP

**Branch**: `069-transaction-codec-note` (répertoire documentaire ; branche git `main`) | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

## Summary

Découper `RatingFileWrite.swift` en façade, types publics, transaction, codec JPEG, édition XMP et constat de préservation, sans changer un octet produit. Ajouter le test C de 062, des tests directs de la transaction et la symétrie JPEG/PNG/TIFF des injections.

## Technical Context

**Language/Version**: Swift 5, macOS 14+

**Primary Dependencies**: Foundation, ImageIO, CryptoKit ; writers HEIC/PNG/TIFF existants.

**Testing**: XCTest. Suites de `quickstart.md`. Nouveaux : `NoteFileTransactionTests` (transaction directe, octets quelconques), `NoteWriteFormatSymmetryTests` (injections × JPEG/PNG/TIFF), test C dans `NotesWriteActivationTests`.

**Stratégie de tests** (principe VI) : ligne de base et inventaire public ; tests de caractérisation ajoutés et verts sur l'ancien code ; découpage par étapes avec suites ciblées ; mutation ciblée en copie jetable ; passe complète.

**Constraints**: aucune écriture nouvelle ; données synthétiques ou temporaires seulement.

## Constitution Check

- **I.** Comportement identique ; tests de caractérisation d'abord.
- **II.** Non concerné.
- **III.** Garanties inchangées : sauvegarde hors du dossier, temporaire voisin seulement pendant le remplacement, double contrôle de changement externe, restauration seulement sur nos octets, aucun sidecar.
- **IV.** Non concerné.
- **V.** Appelants inchangés (hors fil principal).
- **VI.** Caractérisation, mutation, passe complète.
- **VII.** Aucun texte (codes seulement).
- **VIII.** 1 219 lignes → six fichiers sous 500.

**Gate** : PASS.

## Project Structure

```text
Sources/CullingMedia/
├── RatingFileWrite.swift          (façade, formats, préparation)
├── RatingFileWriteTypes.swift     (nouveau : types publics)
├── NoteFileTransaction.swift      (nouveau)
├── JPEGNoteCodec.swift            (nouveau)
├── XMPNoteEditing.swift           (nouveau)
└── NotePreservationCheck.swift    (nouveau)

Tests/CullingMediaTests/NoteFileTransactionTests.swift        (nouveau, @testable)
Tests/CullingMediaTests/NoteWriteFormatSymmetryTests.swift    (nouveau)
Tests/MediaHubCullingTests/NotesWriteActivationTests.swift    (+ test C)
```

## Design et séquencement

1. Ligne de base, inventaire public.
2. Tests de symétrie et test C, verts sur l'ancien code.
3. Types publics, puis édition XMP, codec JPEG, constat ; suites après chaque étape.
4. Transaction ; tests directs ; suites.
5. Tailles, inventaire, recherche de références (SC-004), mutation, passe complète.

## Risques

| Risque | Garde |
|---|---|
| Ordre des étapes modifié | relecture du diff de `ecrire` ; tests d'injection |
| Seconde lecture appelée trop tôt | `constater` est une fermeture évaluée après `pendantRelecture` |
| Collision de noms internes | fonctions regroupées en `enum` |
| Écart d'octets | suites JPEG/HEIC/PNG/TIFF existantes, toutes à l'identique |
