import Combine
import CullingCore
import Foundation

struct RelocationDraft: Equatable {
    var preview: RelocationAttachPreview
    var choice: RelocationDecisionChoice?
    var ratingChoice: RelocationRatingChoice? = nil
    var refusal: RelocationConfirmRefusal?

    var canConfirm: Bool {
        (!preview.needsDecisionChoice || choice != nil) && (!preview.needsRatingChoice || ratingChoice != nil)
    }
}

struct RelocationSearch: Equatable {
    var departureID: Int64
    var query: String
    var results: [RelocationCandidateInfo]
    var total = 0
    var limit = RelocationPaging.search
    var departurePath: String?
}

struct RelocationPageSizes: Equatable {
    var entries = RelocationPaging.entries
    var setAside = RelocationPaging.setAside
    var proposalGroups = RelocationPaging.proposalGroups
    var candidates = RelocationPaging.candidates
    var search = RelocationPaging.search
}

struct RelocationSessionContext: Equatable {
    var libraryID: Int64?
    var generation: UInt64
    var canMutate: Bool
}

@MainActor
final class RelocationModel: ObservableObject {
    typealias ProposalPageLoader = @Sendable (
        _ libraryID: Int64,
        _ groupLimit: Int,
        _ candidateLimits: [Int64: Int],
        _ defaultCandidateLimit: Int
    ) async -> RelocationProposalPage

    @Published private(set) var relocationNotice: RelocationNotice?
    @Published private(set) var relocationOverview: RelocationOverview = .empty
    @Published private(set) var isRelocationSheetPresented = false
    @Published private(set) var relocationUndoRefusal: RelocationUndoRefusal?
    @Published private(set) var pendingRelocationUndoID: Int64?
    @Published private(set) var relocationProposals: [RelocationProposalGroup] = []
    @Published private(set) var relocationProposalTotal = 0
    @Published private(set) var relocationProposedIDs: Set<Int64> = []
    @Published private(set) var relocationDraft: RelocationDraft?
    @Published private(set) var relocationSearch: RelocationSearch?
    @Published private(set) var relocationShownEntries = RelocationPaging.entries
    @Published private(set) var relocationShownOthers = RelocationPaging.setAside
    @Published private(set) var relocationShownProposals = RelocationPaging.proposalGroups
    @Published private(set) var context = RelocationSessionContext(libraryID: nil, generation: 0, canMutate: false)

    var relocationPageSizes = RelocationPageSizes()
    var proposalPageLoader: ProposalPageLoader

    private let catalog: Catalog
    private let requestGridFocus: @MainActor () -> Void
    private let presentError: @MainActor (String) -> Void
    private let useCurrentVolumeEffect: @MainActor (_ libraryID: Int64, _ volumeUUID: String) -> Bool
    private let removeAnywayEffect: @MainActor () -> Void
    private var relocationCandidateLimits: [Int64: Int] = [:]
    private var relocationSubscribedLimits: [Int] = []
    private var relocationProposalTask: Task<Void, Never>?
    private var relocationSubscription: CatalogSubscription?

    init(
        catalog: Catalog,
        requestGridFocus: @escaping @MainActor () -> Void,
        presentError: @escaping @MainActor (String) -> Void,
        useCurrentVolume: @escaping @MainActor (_ libraryID: Int64, _ volumeUUID: String) -> Bool,
        removeAnyway: @escaping @MainActor () -> Void
    ) {
        self.catalog = catalog
        self.requestGridFocus = requestGridFocus
        self.presentError = presentError
        useCurrentVolumeEffect = useCurrentVolume
        removeAnywayEffect = removeAnyway
        proposalPageLoader = { libraryID, groupLimit, candidateLimits, defaultCandidateLimit in
            await Task.detached(priority: .utility) {
                (try? catalog.relocationProposalPage(
                    inLibrary: libraryID,
                    groupLimit: groupLimit,
                    candidateLimits: candidateLimits,
                    defaultCandidateLimit: defaultCandidateLimit
                )) ?? .empty
            }.value
        }
    }

    var canRefresh: Bool { context.canMutate }

    var relocationOthers: [SetAsideEntry] {
        relocationOverview.setAside.filter { !relocationProposedIDs.contains($0.id) }
    }

    var relocationOthersTotal: Int {
        max(0, relocationOverview.setAsideTotal - relocationProposedIDs.count)
    }

    func activate(libraryID: Int64, canMutate: Bool) {
        deactivate()
        context.libraryID = libraryID
        context.canMutate = canMutate
        resetRelocationPaging()
        startRelocationSubscription(libraryID: libraryID, generation: context.generation)
        refreshRelocationProposals()
    }

    func updateCanMutate(_ canMutate: Bool) {
        context.canMutate = context.libraryID == nil ? false : canMutate
    }

    func discoveryCompleted(_ summary: RelocationSummary, libraryID: Int64) {
        guard context.libraryID == libraryID else { return }
        relocationNotice = RelocationNotice(summary)
        refreshRelocationProposals()
    }

    func discoveryStarted(libraryID: Int64) {
        guard context.libraryID == libraryID else { return }
        relocationNotice = nil
    }

    func deactivate() {
        context.generation &+= 1
        context.libraryID = nil
        context.canMutate = false
        relocationProposalTask?.cancel()
        relocationProposalTask = nil
        relocationSubscription = nil
        relocationNotice = nil
        relocationOverview = .empty
        isRelocationSheetPresented = false
        relocationUndoRefusal = nil
        pendingRelocationUndoID = nil
        relocationProposals = []
        relocationProposalTotal = 0
        relocationProposedIDs = []
        relocationDraft = nil
        relocationSearch = nil
        resetRelocationPaging()
    }

    func shutDown() {
        deactivate()
    }

    func showRelocations() {
        guard context.libraryID != nil else { return }
        relocationUndoRefusal = nil
        pendingRelocationUndoID = nil
        relocationDraft = nil
        relocationSearch = nil
        isRelocationSheetPresented = true
        resetRelocationPaging()
        adjustRelocationSubscriptionIfNeeded()
        refreshRelocationProposals()
    }

    func closeRelocations() {
        isRelocationSheetPresented = false
        pendingRelocationUndoID = nil
        relocationUndoRefusal = nil
        relocationDraft = nil
        relocationSearch = nil
        requestGridFocus()
    }

    func showMoreRelocationEntries() {
        guard relocationOverview.hasMoreEntries else { return }
        relocationShownEntries += relocationPageSizes.entries
        adjustRelocationSubscriptionIfNeeded()
    }

    func showMoreRelocationSetAside() {
        guard relocationOthers.count < relocationOthersTotal else { return }
        relocationShownOthers += relocationPageSizes.setAside
        adjustRelocationSubscriptionIfNeeded()
    }

    func showMoreRelocationProposals() {
        guard relocationProposals.count < relocationProposalTotal else { return }
        relocationShownProposals += relocationPageSizes.proposalGroups
        refreshRelocationProposals()
    }

    func showMoreRelocationCandidates(departureID: Int64) {
        relocationCandidateLimits[departureID] =
            (relocationCandidateLimits[departureID] ?? relocationPageSizes.candidates)
            + relocationPageSizes.candidates
        refreshRelocationProposals()
    }

    func refreshRelocationProposals() {
        guard let libraryID = context.libraryID else { return }
        relocationProposalTask?.cancel()
        let generation = context.generation
        let groupLimit = relocationShownProposals
        let candidateLimits = relocationCandidateLimits
        let defaultCandidates = relocationPageSizes.candidates
        let loader = proposalPageLoader
        relocationProposalTask = Task { [weak self] in
            let page = await loader(libraryID, groupLimit, candidateLimits, defaultCandidates)
            guard let self, !Task.isCancelled,
                  self.context.libraryID == libraryID,
                  self.context.generation == generation else { return }
            if self.relocationProposals != page.groups { self.relocationProposals = page.groups }
            if self.relocationProposalTotal != page.total { self.relocationProposalTotal = page.total }
            if self.relocationProposedIDs != page.proposedDepartureIDs {
                self.relocationProposedIDs = page.proposedDepartureIDs
            }
            self.adjustRelocationSubscriptionIfNeeded()
        }
    }

    func beginRelocationAttach(departureID: Int64, candidatePhotoID: Int64) {
        guard context.libraryID != nil else { return }
        relocationUndoRefusal = nil
        relocationSearch = nil
        do {
            guard let preview = try catalog.relocationAttachPreview(
                departureID: departureID, candidatePhotoID: candidatePhotoID
            ) else {
                relocationDraft = nil
                presentError(RelocationText.attachUnavailable)
                refreshRelocationProposals()
                return
            }
            relocationDraft = RelocationDraft(preview: preview, choice: nil, refusal: nil)
        } catch {
            presentError(AppShellText.relocationPrepareFailed(cause: error.localizedDescription))
        }
    }

    func chooseRelocationDecision(_ choice: RelocationDecisionChoice) {
        guard var draft = relocationDraft, draft.preview.needsDecisionChoice else { return }
        draft.choice = choice
        draft.refusal = nil
        relocationDraft = draft
    }

    func chooseRelocationRating(_ choice: RelocationRatingChoice) {
        guard var draft = relocationDraft, draft.preview.needsRatingChoice else { return }
        draft.ratingChoice = choice
        draft.refusal = nil
        relocationDraft = draft
    }

    func cancelRelocationDraft() {
        relocationDraft = nil
    }

    func confirmRelocationDraft() {
        guard context.canMutate, let draft = relocationDraft, draft.canConfirm else { return }
        do {
            switch try catalog.confirmRelocation(
                departureID: draft.preview.departureID,
                candidatePhotoID: draft.preview.candidate.photoID,
                keeping: draft.choice,
                keepingRating: draft.ratingChoice,
                expecting: draft.preview.fingerprint
            ) {
            case .applied:
                relocationDraft = nil
                relocationUndoRefusal = nil
                refreshRelocationProposals()
            case let .refused(refusal):
                var updated = draft
                updated.refusal = refusal
                if refusal == .changedSinceShown,
                   let fresh = try catalog.relocationAttachPreview(
                       departureID: draft.preview.departureID,
                       candidatePhotoID: draft.preview.candidate.photoID
                   ) {
                    updated = RelocationDraft(preview: fresh, choice: nil, refusal: refusal)
                }
                relocationDraft = updated
            }
        } catch {
            presentError(AppShellText.relocationFailed(cause: error.localizedDescription))
        }
    }

    func refuseRelocationProposal(departureID: Int64, candidatePhotoID: Int64) {
        guard context.canMutate else { return }
        do {
            try catalog.refuseRelocationProposal(departureID: departureID, candidatePhotoID: candidatePhotoID)
            refreshRelocationProposals()
        } catch {
            presentError(AppShellText.relocationRefusalSaveFailed(cause: error.localizedDescription))
        }
    }

    func beginRelocationSearch(departureID: Int64) {
        relocationDraft = nil
        let path = relocationOverview.setAside.first { $0.id == departureID }?.path
            ?? relocationProposals.first { $0.departure.id == departureID }?.departure.path
        relocationSearch = RelocationSearch(
            departureID: departureID,
            query: "",
            results: [],
            limit: relocationPageSizes.search,
            departurePath: path
        )
    }

    func updateRelocationSearch(_ query: String) {
        guard var search = relocationSearch else { return }
        search.query = query
        search.limit = relocationPageSizes.search
        relocationSearch = loadedSearch(search)
    }

    func showMoreRelocationSearchResults() {
        guard var search = relocationSearch, search.results.count < search.total else { return }
        search.limit += relocationPageSizes.search
        relocationSearch = loadedSearch(search)
    }

    func cancelRelocationSearch() {
        relocationSearch = nil
    }

    func dismissRelocationNotice() {
        relocationNotice = nil
        requestGridFocus()
    }

    func requestUndoRelocation(_ id: Int64) {
        relocationUndoRefusal = nil
        pendingRelocationUndoID = id
    }

    func cancelUndoRelocation() {
        pendingRelocationUndoID = nil
    }

    func confirmUndoRelocation() {
        guard let id = pendingRelocationUndoID else { return }
        pendingRelocationUndoID = nil
        do {
            switch try catalog.undoRelocation(id: id) {
            case .undone:
                relocationUndoRefusal = nil
            case let .refused(reason):
                relocationUndoRefusal = reason
            }
        } catch {
            presentError(AppShellText.relocationUndoFailed(cause: error.localizedDescription))
        }
    }

    func useCurrentVolume() {
        guard context.canMutate,
              case let .skipped(.volumeChanged(current)) = relocationNotice,
              let libraryID = context.libraryID else { return }
        if useCurrentVolumeEffect(libraryID, current) {
            relocationNotice = nil
        }
    }

    func removeAnywayAfterSuspectFolder() {
        guard context.canMutate, case .skipped(.suspectFolder) = relocationNotice else { return }
        relocationNotice = nil
        removeAnywayEffect()
    }

    private var relocationSetAsideFetchLimit: Int {
        relocationShownOthers + relocationProposedIDs.count
    }

    private func startRelocationSubscription(libraryID: Int64, generation: UInt64) {
        relocationSubscribedLimits = [relocationShownEntries, relocationSetAsideFetchLimit]
        relocationSubscription = catalog.observeRelocationOverview(
            inLibrary: libraryID,
            entryLimit: relocationShownEntries,
            setAsideLimit: relocationSetAsideFetchLimit
        ) { [weak self] overview in
            guard let self,
                  self.context.libraryID == libraryID,
                  self.context.generation == generation else { return }
            let changed = overview.setAside != self.relocationOverview.setAside
            self.relocationOverview = overview
            if changed { self.refreshRelocationProposals() }
        }
    }

    private func adjustRelocationSubscriptionIfNeeded() {
        guard let libraryID = context.libraryID, relocationSubscription != nil else { return }
        if [relocationShownEntries, relocationSetAsideFetchLimit] != relocationSubscribedLimits {
            startRelocationSubscription(libraryID: libraryID, generation: context.generation)
        }
    }

    private func resetRelocationPaging() {
        relocationShownEntries = relocationPageSizes.entries
        relocationShownOthers = relocationPageSizes.setAside
        relocationShownProposals = relocationPageSizes.proposalGroups
        relocationCandidateLimits = [:]
    }

    private func loadedSearch(_ search: RelocationSearch) -> RelocationSearch {
        guard let libraryID = context.libraryID else { return search }
        var loaded = search
        let page = (try? catalog.relocationAttachSearch(
            inLibrary: libraryID, matching: search.query, limit: search.limit
        )) ?? RelocationSearchPage(results: [], total: 0)
        loaded.results = page.results
        loaded.total = page.total
        return loaded
    }
}
