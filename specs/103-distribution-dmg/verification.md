# Vérification slice 103 — distribution DMG

**Statut** : outillage vérifié le 2026-12-21 par la passe complète et `./publish.sh --dry-run`. Profil notarytool `mediahub-notary` créé et validé par l'auteur. La première publication réelle (`0.1.0`, build `1`) est à lancer par l'auteur.

## Décisions de l'auteur (2026-12-21)

- Modèle embarqué ; BLOQUANT-L1 et BLOQUANT-L2 (045) levés ; licences dans le bundle (D1).
- Identifiant `com.mediahub.MediaHubCulling` conservé (D2).
- Version `0.1.0`, build `1` (D3).
- `--skip-tests` accepté seulement avec `--dry-run` ; la publication lance toujours `./Scripts/test.sh full` (D9).

## Tests

`./Scripts/test.sh full` : `PROFILE full: OK`, 2 885 cas réussis, 91 sautés, 0 échec.

Ciblés : `PublishScriptTests` (6), `InstallAppScriptTests`, `EmbedSemanticModelScriptTests`, `AppLanguageInfrastructureTests`, `LocalizationLiteralCeilingTests` : tous passés. Le cliquet de localisation passe grâce au commit séparé `ccdb931` (102).

## Essai à blanc

`./publish.sh --dry-run` (tests compris), dossier non commité :

| Étape | Résultat |
|---|---|
| Gardes | Passées. Un avertissement, refusé hors `--dry-run` : dossier non propre (slice non commitée). Profil notarytool présent. Première release : aucun tag `v*`. |
| Tests | `./Scripts/test.sh full` : OK (2 885 réussis, 91 sautés, 0 échec) |
| Assemblage | Release, `0.1.0 (1)`, modèle embarqué (empreinte vérifiée), licences copiées |
| Signature de l'app | Developer ID ; `codesign --verify --deep --strict` OK ; runtime renforcé ; horodatage présent ; entitlements sandbox, signets, lecture-écriture choisie par l'utilisateur ; un seul Mach-O, arm64 |
| DMG | `dist/MediaHubCulling-0.1.0-macos-arm64.dmg`, **703 Mo** (703 289 163 octets) ; app de 755 Mo ; volume « MediaHub Culling », HFS+ ; contient l'app et un lien vers `/Applications` ; app copiée vérifiée |
| Signature du DMG | Developer ID ; `codesign --verify --strict` OK ; horodatage présent |
| Gatekeeper | `rejected — Unnotarized Developer ID` : attendu sans notarisation |
| Notarisation, push, release | Non faits (`--dry-run`) |

Aucun identifiant affiché : ni Apple ID, ni équipe, ni empreinte.

## Reste à faire par l'auteur

1. Sur `main` propre : `./publish.sh`. Confirmer « oui » avant `git push` puis avant `gh release create`.
2. Vérifier le lien stable du README et l'ouverture du DMG téléchargé sur un autre compte ou un autre Mac.

## Limites

- Notarisation Apple jamais exercée : le premier refus éventuel apparaîtra pendant la vraie publication (journal dans `dist/`).
- Mac Intel non pris en charge (hors périmètre).
- Pas d'avis juridique extérieur sur la redistribution du modèle (décision de l'auteur).
