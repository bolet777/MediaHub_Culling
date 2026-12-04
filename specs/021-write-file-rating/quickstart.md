# Contrôles — écriture de la note

Le jalon JPEG est consigné dans [verification.md](verification.md), section 7, par les essais de l'agent. Les contrôles ci-dessous ne sont pas des validations manuelles. Ils ne sont pas faits.

1. **Images fabriquées.** Déjà couvert par `RatingWriteProbeTests` : lire, écrire, remplacer, effacer, deux lectures, cinq constats, restauration.
2. **Copies JPEG.** JPEG-A et JPEG-B, le 2026-12-04. L'échantillon de six fichiers n'est pas repris pour ce jalon. PNG et HEIC restent refusés.
3. **Démonstration, à faire à la main.** `Scripts/demo-library.sh --file-write` prépare `/tmp/culling-demo-file-write` (un JPEG synthétique et un PNG). Ouvrir avec `./Scripts/run-app.sh`, ajouter ce dossier, pas une photothèque personnelle.
   - Attendre la lecture. Sélectionner `note-a-ecrire.jpg`, poser 4 étoiles, puis « Autoriser l'écriture dans ce dossier » sur ce même dossier.
   - « Écrire dans le fichier ». La ligne dit « 4 étoiles écrites dans le fichier ». La décision ne change pas.
   - Changer la note de Culling pour 2. La ligne garde les 4 étoiles écrites et dit que la note de Culling est différente.
   - « Annuler l'écriture » sur le fichier intact ramène « Note enregistrée dans Culling ». `format-refuse.png` reste refusé.

Validation manuelle de Cyril le 2026-12-04, distincte des tests : le retest 4 écrites, note locale 2, note locale 4 passe. La ligne finale n'annonce plus de différence. L'annulation sur un fichier intact, le refus de `format-refuse.png` et l'invariance de la décision ne sont pas rapportés. La commande d'ouverture reste `./Scripts/run-app.sh`.
