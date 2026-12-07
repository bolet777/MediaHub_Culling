# Quickstart : Couples DNG+JPEG

Essai manuel, distinct des tests automatisés. Dossier et catalogue temporaires seulement. Pas de photothèque personnelle, pas d’installation dans `/Applications`, scripts inchangés.

Les fichiers fabriqués ne prouvent pas qu’un DNG d’appareil se décode. La section « Vrais DNG » reste à part et n’est pas déclarée faite par le reste.

## Préparer

1. Créer un dossier vide hors des photos personnelles, par exemple sous le répertoire temporaire du système.
2. Y placer, en copies :
   - `prise/IMG_1001.DNG` et `prise/IMG_1001.JPG` (couple) ;
   - `prise/IMG_1002.DNG` (seul) ;
   - `autre/IMG_1001.JPEG` (même nom, autre dossier) ;
   - `prise/IMG_1003.DNG`, `prise/IMG_1003.JPG` et `prise/IMG_1003.JPEG` (ambigu) ;
   - un `.dng` de quelques octets, nommé `prise/illisible.dng` ;
   - un `.cr2` de quelques octets, qui doit rester ignoré.
3. Lancer `./Scripts/run-app.sh` et ajouter ce dossier.

## Parcours

1. La grille montre le couple en une entrée « DNG + JPG », le DNG seul, le JPEG de l’autre dossier, l’ambiguïté en fichiers séparés, et `illisible.dng`. Le `.cr2` est absent. Le compteur dit les prises de vue et les fichiers.
2. L’image du couple est le JPEG, et le libellé dit JPEG. « Voir le DNG » sur `illisible.dng` groupé avec rien, ou sur un couple dont le DNG ne se décode pas, montre l’échec, pas le JPEG. La sélection ne change pas de prise.
3. « Afficher séparément », puis « Revenir au regroupement ». Quitter l’application et rouvrir le même catalogue : la séparation choisie est encore là ; un couple non séparé repart du JPEG.
4. Poser des notes différentes sur les deux fichiers séparés, regrouper : la différence reste. Poser ensuite une note sur l’entrée groupée : les deux enregistrements locaux prennent la nouvelle note.
5. Filtrer le format JPEG : le couple n’est plus groupé, le DNG n’est pas dans le résultat. Changer la décision ne change pas le DNG. Retirer le filtre : l’entrée groupée revient, les deux décisions sont visibles si elles diffèrent.
6. ⌘A dans un résultat qui mélange un couple et des fichiers seuls, puis une décision groupée : chaque fichier une fois. Glisser le couple vers une collection manuelle : les deux fichiers, sans doublon.
7. Avec l’écriture des notes déjà autorisée sur ce dossier temporaire, enregistrer une note du couple. Le bilan dit « JPEG écrit · DNG : dans Culling uniquement » si seul le JPEG a été écrit. Vérifier qu’aucun `.xmp` nouveau n’existe et que le DNG a la même taille qu’avant.
8. Retirer `IMG_1001.DNG` du dossier temporaire et actualiser. Le JPEG, sa note et la collection restent.

## Vrais DNG

Sur des copies temporaires désignées par la personne, pas sur les originaux :

- un couple réel DNG+JPEG de même nom ;
- un DNG seul ;
- si possible, un DNG que le système n’affiche pas.

Noter si l’image obtenue par « Voir le DNG » est un aperçu embarqué ou une image exploitable, et si la couleur et l’orientation sont acceptables. Cet essai ne remplace pas les tests automatisés, et les tests automatisés ne le remplacent pas.

## Hors de cet essai

VoiceOver au-delà des libellés accessibles prévus, RAW propriétaires, écriture dans le DNG, navigation par date de prise de vue, photothèque personnelle.
