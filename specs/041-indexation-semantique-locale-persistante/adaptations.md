# Adaptations : chemins et nom du fichier sémantique

**Date** : 2026-12-08
**Tâche** : T001 (décision définitive, BQ-1 clos)

## Emplacement

Aligné sur `Catalog.defaultDirectory()` (`Catalog.swift`) :

| Élément | Chemin |
|---|---|
| Racine application | `Application Support/MediaHubCulling/` |
| Catalogue utilisateur | `…/catalog.sqlite` (inchangé) |
| Indexes sémantiques | `…/SemanticIndex/` (répertoire créé à la demande) |

Les tests utilisent le même schéma relatif sous un dossier temporaire (`TestCatalog.directory` + `SemanticIndex/`).

## Convention de nom

Un fichier SQLite **par identité d’instance de catalogue** (`catalog_instance_id`, UUID v4) :

```text
SemanticIndex/semantic-<instance-uuid-minuscule>.sqlite
```

Exemple : `SemanticIndex/semantic-7c4e8f12-3a9b-4d1e-8f0c-1b2a3c4d5e6f.sqlite`

Règles :

- UUID en **minuscules**, avec tirets, tel que `UUID.uuidString.lowercased()` en Swift.
- Préfixe fixe `semantic-` pour distinguer du catalogue et faciliter le nettoyage.
- **Pas** de nom dérivé du chemin du dossier photo ni du `last_path` de bibliothèque.
- Un second catalogue (nouvelle instance) crée un **autre** fichier ; l’ancien reste jusqu’à effacement explicite (slice US5).

## Fichiers WAL

SQLite WAL standard : `semantic-<uuid>.sqlite-wal` et `-shm` à côté du fichier principal, même politique que le catalogue.

## Constitution

Fichier dérivé sous Application Support, famille `ai_` : conforme aux principes III, IV et V en vigueur. Aucun amendement requis pour ce choix de chemin (voir [research.md](research.md) § 8).