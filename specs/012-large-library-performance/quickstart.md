# Quickstart : Grandes bibliothèques, grille et écritures par lots

**Date** : 2026-12-02. **Statut** : **quatre contrôles réalisés et réussis par l'utilisateur le 2026-12-02**, consignés dans `verification.md`, **distincts des tests et des mesures**. Le texte ci-dessous est la **procédure** ; il ne rajoute aucun détail que l'utilisateur n'a pas rapporté. **Aucune durée n'est promise** ici : les durées se lisent dans `measures-before.md` et `measures-after.md`.

## 1. Générer la démonstration

```bash
Scripts/demo-library.sh --performance            # crée /tmp/culling-demo-performance (5 000 petites images par défaut)
```

Contenu : petites images synthétiques rangées en `AAAA/MM`, quelques sidecars XMP portant des mots-clés. **Aucune vraie photo.** Mêmes garde-fous que les démonstrations précédentes : refus d'un dossier non vide, sans marqueur, lien symbolique ou hors du dossier temporaire ; **aucun `rm -rf`**.

Ouvrir l'application **isolée** (`.build/app-test/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling.test`), **jamais** une copie installée, avec **ce dossier seulement**.

## 2. Les quatre contrôles manuels (au plus)

**1. Actualiser dans la même vue, puis changer de vue** (US1)
Sélectionner plusieurs photos (⌘-clic), dont une dernière ajoutée (principale). Actualiser (⌘R) **sans quitter cette vue**. Ensuite seulement, changer de vue (une période, une collection ou un filtre) et revenir à toute la bibliothèque.
*Voir* : après ⌘R **dans la même vue**, les photos sélectionnées **encore présentes** restent sélectionnées (une photo qui n'est plus affichée en sort ; aucune n'est ajoutée), la principale encore présente garde son cadre épais, la grille **ne saute pas**. Un **changement de vue** ne conserve pas toute la sélection : il suit la règle de la slice 011 (la photo principale seule, si elle est encore affichée ; sinon aucune). La fenêtre **ne se fige pas** de façon perceptible. Aucune photo ne montre l'image d'une autre.

**2. Ouvrir ou actualiser une grande bibliothèque** (US2)
Ajouter le dossier. Observer la grille et le compteur pendant la découverte, puis actualiser (⌘R) **sans rien changer**.
*Voir* : les **premières photos apparaissent tôt**, le compteur **ne recule jamais** ; l'actualisation sans changement ne fait **ni clignoter ni déplacer** la grille.

**3. Lire les mots-clés, puis changer de bibliothèque** (US3)
Pendant la lecture des mots-clés, observer la progression ; filtrer par un mot-clé après la fin. Recommencer, mais **changer de bibliothèque** pendant la lecture, puis revenir.
*Voir* : la progression avance **par à-coups** sans jamais annoncer plus que le résultat final ; après le retour, la lecture **se termine** ; le filtre donne les photos attendues ; aucune photo n'a des mots-clés **à moitié** présents.

**4. Décider pendant la lecture** (US4)
Pendant une lecture des mots-clés ou une découverte, appuyer sur `P`, `R` ou `X` sur quelques photos.
*Voir* : la décision **s'affiche** (badge) et **reste** à la fin de la lecture ; **aucun message d'erreur** ; le clavier reste à la grille. Une **brève attente** est possible pendant un rangement : elle est **mesurée** (M-D), pas promise.

## 3. Ce que cette démonstration ne vérifie pas

Les **durées** (mesures à part) ; les très grandes bibliothèques (50 000 photos) ; les disques lents, externes ou réseau ; la lecture réelle des fichiers à l'échelle ; la mémoire ; VoiceOver ; les vraies photos ; la fermeture brutale de l'application pendant un lot.

## 4. Nettoyage

`rm` du seul dossier `/tmp/culling-demo-performance` **par la personne** ; l'application isolée utilise son propre catalogue (identifiant `…test`), jamais celui de l'application installée.
