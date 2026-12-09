# Contrat : découpage en jetons (mSigLIP)

Source de vérité de la chaîne : [chaine-tokenizer-msiglip.md](../../../docs/05-recherche-semantique/etape-3/chaine-tokenizer-msiglip.md), validée par le prototype ([resultats-controle-tokenizer.md](../../../docs/05-recherche-semantique/etape-3/resultats-controle-tokenizer.md)). Révision du modèle : `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6`.

## Sortie

`MSigLIPTokenizer.encode(_ text: String) -> TokenizedQuery` :

| Champ | Contrainte |
|---|---|
| `ids` | `[Int32]`, **exactement 64** éléments. |
| `truncated` | `true` si la séquence (jetons de contenu + `</s>`) dépassait 64 éléments avant la troncature. La séquence tronquée garde ses 64 premiers éléments, comme la référence. |
| `isEmpty` | `true` si aucun jeton de contenu n’est produit (ex. ponctuation seule) ; la requête est alors refusée (« Décrivez ce que montre la photo avec des mots. »). |

## Chaîne

1. **Aucune** mise en minuscules par l’appelant.
2. Normalisation : minuscules (en préservant les jetons spéciaux), retrait de la ponctuation ASCII de `string.punctuation`, **y compris `/`, `<`, `>`** (écart connu de `tokenizer.json`, comblé avant l’encodage), espaces multiples → un seul, retrait des espaces de bord, charmap `Precompiled`.
3. Pré-découpage Metaspace `▁`, `prepend_scheme = always`.
4. Unigram par Viterbi (scores log du vocabulaire), `add_dummy_prefix = false`, jeton inconnu `<unk>`.
5. Post-traitement : `</s>` (id 1) en fin de séquence.
6. Troncature à 64.
7. Remplissage par 1 jusqu’à 64.
8. Pas d’`attention_mask`.

Pas de normalisation NFC/NFD explicite en dehors de la charmap : les formes composée et décomposée d’un même mot doivent donner les mêmes identifiants (cas cibles de la référence).

## Données

Les fichiers `tokenizer/tokenizer.json` et `tokenizer/tokenizer_config.json` sont des artefacts du paquet (empreintes SHA-256 dans le manifeste de texte). **Aucune copie à la racine du paquet** : le chargeur ouvre uniquement le dossier `tokenizer/` après vérification du manifeste. L’analyseur interne (moteur Unigram de test) lit **seulement** les sections nécessaires de `tokenizer.json` : `normalizer` (`Precompiled.precompiled_charsmap` en base 64), `model.vocab` (liste `[pièce, score]`), `model.unk_id`, `added_tokens`. Une section absente ou inattendue → `tokenizerInvalid` (refus à l’import, pas de repli silencieux).

## Porte de décision T008

| Jeu | Taille | Exigence |
|---|---:|---|
| Références versionnées [fixtures/tokenizer-golden.json](../fixtures/tokenizer-golden.json) (phrases FR/EN, accents NFC/NFD, majuscules, ponctuation dont `/ < >`, chiffres, emoji, texte vide, 200 mots, un mot de 300 lettres) | ≈ 300 | Égalité exacte des 64 identifiants. Exécutée avec le vrai `tokenizer.json` si disponible (opt-in) ; sinon la suite vérifie seulement le format et le moteur Viterbi sur un petit modèle synthétique. |
| Corpus FR du prototype (étape 1) | 8 562 | Égalité exacte, opt-in local. |
| Corpus EN du prototype (étape 1) | 7 200 | Égalité exacte, opt-in local. |
| Lot de 32 et 12 cas cibles | 44 | Égalité exacte, opt-in local. |

Résultat consigné dans `verification.md`. **Un seul écart** non expliqué = la porte échoue.

### Repli T009 (si la porte échoue)

`swift-transformers` 1.4.0 épinglé dans `Package.swift`, produit `Tokenizers` seulement, ajouté à la cible `CullingMedia` uniquement. Un shim reproduit les règles du prototype (retrait de `/ < >`, remplissage, troncature). Le repli est inscrit dans `plan.md` (Complexity Tracking) avec la liste exacte des paquets transitifs résolus et leurs licences ; `Package.resolved` est relu ; un test de source vérifie qu’aucun code d’accès réseau du paquet n’est appelé (aucun import de `HubApi`).

## Tests sans vocabulaire réel

Un petit modèle synthétique (≈ 40 pièces, charmap triviale) permet de tester le moteur : Viterbi à chemins multiples, jeton inconnu, troncature à 64, remplissage, texte vide, ponctuation seule, espaces, casse. Ces tests sont des tests du **moteur**, pas de la fidélité au vocabulaire réel (qui est l’affaire de la porte).
