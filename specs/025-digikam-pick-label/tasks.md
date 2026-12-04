# Tâches : Décision digiKam dans l'image

- [x] Règles d'accord, plan à 100 000 lignes, table `cull_pick_sync` (migration `v13-cull-pick`).
- [x] Lecture et écriture JPEG du seul champ `PickLabel`, vérification après écriture, sidecar ignoré.
- [x] Synchronisation après la découverte, deux lectures à la fois, lots, annulation, priorité aux photos visibles, relecture forcée par « Actualiser ».
- [x] Décision, groupe et annulation de groupe. Échec visible et « Réessayer ». Panneau d'écriture seulement sur demande explicite.
- [x] Tests sur copies et catalogues temporaires. Mesure du parcours et des lectures.
- [ ] Contrôles manuels de [quickstart.md](quickstart.md). Aller-retour digiKam non fait : application absente.
