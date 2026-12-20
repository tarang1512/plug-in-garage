import AppIntents
import WidgetKit

/// AppEnum is required for widget buttons — a raw String parameter
/// leaves the intent unresolved and Button(intent:) silently does nothing.
enum JeepActionEnum: String, AppEnum {
    case lock, unlock, start, stop, panic
    case hvacOn, hvacOff
    case liftgateUnlock, trunkUnlock
    case preconditionOn, vent

    nonisolated(unsafe) static var typeDisplayRepresentation: TypeDisplayRepresentation = "Vehicle Action"

    nonisolated(unsafe) static var caseDisplayRepresentations: [JeepActionEnum: DisplayRepresentation] = [
        .lock: "Lock",
        .unlock: "Unlock",
        .start: "Start",
        .stop: "Stop",
        .panic: "Panic",
        .hvacOn: "Climate On",
        .hvacOff: "Climate Off",
        .liftgateUnlock: "Liftgate",
        .trunkUnlock: "Trunk",
        .preconditionOn: "Precondition",
        .vent: "Vent",
    ]

    var action: JeepAction {
        switch self {
        case .lock: return .lock
        case .unlock: return .unlock
        case .start: return .start
        case .stop: return .stop
        case .panic: return .panic
        case .hvacOn: return .hvacOn
        case .hvacOff: return .hvacOff
        case .liftgateUnlock: return .liftgateUnlock
        case .trunkUnlock: return .trunkUnlock
        case .preconditionOn: return .preconditionOn
        case .vent: return .vent
        }
    }

    init(_ action: JeepAction) {
        switch action {
        case .lock: self = .lock
        case .unlock: self = .unlock
        case .start: self = .start
        case .stop: self = .stop
        case .panic: self = .panic
        case .hvacOn: self = .hvacOn
        case .hvacOff: self = .hvacOff
        case .liftgateUnlock: self = .liftgateUnlock
        case .trunkUnlock: self = .trunkUnlock
        case .preconditionOn: self = .preconditionOn
        case .vent: self = .vent
        }
    }
}

struct JeepControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Control Vehicle"
    static let description = IntentDescription("Lock, unlock, or remote start your vehicle.")

    /// Widget buttons must run without foregrounding the app.
    static let openAppWhenRun: Bool = false

    /// Short timeout so iOS doesn't kill the widget interaction.
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Action")
    var action: JeepActionEnum

    init() {
        self.action = .lock
    }

    init(action: JeepAction) {
        self.action = JeepActionEnum(action)
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        do {
            _ = try await JeepAPI.shared.send(action: action.action)
            // Ask WidgetKit to reload; the widget's own provider refetches.
            WidgetCenter.shared.reloadAllTimelines()
            return .result(dialog: "\(action.action.title) sent")
        } catch {
            return .result(dialog: "Failed: \(error.localizedDescription)")
        }
    }
}
