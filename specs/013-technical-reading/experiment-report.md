# Bilan : expérimentation isolée, sonde sandbox

**Date** : 2026-12-02. **Arrêt avant** la migration `v8-ai-technical` et avant l'interface. Aucune roue installée. Aucun calcul d'image. Les chiffres ne sont pas un feu vert : il n'y a pas de seuil convenu, et la sonde n'a pas atteint les calculs.

## Bilan

- **Application sandboxée** : la copie d'essai `com.mediahub.MediaHubCulling.technical-experiment` (`.build/app-test/MediaHubCulling.app`, droits inchangés) démarre la sonde et s'arrête avant d'ouvrir un catalogue. Elle n'a pas pu lancer un Python `>= 3.10`. Elle ne lit pas un fichier hors de son conteneur. Le conteneur habituel de Culling n'a pas changé.
- **Dépendances et taille** : non installées. Aucun `venv`. Taille non mesurée.
- **Temps pour douze images** : non mesuré.
- **Résultats** : aucune valeur de netteté ni d'exposition. Les limites prévues (grand côté 1 600, JPEG/PNG, fonctions Facet) n'ont pas été exercées.
- **Recommandation** : ne pas migrer et ne pas ouvrir l'interface. Poursuivre les calculs exige un changement de sandbox ou de distribution. Ce choix n'est pas fait ici.

## Ce qui a été lancé

Interpréteurs déjà présents, aucun téléchargement :

| Binaire | Version | Vu par la copie sandboxée |
|---|---|---|
| `/usr/bin/python3` | 3.9.6, relais `xcrun` vers Xcode | le relais démarre, puis `xcrun` refuse : « cannot be used within an App Sandbox ». Trop ancien pour Facet (`>= 3.10`). |
| `/Users/cyril/.pyenv/versions/3.11.8/bin/python3.11` | 3.11.8, binaire réel | « The file doesn’t exist. » Le conteneur ne voit pas `~/.pyenv`. |
| Python Homebrew 3.14.7, chemin réel dans le Cellar | 3.14.7 | même refus. Le conteneur ne voit pas `/opt/homebrew`. |

Aucun framework Python dans `/Library/Frameworks`, aucun Python dans `/usr/local/bin`.

La copie a écrit une fixture dans son Application Support d'essai et a refusé `/tmp/culling-013-outside.txt` (`app_outside = denied`). Le sous-processus n'a donc pas pu montrer une lecture de fixture : il n'a pas démarré. Les signets de dossier choisi par la personne ne rendent pas visibles ces interpréteurs. Cette partie n'a pas été simulée par un clic.

`otool -L` sur les deux Python compatibles, sans les copier :

- 3.11.8 charge `libpython3.11.dylib` par un chemin absolu sous `~/.pyenv`, et `libintl.8.dylib` sous `/opt/homebrew/opt/gettext`.
- 3.14.7 charge le framework `Python` par un chemin absolu dans le Cellar.

Copier le binaire dans le conteneur laisserait ces chemins absolus. Ce n'est pas une solution sans changement de sandbox ou de distribution. Rien n'a été copié.

## Dossiers sources

Empreintes de métadonnées identiques avant et après la sonde :

- dépôt Facet : `11ad7548784dc715a50f87d0b9bb064cbc16b4085f04858321a3f14c09b7064a`
- `/Applications/Facet.app` : `491ab4af050a97bc0a121990e96d4a8d6db46f850f9c95c8ea3869d0c68a9f4f`
- `~/Library/Application Support/Facet` : absent
- `.git/index`, `.git/HEAD`, `.git/config` : mêmes date et taille
- conteneur `com.mediahub.MediaHubCulling` : mêmes date et taille (`1796154995`, 128)

`HEAD` du dépôt Facet est toujours `2dadc489713887c56cd899c6db27dfa8c824013a`. Pas de `git archive`, pas d'écriture dans ce dépôt, pas d'installation dans `/Applications`.

## Options, sans suite engagée

La sandbox n'a pas été désactivée. `Config/MediaHubCulling.entitlements` n'a pas changé.

1. **Exception de lecture sur la copie d'essai seulement**, sans ôter `com.apple.security.app-sandbox`. Le droit `com.apple.security.temporary-exception.files.absolute-path.read-only` viserait le préfixe lu par `otool`. Le 3.14.7 n'annonce que son framework et `libSystem`. Le 3.11.8 annonce en plus gettext dans Homebrew. D'autres bibliothèques peuvent apparaître au premier import. Ce droit élargit la lecture au-delà des dossiers choisis. Il se déciderait sur un fichier d'essai, pas sur les droits de l'application habituelle, et l'App Store le refuse en général.
2. **Python relogeable dans le bundle**, signé avec la même identité, bibliothèques en `@rpath`. Les builds pyenv et Homebrew actuels ne le sont pas. Les roues iraient dans le conteneur ou le bundle. C'est un changement de distribution, avec la licence de CPython à conserver. OpenCV resterait une roue binaire volumineuse.
3. **Auxiliaire hors sandbox**. Autre modèle de permission et de distribution. Non nécessaire pour trancher l'essai.
4. **Réécriture Swift des deux fonctions**, plus tard, avec son propre `formula_id`. Ce serait une réimplémentation, pas un appel au commit Facet.

Tant qu'aucune de ces voies n'est choisie, T006 et la suite restent arrêtées.
