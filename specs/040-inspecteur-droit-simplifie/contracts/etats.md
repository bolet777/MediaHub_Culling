# Contrat : états et périmètre des actions

Chaque ligne a un rendu hors écran (capture) et une assertion. « Cible » = `actionTargetPhotoIDs()` (inchangé, slices 011 et 039). Le fichier consulté ne change jamais la cible.

## États de sélection

| ID | État | En-tête | Aperçu et sélecteur | Décision | Note | Sections | Pied |
|---|---|---|---|---|---|---|---|
| E01 | Aucune sélection | **colonne entière absente**, aucun espace réservé | — | — | — | — | — |
| E02 | Photo seule JPEG (ou HEIC, PNG, TIFF) | nom ; pas de ligne 2 ; menu « … » absent | image, pas de sélecteur, agrandissement | décision de la photo | statut de la photo | 4, 1 à 3 par photo | oui |
| E03 | Photo seule RAW sans JPEG (ex. DNG isolé) | nom ; idem | image, pas de sélecteur ; ligne compacte « DNG · … » | idem | « Dans Culling uniquement » (format non écrivable) | idem | oui |
| E04 | Couple groupé, valeurs concordantes | nom commun, badge, « 2 fichiers » replié, menu « … » | image du consulté, sélecteur JPEG \| DNG | un bouton actif ; cible = 2 fichiers | notes identiques, statut de groupe, bilan par fichier si écrit | 4 | oui |
| E05 | Couple groupé, valeurs différentes | idem | idem | aucun bouton actif + « Décisions variées » | « Notes variées » | 4 | oui |
| E06 | Couple, DNG consulté | idem ; sélecteur sur DNG ; ligne compacte « DNG · … » | image du DNG ou son échec | cible inchangée | inchangée | inchangés | oui |
| E07 | Couple, un membre manquant | idem + message « DNG manquant » ou « JPEG manquant » visible replié | segment du membre manquant désactivé | cible = membre présent ; rien n’est transféré | statut de groupe | 4 | oui |
| E08 | Couple affiché séparément (2 entrées) | l’entrée sélectionnée : nom, « 2 fichiers · séparés », menu « … » avec « Revenir au regroupement » | photo seule, pas de sélecteur | photo seule | photo seule | 4 | oui |
| E09 | Sélection multiple, valeurs uniformes | nom de la photo principale ; sous-ligne « Photo principale · N photos sélectionnées » | image de la principale, agrandissement (réduit à la principale) | bouton actif | statut de groupe, menu « Sans note » / « Reprendre » | Collections avec « + » sans compteur | oui, interrupteur inactif |
| E10 | Sélection multiple, valeurs différentes | idem | idem | aucun actif + « Décisions variées » | « Notes variées » | idem | idem |
| E11 | Sélection multiple contenant des couples | idem ; la principale peut être un couple, le sélecteur n’agit que sur elle | idem | cible = tous les fichiers des entrées | statut de groupe | idem | idem |
| E12 | Photo indisponible | nom ; message « Photo indisponible » | placeholder, image atténuée | décision possible | statut ; écriture impossible dite | sections selon lecture | oui |
| E13 | Photo illisible | nom ; message « Image illisible » ou décodage échoué | placeholder | idem | idem | idem | oui |

## États de lecture et d’écriture

| ID | État | Présentation |
|---|---|---|
| E20 | Aperçu en chargement | `ProgressView` dans la boîte ; boîte de même taille ; image précédente jamais montrée |
| E21 | Mots-clés en lecture, à venir, non lus, incomplets | phrases de 036 ; aucun 0 affiché quand la lecture n’est pas faite |
| E22 | Personnes en lecture, à venir, non lues | phrases de 035 ; aucun 0 faux |
| E23 | Indicateurs en lecture | « Lecture en cours… », « Annuler la lecture », progression, dans Détails techniques ; résumé fermé qui le dit |
| E24 | Indicateurs : erreur ou refus | phrases de 015 dans Détails techniques ; résumé fermé qui le dit |
| E25 | Note : écriture en attente (`pendingWrite`) | statut calme avec icône horloge ; menu « Écrire » |
| E26 | Note : écriture en cours (`writingNow`) | statut calme avec icône ; menu « Annuler l’écriture » si offert |
| E27 | Note : échec (`writeFailed`) | statut d’attention ; menu « Réessayer » si l’échec est répétable |
| E28 | Note : conflit ou différence | statut d’attention ; menu « Écrire la note de Culling » et « Reprendre … » |
| E29 | Note : écriture vérifiée mais fichier modifié depuis | **S7a** « Fichier modifié depuis l’écriture », attention |
| E30 | Note : écriture vérifiée, état non confirmé | **S7b** « État du fichier non confirmé », attention |
| E31 | Note : relecture différente, sidecar inchangé | statuts d’attention de 037 |
| E32 | Décision : avertissement `PickNotice` | sous les boutons, avec actions ; note et décision peuvent avoir chacune un avertissement |
| E33 | Couple : un membre écrit | bilan par fichier sous la note : « JPEG écrit · DNG : dans Culling uniquement » ; jamais de succès global |

## Contextes de la fenêtre

| ID | État | Présentation |
|---|---|---|
| E40 | Comparaison ouverte | inspecteur présent ; interrupteur inactif, phrase `CompareText.advanceDisabled` ; le bandeau technique de la comparaison est inchangé |
| E41 | Vue agrandie ouverte | inspecteur sans changement ; suit le fichier consulté |
| E42 | Fenêtre minimale 1 020 × 640 | contenu défilant ; pied fixe si ≥ 120 pt de contenu visible, sinon défilant |
| E43 | Texte agrandi ou gras | boutons de décision en symbole sur libellé ; hauteur augmentée ; rien de tronqué |
| E44 | Nom de fichier de 120 caractères ou mot-clé très long | largeur de colonne inchangée ; titre 2 lignes, troncature au milieu ; pastille tronquée avec aide |

## Règles transverses

- **Cible** : toute action de décision, de note, de mot-clé, de collection, d’écriture et de lecture s’applique à la cible, jamais au format consulté (FR-026).
- **Bilans** : l’écriture d’un membre est dite pour ce membre ; le DNG n’est jamais annoncé écrit (FR-027).
- **Aucune écriture** par consultation, changement de segment, dépliage, ouverture de menu, de popover ou de feuille (FR-030).
- **Changement de sélection avec feuille ouverte** (ⓘ, Réglages, sélecteur de mots-clés) : règle déjà livrée pour chacun ; aucun ne choisit une autre photo.
