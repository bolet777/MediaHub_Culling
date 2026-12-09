# Étape 0 — outil jetable

Ce dossier n'est pas une cible du paquet. Il ne fait pas partie de l'application.

| Fichier | Rôle |
|---|---|
| `BalayageExact.swift` | Source. Swift et Accelerate seulement. |
| `resultats.json` | Sortie de l'exécution du 2026-12-08, échantillons compris. |
| `environnement.txt` | Machine, Swift, commande de cette exécution. |

Le compte rendu, les limites et la conclusion sont dans [../06-preuve-de-concept.md](../06-preuve-de-concept.md), section 11. `resultats.json` est la sortie de l'exécution dont le source maintient le tampon de copie le temps de la mesure.

Commande, depuis la racine du dépôt. Le binaire et les vecteurs sont détruits avec le dossier temporaire.

```bash
TMP=$(mktemp -d "${TMPDIR:-/tmp}/mh-balayage-etape0.XXXXXX")
swiftc -O -DACCELERATE_NEW_LAPACK \
  -o "$TMP/balayage-exact" \
  docs/05-recherche-semantique/etape-0/BalayageExact.swift
"$TMP/balayage-exact" --out docs/05-recherche-semantique/etape-0/resultats.json
rm -rf "$TMP"
```

Avec Swift 6.4.2, le `-D` ci-dessus n'active pas le nouvel en-tête Accelerate : le compilateur avertit encore que `cblas_sgemv` est l'interface classique. Les chiffres de la section 11 sont ceux de cette interface.
