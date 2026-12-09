# Contrat : interface de la recherche par contenu

Apparence : [Maquette/maquette2.png](../../../Maquette/maquette2.png) (sombre, cuivre et pêche), `Theme.swift`. Aucune couleur nouvelle. Aucune maquette dédiée n’existe : l’essai manuel dit ce qui n’a pas été regardé.

## 1. Champ de recherche

| Élément | Règle |
|---|---|
| Emplacement | Le champ de l’en-tête (`FilterSearchField`). Pas de second champ. |
| Sélecteur de mode | Deux segments dans le champ, « Nom » et « Contenu ». Le segment actif est lisible par le **texte** (gras) et le trait, pas par la couleur seule. Libellés d’accessibilité : « Mode de recherche : Nom », « … : Contenu ». |
| Défaut | « Nom » à chaque lancement et à chaque changement de bibliothèque. Le mode n’est pas persisté. |
| Invite | Nom : « Rechercher un fichier… ». Contenu : « Décrire ce que montre la photo… ». |
| Nom | Inchangé (filtre à chaque frappe, pastille, Entrée/Échap rendent le clavier). |
| Contenu | Aucune requête à la frappe. Entrée valide. Échap rend le clavier à la grille et **conserve** la recherche active. Entrée sur une description vide ou d’espaces : sans effet. |
| Effacement | La croix du champ efface le **brouillon** de ce mode ; elle ne retire pas la pastille déjà validée. |
| Focus | Pendant la frappe en mode Contenu, les lettres sont du texte (jamais un raccourci `P R X U`) : même garde que le champ de nom. |
| Passage de mode | Changer de mode ne retire aucune pastille ; chaque mode garde son propre brouillon dans la session. |

## 2. Pastille

- Texte : « Contenu : {description} » (description coupée à 40 caractères avec « … » dans la pastille, entière dans l’infobulle et le libellé d’accessibilité).
- Retrait par la croix ou « Tout effacer » (la vue reste). Retirer la pastille rend l’ordre d’avant ; la sélection est conservée si la photo est encore affichée.
- Elle compte dans le badge numérique de « Filtres » (même règle que les autres pastilles, 026).
- Elle **n’entre pas** dans `FilterCriteria`.

## 3. En-tête du résultat (sous les pastilles)

Une ligne, visible seulement quand une recherche par contenu est active :

| Situation | Texte |
|---|---|
| E > 200 | « 200 plus proches · {E} {unité} analysées sur {T} dans cette vue » |
| 0 < E ≤ 200 | « {E} classées par proximité · {E} analysées sur {T} dans cette vue » ; si E = T : « Toutes les {T} {unité} de cette vue sont classées par proximité » |
| T − E > 0 | ajoute « · {T − E} non analysées » avec un bouton « Détails » qui ouvre un panneau (raisons comptées : « en attente d’analyse », « à réanalyser (fichier modifié) », « non pris en charge », « échec d’analyse », « pas de vecteur propre (DNG d’un couple) ») |
| Analyse en cours | « · analyse en cours : {a} sur {b} » |
| Nouvelles analyses depuis la requête | « {n} photos analysées depuis · Actualiser » (bouton) |
| Description tronquée | « Description raccourcie à la longueur que le modèle accepte. » |
| Calcul | « Préparation du modèle… » puis « Recherche… » ; le résultat précédent reste affiché et atténué |

`{unité}` = « photos » si aucune entrée de la vue n’est un couple, « prises de vue » sinon (convention de la 039). Les nombres sont formatés à la locale de l’utilisateur.

Un bouton « Limites » ouvre une note repliable : *Les relations sont approximatives* (une personne près d’un canoë rouge) ; *les nombres ne sont pas comptés* ; *la négation est ignorée* ; *les noms propres de personnes sont inconnus* ; *le texte présent dans l’image n’est pas lu de façon fiable* ; *les dates, lieux et réglages ne sont pas pris en compte*. Titre : « Ce que la recherche par contenu ne fait pas ». Cette note est aussi la seule explication qu’une proximité n’est ni une probabilité ni une certitude.

## 4. Tri

« Trier » (034) reçoit une première entrée « Proximité », **cochée** quand une recherche par contenu est active et que le rangement est la proximité. Elle n’existe pas sans recherche active. « Croissant » et « Décroissant » restent disponibles et rangent par chemin les mêmes entrées. Aucune écriture dans `UserDefaults` par « Proximité ».

## 5. Panneau d’état du mode « Contenu »

S’ouvre sous le champ quand le mode Contenu est choisi **et** qu’aucune recherche ne peut partir. Un seul état à la fois ; chaque état a un titre, une phrase, au plus deux boutons.

| État | Titre | Texte | Boutons |
|---|---|---|---|
| Aucun modèle | « Chercher par ce que montre la photo » | « Décrivez une photo avec des mots, en français ou en anglais. La recherche se fait entièrement sur cet ordinateur : rien n’est envoyé. Il faut d’abord importer un modèle (environ 750 Mo). » | « Importer un modèle… » |
| Import en cours | « Import du modèle » | étape courante + barre de progression | « Annuler » |
| Import refusé | « Le modèle n’a pas été importé » | raison en mots simples ([modele-texte.md](modele-texte.md)) | « Réessayer », « Fermer » |
| Modèle endommagé | « Le modèle importé est endommagé » | « Importez-le de nouveau. Vos photos analysées sont conservées. » | « Importer un modèle… » |
| Modèle prêt, rien d’analysé dans la bibliothèque | « Analyser vos photos » | « Pour chercher, l’application doit d’abord regarder vos photos. Cela peut durer longtemps sur une grande bibliothèque et se fait sur cet ordinateur. Vous pouvez chercher dès les premières photos analysées. » | « Analyser le contenu des photos de cette bibliothèque » |
| Analyse en cours, rien de prêt | « Analyse en cours : {a} sur {b} » | « Les premiers résultats seront disponibles dans un instant. » | « Annuler l’analyse » |
| Rien d’analysé dans la **vue** | « Aucune photo analysée dans cette vue » | « Les photos de cette vue n’ont pas encore de vecteur. La grille précédente reste affichée. » | « Analyser… » si pas en cours |
| Bibliothèque trop grande | « Bibliothèque trop grande pour cette version » | « La recherche par contenu est limitée à 130 000 photos analysées. » | « Fermer » |
| Bibliothèque hors ligne et rien d’analysé | « Dossier indisponible » | « Reconnectez le dossier pour lancer l’analyse. » | « Fermer » |

Le panneau d’import est aussi accessible depuis « Réglages » (ligne « Recherche par contenu : modèle importé / retirer »), pour retirer le modèle ou le remplacer. Le retrait demande une confirmation qui dit : « Les photos analysées sont conservées. La recherche cessera de fonctionner jusqu’à un nouvel import. »

## 6. Analyse depuis l’interface

- Le bouton « Analyser le contenu des photos de cette bibliothèque » appelle `startSemanticIndexing()` pour la bibliothèque affichée, après vérification que le modèle est `ready`.
- Pendant l’analyse : texte « {a} sur {b} » dans le panneau et dans l’en-tête du résultat ; « Annuler l’analyse » appelle `cancelSemanticIndexing()`.
- Changer de bibliothèque affichée annule l’analyse (comportement 041) et arrête la recherche par contenu.
- Aucun démarrage automatique, au lancement, à l’import ou à la validation d’une description.

## 7. Actions et clavier

| Action | Règle |
|---|---|
| Sélection, flèches | Bornées au résultat classé. |
| `P R X U`, étoiles | Sur la bonne photo ; l’avance automatique suit le classement et s’arrête à la dernière entrée. |
| ⌘A | Entrées du résultat classé, cible = union des fichiers. |
| Glisser | Entrée(s) vers une collection manuelle comme aujourd’hui. |
| Aperçu, vue agrandie, comparaison | Inchangés. Navigation dans le résultat classé. |
| « Collection intelligente… » | Indisponible avec : « La recherche par contenu ne s’enregistre pas comme collection intelligente. » |
| Inspecteur, photo issue d’un couple | Une ligne « Proximité calculée sur le JPEG » (sans nombre) pour une entrée de couple regroupé. |

## 8. Textes : mots permis et interdits

- Permis : proche, proximité, « classées par proximité avec la description », analysées, analyse.
- Interdits (contrôle automatique sur **tous** les textes du fichier `ContentSearchText.swift`, y compris libellés d’accessibilité) : probabilité, confiance, certitude, reconnu, identifié, « correspond », pourcentage, `%`, score. Aucun nombre à virgule affiché pour une proximité.
- Messages en français ; aucune trace d’erreur brute.

## 9. Accessibilité

| Élément | Règle |
|---|---|
| Sélecteur de mode | `accessibilityLabel` et valeur ; actif annoncé « sélectionné ». |
| Pastille | Libellé « Contenu : {description entière}. Retirer. » |
| En-tête du résultat | Un seul élément lu en entier, dans l’ordre du tableau § 3. |
| Panneau d’état | Titre en en-tête, boutons étiquetés, focus initial sur le premier bouton. |
| Calcul | « Recherche en cours » annoncé ; fin annoncée par le changement du texte d’en-tête. |
| Couleur | Aucun état n’est porté par la seule couleur. |
| Cibles | ≥ 28 pt ; mode et boutons au clavier (Tab), Entrée active. |

VoiceOver n’est pas vérifié par les tests (limite déclarée).

## 10. Ce que la recherche ne change pas

Le mode « Nom », les filtres, `FilterCriteria`, les collections, `cull_*`, `src_*`, le catalogue, les photos. Le seul état persistant ajouté est le paquet de modèle importé.
