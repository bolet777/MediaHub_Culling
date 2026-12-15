# Contrat — stockage de l'index sémantique

## Façade

- `SemanticIndex` est la seule surface publique ; ses déclarations publiques ne changent pas.
- `SemanticIndexSchema`, `SemanticIndexStore`, `SemanticIndexLifecycle` sont internes au module.

## Transactions

- Chaque opération publique ouvre au plus une transaction (`pool.read` ou `pool.write`) ; l'unité de stockage n'en ouvre jamais.
- Le protocole de commit lit la ligne, compare séquence, époque et liaison, puis écrit l'issue dans la même transaction.

## Cycle de vie

- Ouverture : identité prouvée avant le handle ; refus classés comme aujourd'hui.
- Création initiale : un seul créateur par fichier dans le processus ; les autres ouvertures attendent la fin de ses migrations et de l'enregistrement de l'identité.
- Effacement et quarantaine : mutation exclusive, refus si sessions d'encodage actives, handles ouverts ou identité non prouvée.
- Fermeture : unique par handle ; un seul retrait du registre.

## Interdits

- Aucune migration nouvelle, aucun changement de colonne, d'index SQL ou de format de vecteur.
- Aucune écriture hors du fichier d'index du catalogue ; aucune photo lue ou écrite par l'index.
