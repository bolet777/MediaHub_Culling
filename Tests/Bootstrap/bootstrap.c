// Démarrage des bundles de test.
//
// Une globale Swift n'est initialisée qu'à son premier accès : une inscription d'observateur posée dans une
// globale jamais lue ne s'exécute jamais. Un constructeur C, lui, s'exécute au chargement du bundle par XCTest,
// avant le premier test. Il appelle `culling_test_bootstrap`, défini en Swift dans CullingTestSupport
// (`TestLanguageBootstrap.swift`).

#include "CullingTestBootstrap.h"

extern void culling_test_bootstrap(void);

__attribute__((constructor))
static void culling_test_bootstrap_on_load(void) {
    culling_test_bootstrap();
}
