# Essai — Mots-clés depuis l’inspecteur

Les tests automatisés et le parcours dans la fenêtre sont deux choses. Ne pas modifier `Scripts/run-app.sh` ni `Scripts/install-app.sh`. Ne pas committer. Ne pas installer dans `/Applications`. Ne pas ouvrir une bibliothèque personnelle : les tests créent un dossier et un catalogue temporaires.

Les champs cités sont ceux de [data-model.md](data-model.md).

## Automatique

Pendant le travail, les tests de cette slice. À la fin, une compilation et une passe complète.

```bash
swift test --filter KeywordAssociationRulesTests
swift test --filter KeywordAssociationCatalogTests
swift test --filter KeywordAssociationModelTests
swift test --filter KeywordAssociationLayoutTests
swift build
swift test
```

Attendu des règles, sans fichier : `NomSaisi.cleaned` vide pour une saisie vide ou invisible ; `NomSaisi.comparisonKey` identique pour « Architecture », « architecture » et «  Architecture  » ; « Architecture » et « Architécture » diffèrent ; « Lieux/Architecture » reste un seul composant ; « Lieux › Architecture » déjà connu n’est pas recalculé depuis une saisie.

Attendu du catalogue temporaire : une association survit à une réouverture ; une relecture qui ne contient pas le mot-clé ajouté laisse `AssociationCulling` ; une relecture retire un mot-clé qui n’était que dans `src_tag` ; `clearKeywordIndex` laisse les associations ; deux ajouts du même couple ne font qu’une ligne ; une transaction en échec n’en laisse aucune ; le dossier de photos garde la même empreinte et aucun sidecar n’apparaît ; les choix d’écriture des notes et des décisions sont inchangés ; le filtre et une collection intelligente retrouvent les photos associées, parent compris pour un chemin hiérarchique.

Attendu du modèle : la cible copiée à l’ouverture ne suit pas un changement de sélection ; sans sélection, l’ajout est indisponible ; un échec affiche une erreur et pas un succès ; une bibliothèque ne propose pas les mots-clés d’une autre.

Attendu de la disposition, fenêtre hors écran 1 020 × 640 : « +N » ouvre sans filtrer ; une pastille filtre sans déplier ; « + » ouvre le sélecteur sans changer le dépliage ; le libellé accessible du « + » est « Ajouter un mot-clé » ; « + » et « +N » font au moins 28 × 28 pt et un clic n’en déclenche qu’un ; un nom long ne pousse pas « + » hors de la colonne ; Échap ferme le sélecteur. Les assertions de la slice 035 qui interdisaient ce libellé sont mises à jour parce que la règle change. Celles des collections, des personnes et des détails techniques restent.

Ces commandes, tant que l’écriture des mots-clés n’est pas activée, ne modifient pas un dossier de photos.

## Écriture — non exécutée

Autorisée par l’exception 2.10.0. Copies et catalogue temporaires seulement :

- ajout sur un fichier sans mot-clé et sur un fichier déjà renseigné ;
- accents, Unicode, doublon de comparaison, hiérarchie déjà présente, nom saisi avec `/` ;
- sélection mixte de formats et d’autorisations, bilan de réussites, d’attentes et d’échecs ;
- refus, « Pas maintenant », activation, désactivation, reprise après redémarrage ;
- mot-clé apparu ailleurs conservé, mot-clé vérifié puis retiré non réintroduit, note ou décision écrite en même temps sans s’effacer ;
- relecture ExifTool seulement s’il est sur le chemin, sinon le dire et ne pas prétendre qu’elle a eu lieu ;
- métadonnées auxiliaires HEIC intactes, aucun sidecar, pixels et champs non concernés inchangés ;
- filtres et collections intelligentes à jour même si le fichier a été refusé.

Ce paragraphe n’est pas un essai fait.

## Parcours dans la fenêtre

À faire à la main, après `./Scripts/run-app.sh`, sur un dossier de démonstration ou un dossier temporaire, pas sur une photothèque personnelle. Ce parcours ne remplace pas les tests.

1. Une photo sans mot-clé, lecture terminée : ligne fermée sans phrase, section ouverte « Aucun mot-clé », « + » présent.
2. Une photo pas encore lue : phrase d’attente, pas « Aucun mot-clé ».
3. Plusieurs mots-clés : pastilles et « +N » selon la largeur. « +N » déplie. Une pastille filtre. « + » ne déplie pas.
4. Ajouter deux mots-clés déjà connus sans refermer le sélecteur. Pas de doublon. Fermer, rouvrir : ils sont là. Filtrer : les photos reviennent.
5. Recherche sans résultat : « Créer “…” ». Espaces seuls : pas de création. Le même nom en une autre casse n’en crée pas un second. Un nom avec « / » reste un seul mot-clé.
6. Deux photos : un mot-clé commun et un mot-clé partiel se distinguent sans la seule couleur. Changer la sélection pendant que le sélecteur est ouvert n’ajoute pas à la nouvelle sélection.
7. Couper l’enregistrement (le test automatisé le fait par un déclencheur) : message d’erreur, pas de succès, mots-clés inchangés.
8. Actualiser après un changement de fichier qui retire un mot-clé seulement lu : il disparaît. Un mot-clé ajouté dans l’application reste. Le dossier n’a pas de sidecar nouveau.

VoiceOver, le focus physique et le rendu réel de la pastille partielle ne sont pas couverts par la fenêtre hors écran. Les dire à part s’ils ne sont pas faits.
