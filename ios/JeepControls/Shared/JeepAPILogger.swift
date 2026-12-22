import Foundation

actor JeepAPILogger {
    static let shared = JeepAPILogger()

    private var lines: [String] = []
    private let maxLines = 300

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("jeep-log.txt")
    }

    func log(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        lines.append("[\(timestamp)] \(message)")
        if lines.count > maxLines {
            lines.removeFirst(lines.count - maxLines)
        }
        flush()
    }

    func allLines() -> String {
        lines.joined(separator: "\n")
    }

    func clear() {
        lines.removeAll()
        flush()
    }

    /// Append-only side channel used by the endpoint probe, because the main log
    /// is cleared on every refresh.
    /// Maximum probe file size (1 MB) before rotation.
    private static let maxProbeBytes = 1_048_576

    func probe(_ message: String) {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = dir.appendingPathComponent("probe.txt")
        let line = "\(Date().timeIntervalSince1970) \(message)\n"
        
        // Rotate if file exceeds max size
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? Int, size > Self.maxProbeBytes {
            try? FileManager.default.removeItem(at: url)
        }
        
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
        excludeFromBackup(at: url)
    }

    /// The log holds VIN, coordinates and command outcomes. Keep it out of
    /// iCloud/iTunes backups so vehicle data does not travel off the device.
    private func excludeFromBackup() {
        excludeFromBackup(at: fileURL)
    }

    private func excludeFromBackup(at url: URL) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var target = url
        try? target.setResourceValues(values)
    }

    private func flush() {
        let text = lines.isEmpty ? "(no log entries)\n" : lines.joined(separator: "\n")
        try? text.write(to: fileURL, atomically: true, encoding: .utf8)
        excludeFromBackup()
    }
}
