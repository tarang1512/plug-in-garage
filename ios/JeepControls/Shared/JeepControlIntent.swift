import AppIntents
import WidgetKit

/// AppEnum is required for widget buttons — a raw String parameter
/// leaves the intent unresolved and Button(intent:) silently does nothing.
enum JeepActionEnum: String, AppEnum {
    case lock, unlock, start, stop, panic
    case hvacOn, hvacOff
    case liftgateUnlock, trunkUnlock
    case preconditionOn, vent

    nonisolated static let typeDisplayRepresentation: TypeDisplayRepresentation = "Vehicle Action"

    nonisolated static let caseDisplayRepresentations: [JeepActionEnum: DisplayRepresentation] = [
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

    /// Face ID / device passcode is required before any vehicle command,
    /// even from the lock-screen widget. Without this, anyone holding an
    /// unlocked phone could fire a remote command.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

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
            // Skip the 40s poll: widget intents have ~30s, and the user gets
            // the verification banner from the app on the next refresh.
            _ = try await JeepAPI.shared.send(action: action.action, awaitConfirmation: false)
            WidgetCenter.shared.reloadAllTimelines()
            return .result(dialog: "\(action.action.title) sent — open the app to confirm.")
        } catch {
            return .result(dialog: "Failed: \(error.localizedDescription)")
        }
    }
}
