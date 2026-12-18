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

/// Options de signet. Le parcours reste en lecture seule. L'écriture n'utilise
/// pas ces options-là : un second signet est créé sans l'option de lecture seule.
public enum BookmarkAccess: Equatable, Sendable {
    case readOnly
    case write

    public var creationOptions: URL.BookmarkCreationOptions {
        switch self {
        case .readOnly:
            return [.withSecurityScope, .securityScopeAllowOnlyReadAccess]
        case .write:
            return [.withSecurityScope]
        }
    }
}

/// Frontière testable de l'accès aux dossiers. Les tests de transition
/// d'état utilisent un double ; les signets réels se jugent à la main
/// (`research.md`, section 10).
public protocol FolderAccessing: Sendable {
    func makeGrant(for url: URL) throws -> BookmarkGrant
    /// Signet d'écriture distinct. Le signet de lecture n'est ni lu ni réécrit ici.
    func makeWriteGrant(for url: URL) throws -> BookmarkGrant
    /// Signet d'écriture pris pendant le choix initial du dossier. Absent chez un double de test.
    func makeInitialWriteGrant(for url: URL) throws -> BookmarkGrant
    func open(_ library: Bibliotheque) -> FolderAccessOutcome
    /// Signet d'écriture seulement. Un signet de lecture ne s'ouvre pas ici.
    func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome
}

public extension FolderAccessing {
    func makeWriteGrant(for url: URL) throws -> BookmarkGrant {
        throw CatalogError.writeGrantMismatch
    }

    func makeInitialWriteGrant(for url: URL) throws -> BookmarkGrant {
        throw CatalogError.writeGrantMismatch
    }

    func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome {
        .unavailable(.inaccessible)
    }
}

/// Implémentation réelle : signets de sécurité propres à l'application, en
/// lecture seule.
public struct SystemFolderAccess: FolderAccessing {
    public init() {}

    public func makeGrant(for url: URL) throws -> BookmarkGrant {
        try grant(for: url, access: .readOnly)
    }

    /// Signet d'écriture. Ne remplace pas le signet de parcours.
    public func makeWriteGrant(for url: URL) throws -> BookmarkGrant {
        try grant(for: url, access: .write)
    }

    /// Même URL que le choix d'ajout : l'accès macOS est encore celui du sélecteur.
    public func makeInitialWriteGrant(for url: URL) throws -> BookmarkGrant {
        try makeWriteGrant(for: url)
    }

    private func grant(for url: URL, access: BookmarkAccess) throws -> BookmarkGrant {
        let data = try url.bookmarkData(
            options: access.creationOptions,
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

    /// Ouvre le signet d'écriture. Un signet de lecture ne sert pas ici.
    /// Un signet seulement périmé est renouvelé avant d'être tenu pour perdu.
    public func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome {
        guard let data = library.writeBookmark, !data.isEmpty else {
            return .unavailable(.inaccessible)
        }
        if let outcome = resolveWrite(data, library: library, options: [.withSecurityScope, .withoutUI]) {
            return outcome
        }
        if let outcome = resolveWrite(data, library: library, options: [.withSecurityScope]) {
            return outcome
        }
        return .unavailable(.inaccessible)
    }

    /// `nil` : la résolution a échoué et un autre essai reste possible.
    /// Un dossier introuvable n'est pas retenté.
    private func resolveWrite(
        _ data: Data, library: Bibliotheque, options: URL.BookmarkResolutionOptions
    ) -> FolderAccessOutcome? {
        var stale = false
        let resolved: URL
        do {
            resolved = try URL(
                resolvingBookmarkData: data,
                options: options,
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
        } catch {
            if Self.isNotFound(error) { return .unavailable(.missing) }
            return nil
        }
        guard PathNormalization.canonicalPath(of: resolved) == PathNormalization.nfc(library.lastPath) else {
            return .unavailable(.missing)
        }
        let started = resolved.startAccessingSecurityScopedResource()
        let session = FolderSession(url: resolved, needsStop: started)
        var refreshed: Data?
        if stale { refreshed = try? makeWriteGrant(for: resolved).bookmark }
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
    /// `enablingWrites` : case du sélecteur d'ajout (slice 091).
    public func add(folder url: URL, enablingWrites: Bool = false) throws -> Bibliotheque {
        let grant = try folders.makeGrant(for: url)
        let write = try? folders.makeInitialWriteGrant(for: url)
        let library = try catalog.addOrUpdateLibrary(
            path: grant.canonicalPath, name: grant.name,
            bookmark: grant.bookmark, volumeUUID: grant.volumeUUID,
            writeBookmark: write?.bookmark
        )
        // Slice 091 : la case cochée à l'ajout active les trois écritures, seulement si le signet
        // d'écriture vient d'être pris. Décochée, les choix déjà mémorisés ne changent pas.
        guard enablingWrites, write != nil else { return library }
        try catalog.enableWrites(.all, forLibrary: library.id)
        return try catalog.library(id: library.id) ?? library
    }

    /// Rouvre l'accès conservé, met l'état à jour dans le catalogue, et renvoie
    /// la session si le dossier est lisible.
    /// Enregistre un signet d'écriture pour le dossier déjà choisi en lecture.
    /// Un autre chemin est refusé. Le signet de parcours n'est pas réécrit.
    public func grantWrite(for library: Bibliotheque, folder url: URL) throws -> Bibliotheque {
        guard PathNormalization.canonicalPath(of: url) == PathNormalization.nfc(library.lastPath) else {
            throw CatalogError.writeGrantMismatch
        }
        let grant = try folders.makeWriteGrant(for: url)
        try catalog.updateWriteBookmark(grant.bookmark, forLibrary: library.id)
        guard let updated = try catalog.library(id: library.id) else { throw CatalogError.libraryNotFound }
        return updated
    }

    /// Session d'écriture. Le signet de lecture n'est pas promu.
    public func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome {
        let outcome = folders.openWrite(library)
        if case let .granted(_, refreshed?) = outcome {
            try? catalog.updateWriteBookmark(refreshed, forLibrary: library.id)
        }
        return outcome
    }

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
