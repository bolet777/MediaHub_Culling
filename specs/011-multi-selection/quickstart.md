# Quickstart : Sélection multiple et actions groupées

**Date** : 2026-12-02. **Statut** : slice close. La démonstration existe. **L'utilisateur a réalisé les cinq contrôles ci-dessous le 2026-12-02 et les a rapportés comme réussis**, sans détail (voir `verification.md`, « Validation manuelle de l'utilisateur »). Ils sont distincts des tests automatisés. Les compteurs de ce document sont les **attentes de la procédure** ; l'utilisateur n'a rapporté aucun compteur.

## 1. Générer la démonstration

```bash
Scripts/demo-library.sh --selection            # crée /tmp/culling-demo-selection
Scripts/demo-library.sh --selection-move /tmp/culling-demo-selection disparition   # étape du contrôle 5, UNE fois
```

Contenu : **36 photos synthétiques** `vue-01.jpg` à `vue-36.jpg` (le **numéro** et une **couleur** sont dessinés dans l'image, lisibles dans la vignette), **plus** `vue-37-a-supprimer.jpg`, soit **37 photos** à l'ouverture. Aucune vraie photo.

**Décompte à retenir** : la grille affiche **37 photos** tant que l'étape `disparition` n'a pas été appliquée et la bibliothèque actualisée, puis **36**. Dans les contrôles 1 à 4, le compteur attendu est donc « n photos sélectionnées sur **37** affichées ». Après la disparition et l'actualisation (contrôle 5), le total affiché est **36**. Un filtre ou une collection ouverte change aussi ce total : le compteur se lit alors sur le nombre de photos de la vue.

Mêmes garde-fous que les démonstrations précédentes : refus d'un dossier non vide, sans marqueur, lien symbolique ou hors du dossier temporaire ; **aucun `rm -rf`**.

Ouvrir l'application **isolée** (`.build/app-test/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling.test`), **jamais** une copie installée, avec **ce dossier seulement**. Les décisions et la collection se créent **dans l'application** : c'est ce que l'on essaie.

## 2. Les cinq contrôles manuels (au plus)

Chaque contrôle dit **ce que l'on fait** et **ce que l'on doit voir**. Ils ne répètent pas les tests ; ils portent sur ce que les tests **ne vérifient pas** (rendu, focus réel, ⌘A du menu).

**1. Sélectionner, compter, revenir** (US1)
Cliquer `vue-05`. ⌘-cliquer `vue-08` et `vue-12`. ⇧-cliquer `vue-20` : la **plage** de `vue-12`… à `vue-20` remplace la sélection (9 photos attendues : `vue-12` à `vue-20`). ⌘A : tout est sélectionné, **l'aperçu ne change pas**. Observer le compteur : « n photos sélectionnées sur **37** affichées » (37 photos tant que l'étape de disparition n'est pas appliquée). Après ⌘A : « **37** photos sélectionnées sur **37** affichées ». Échap : on revient à **une** photo. Une flèche sur une sélection multiple : **une seule** photo reste.
*Voir* : cadre épais sur la photo principale, **pastille cochée** sur les autres (pas seulement une couleur) ; aucune photo ne change d'état ; le titre « Photo principale : … » au-dessus des mots-clés.

**2. Décider sur un lot aux états variés** (US2)
Mettre `vue-01` et `vue-02` en **Conserver** (`P`), `vue-03` en **À revoir** (`R`). Sélectionner `vue-01` à `vue-06` (⇧-clic). Lire l'état : **« Décisions variées : conservées 2 · à revoir 1 · sans décision 3 »**, **aucun bouton actif**. Appuyer sur `X`. Lire le message « 6 photos rejetées. ». Vérifier `vue-07` (voisine, non sélectionnée) : **sans décision**. Avec l'option d'avance **active** : la sélection **n'avance pas**. Cliquer « Annuler » (ou ⌘Z) : les états d'avant reviennent. Refaire `X`, puis appuyer sur `P` sur **une seule** photo : « Annuler » disparaît.
*Voir* : état mixte lisible à la **largeur minimale** de la fenêtre ; le clavier reste à la grille.

**3. Ajouter à une collection sans doublon** (US3)
Créer une collection manuelle « Essai » avec `vue-10` et `vue-11`. Sélectionner `vue-10` à `vue-15`, menu **« Ajouter la sélection à une collection… »** → « Essai ». Lire « 4 photos ajoutées à « Essai ». 2 y étaient déjà. ». Ouvrir « Essai » : **6 photos**, aucun doublon. Avec plusieurs photos sélectionnées, **aucune croix « Retirer »** n'est proposée.
*Voir* : aucune décision n'a changé ; la vue ne change pas.

**4. Vue agrandie, comparaison et changement de vue** (US4)
Sélectionner 5 photos. Espace : la vue agrandie s'ouvre sur la **principale**, la sélection devient **cette** photo. Retour (Échap). Resélectionner 5 photos : `C` **ne fait rien**. Cliquer une seule photo, `C` : la marque de la 010 se pose comme avant. Filtrer sur la période ou la collection « Essai » avec 5 photos sélectionnées : seule **la principale** (si elle est visible) reste sélectionnée.
*Voir* : **aucune** photo masquée ne reste sélectionnée.

**5. Photo qui disparaît pendant l'action** (US2, US4)
Sélectionner `vue-35`, `vue-36` et `vue-37-a-supprimer` (3 photos, sur 37 affichées). Lancer l'étape `--selection-move … disparition` dans un terminal, puis **actualiser** la bibliothèque : 36 photos affichées. Observer la sélection (la photo disparue **en sort**, pas les autres : 2 photos restent sélectionnées). Appuyer sur `R` : « 2 photos à revoir. ». Variante : si l'actualisation n'a pas eu lieu avant `R`, le message dit « 1 photo n'existe plus : ignorée. ».
*Voir* : aucun succès partiel **silencieux** ; les deux photos restantes sont bien « À revoir ».

## 3. Ce que cette démonstration **ne vérifie pas**

VoiceOver ; sélections de 20 000 photos ou plus (mesure à part, `T004`) ; écrans à échelle non entière ; vraies photos ; ⌘Z quand le focus est dans un autre contrôle (le **bouton** « Annuler » du message suffit alors) ; fenêtre inactive (couverte par test seulement).

## 4. Nettoyage

`rm` du seul dossier `/tmp/culling-demo-selection` **par la personne** ; l'application isolée utilise son propre catalogue (identifiant `…test`), jamais celui de l'application installée.
