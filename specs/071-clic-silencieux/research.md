# Research: Clic silencieux

## 1. Où naissent les messages d'un clic (code au 2026-12-15)

| Source | Lieu | Après 071 |
|---|---|---|
| Ligne d'état (20 cas) | `NoteCompactPresentation.resolveStatus` | 3 formes (FR-001) |
| Menu de note (10 actions) | `NoteCompactPresentation.resolveActions`, `groupActions` | 2 actions |
| Échec de format au clic (DNG seul) | `AppModel.scheduleDirectFileWrite` → `recordDirectFailure(announce: true)` | sans annonce |
| Bilan de groupe | `AppModel.publishGroupBalance` | seulement échecs et absents |
| Bilan de couple | `AppModel.publishMemberWriteReport` | seulement échec du JPEG |
| Question d'activation, choix du dossier | `prepareWriteAccess` | inchangés (une fois par bibliothèque) |

## 2. Décisions

- **Ligne neutre = la note.** Elle ne bouge pas pendant l'écriture. Cadenas si la note reste dans Culling (format, écriture désactivée, dossier non accordé), raison sous le bouton d'information. Pas de point d'attention.
- **« Note du fichier à vérifier »** plutôt que « illisible » (analyse) : couvre aussi rejetée et contradictoire, que « illisible » décrit mal. Raison précise dans le détail.
- **Format non écrit** : l'enregistrement d'échec `formatRefused` reste (modèle inchangé) mais n'est plus présenté comme un échec ; le clic ne l'annonce plus.
- **`NoteCompactInput` inchangé** : ses champs retirés de la décision restent lus ; 072 les retire avec le modèle (évite deux migrations des tests).
- **« Reprendre la note du fichier »** disparaît : pour revenir à la note du fichier, cliquer l'étoile correspondante (aucune écriture : `storedNoteMatchesCurrentFile`). 072 rend l'adoption automatique.
- **Menu toujours présent** (photo seule) : « Sans note » grisé sans note. Un menu qui apparaît au premier clic serait un changement de plus à chaque clic ; les tests d'accessibilité et de mise en page le supposent présent.
- **Exemple d'alerte des tests d'interface** : un échec d'écriture (`InspectorComparisonBench.makeWriteFailure`) remplace le conflit, qui n'est plus montré.
- **Accès refusé dans un groupe** : dit une fois, au refus (`justDeclined`), comme pour une photo seule ; ensuite silencieux.
- **Activation et dossier** : déjà dans le menu Fichier ; rien à ajouter.
