import CullingCore

// Slice 081 : intentions et textes du filtre par date (`specs/081-filtre-date/spec.md`, FR-003, FR-006, FR-011).
// L'observation des jours est dans `CaptureDayFilterSource` ; `AppModel` ne garde que l'abonnement et le passage des
// jours à la projection.
extension AppModel {
    var isObservingCaptureDays: Bool { captureDaySource.isObserving }

    /// La sous-partie « Date » du panneau est visible : les jours de la vue sont lus pour ouvrir « Du » et « Au ».
    func requestCaptureDaysForPanel() {
        guard filterPanelModel.isPresent, !captureDaysRequestedByPanel else { return }
        captureDaysRequestedByPanel = true
        syncCaptureDayObservation()
    }

    func setDraftCaptureFrom(_ day: CaptureDay?) {
        filterPanelModel.edit { $0.captureFrom = day }
        syncCaptureDayObservation()
    }

    func setDraftCaptureTo(_ day: CaptureDay?) {
        filterPanelModel.edit { $0.captureTo = day }
        syncCaptureDayObservation()
    }

    /// Jours d'ouverture de « Du » et de « Au » : premier et dernier jour daté de la vue, sinon aujourd'hui (Q1).
    var captureDayOpening: (first: CaptureDay, last: CaptureDay) {
        let today = CaptureDayCalendar.today()
        return (captureDayStats?.first ?? today, captureDayStats?.last ?? today)
    }

    /// « 312 photos sans date de prise de vue, exclues (dont 58 852 pas encore lues) » : seulement quand la date de la
    /// barre est posée et que des photos de la vue n'ont pas de jour.
    var captureDayExclusionText: String? {
        guard filterBar.filters.captureDays != nil, let stats = captureDayStats else { return nil }
        return FilterDateText.exclusion(
            undated: stats.undated, unread: stats.unread, folderPartial: stats.folderPartial
        )
    }
}
