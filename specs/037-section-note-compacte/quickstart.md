# Quickstart : Section Note compacte

Référence visuelle : [`Maquette/droite-compact.png`](../../Maquette/droite-compact.png).

Essais manuels distincts des tests automatisés. Données : dossier temporaire ou bibliothèque de démo, pas de catalogue personnel.

## Prérequis

- `./Scripts/run-app.sh` depuis le dépôt.
- JPEG et HEIC de fixture, un PNG pour format refusé.
- Dossier avec signet lecture ; activer écriture notes après modale si besoin.

## 1. Parité étoiles (P1)

1. Sélectionner une photo sans note.
2. Cliquer étoile 1 → une étoile.
3. Recliquer étoile 1 → sans note (pas rejet, vignette alignée).
4. Noter 3, cliquer étoile 1 → note 1 ; recliquer 1 → sans note.
5. Raccourcis 2 puis 0 : même résultat qu’avant refonte.

## 2. Statuts principaux (P1)

| # | Mise en place | Statut court attendu | Action visible |
|---|---------------|----------------------|----------------|
| Q2a | PNG, note locale | Dans Culling uniquement + détail format | Pas d’écriture réussie |
| Q2b | JPEG, écriture non activée | Dans Culling uniquement | Activer dans menu |
| Q2c | JPEG, pas de signet écriture | Dans Culling uniquement | Choisir dossier |
| Q2d | Écriture activée, note nouvelle | En attente / puis écrite | Écrire ou auto |
| Q2e | Échec simulé (fichier verrouillé si possible) | Échec d’écriture | Réessayer si permis |
| Q2f | Note fichier ≠ Culling | Notes différentes | Résoudre |

## 3. Menu (P1)

1. Ouvrir « Options de la note ».
2. Vérifier « Annuler l’écriture » seulement après écriture vérifiée avec sauvegarde.
3. Résoudre : écrire Culling vs reprendre fichier.
4. Désactiver l’écriture via menu bar : comportement inchangé.

## 4. ⓘ et clavier (P2)

1. Tab jusqu’à ⓘ ; Entrée ouvre le détail.
2. Échap ferme ; focus sur ⓘ.
3. Échap depuis menu « … » ferme le menu.

## 5. Groupe et panneau étroit (P2)

1. Deux photos, notes différentes : pas de statut fichier ; étoiles mixtes.
2. Fenêtre largeur minimale : pas de chevauchement titre / étoiles / menu.

## 6. Sans note dans le fichier (P1)

1. Photo notée puis sans note avec écriture activée.
2. Vérifier effacement dans le fichier (JPEG/HEIC fixture), pas de −1 XMP.

## Captures (opt-in)

```bash
CULLING_NOTE_COMPACT_SNAPSHOT=1 swift test --filter NoteCompactSnapshotTests
```

Résultats dans `specs/037-section-note-compacte/captures/`.

## Non vérifié ici

- VoiceOver complet (noter dans verification.md après essai).
- Vraie photothèque volumineuse.
- Tous les `FileWriteFailure` en conditions réelles.