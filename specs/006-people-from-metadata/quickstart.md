# Quickstart: Personnes issues des métadonnées

> **État au 2026-12-02 : clôturé.** Les cinq contrôles manuels ont été réalisés et réussis par l'utilisateur le 2026-12-02 (`verification.md`, section 3 bis) ; **l'actualisation (geste 8) n'a pas été essayée à la main**. Les nombres ci-dessous sont **mesurés** sur les 29 fixtures synthétiques (`research.md`, section 8). L'agent n'émet aucune touche ni clic système, ne lance pas l'application et n'installe rien. Les fixtures prouvent **uniquement les cas qu'elles contiennent** : ce que vous verrez ne dit rien des fichiers réels de digiKam.

Cet essai se fait sur la copie isolée, **jamais** sur une bibliothèque réelle ni sur les applications installées. Les photos et sidecars du dossier de démonstration sont **synthétiques** ; les noms sont inventés.

## Préparation (automatique)

1. Reconstruire la copie isolée (fait par l'agent à la clôture, sans installation ni lancement) : `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build`.
2. Préparer le dossier de démonstration, **une commande** :

   ```bash
   Scripts/demo-library.sh --people /tmp/culling-demo-people
   ```

   Elle crée ce dossier (refus s'il n'est pas vide, s'il est un lien symbolique, ou hors des répertoires temporaires), y écrit les 29 photos synthétiques (plus leurs sidecars) et un marqueur caché `.culling-demo-fixtures`, puis affiche son chemin. Sans argument : `/tmp/culling-demo-people`.
3. Lancer la copie isolée (`.build/app-test/MediaHubCulling.app`) et ajouter ce dossier avec ⌘O (`/tmp` est un lien vers `/private/tmp` : au besoin, ⇧⌘G pour saisir le chemin). Attendre la fin de la lecture (les nombres perdent leur « … »).

## Les gestes essentiels (8 gestes, dont un facultatif)

1. **La section** : regarder la barre latérale. *Attendu* : « PERSONNES » sous « COLLECTIONS INTELLIGENTES », **cinq** lignes : Thomas 8, Camille 7, Sophie 5, Éloïse 2, Camille Durand 1. **Aucune** ligne « Rex », aucune pour le mot-clé « Camille » seul. Sous la liste : « 3 photos : personnes non lues. » et « Lecture des noms de personnes potentiellement incomplète (4 photos). ».
2. **Retrouver** : cliquer « Camille ». *Attendu* : la grille montre **7** photos, la barre « Personne : Camille · 7 photos sur 29 » avec « Quitter la personne » ; les flèches et `P` agissent aussitôt.
3. **Quitter** : « Quitter la personne ». *Attendu* : les 29 photos, la sélection conservée.
4. **Un mot-clé n'est pas une personne** : sélectionner `mot-cle-prenom.jpg`. *Attendu* : bloc « Mots-clés » avec « Camille » ; bloc « Personnes » : « Aucune personne inscrite ».
5. **Lecture impossible ou limitée ≠ absence** : sélectionner `animation.gif` (*Attendu* : « Personnes non lues », raison : format non pris en charge, seul un sidecar l'est), puis `heic-mwg.heic` et `regions-non-interpretables.jpg` (*Attendu* : « Aucune personne lue » avec « Lecture des noms de personnes potentiellement incomplète » ; **jamais** « Aucune personne inscrite », **jamais** « visage sans nom »), puis `heic-mwg-et-microsoft.heic` (*Attendu* : « Thomas » **et** la même limitation).
6. **Provenance** : sélectionner `groupe-trois.jpg`. *Attendu* : trois noms (Camille, Sophie, Thomas), chacun avec « image · zone de visage ». Cliquer « Thomas ». *Attendu* : la vue de Thomas s'ouvre (8 photos).
7. **Relancer** : ⌘Q puis relancer la copie isolée. *Attendu* : la section est là aussitôt avec les mêmes nombres, aucune vue ouverte, pas de relecture visible.
8. (facultatif) **Actualiser** : ouvrir « Camille Durand » (1 photo), puis `Scripts/demo-library.sh --people-refresh /tmp/culling-demo-people` dans un terminal, puis ⌘R dans l'application. *Attendu* : Sophie passe à 6 ; « Camille Durand » reste affichée **à 0** avec « Aucune photo de la bibliothèque ne porte plus ce nom. » tant que sa vue est ouverte, puis disparaît de la liste quand on la quitte.

## Vérifications que les tests ne remplacent pas

- Le **rendu** de la section (avatar neutre, alignement, troncature des noms), de la barre et du bloc, à la taille minimale de la fenêtre.
- Que le texte d'aide ne **promet** rien de plus que « noms inscrits dans les fichiers » ; qu'il dit « GIF et WebP : seuls les sidecars sont lus » (relire l'infobulle de « PERSONNES »).
- Que « Aucune personne lue » avec sa limitation vous paraît **assez prudent** : ce libellé, choisi à la place de votre décision, est la seule mention d'« aucune personne » possible pour une lecture limitée.
- Que le **clavier** revient à la grille après un clic sur une ligne, sur un nom du bloc et sur « Quitter ».
- Que la **première ouverture** d'un catalogue de la slice précédente affiche la progression de lecture puis les personnes.

## Non essayé volontairement

- **De vraies photos** : les photos de l'utilisateur contiennent peut-être des noms et zones, ou aucun ; on ne les ouvre pas ici. Pour savoir ce qu'elles contiennent, l'étape suivante est une **vérification explicite** avec accord (`docs/03-plan.md`, section 5), pas cet essai.
- **Les outils réels** (digiKam, Lightroom, Apple Photos…) : leurs sérialisations sont inconnues (`research.md`, H3) ; **la compatibilité avec les fichiers réels de digiKam n'est pas acquise**.
- **Un vrai fichier HEIF** : seule une fixture adaptée (`heif-adapte.heif`, un HEIC dont la marque est `mif1`) existe ; HEIF n'est pas présenté comme vérifié.
- VoiceOver, performances, grandes bibliothèques, durée de la relecture unique.
