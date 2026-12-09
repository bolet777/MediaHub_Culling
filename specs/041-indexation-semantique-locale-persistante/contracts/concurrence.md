# Contrat : Concurrence et priorités

## Priorités (haute → basse)

1. Thread UI / MainActor (réponses interactives).
2. Découverte bibliothèque (`LibraryDiscovery`) et réconciliation catalogue.
3. Décodage vignettes / vue agrandie (cache 031).
4. Indexation mots-clés (`KeywordIndexer`) — même priorité que sémantique ou légèrement supérieure si un seul worker : **une seule** file lourde à la fois entre keyword et semantic (choix impl. : alternance ou mutex global `BackgroundIndexing`).
5. Indexation sémantique.

## Bornes

- `maxConcurrentEncoding` : défaut 1 (POC mémoire non prouvée à 8 Gio).
- Taille de lot : ≤ taille premier lot découverte ou constante petite (ex. 4–8), ajustable.
- Pas d’attente bloquante du MainActor sur encodage.

## Annulation

- `cancelIndexing` pose un flag ; le lot courant finit une étape atomique puis s’arrête.
- Coopératif avec `Task.isCancelled`.

## Coexistence scan

- Ne pas tenir de transaction catalogue longue pendant l’encodage.
- Après découverte : enqueue des `pending` dans le fichier sémantique sans re-scanner le disque depuis le pipeline sémantique.

## Mémoire

- Libérer buffer image après chaque encodage.
- Exigence : appeler `unload` / release modèle image hors lot si RSS mesuré > plafond (détail en `measures.md` à la clôture).
- Prototype : baisse RSS après unload **non démontrée** — test obligatoire avant de promettre en UI.