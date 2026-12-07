# Contrat : statut compact de la note

Une ligne sous les étoiles : **icône** + **libellé court** (+ détail derrière ⓘ). Le libellé court est unique par situation ; le détail reprend les phrases longues existantes (`FileWriteCopy`, `DecisionRatingCopy`, `NoteFilterText`, `RatingSyncRules.sentence`).

| ID | Situation (données) | Icône (sens) | Libellé court | Détail (ⓘ / accessible) | Actions visibles sans ⓘ |
|----|---------------------|--------------|---------------|-------------------------|-------------------------|
| S0 | Aucune photo sélectionnée | `photo` barré ou neutre | « Aucune photo sélectionnée » | Rappel : choisir une photo pour noter | Aucune |
| S1 | `DisplayedNote` sans étoiles 1–5, pas de review ; pas d’intention Culling distinctive | neutre | « Sans note » | Provenance fichier si lecture seule ; pas d’écriture en cours | — |
| S2 | Note Culling seule : `fileWrites` absent ou `kind == .local`, format **non** écrivable | cadenas ou info | « Dans Culling uniquement » | `FileWriteCopy.refusedFormat` | Activer si applicable ; pas d’« Écrire » |
| S3 | Note Culling, format écrivable, `notesWriteEnabled != true` | cadenas | « Dans Culling uniquement » | `FileWriteCopy.notesLater` | « Activer l’écriture des notes » (menu) |
| S4 | Format écrivable, signet d’écriture manquant ou invalide | cadenas | « Dans Culling uniquement » | `FileWriteCopy.needGrant` | « Choisir le dossier… » |
| S5 | `kind == .pending` ou intention locale avec écriture activée et autorisée, pas encore vérifiée | horloge | « En attente d’écriture » | `FileWriteCopy.pending` | « Écrire… » / déclenchement auto inchangé |
| S6 | Écriture en cours (`directQueue.active` ou write en file pour cette photo) | flèche circulaire | « Écriture en cours… » | Dernière intention `ValeurEcrite` | « Annuler l’écriture » si disponible |
| S7 | `kind == .verified` ET `readAgrees` ET pas de `ratingConflictText` ni carte différence active | coche | « Écrite dans le fichier » | `FileWriteCopy.writtenValue` ; pas de « succès » si relecture stale (`stale()` dans caption) | « Annuler l’écriture » si sauvegarde |
| S8 | `verified` mais relecture ne concorde pas ; source fichier | triangle ou info | « Relecture différente » | `DecisionRatingCopy.readDisagrees` + détail caption | « Écrire… », « Annuler… » selon cas |
| S9 | `verified` mais sidecar garde autre note | info | « Sidecar inchangé » | `DecisionRatingCopy.sidecarKeeps` | Résoudre / reprendre |
| S10 | `kind == .failed` | triangle | « Échec d’écriture » | `FileWriteCopy.failed(reason)` ou `blocked(...)` | « Réessayer » si `retries` |
| S11 | `ratingSync.relation == .conflict` et phrase de conflit affichée | deux flèches | « Notes en conflit » | `RatingSyncRules.sentence` + « Aucune des deux n’a été écrasée » | Résoudre (écrire / reprendre) |
| S12 | Carte différence (Culling vs fichier/sidecar) sans conflit sync | flèche gauche-droite | « Notes différentes » | Contenu `NoteDifferenceContent.spoken` | Menu Résoudre |
| S13 | `DisplayedNote.review` : rejected | avertissement | « Rejet dans le fichier » | `NoteFilterText.reviewTitle(.rejected)` | Pas d’écriture rejet |
| S14 | review : invalid | avertissement | « Note invalide » | idem | — |
| S15 | review : contradictory | avertissement | « Notes contradictoires » | idem | — |
| S16 | review : unreadable | avertissement | « Lecture impossible » | idem | — |
| S17 | review : unsupported | avertissement | « Note intégrée non lue » | idem | — |
| S18 | Sélection multiple, notes non uniformes | tiret ou mélange | Phrase mixte groupe (`GroupRatingSummary.mixedPhrase`) | Détail par photo non affiché ici | Étoiles seulement |
| S19 | Sélection multiple uniforme | selon note | `GroupRatingSummary.stateName` | Pas d’écriture fichier dans ce panneau | — |

## Règles de priorité d’affichage

1. S0 si pas de sélection (une photo) ou panneau groupe selon contexte.
2. S13–S17 si `reviewKind != nil` (prime sur étoiles pour le statut).
3. S11 avant tout libellé de succès S7.
4. S12 si différence Culling/fichier affichée (`NotePanelPresentation.difference`).
5. S6 pendant travail actif sur la photo.
6. S10 sur échec explicite.
7. S5 sur pending.
8. S7–S9 sur verified selon `readAgrees` et source.
9. S2–S4 selon format, activation, signet (dans cet ordre si plusieurs vraies).
10. S1 par défaut.

## Interdictions

- Ne pas afficher S7 « Écrite dans le fichier » si S11 ou S12 s’applique.
- Ne pas fusionner S2 (format) avec S10 (échec) ou S4 (autorisation).
- Le journal d’une écriture réussie passée ne remplace pas S11.