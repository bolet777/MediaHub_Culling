# Contrat : Démarrage automatique

## Objectif

Lancer l’indexation sémantique de la **bibliothèque affichée** sans geste explicite, tout en respectant pause utilisateur, réglages et travaux prioritaires.

## Préconditions (toutes requises)

1. `fatalError == nil`, catalogue ouvert, bibliothèque cible `state == .online`.
2. Modèle image **ready** (embarqué 045 validé ou import explicite accepté).
3. `SemanticAnalysisPolicy.autoAnalyzeEnabled == true`.
4. `SemanticAnalysisPolicy.userPaused == false`.
5. `BackgroundWorkAdmission` : découverte et mots-clés inactifs (`depth == 0`).
6. Au moins une photo **éligible** sans vecteur **valid** pour l’espace actif (v2).
7. Aucun run d’indexation **déjà actif** pour cette bibliothèque.

## Délai

- **Défaut proposé** : **45 s** après que les préconditions 1–5 deviennent vraies simultanément.
- Timer **annulé** si : changement de bibliothèque affichée, bibliothèque hors ligne, modèle non prêt, pause utilisateur, réglage auto désactivé, ou découverte/mots-clés recommencent.
- **Replannification** : si les préconditions redeviennent vraies plus tard, nouveau délai complet.

## Action

- Appeler la même entrée que l’analyse manuelle (`startSemanticIndexing` / coordinateur) avec origine `auto` (journalisation interne distincte optionnelle).
- Ne pas ouvrir le mode Contenu automatiquement.

## Interdictions

- Pas de démarrage si l’utilisateur a **annulé** manuellement l’analyse **pendant la même session** et politique « ne pas relancer auto avant rechargement bib » — **hors scope v1** sauf décision ; par défaut : l’annulation manuelle arrête le run mais **n’empêche pas** un futur auto après délai (l’utilisateur peut activer pause).

## Tests automatisés attendus

- Timer fake : départ après délai si conditions OK.
- Découverte simulée active : pas de départ ; départ après `discoveryEnded`.
- `userPaused` : pas de départ même après délai infini simulé.
- `autoAnalyzeEnabled == false` : idem.

## Évolution 042

Remplace la partie « aucun démarrage automatique » de FR-013 par « aucun démarrage automatique **hors** conditions de ce contrat ».