# Quickstart : Indexation sémantique locale persistante

**Statut** : slice non implémentée. Ce document décrit comment **vérifier** la slice une fois le code livré. Aucune commande d’installation de modèle ici.

## Prérequis (futur)

- macOS 14+, build `swift test` / `./Scripts/run-app.sh` comme le dépôt.
- Paquet Core ML mSigLIP FP16 placé localement (voir `contracts/modele-importe.md`) — **pas** fourni par Git.
- Dossier temporaire ou catalogue de démo ; **pas** de photothèque personnelle.

## 1. Tests automatisés (obligatoire clôture)

```bash
cd /Volumes/Photos/_DevTools/MediaHub_Culling
swift test --filter Semantic
```

Puis une passe complète `swift test` une fois à la fin de l’implémentation (constitution VI).

**Preuve attendue** : scénarios V-01 à V-14 dans [contracts/validation.md](contracts/validation.md).

## 2. Contrôle manuel minimal (sans UI recherche)

1. Ouvrir l’application sur un **dossier temporaire** avec quelques JPEG synthétiques ou de démo.
2. Déclencher l’indexation sémantique (commande développeur ou réglage interne — détail à documenter en implémentation).
3. Observer progression puis fin ; fermer et rouvrir : **pas** de ré-encodage si fichiers inchangés.
4. Vérifier dans le Finder : **aucun** fichier créé/modifié dans le dossier photo.
5. Localiser le fichier sémantique sous Application Support (chemin documenté en `verification.md` à la clôture).

## 3. Scénarios manuels ciblés

| # | Action | Résultat attendu |
|---|---|---|
| M-1 | Remplacer un JPEG par autre taille | ré-indexation de cette photo seulement |
| M-2 | Actualiser (⌘R) pendant indexation | UI reste réactive ; scan prioritaire |
| M-3 | Couple DNG+JPEG (fixture démo) | un seul vecteur côté JPEG (logs / outil debug) |
| M-4 | Effacer index (commande interne) | décisions catalogue intactes |

## 4. Qualification formats réels (US6, opt-in)

Sur **copies** obtenues légalement (échantillons codec, exports personnels copiés ailleurs) :

- JPEG avec orientation EXIF
- HEIC avec profil colorimétrique
- DNG (sans prétendre couvrir tous les capteurs)

Cocher [checklists/indexation.md](checklists/indexation.md). Noter dans `verification.md` : **synthétique seulement** vs **réel vérifié**.

## 5. Ce qui n’est pas dans ce quickstart

- Recherche par texte dans la grille
- Import modèle via réseau
- Benchmark 100 000 images (sauf campagne exceptionnelle documentée)