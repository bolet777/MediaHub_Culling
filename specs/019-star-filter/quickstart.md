# Contrôles manuels — lecture et filtre

**Non réalisés.** La clôture du 2026-12-03 repose sur les tests automatisés. Elle ne marque aucun de ces cinq contrôles comme fait.

À exécuter seulement s'ils sont demandés. Ouvrir avec `./Scripts/run-app.sh`. Dossier de démonstration temporaire produit par `./Scripts/demo-library.sh --stars`, pas la photothèque et pas `/Users/cyril/Pictures/TestMediaHubCulling`.

Aucun de ces contrôles ne doit modifier une image ou un sidecar. Les contrôles d'écriture ne font pas partie de cette liste.

1. **Étoile de fichier.** `note-06.jpg` porte `xmp:Rating` 3 et aucune note Culling. La rangée montre 3 étoiles et « Fichier ». « Au moins 3 étoiles » la montre. « Sans note » ne la montre pas. La date du fichier ne change pas.
2. **Effacement distinct.** Choisir « Sans note » sur cette photo. Elle quitte « Au moins 3 étoiles », entre dans « Sans note », et la provenance dit Culling. Relancer la lecture des métadonnées : elle ne revient pas à 3. Une photo qui n'a jamais eu de note Culling reste « Sans note » sans que l'application invente un effacement.
3. **À vérifier.** Une photo dont la note est rejetée, invalide, contradictoire ou illisible reste dans la bibliothèque entière. Elle n'entre ni dans « Sans note » ni dans « Au moins n étoiles ». La rangée « À vérifier » affiche son nombre, et ce choix ne montre qu'elle.
4. **Reprendre la note du fichier.** Sur la photo effacée au contrôle 2, choisir « Reprendre la note du fichier ». Les 3 étoiles du fichier reviennent, la provenance redevient « Fichier », et la date du fichier est inchangée. Aucun raccourci ne fait ce geste.
5. **Vues et relancement.** La barre indique le choix et « n photos sur N ». Ouvrir une collection, une personne, une période ou un mot-clé quitte le filtre. « Retirer le filtre » rend toute la bibliothèque. Noter une photo pour qu'elle sorte du filtre la retire aussi de la sélection. Quitter et rouvrir : le filtre n'est pas réactivé, les décisions et les notes Culling restantes sont les mêmes.
