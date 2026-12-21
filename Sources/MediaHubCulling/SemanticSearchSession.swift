import CullingCore
import CullingMedia
import Foundation

/// Session d'analyse sémantique : seul propriétaire du run, de ses tâches et de son état (démarrage automatique,
/// pause de la personne, conditions système, débit). Le travail lourd reste dans `SemanticIndexingCoordinator`, hors du
/// fil principal ; la session planifie, filtre les rappels périmés et annule.
@MainActor
final class SemanticSearchSession: ObservableObject {
    static let autoStartDelaySeconds: TimeInterval = 45
    static let systemAutoResumeDelaySeconds: TimeInterval = 30

    weak var host: SemanticSessionHost?
    /// Politique d'analyse (`SemanticAnalysisPolicy`) ; lue et écrite par `SemanticSearchSession+Policy.swift`.
    let preferences: UserDefaults

    // MARK: Run

    @Published private(set) var status = SemanticIndexingStatus(phase: .idle)
    @Published var isResumeDespiteSystemConfirmationPresented = false
    private(set) var runScope: WorkScope?
    private(set) var runToken: UUID?
    private(set) var runLibraryID: Int64?
    private(set) var progressSnapshot: (done: Int, total: Int)?
    let progressThrottle = SemanticProgressThrottle()  // slice 100
    var isRunning: Bool { runToken != nil }
    /// Vrai tant qu'une tâche de la session existe (run, démarrage automatique, compte à rebours, reprise, surveillance,
    /// débit). Faux après `shutDown()`.
    var hasLiveTasks: Bool {
        runScope != nil || autoStartTask != nil || countdown.isTicking || systemAutoResumeTask != nil
            || systemMonitorTask != nil || throughput.isTracking || progressThrottle.hasLiveTask
    }

    // MARK: Démarrage automatique

    private(set) var autoStartTask: Task<Void, Never>?
    private(set) var autoStartScheduleToken: UUID?
    private let countdown = SemanticAutoStartCountdown()
    /// Lu par la présentation de l'analyse pour se recalculer à chaque seconde du compte à rebours.
    var autoStartCountdownTick: Int { countdown.tick }

    // MARK: Conditions système et pause

    var systemConditionMonitoring = SystemConditionMonitoring()
    var systemThrottleReason: SystemThrottleReason?
    private(set) var systemPauseReason: SystemThrottleReason?
    private var forceResumeDespiteSystem = false
    private var systemAutoResumeTask: Task<Void, Never>?
    private var systemMonitorTask: Task<Void, Never>?
    private var lastWorkerCapDecision: SemanticWorkerCapDecision?
    private var cooperativePauseRequestedByUser = false

    // MARK: Débit

    private let throughput = SemanticThroughputMeter()
    var throughputETA: ContentSearchAnalysisETA { throughput.eta }

    // MARK: Crochets de test

    var testingClock: AutoStartClock?
    var testingAutoStartDelay: TimeInterval?
    var testingAutoStartDidFire = false
    var testingStartCount = 0
    var testingSystemAutoResumeDelay: TimeInterval?

    init(preferences: UserDefaults) {
        self.preferences = preferences
    }

    private var clock: AutoStartClock { testingClock ?? LiveAutoStartClock() }

    // MARK: - Run

    /// Démarre l'indexation pour la bibliothèque indiquée ou la bibliothèque affichée. Aucun démarrage automatique.
    func start(libraryID: Int64? = nil, clearingUserPause: Bool = true) {
        testingStartCount += 1
        cancelAutoStartSchedule()
        cancelSystemAutoResume()
        let policyAtStart = loadPolicy()
        if !clearingUserPause, policyAtStart.userPaused { return }
        if clearingUserPause, policyAtStart.userPaused {
            var policy = policyAtStart
            policy.userPaused = false
            policy.userPausedAt = nil
            savePolicy(policy)
        }
        systemPauseReason = nil
        if !forceResumeDespiteSystem {
            SemanticForceResumeHolder.shared.set(false)
        }
        guard let host else { return }
        guard host.semanticHostIsUsable, let catalog = host.semanticHostCatalog, let libraryAccess = host.semanticHostAccess else {
            host.publishContentSearchAnalysisStartBlocked(ContentSearchText.Analysis.catalogUnavailable)
            return
        }
        guard let targetID = libraryID ?? host.selectedLibraryID else { return }
        guard host.semanticHostListsLibrary(targetID) else { return }
        guard let library = try? catalog.library(id: targetID), library.state == .online else {
            host.publishContentSearchAnalysisStartBlocked(ContentSearchText.Analysis.libraryOffline)
            return
        }
        host.semanticHostClearStartBlocked()

        if host.semanticServices.configuration.activeVectorSpace.isSimulated {
            host.applySemanticModelReadiness(.ready)
        } else {
            host.applySemanticModelReadiness(host.semanticModelReadiness)
        }

        cancel(keepingModelReadiness: true)
        throughput.reset()

        let token = UUID()
        runToken = token
        let scope = WorkScope()
        runScope = scope
        runLibraryID = targetID
        publish(SemanticIndexingStatus(phase: .running(completed: 0, total: 0)))
        host.refreshContentSearchPanelPresentation()

        let services = servicesWithPolicy(host.semanticServices)
        let callbacks = makeCallbacks(libraryID: targetID, token: token, scope: scope)
        scope.launch(priority: .utility) {
            await SemanticIndexingCoordinator.run(
                libraryID: targetID,
                catalog: catalog,
                access: libraryAccess,
                services: services,
                callbacks: callbacks
            )
        }
    }

    func cancel(keepingModelReadiness: Bool = false) {
        runScope?.cancelAll()
        runScope = nil
        runToken = nil
        runLibraryID = nil
        throughput.reset()
        publish(SemanticIndexingStatus(phase: .idle))
        if !keepingModelReadiness, let host, host.semanticServices.configuration.bundleRootURL == nil {
            host.applySemanticModelReadiness(.unconfigured)
        }
    }

    /// Nouvel état, publié tout de suite (abandonne l'avancement en attente), puis effets d'affichage de l'hôte.
    func publish(_ newStatus: SemanticIndexingStatus) {
        progressThrottle.didPublish()
        status = newStatus
        recordProgressSnapshot(newStatus)
        host?.semanticSessionDidRecord(newStatus)
    }

    /// Avancement de l'indexeur (slice 100) : compte interne à chaque rappel, publication intermédiaire bornée.
    func publishProgress(_ newStatus: SemanticIndexingStatus) {
        guard SemanticProgressThrottle.isIntermediate(newStatus, after: status) else {
            publish(newStatus)
            return
        }
        recordProgressSnapshot(newStatus)
        progressThrottle.offer(newStatus) { [weak self] waiting in
            self?.publish(waiting)
        }
    }

    private func recordProgressSnapshot(_ new: SemanticIndexingStatus) { progressSnapshot = new.phase.progressCounts ?? progressSnapshot }

    func displayedLibraryWillChange() {
        cancelAutoStartSchedule()
        cancel(keepingModelReadiness: true)
    }

    func libraryWillBeWithdrawn(_ libraryID: Int64) {
        if runLibraryID == libraryID {
            cancel(keepingModelReadiness: true)
        }
    }

    /// Arrêt de l'application : plus aucune tâche de la session ne tourne ni ne touche l'hôte.
    func shutDown() {
        cancel(keepingModelReadiness: true)
        cancelAutoStartSchedule()
        cancelSystemAutoResume()
        systemMonitorTask?.cancel()
        systemMonitorTask = nil
        throughput.stop()
    }

    private func makeCallbacks(libraryID: Int64, token: UUID, scope: WorkScope) -> SemanticIndexingCoordinator.Callbacks {
        SemanticIndexingCoordinator.Callbacks(
            applyReadiness: { [weak self] readiness in
                await MainActor.run { [weak self] in
                    guard let self, self.runToken == token, self.runScope === scope else { return }
                    self.host?.applySemanticModelReadiness(readiness)
                    if case .ready = readiness {} else {
                        self.publish(SemanticIndexingStatus(phase: .idle))
                    }
                }
            },
            applyStatus: { [weak self] status in
                await MainActor.run { [weak self] in
                    guard let self, self.applies(libraryID: libraryID, token: token, scope: scope) else { return }
                    self.publishProgress(status)
                }
            },
            applyProgress: { [weak self] done, total in
                await MainActor.run { [weak self] in
                    guard let self, self.applies(libraryID: libraryID, token: token, scope: scope) else { return }
                    self.publishProgress(SemanticIndexingStatus(phase: .running(completed: done, total: total)))
                    self.throughput.note(done: done, total: total)
                }
            },
            applyFinished: { [weak self] outcome in
                await MainActor.run { [weak self] in
                    self?.finished(libraryID: libraryID, token: token, scope: scope, outcome: outcome)
                }
            },
            applyStartBlocked: { [weak self] message in
                await MainActor.run { [weak self] in
                    guard let self, self.runToken == token, self.runScope === scope else { return }
                    self.host?.publishContentSearchAnalysisStartBlocked(message)
                }
            },
            currentSession: { [weak self] id in
                await MainActor.run { [weak self] in self?.host?.semanticHostFolderSession(id) }
            },
            storeSession: { [weak self] session, id in
                await MainActor.run { [weak self] in
                    self?.host?.semanticHostStoreFolderSession(session, for: id)
                }
            }
        )
    }

    private func finished(libraryID: Int64, token: UUID, scope: WorkScope, outcome: SemanticIndexOutcome) {
        guard applies(libraryID: libraryID, token: token, scope: scope) else { return }
        publish(SemanticIndexingStatus(phase: .idle))
        switch outcome {
        case .cancelled:
            didFinishCancelled()
        case .completed:
            systemPauseReason = nil
            systemThrottleReason = nil
            cooperativePauseRequestedByUser = false
            scheduleAutoStartIfNeeded()
        case .indexFailed:
            cooperativePauseRequestedByUser = false
        }
        if runToken == token {
            runScope = nil
            runToken = nil
            runLibraryID = nil
        }
    }

    /// Un rappel ne compte que pour le run courant, sur la bibliothèque affichée et encore listée.
    private func applies(libraryID: Int64, token: UUID, scope: WorkScope) -> Bool {
        guard let host,
              libraryID == host.selectedLibraryID,
              runToken == token,
              runScope === scope,
              host.semanticHostListsLibrary(libraryID)
        else { return false }
        return true
    }

    // MARK: - Démarrage automatique (contrat 044)

    /// Replannifie le délai si les préconditions sont réunies.
    func scheduleAutoStartIfNeeded() {
        cancelAutoStartSchedule()
        guard let host, host.semanticHostIsUsable else { return }
        let policy = loadPolicy()
        guard policy.autoAnalyzeEnabled, !policy.userPaused else { return }
        guard runToken == nil else { return }
        guard let libraryID = host.selectedLibraryID,
              let catalog = host.semanticHostCatalog,
              let library = try? catalog.library(id: libraryID),
              library.state == .online
        else { return }
        guard host.semanticHostModelIsReadyForIndexing else { return }

        let vectorSpace = host.semanticServices.configuration.activeVectorSpace
        let token = UUID()
        autoStartScheduleToken = token
        let delay = testingAutoStartDelay ?? Self.autoStartDelaySeconds
        let clock = self.clock
        // Échéance fixée ici, pas dans la tâche : un temps qui avance avant son premier tour ne la repousse pas.
        let fireDate = clock.now().addingTimeInterval(delay)
        countdown.begin(fireDate: fireDate, clock: clock)

        autoStartTask = Task { @MainActor [weak self] in
            do {
                try await clock.sleep(until: fireDate)
            } catch {
                return
            }
            await self?.autoStartFireIfScheduled(token: token, libraryID: libraryID, vectorSpace: vectorSpace)
        }
    }

    func cancelAutoStartSchedule() {
        autoStartTask?.cancel()
        autoStartTask = nil
        autoStartScheduleToken = nil
        countdown.clear()
    }

    func cancelAutoStartFromUser() {
        var policy = loadPolicy()
        policy.autoAnalyzeEnabled = false
        savePolicy(policy)
        countdown.clear()
        cancelAutoStartSchedule()
    }

    private func autoStartFireIfScheduled(token: UUID, libraryID: Int64, vectorSpace: SemanticVectorSpace) async {
        guard autoStartScheduleToken == token else { return }
        testingAutoStartDidFire = true
        autoStartTask = nil
        autoStartScheduleToken = nil

        let policy = loadPolicy()
        guard policy.autoAnalyzeEnabled, !policy.userPaused else { return }
        guard runToken == nil, let host else { return }
        guard libraryID == host.selectedLibraryID else { return }
        guard let catalog = host.semanticHostCatalog,
              let library = try? catalog.library(id: libraryID),
              library.state == .online
        else { return }
        guard host.semanticHostModelIsReadyForIndexing else { return }
        guard await !BackgroundWorkAdmission.shared.hasHigherPriorityWork() else {
            scheduleAutoStartIfNeeded()
            return
        }

        let hasWork: Bool
        do {
            hasWork = try SemanticIndexingPendingWork.hasPendingEncoding(
                catalog: catalog,
                library: library,
                vectorSpace: vectorSpace
            )
        } catch {
            return
        }
        guard hasWork else { return }
        start(libraryID: libraryID)
    }

    func autoStartCountdownSeconds() -> Int? {
        guard autoStartScheduleToken != nil else { return nil }
        return countdown.secondsRemaining(clock: clock)
    }

    // MARK: - Pause de la personne

    func pause() {
        var policy = loadPolicy()
        guard !policy.userPaused else { return }
        policy.userPaused = true
        policy.userPausedAt = Date()
        savePolicy(policy)
        cancelAutoStartSchedule()
        cancelSystemAutoResume()
        throughput.reset()
        guard runToken != nil else { return }
        cooperativePauseRequestedByUser = true
        Task { await SemanticIndexingCooperativePause.shared.requestPause() }
    }

    func resume() {
        var policy = loadPolicy()
        guard policy.userPaused else { return }
        policy.userPaused = false
        policy.userPausedAt = nil
        savePolicy(policy)
        systemPauseReason = nil
        forceResumeDespiteSystem = false
        SemanticForceResumeHolder.shared.set(false)
        start(clearingUserPause: false)
    }

    func resumeDespiteSystemConditions() {
        guard !loadPolicy().userPaused else { return }
        forceResumeDespiteSystem = true
        SemanticForceResumeHolder.shared.set(true)
        systemPauseReason = nil
        cancelSystemAutoResume()
        start(clearingUserPause: false)
    }

    func requestResumeDespiteSystemConditions() {
        isResumeDespiteSystemConfirmationPresented = true
    }

    func confirmResumeDespiteSystemConditions() {
        isResumeDespiteSystemConfirmationPresented = false
        resumeDespiteSystemConditions()
    }

    func cancelResumeDespiteSystemConfirmation() {
        isResumeDespiteSystemConfirmationPresented = false
    }

    // MARK: - Conditions système

    func startSystemConditionMonitoring() {
        systemMonitorTask?.cancel()
        systemMonitorTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.tickSystemConditions()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    func tickSystemConditions() {
        handleWorkerCapDecision(currentWorkerCapDecision())
    }

    func handleWorkerCapDecision(_ decision: SemanticWorkerCapDecision) {
        lastWorkerCapDecision = decision
        let previousReason = systemThrottleReason
        if decision.shouldPause {
            systemThrottleReason = nil
            if forceResumeDespiteSystem {
                systemThrottleReason = decision.throttleReason
                return
            }
            if runToken != nil {
                Task { await SemanticIndexingCooperativePause.shared.requestPause() }
            } else {
                systemPauseReason = decision.throttleReason
            }
        } else {
            systemThrottleReason = decision.throttleReason
            if runToken == nil {
                systemPauseReason = nil
                scheduleSystemAutoResumeIfNeeded()
            }
        }
        if decision.throttleReason != previousReason {
            forceResumeDespiteSystem = false
            SemanticForceResumeHolder.shared.set(false)
        }
    }

    private func currentWorkerCapDecision() -> SemanticWorkerCapDecision {
        SemanticWorkerCapPolicy.evaluate(
            snapshot: systemConditionMonitoring.snapshot(),
            skipAnalysisOnBattery: loadPolicy().skipAnalysisOnBattery
        )
    }

    private func cancelSystemAutoResume() {
        systemAutoResumeTask?.cancel()
        systemAutoResumeTask = nil
    }

    private func scheduleSystemAutoResumeIfNeeded() {
        cancelSystemAutoResume()
        guard !loadPolicy().userPaused else { return }
        guard systemPauseReason != nil else { return }
        guard runToken == nil else { return }
        guard !currentWorkerCapDecision().shouldPause else { return }
        let delay = testingSystemAutoResumeDelay ?? Self.systemAutoResumeDelaySeconds
        let clock = self.clock
        let target = clock.now().addingTimeInterval(delay)
        systemAutoResumeTask = Task { @MainActor [weak self] in
            try? await clock.sleep(until: target)
            guard let self, !Task.isCancelled else { return }
            self.systemAutoResumeFireIfNeeded()
        }
    }

    private func systemAutoResumeFireIfNeeded() {
        systemAutoResumeTask = nil
        guard !loadPolicy().userPaused else { return }
        guard runToken == nil else { return }
        guard systemPauseReason != nil else { return }
        guard !currentWorkerCapDecision().shouldPause else { return }
        systemPauseReason = nil
        start(clearingUserPause: false)
    }

    private func didFinishCancelled() {
        if cooperativePauseRequestedByUser {
            cooperativePauseRequestedByUser = false
            throughput.reset()
            return
        }
        if let reason = lastWorkerCapDecision?.throttleReason, lastWorkerCapDecision?.shouldPause == true {
            systemPauseReason = reason
            throughput.reset()
            scheduleSystemAutoResumeIfNeeded()
        }
    }
}
