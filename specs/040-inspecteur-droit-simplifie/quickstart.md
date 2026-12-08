# Quickstart : Inspecteur droit simplifié

Essai manuel, **distinct** des tests automatisés et des captures hors écran. Dossier et catalogue temporaires seulement. Pas de photothèque personnelle, pas d’installation dans `/Applications`, `Scripts/` inchangés. Ce document décrit l’essai à faire après l’implémentation ; rien n’a été exécuté.

## Préparer

1. Créer un dossier vide hors des photos personnelles, sous le répertoire temporaire du système.
2. Y placer des copies de :
   - `a/portrait.jpg` (portrait) et `a/paysage.jpg` (paysage), au moins 10 Mo pour l’un ;
   - `a/nom-tres-long-…-120-caracteres.jpg` ;
   - `prise/IMG_2001.DNG` + `prise/IMG_2001.JPG` (couple) ;
   - `prise/IMG_2002.DNG` seul ;
   - un `.dng` de quelques octets, `prise/illisible.dng`.
3. Lancer `./Scripts/run-app.sh` et ajouter ce dossier.
4. Optionnel, pour comparer : `CULLING_INSPECTOR_SNAPSHOT=<dossier-de-captures> swift test --filter InspectorSnapshotTests`, qui écrit des images **hors écran**.

## Parcours

### Une photo seule
1. Sélectionner `portrait.jpg`. L’inspecteur montre le nom une fois, un aperçu entier, « JPEG · … Mo · date », « Décision » avec la gomme, trois boutons bas, « Note » avec cinq étoiles, quatre sections fermées, le pied. Rien n’est caché derrière un défilement à 340 pt de large, fenêtre à la taille minimale.
2. Même chose avec `paysage.jpg` et avec le nom très long : le nom passe sur deux lignes, la colonne ne s’élargit pas.
3. Cliquer l’agrandissement, puis Espace : la vue agrandie s’ouvre ; la fermer.

### Décision
4. Cliquer « Conserver » : le bouton est actif, aucune ligne « Conservée ». La gomme remet « Sans décision ». P, R, X, U au clavier (grille active) font de même ; Tab atteint aussi la gomme et les trois boutons (Espace les active, le focus reste visible), un clic de souris rend la grille active.
5. Activer « Avance automatique », décider : la photo suivante est sélectionnée. « Sans décision » n’avance pas. Sélectionner deux photos : l’interrupteur est inactif et dit pourquoi.

### Note
6. Cliquer la 3ᵉ étoile, puis la 1ʳᵉ : 1 étoile ; cliquer encore la 1ʳᵉ : sans note. Comparer avec le clic sur la vignette.
7. Ouvrir « Options de la note » sans rien choisir : aucun fichier ne change (taille et date du JPEG identiques).
8. Avec l’écriture des notes autorisée sur ce dossier temporaire : écrire une note, vérifier « Écrite dans le fichier ». Modifier le JPEG hors de l’application (copie à la main), actualiser : le statut dit que le fichier a changé depuis l’écriture, et non « Écrite dans le fichier ».

### Couple
9. Sélectionner le couple : nom commun, badge « DNG + JPG », « 2 fichiers » replié. Déplier : deux noms complets, formats, tailles, disponibilités, « Afficher séparément ».
10. Choisir DNG : l’aperçu suit le DNG (ou dit son échec, jamais le JPEG), « Consulté : DNG » ; la décision posée ensuite s’applique aux deux fichiers.
11. `illisible.dng` : l’échec est dit pour le DNG ; revenir à JPEG rétablit l’image.
12. « Afficher séparément » depuis le menu « … » puis « Revenir au regroupement ».
13. Écrire une note sur le couple : le bilan dit « JPEG écrit · DNG : dans Culling uniquement » ; le DNG a la même taille qu’avant, aucun `.xmp`.

### Sections et réglages
14. Ouvrir Mots-clés et Détails techniques ensemble ; changer trois fois de photo : elles restent ouvertes. « + » des mots-clés ouvre le sélecteur, sans replier.
15. Sélectionner plusieurs photos : la ligne Collections a son « + » (« Ajouter la sélection à une collection… »), pas de compteur.
16. « Réglages » : « Calculer à la sélection » y est avec sa valeur ; la changer ; Échap ferme et le focus revient à « Réglages ». Quitter et relancer : les deux préférences gardent leur valeur.
17. Cliquer l’interrupteur « Avance automatique » à la souris, puis appuyer sur P : la décision s’applique (la grille a gardé le clavier).

### Clavier
18. Tab parcourt : menu d’en-tête, « 2 fichiers », JPEG | DNG, agrandissement, gomme, Conserver, À revoir, Rejeter, étoiles, menu de la note (s'il existe), ⓘ, en-têtes de section, « + », « +N », Réglages, interrupteur. Le focus cuivre est visible. Échap ferme le menu ou la feuille ouverts et rend le focus à son déclencheur.

## Non vérifié par cet essai

- VoiceOver et Voice Control au-delà des libellés prévus.
- Vrais DNG d’appareil (copies désignées par la personne).
- Vraie photothèque personnelle.
- Thèmes clair et sombre du système, contraste renforcé, texte très agrandi réels (les captures hors écran n’en sont pas la preuve).
- Les captures hors écran ne prouvent ni le rendu réel d’une fenêtre ni l’accessibilité.

Le résultat de cet essai se consigne dans `verification.md` séparément des tests automatisés.
