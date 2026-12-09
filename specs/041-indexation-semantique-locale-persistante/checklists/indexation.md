# Checklist : Indexation sémantique (validation manuelle formats réels)

**Usage** : après implémentation, sur **copies** de fichiers — jamais la photothèque principale.

**État 2026-12-08** : non exécutée (T040 ouvert). Tests automatisés + opt-in POC JPEG/PNG uniquement.

## Préparation

- [ ] Dossier temporaire dédié, hors bibliothèques de production
- [ ] Copies JPEG / HEIC / DNG identifiées (provenance notée dans `verification.md`)
- [ ] Paquet modèle local présent et empreinte OK
- [ ] Aucun droit réseau requis pour la session

## Encodage

- [ ] JPEG orientation EXIF → état `valid` ou échec explicite documenté
- [ ] HEIC profil colorimétrique → idem
- [ ] DNG seul (sans couple) → idem si dans périmètre encodable
- [ ] Couple DNG+JPEG groupé → vecteur sur JPEG uniquement
- [ ] Fichier refusé (ex. GIF) → `unsupported`

## Intégrité

- [ ] Hash des originaux dans le dossier temporaire inchangé après indexation
- [ ] Aucun sidecar créé à côté des photos
- [ ] Fichier sémantique uniquement sous Application Support

## Reprise

- [ ] Force-quit pendant indexation → reprise sans doublon perceptible (outil debug / compteurs)

## Non vérifié (cocher si laissé ouvert)

- [ ] Tous capteurs DNG du marché
- [ ] Mac 8 Gio mémoire
- [ ] 100 000 images