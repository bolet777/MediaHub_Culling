import Foundation

/// Accès ouvert à un dossier choisi. Tant que la session vit, la sandbox
/// autorise la lecture du dossier ; `stop()` ou la libération la referme.
public final class FolderSession: @unchecked Sendable {
    public let url: URL
    private let needsStop: Bool
    private var stopped = false
    private let lock = NSLock()

    public init(url: URL, needsStop: Bool) {
        self.url = url
        self.needsStop = needsStop
    }

    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped else { return }
        stopped = true
        if needsStop { url.stopAccessingSecurityScopedResource() }
    }

    deinit { stop() }
}

/// Ce que produit le choix d'un dossier : un signet en lecture seule.
public struct BookmarkGrant: Sendable {
    public var bookmark: Data
    public var volumeUUID: String?
    public var canonicalPath: String
    public var name: String

    public init(bookmark: Data, volumeUUID: String?, canonicalPath: String, name: String) {
        self.bookmark = bookmark
        self.volumeUUID = volumeUUID
        self.canonicalPath = canonicalPath
        self.name = name
    }
}

public enum FolderAccessOutcome: Sendable {
    /// Dossier lisible. `refreshedBookmark` est non nil si le signet était périmé.
    case granted(FolderSession, refreshedBookmark: Data?)
    case unavailable(LibraryState)
}

/// Frontière testable de l'accès aux dossiers. Les tests de transition
/// d'état utilisent un double ; les signets réels se jugent à la main
/// (`research.md`, section 10).
public protocol FolderAccessing: Sendable {
    func makeGrant(for url: URL) throws -> BookmarkGrant
    func open(_ library: Bibliotheque) -> FolderAccessOutcome
}

/// Implémentation réelle : signets de sécurité propres à l'application, en
/// lecture seule.
public struct SystemFolderAccess: FolderAccessing {
    public init() {}

    public func makeGrant(for url: URL) throws -> BookmarkGrant {
        let data = try url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: [.volumeUUIDStringKey],
            relativeTo: nil
        )
        let volume = try? url.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString
        return BookmarkGrant(
            bookmark: data,
            volumeUUID: volume,
            canonicalPath: PathNormalization.canonicalPath(of: url),
            name: PathNormalization.nfc(url.lastPathComponent)
        )
    }

    public func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        var stale = false
        let resolved: URL
        do {
            resolved = try URL(
                resolvingBookmarkData: library.bookmark,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
        } catch {
            // Un signet qui ne se résout pas : chemin disparu ou accès perdu.
            if Self.isNotFound(error) { return .unavailable(.missing) }
            let exists = FileManager.default.fileExists(atPath: library.lastPath)
            return .unavailable(exists ? .inaccessible : .missing)
        }

        // Un signet suit un dossier déplacé ou mis à la corbeille. La
        // bibliothèque est identifiée par son chemin : déplacé = absent.
        guard PathNormalization.canonicalPath(of: resolved) == PathNormalization.nfc(library.lastPath) else {
            return .unavailable(.missing)
        }

        let started = resolved.startAccessingSecurityScopedResource()
        let session = FolderSession(url: resolved, needsStop: started)

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return .unavailable(.missing)
        }
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: resolved.path)
        } catch {
            return .unavailable(Self.isNotFound(error) ? .missing : .inaccessible)
        }

        var refreshed: Data?
        if stale { refreshed = try? makeGrant(for: resolved).bookmark }
        return .granted(session, refreshedBookmark: refreshed)
    }

    public static func isNotFound(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain {
            return [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(ns.code)
        }
        if ns.domain == NSPOSIXErrorDomain {
            return ns.code == Int(ENOENT) || ns.code == Int(ENOTDIR)
        }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? Error {
            return isNotFound(underlying)
        }
        return false
    }
}

/// Relie l'accès aux dossiers et le catalogue : le choix d'un dossier, la
/// réouverture d'un accès conservé, et la traduction d'un échec en
/// `missing` ou `inaccessible` (photos `unavailable`).
public struct LibraryAccess: Sendable {
    public let catalog: Catalog
    public let folders: FolderAccessing

    public init(catalog: Catalog, folders: FolderAccessing = SystemFolderAccess()) {
        self.catalog = catalog
        self.folders = folders
    }

    /// Ajoute (ou met à jour) la bibliothèque d'un dossier explicitement choisi.
    public func add(folder url: URL) throws -> Bibliotheque {
        let grant = try folders.makeGrant(for: url)
        return try catalog.addOrUpdateLibrary(
            path: grant.canonicalPath, name: grant.name,
            bookmark: grant.bookmark, volumeUUID: grant.volumeUUID
        )
    }

    /// Rouvre l'accès conservé, met l'état à jour dans le catalogue, et renvoie
    /// la session si le dossier est lisible.
    public func reopen(_ library: Bibliotheque) throws -> FolderSession? {
        switch folders.open(library) {
        case let .granted(session, refreshedBookmark):
            if let refreshedBookmark { try catalog.updateBookmark(refreshedBookmark, forLibrary: library.id) }
            if library.state != .online { try catalog.setState(.online, forLibrary: library.id) }
            return session
        case let .unavailable(state):
            try catalog.setState(state, forLibrary: library.id)
            return nil
        }
    }
}
