# Quickstart: Coordination des écritures de note

Validation de la slice 062. Les détails d’intention, de résultat et de façade sont dans [contracts/](contracts/). Ce guide ne les répète pas.

## Prérequis

- dépôt compilable ;
- copies temporaires ou fichiers synthétiques seulement ;
- aucun dossier personnel, aucun original, aucun sidecar réel, aucun catalogue digiKam.

L’ouverture éventuelle de l’application reste `./Scripts/run-app.sh`, pointée vers un dossier de copies créé pour l’essai.

## Essais automatiques pendant la slice

Filtre ciblé, attentes bornées par les harnais existants :

```sh
swift test --filter 'FileWriteModelTests|NotesWriteActivationTests|FileWriteFreshnessTests|InspectorNoteGroupTests|GroupActionModelTests|FileWriteProtectionTests|HEICFileWriteProtectionTests|FileWriteIntegrationTests'
```

La caractérisation nouvelle fait partie de `FileWriteModelTests` : portée active, écriture retenue par la sonde existante, changement vers une seconde bibliothèque temporaire. Elle vérifie les fichiers de la seconde bibliothèque, ses notes affichées, et l’enregistrement sur la photo d’origine.

Les suites média de protection ne doivent pas changer : elles gardent le remplacement, la restauration et le changement externe.

## Clôture

Une fois les filtres verts et les trois contrôles manuels faits ou explicitement réservés :

```sh
swift build
./Scripts/test.sh full
```

Une seule passe complète et une seule compilation, répétées seulement après un échec ou une modification. Les compter à part des contrôles manuels.

## Contrôles manuels

Trois gestes, chacun sur une copie jetable. Noter le résultat dans la vérification de clôture, quand elle existera. Ne pas la rédiger tant que la slice n’est pas implémentée.

1. **Deux notes rapides.** Activer les notes sur le dossier de la copie. Noter 4, puis 2 avant la fin visible de la première écriture. La copie relue porte 2. La note locale est 2. L’interface a accepté la seconde note sans bloquer.
2. **Désactivation avant le second remplacement.** Noter, puis désactiver les notes pendant que le remplacement n’a pas eu lieu. Les octets de la copie sont ceux d’avant ce remplacement. La note locale est toujours là. Rien ne s’écrit tant que les notes restent désactivées.
3. **Refus.** Provoquer un refus déjà connu, par exemple un format non pris en charge ou un fichier modifié ailleurs pendant l’attente. La copie refusée est intacte. L’échec n’est pas affiché comme une note écrite dans le fichier.

## Hors de cette validation

- photothèque personnelle ;
- unification avec les décisions ou les mots-clés ;
- nouveau champ ou nouveau format ;
- campagne de mutations ;
- mesure de performance de la file.
