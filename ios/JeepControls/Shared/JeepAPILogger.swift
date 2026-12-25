import Foundation

/// In-memory diagnostics. Only static event messages are accepted, so account
/// identifiers, server bodies, tokens and coordinates cannot be interpolated.
actor JeepAPILogger {
    static let shared = JeepAPILogger()
    private var lines: [String] = []
    private var probes: [String] = []
    private let maxLines = 300

    init() { Self.removeLegacyFiles() }

    private static func removeLegacyFiles() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        for name in ["jeep-log.txt", "probe.txt"] {
            try? FileManager.default.removeItem(at: docs.appendingPathComponent(name))
        }
    }

    func log(_ event: StaticString) {
        lines.append("[\(DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium))] \(event)")
        if lines.count > maxLines { lines.removeFirst(lines.count - maxLines) }
    }

    func probe(_ event: StaticString) {
        probes.append(String(describing: event))
        if probes.count > maxLines { probes.removeFirst(probes.count - maxLines) }
    }

    func allLines() -> String { (lines + probes).joined(separator: "\n") }
    func clear() { lines.removeAll(); probes.removeAll() }
    func purge() { clear(); Self.removeLegacyFiles() }
}
