import SwiftUI

/// Slice 091 : avis de l'inspecteur. La valeur est gardée dans Culling ; « Autoriser… » lance le parcours
/// pour ce seul type. Aucune fenêtre ne s'ouvre au geste.
struct WriteNoticeView: View {
    var notice: WriteNotice
    var authorize: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(notice.text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(WriteAuthorizationText.noticeButton, action: authorize)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .accessibilityElement(children: .contain)
        .background(LayoutMarker(name: "inspector-write-notice", label: notice.text))
    }
}

/// Slice 091 : entrée « Autoriser l'écriture dans les fichiers… » du menu contextuel d'une bibliothèque.
struct LibraryAuthorizationAction {
    var enabled: Bool
    var perform: () -> Void
}

private struct LibraryAuthorizationKey: EnvironmentKey {
    static let defaultValue: LibraryAuthorizationAction? = nil
}

extension EnvironmentValues {
    var libraryAuthorization: LibraryAuthorizationAction? {
        get { self[LibraryAuthorizationKey.self] }
        set { self[LibraryAuthorizationKey.self] = newValue }
    }
}
