# Checklist essai manuel — slice 044

**Requirements quality** : parcours utilisateur décrit dans [spec.md](../spec.md) et [quickstart.md](../quickstart.md).

**Pré-requis** : build Release (`./Scripts/run-app.sh --build` sans remplacer l’app en cours), bibliothèque test en ligne, modèle prêt.

## Démarrage automatique

- [ ] Réglage « Analyser automatiquement » visible Réglages › Avancé avec texte d’aide compréhensible
- [ ] À l’ouverture d’une bibliothèque en ligne (modèle prêt), l’analyse démarre sans clic après le délai
- [ ] Pendant une grosse découverte, l’analyse n’empiète pas (pas de départ avant fin scan)
- [ ] Désactiver le réglage empêche tout nouveau départ auto

## Pause / reprise

- [ ] Boutons pause / reprise accessibles ligne d’état et Détails
- [ ] État « En pause » distinct de « Non lancée » et « Terminée »
- [ ] Après pause, défilement et recherche restent fluides
- [ ] Relancer l’app conserve la pause utilisateur
- [ ] « Reprendre » reprend au bon compteur sans tout recommencer

## Chaleur / batterie (si testable)

- [ ] Message affiché quand l’app ralentit ou pause d’elle-même
- [ ] Bouton pour forcer la reprise (avec avertissement si pertinent)
- [ ] Réglage batterie se comporte comme décrit

## Message unique

- [ ] Un seul bloc d’état cohérent (pas de % + « non lancée » + « N non analysées »)
- [ ] Estimation du temps restant lisible (si validée BQ-044-3)

## Reprise robuste

- [ ] Forcer quitter pendant analyse → pas de corruption ; reprise possible
- [ ] Changer de bibliothèque affichée → état correct sur la nouvelle

## Accessibilité

- [ ] VoiceOver : états et boutons annoncés clairement