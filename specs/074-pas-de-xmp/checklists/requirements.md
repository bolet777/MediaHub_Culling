# Specification Quality Checklist: Pas de XMP

- [x] Aucun détail d'implémentation dans les scénarios utilisateur
- [x] Exigences testables et non ambiguës
- [x] Critères de succès mesurables (aucune lecture de `.xmp`, relecture unique)
- [x] Cas limites identifiés (GIF/WebP, DNG, anciens motifs d'échec, stockage resté)
- [x] Périmètre borné : lecture des mots-clés et des personnes, écriture des mots-clés ; stockage vide retiré plus tard
- [x] Conséquence visible mesurée : 67 photos de l'auteur perdent des mots-clés venus d'un `.xmp`
- [x] Constitution : amendement 3.1.0
