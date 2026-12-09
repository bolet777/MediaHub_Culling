# Contrat : Validation et preuves attendues

## Jeux de tests automatisés (catalogues temporaires)

| ID scénario | Couvre | Preuve |
|---|---|---|
| V-01 | Indexation initiale N photos JPEG synthétiques | N lignes `valid`, vecteur longueur 1536 |
| V-02 | Second passage sans changement | compteur encodages = 0 |
| V-03 | Modification taille/date fichier | ancien `stale`, nouveau `valid` après run |
| V-04 | Suppression photo catalogue | non servi ; état orphelin/stale |
| V-05 | Déplacement in-library (008 simulé) | id stable, vecteur reste valid si empreinte égale |
| V-06 | Interruption mid-batch | reprise sans doublon UNIQUE |
| V-07 | Corruption SQLite sémantique (troncature) | ouverture refuse de servir ; rebuild possible |
| V-08 | Manque d’espace (simulé injecté) | `failed`, fichier non corrompu |
| V-09 | Remplacement `catalog.sqlite` autre instance | serve = 0 vecteurs |
| V-10 | Restauration catalogue même instance + empreintes | vecteurs concordants servis |
| V-11 | Couple DNG+JPEG groupé | un vecteur, asset JPEG |
| V-12 | Format refusé | `unsupported` |
| V-13 | Octets source inchangés après run | hash dossier photo identique |
| V-14 | Aucun réseau pendant run | hook compteur ou entitlement |

## Fixtures synthétiques vs réels

| Type | Usage |
|---|---|
| Synthétique | Tous tests CI par défaut |
| Copie JPEG/HEIC/DNG réel | Checklist manuelle US6 uniquement ; chemins jamais dans le dépôt |

## Golden vector (optionnel)

- Une image synthétique fixe + mock encodeur déterministe pour stabilité blob.
- Avec modèle réel : test opt-in local, non requis en CI.

## Mesures performance (clôture slice)

- Documenter dans `verification.md` : 5k / 20k synthétique (référence 012), et mention explicite **100k non mesuré** si non fait.