import CullingCore
import SwiftUI

/// Identifiants stables du bloc de décision, partagés par une photo et par un groupe.
enum DecisionCommandID {
    static let panel = "decision-panel"
    static let state = "decision-state"
    static let bar = "decision-command-bar"
    static let rating = "decision-rating-slot"
    static let clearRating = "decision-rating-clear"
    static let releaseRating = "decision-rating-release"
    static let provenance = "decision-rating-provenance"
    static let fileWriteState = "decision-file-write-state"
    static let fileWrite = "decision-file-write"
    static let fileRestore = "decision-file-restore"
    static let fileGrant = "decision-file-grant"
    static let advance = "decision-advance"

    static func star(_ rank: Int) -> String { "decision-rating-star-\(rank)" }
    static let activeMark = "decision-active-mark"

    static func choice(_ action: DecisionAction) -> String {
        switch action {
        case .keep: return "decision-choice-keep"
        case .maybe: return "decision-choice-maybe"
        case .reject: return "decision-choice-reject"
        case .clear: return "decision-choice-clear"
        }
    }
}

/// Textes de la rangée de note (`contracts/notation.md`).
enum DecisionRatingCopy {
    static let starCount = 5
    static let help =
        "Note personnelle de 1 à 5. Elle ne change pas la décision. Un JPEG pris en charge est écrit dès que le dossier est autorisé, y compris par le choix accepté pour ce dossier. Un groupe, un format refusé et la reprise de la note n'écrivent pas. Raccourcis 1 à 5, 0 pour Sans note."
    static let clearLabel = "Sans note, raccourci 0"
    static let releaseLabel = "Reprendre la note du fichier"
    static let releaseHelp = "Abandonne la note enregistrée dans Culling et affiche la note des métadonnées. Aucun fichier n'est modifié."

    static func starLabel(_ rank: Int) -> String {
        rank == 1 ? "Noter 1 étoile" : "Noter \(rank) étoiles"
    }

    static func state(_ stars: Int?) -> String {
        switch stars {
        case nil: return "Sans note"
        case 1?: return "1 étoile"
        default: return "\(stars!) étoiles"
        }
    }

    /// Valeur annoncée du groupe : « Sans note » ou « n étoiles sur 5 ».
    static func announced(_ stars: Int?) -> String {
        switch stars {
        case nil: return "Sans note"
        default: return "\(stars!) étoiles sur 5"
        }
    }
}

enum FileWriteCopy {
    static let local = "Note enregistrée dans Culling"
    static let pending = "Écriture en attente"
    static let verified = "Écriture vérifiée"
    static let writeButton = "Écrire dans le fichier"
    static let restoreButton = "Annuler l'écriture"
    static let grantButton = "Autoriser l'écriture dans ce dossier"
    static let writeHelp = "Écrit la note enregistrée dans Culling dans ce JPEG. Une photo à la fois. Aucun autre format. Aucun fichier n'est créé à côté de la photo."
    static let grantHelp = "Choix distinct du parcours en lecture. Le signet déjà enregistré n'est pas transformé. Le dossier doit être celui déjà ajouté."
    static let restoreHelp = "Remet les octets d'avant cette écriture si le fichier est encore celui qui a été écrit. Une modification externe est conservée, ainsi que la sauvegarde."
    static let refusedFormat = "Ce format est refusé."
    static let needGrant = "L'écriture demande un choix de dossier distinct."

    static func failed(_ reason: FileWriteFailure) -> String {
        switch reason {
        case .formatRefused: return "Format refusé."
        case .externalChange: return "Le fichier a changé. La sauvegarde est conservée."
        case .preservation: return "La vérification a échoué."
        case .unreadable: return "Lecture impossible."
        case .interrupted: return "Écriture interrompue."
        case .access: return "Accès en écriture manquant."
        }
    }

    /// `localStars` et `localClear` sont la note de Culling, pas celle du fichier.
    /// `photoSize` et `photoMTime` viennent du catalogue déjà chargé. Aucun fichier n'est relu ici.
    static func caption(
        _ record: FileWriteRecord?, localStars: Int? = nil, localClear: Bool = false,
        photoSize: Int64? = nil, photoMTime: TimeInterval? = nil
    ) -> String {
        guard let record else { return local }
        switch record.kind {
        case .local: return local
        case .pending: return pending
        case .verified:
            return verifiedLine(
                record, localStars: localStars, localClear: localClear,
                photoSize: photoSize, photoMTime: photoMTime
            )
        case .failed:
            return "Conflit ou échec. \(failed(record.failureReason ?? .unreadable))"
        }
    }

    static func writtenValue(_ record: FileWriteRecord) -> String {
        if record.requestedClear || record.stars == nil { return "Sans note écrit dans le fichier." }
        let n = record.stars ?? 0
        return n == 1 ? "1 étoile écrite dans le fichier." : "\(n) étoiles écrites dans le fichier."
    }

    private static func verifiedLine(
        _ record: FileWriteRecord, localStars: Int?, localClear: Bool,
        photoSize: Int64?, photoMTime: TimeInterval?
    ) -> String {
        var parts = [writtenValue(record)]
        if let ecart = ecart(record, stars: localStars, clear: localClear) {
            parts.append(ecart)
        }
        if stale(record, photoSize: photoSize, photoMTime: photoMTime) {
            parts.append(
                record.adoptedSize == nil
                    ? "L'état du fichier n'est pas confirmé."
                    : "Le fichier a changé depuis cette écriture."
            )
        }
        return parts.joined(separator: " ")
    }

    /// Trois faits locaux, jamais confondus. Une valeur présente l'emporte sur un effacement résiduel.
    /// Aucune branche ne change `kind` : l'égalité n'est pas une vérification.
    private static func ecart(_ record: FileWriteRecord, stars: Int?, clear: Bool) -> String? {
        let ecritEfface = record.requestedClear || record.stars == nil
        if let stars {
            if ecritEfface || stars != record.stars { return "La note de Culling est différente." }
            return nil
        }
        if clear {
            return ecritEfface ? nil : "La note de Culling est un effacement."
        }
        return "Culling n'a pas d'intention."
    }

    /// Une seconde d'écart, comme la comparaison déjà utilisée pour les indicateurs.
    private static func stale(_ record: FileWriteRecord, photoSize: Int64?, photoMTime: TimeInterval?) -> Bool {
        guard let size = record.adoptedSize, let nanos = record.adoptedMTimeNs,
              let photoSize, let photoMTime else { return true }
        let mtime = Double(nanos) / 1_000_000_000
        return size != photoSize || abs(mtime - photoMTime) >= 1
    }
}

enum DecisionChoiceCopy {
    static let selected = "Sélectionné"
    static let notSelected = "Non sélectionné"

    static func accessibilityLabel(for action: DecisionAction) -> String {
        switch action {
        case .reject:
            return "Rejeter, raccourci X. Ne supprime pas la photo."
        case .clear:
            return "Sans décision, raccourci U"
        default:
            return "\(action.label), raccourci \(action.shortcut)"
        }
    }

    static func help(for action: DecisionAction) -> String {
        switch action {
        case .reject:
            return "Rejeter (X). Ne supprime pas la photo."
        default:
            return "\(action.label) (\(action.shortcut))"
        }
    }
}

/// Ce qui distingue le bouton actif sans s'en remettre à la seule teinte :
/// un contour plus épais, une barre, un libellé plus fort.
struct DecisionChoiceStyle: Equatable {
    var borderWidth: CGFloat
    var markHeight: CGFloat
    var emphasizesLabel: Bool

    static func resolve(
        isActive: Bool, increasedContrast: Bool, differentiateWithoutColor: Bool
    ) -> DecisionChoiceStyle {
        let idleBorder: CGFloat = increasedContrast ? 1.5 : 1
        guard isActive else {
            return DecisionChoiceStyle(borderWidth: idleBorder, markHeight: 0, emphasizesLabel: false)
        }
        let mark: CGFloat
        if differentiateWithoutColor {
            mark = 8
        } else if increasedContrast {
            mark = 6
        } else {
            mark = 4
        }
        let border: CGFloat = (increasedContrast || differentiateWithoutColor) ? 3 : 2.5
        return DecisionChoiceStyle(borderWidth: border, markHeight: mark, emphasizesLabel: true)
    }
}

/// Permet aux tests d'appliquer contraste renforcé et différenciation sans couleur.
/// `nil` : on suit le réglage du système.
struct DecisionAccessibilityOverride: Equatable {
    var increasedContrast: Bool?
    var differentiateWithoutColor: Bool?
}

private struct DecisionAccessibilityOverrideKey: EnvironmentKey {
    static let defaultValue = DecisionAccessibilityOverride()
}

extension EnvironmentValues {
    var decisionAccessibilityOverride: DecisionAccessibilityOverride {
        get { self[DecisionAccessibilityOverrideKey.self] }
        set { self[DecisionAccessibilityOverrideKey.self] = newValue }
    }
}

enum DecisionChoiceMetrics {
    /// Le texte suit le réglage de taille, puis se resserre dans la largeur de la colonne.
    static func scale(for size: DynamicTypeSize) -> CGFloat {
        switch size {
        case .xSmall: return 0.85
        case .small: return 0.92
        case .medium: return 0.96
        case .large: return 1
        case .xLarge: return 1.12
        case .xxLarge: return 1.24
        case .xxxLarge: return 1.36
        case .accessibility1: return 1.5
        case .accessibility2: return 1.68
        case .accessibility3: return 1.86
        case .accessibility4: return 2.04
        case .accessibility5: return 2.22
        @unknown default: return 1
        }
    }

    /// Gras d'accessibilité : tous les libellés passent en gras. Sinon, seul l'actif est renforcé.
    static func labelWeight(active: Bool, boldText: Bool) -> Font.Weight {
        if boldText { return .bold }
        return active ? .semibold : .medium
    }
}

/// Trois grands boutons de même largeur, emplacement des étoiles, puis « Sans décision ».
/// Aucune de ces vues n'écrit autre chose que l'action de décision qu'on lui donne.
struct DecisionCommandBar: View {
    var active: PhotoDecision?
    var clearSelected: Bool
    var commandsEnabled: Bool
    var clearEnabled: Bool
    var perform: (DecisionAction) -> Void
    var rating: PhotoRating? = nil
    var ratingMixed = false
    var ratingCaption = "Sans note"
    var ratingEnabled = false
    var rate: (PhotoRating?) -> Void = { _ in }
    var clearHighlighted = false
    var releaseEnabled = false
    var release: () -> Void = {}
    var showsFileWrite = false
    var fileWriteCaption = ""
    var fileWriteEnabled = false
    var fileWrite: () -> Void = {}
    var fileRestoreEnabled = false
    var fileRestore: () -> Void = {}
    var fileGrantVisible = false
    var fileGrant: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(DecisionAction.primaryChoices, id: \.self) { action in
                    DecisionChoiceCard(
                        action: action,
                        isActive: action.decision == active,
                        isEnabled: commandsEnabled,
                        perform: { perform(action) }
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            DecisionRatingRow(
                rating: rating, mixed: ratingMixed, caption: ratingCaption,
                enabled: ratingEnabled, clearHighlighted: clearHighlighted, rate: rate,
                releaseEnabled: releaseEnabled, release: release
            )
            if showsFileWrite {
                FileWriteRow(
                    caption: fileWriteCaption, writeEnabled: fileWriteEnabled, write: fileWrite,
                    restoreEnabled: fileRestoreEnabled, restore: fileRestore,
                    grantVisible: fileGrantVisible, grant: fileGrant
                )
            }
            DecisionClearCommand(
                isSelected: clearSelected,
                isEnabled: clearEnabled,
                perform: { perform(.clear) }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(name: DecisionCommandID.bar))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(DecisionCommandID.bar)
    }
}

/// Cinq étoiles et « Sans note ». Les boutons ne prennent pas le focus.
/// Le groupe lui-même n'est pas un bouton : ce sont les étoiles et l'effacement.
private struct DecisionRatingRow: View {
    var rating: PhotoRating?
    var mixed: Bool
    var caption: String
    var enabled: Bool
    var clearHighlighted: Bool
    var rate: (PhotoRating?) -> Void
    var releaseEnabled: Bool
    var release: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicType

    private var shown: PhotoRating? { mixed ? nil : rating }
    private var absenceIsTheChoice: Bool { enabled && !mixed && clearHighlighted }
    private var spoken: String { mixed ? caption : DecisionRatingCopy.state(shown?.value) }
    private var announced: String { mixed ? caption : DecisionRatingCopy.announced(shown?.value) }

    private var starSize: CGFloat {
        15 * min(DecisionChoiceMetrics.scale(for: dynamicType), 1.35)
    }

    private var captionSize: CGFloat {
        11 * min(DecisionChoiceMetrics.scale(for: dynamicType), 1.55)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                ForEach(1 ... DecisionRatingCopy.starCount, id: \.self) { rank in
                    starButton(rank)
                }
            }
            Text(caption)
                .font(.system(size: captionSize, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .background(LayoutMarker(name: DecisionCommandID.provenance, label: caption))
            clearButton
            if releaseEnabled {
                Button(action: release) {
                    Text(DecisionRatingCopy.releaseLabel)
                        .font(.system(size: captionSize, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .background(LayoutMarker(
                    name: DecisionCommandID.releaseRating,
                    label: DecisionRatingCopy.releaseLabel,
                    enabled: true
                ))
                .accessibilityIdentifier(DecisionCommandID.releaseRating)
                .accessibilityLabel(DecisionRatingCopy.releaseLabel)
                .help(DecisionRatingCopy.releaseHelp)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.vertical, 8)
        .padding(.horizontal, 8)
        .background(LayoutMarker(
            name: DecisionCommandID.rating, label: spoken, value: announced, enabled: enabled
        ))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Theme.separator, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
        .accessibilityValue(announced)
        .accessibilityIdentifier(DecisionCommandID.rating)
        .help(DecisionRatingCopy.help)
        .opacity(enabled ? 1 : 0.45)
    }

    private func starButton(_ rank: Int) -> some View {
        let filled = !mixed && (shown?.value ?? 0) >= rank
        let selected = !mixed && shown?.value == rank
        return Button {
            if let stars = PhotoRating(rank) { rate(stars) }
        } label: {
            Image(systemName: filled ? "star.fill" : "star")
                .font(.system(size: starSize, weight: selected ? .bold : .regular))
                .foregroundStyle(filled ? Theme.copper : Theme.textTertiary)
                .frame(width: starSize + 6, height: starSize + 8)
                .overlay(alignment: .bottom) {
                    if selected {
                        Capsule().fill(Theme.textPrimary).frame(height: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!enabled)
        .background(LayoutMarker(
            name: DecisionCommandID.star(rank),
            label: DecisionRatingCopy.starLabel(rank),
            value: selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: enabled
        ))
        .accessibilityIdentifier(DecisionCommandID.star(rank))
        .accessibilityLabel(DecisionRatingCopy.starLabel(rank))
        .accessibilityValue(selected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(DecisionRatingCopy.starLabel(rank))
    }

    private var clearButton: some View {
        Button { rate(nil) } label: {
            Text("Sans note")
                .font(.system(size: captionSize, weight: absenceIsTheChoice ? .semibold : .regular))
                .foregroundStyle(absenceIsTheChoice ? Theme.textPrimary : Theme.textTertiary)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) {
                    if absenceIsTheChoice {
                        Capsule().fill(Theme.textPrimary).frame(width: 28, height: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!enabled)
        .background(LayoutMarker(
            name: DecisionCommandID.clearRating,
            label: DecisionRatingCopy.clearLabel,
            value: absenceIsTheChoice ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: enabled
        ))
        .accessibilityIdentifier(DecisionCommandID.clearRating)
        .accessibilityLabel(DecisionRatingCopy.clearLabel)
        .accessibilityValue(absenceIsTheChoice ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(absenceIsTheChoice ? .isSelected : [])
        .help("Sans note (0)")
    }
}

private struct FileWriteRow: View {
    var caption: String
    var writeEnabled: Bool
    var write: () -> Void
    var restoreEnabled: Bool
    var restore: () -> Void
    var grantVisible: Bool
    var grant: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(caption)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(DecisionCommandID.fileWriteState)
            HStack(spacing: 8) {
                if grantVisible {
                    Button(FileWriteCopy.grantButton, action: grant)
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .focusable(false)
                        .help(FileWriteCopy.grantHelp)
                        .accessibilityIdentifier(DecisionCommandID.fileGrant)
                }
                Button(FileWriteCopy.writeButton, action: write)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(writeEnabled ? Theme.textPrimary : Theme.textTertiary)
                    .focusable(false)
                    .disabled(!writeEnabled)
                    .help(FileWriteCopy.writeHelp)
                    .accessibilityIdentifier(DecisionCommandID.fileWrite)
                Button(FileWriteCopy.restoreButton, action: restore)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(restoreEnabled ? Theme.textPrimary : Theme.textTertiary)
                    .focusable(false)
                    .disabled(!restoreEnabled)
                    .help(FileWriteCopy.restoreHelp)
                    .accessibilityIdentifier(DecisionCommandID.fileRestore)
            }
        }
    }
}

private struct DecisionChoiceCard: View {
    let action: DecisionAction
    let isActive: Bool
    let isEnabled: Bool
    let perform: () -> Void

    @State private var hovered = false
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.legibilityWeight) private var legibility
    @Environment(\.decisionAccessibilityOverride) private var accessibilityOverride

    private var increasedContrast: Bool {
        accessibilityOverride.increasedContrast ?? (contrast == .increased)
    }

    private var differentiateWithoutColor: Bool {
        accessibilityOverride.differentiateWithoutColor ?? differentiate
    }

    private var style: DecisionChoiceStyle {
        DecisionChoiceStyle.resolve(
            isActive: isActive,
            increasedContrast: increasedContrast,
            differentiateWithoutColor: differentiateWithoutColor
        )
    }

    /// Même réserve sur les trois cartes, pour que la barre active ne les décale pas.
    private var reservedMark: CGFloat {
        DecisionChoiceStyle.resolve(
            isActive: true,
            increasedContrast: increasedContrast,
            differentiateWithoutColor: differentiateWithoutColor
        ).markHeight
    }

    private var typeScale: CGFloat { DecisionChoiceMetrics.scale(for: dynamicType) }
    private var labelSize: CGFloat { 12.5 * min(typeScale, 1.35) }
    private var iconSize: CGFloat { 20 * min(typeScale, 1.2) }
    private var shortcutSize: CGFloat { min(11, 9.5 * min(typeScale, 1.15)) }
    private var rowHeight: CGFloat { (72 + reservedMark) * min(typeScale, 1.25) }

    private var tint: Color {
        guard let decision = action.decision else { return Theme.textSecondary }
        return Theme.decisionTint(decision)
    }

    var body: some View {
        Button(action: perform) {
            VStack(spacing: 5) {
                Image(systemName: action.symbol)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(height: iconSize + 2)
                    .accessibilityHidden(true)
                Text(action.label)
                    .font(.system(
                        size: labelSize,
                        weight: DecisionChoiceMetrics.labelWeight(active: isActive, boldText: legibility == .bold)
                    ))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .allowsTightening(true)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 5)
            .padding(.top, 16)
            .padding(.bottom, 8 + reservedMark)
            .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .top)
            .background { cardFill }
            .overlay { cardBorder }
            .overlay(alignment: .topTrailing) {
                Text(action.shortcut)
                    .font(.system(size: shortcutSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(hovered ? Theme.textPrimary : Theme.textTertiary)
                    .padding(6)
                    .accessibilityHidden(true)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .focusable(false)
        .onHover { hovered = $0 }
        .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .top)
        .background(LayoutMarker(
            name: DecisionCommandID.choice(action),
            label: DecisionChoiceCopy.accessibilityLabel(for: action),
            value: isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
            enabled: isEnabled
        ))
        .overlay(alignment: .bottom) { activeMark }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(DecisionChoiceCopy.accessibilityLabel(for: action))
        .accessibilityValue(isActive ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier(DecisionCommandID.choice(action))
        .help(DecisionChoiceCopy.help(for: action))
    }

    private var cardFill: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.card)
            if isActive {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(increasedContrast ? 0.4 : 0.26))
            } else if hovered && isEnabled {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            }
        }
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(isActive ? tint : (increasedContrast ? Theme.textSecondary : Theme.separator), lineWidth: style.borderWidth)
    }

    @ViewBuilder
    private var activeMark: some View {
        if style.markHeight > 0 {
            ZStack {
                Capsule().fill(Theme.textPrimary)
                LayoutMarker(name: DecisionCommandID.activeMark)
            }
            .frame(maxWidth: .infinity)
            .frame(height: style.markHeight)
            .padding(.horizontal, 14)
            .padding(.bottom, 7)
            .accessibilityIdentifier(DecisionCommandID.activeMark)
        }
    }
}

/// Commande secondaire. Le U reste affiché : le raccourci ne dépend pas du survol.
private struct DecisionClearCommand: View {
    let isSelected: Bool
    let isEnabled: Bool
    let perform: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.legibilityWeight) private var legibility
    @Environment(\.decisionAccessibilityOverride) private var accessibilityOverride

    private var increasedContrast: Bool {
        accessibilityOverride.increasedContrast ?? (contrast == .increased)
    }

    private var differentiateWithoutColor: Bool {
        accessibilityOverride.differentiateWithoutColor ?? differentiate
    }

    private var style: DecisionChoiceStyle {
        DecisionChoiceStyle.resolve(
            isActive: isSelected,
            increasedContrast: increasedContrast,
            differentiateWithoutColor: differentiateWithoutColor
        )
    }

    private var reservedMark: CGFloat {
        DecisionChoiceStyle.resolve(
            isActive: true,
            increasedContrast: increasedContrast,
            differentiateWithoutColor: differentiateWithoutColor
        ).markHeight
    }

    private var labelSize: CGFloat {
        12 * min(DecisionChoiceMetrics.scale(for: dynamicType), 1.55)
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: perform) {
                HStack(spacing: 8) {
                    Image(systemName: DecisionAction.clear.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .accessibilityHidden(true)
                    Text(DecisionAction.clear.label)
                        .font(.system(
                            size: labelSize,
                            weight: DecisionChoiceMetrics.labelWeight(active: isSelected, boldText: legibility == .bold)
                        ))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .allowsTightening(true)
                    Text(DecisionAction.clear.shortcut)
                        .font(.system(size: min(12, labelSize), weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Theme.textSecondary, lineWidth: increasedContrast ? 1.5 : 1)
                        )
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 6 + reservedMark)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isSelected ? Theme.card : Color.clear)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(
                            isSelected ? Theme.textPrimary : (increasedContrast ? Theme.textSecondary : Theme.separator),
                            lineWidth: style.borderWidth
                        )
                }
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.72)
            .focusable(false)
            .background(LayoutMarker(
                name: DecisionCommandID.choice(.clear),
                label: DecisionChoiceCopy.accessibilityLabel(for: .clear),
                value: isSelected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected,
                enabled: isEnabled
            ))
            .overlay(alignment: .bottom) {
                if style.markHeight > 0 {
                    ZStack {
                        Capsule().fill(Theme.textPrimary)
                        LayoutMarker(name: DecisionCommandID.activeMark)
                    }
                    .frame(width: 36, height: style.markHeight)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier(DecisionCommandID.activeMark)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(DecisionChoiceCopy.accessibilityLabel(for: .clear))
            .accessibilityValue(isSelected ? DecisionChoiceCopy.selected : DecisionChoiceCopy.notSelected)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier(DecisionCommandID.choice(.clear))
            .help(DecisionChoiceCopy.help(for: .clear))
            Spacer(minLength: 0)
        }
    }
}
