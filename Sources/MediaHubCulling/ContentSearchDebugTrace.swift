import Foundation
import os

/// Chronométrage des étapes de recherche (journaux debug uniquement).
enum ContentSearchDebugTrace {
    private static let log = Logger(subsystem: "com.mediahub.culling", category: "ContentSearch")

    static func begin(_ label: String) -> CFAbsoluteTime {
        CFAbsoluteTimeGetCurrent()
    }

    static func end(_ label: String, started: CFAbsoluteTime) {
        let ms = (CFAbsoluteTimeGetCurrent() - started) * 1000
        log.debug("\(label, privacy: .public) \(ms, privacy: .public) ms")
    }
}