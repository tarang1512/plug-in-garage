import WidgetKit
import SwiftUI
import AppIntents

struct JeepLockScreenWidget: Widget {
    let kind: String = "JeepLockScreenWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: JeepProvider()) { entry in
            JeepLockScreenWidgetView(entry: entry)
        }
        .configurationDisplayName("Jeep Lock Screen")
        .description("Quick lock/unlock/start from the lock screen.")
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct JeepLockScreenWidgetView: View {
    var entry: JeepEntry

    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .accessoryInline:
            HStack(spacing: 8) {
                Button(intent: JeepControlIntent(action: .lock)) {
                    Image(systemName: "lock.fill")
                }
                Button(intent: JeepControlIntent(action: .unlock)) {
                    Image(systemName: "lock.open.fill")
                }
                Button(intent: JeepControlIntent(action: .start)) {
                    Image(systemName: "fanblades.fill")
                }
            }
        case .accessoryCircular:
            VStack(spacing: 2) {
                Image(systemName: entry.isLocked == true ? "lock.fill" : "lock.open")
                    .font(.title3)
                Text(entry.lastUpdate)
                    .font(.system(size: 8))
                    .minimumScaleFactor(0.5)
            }
        case .accessoryRectangular:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.isLocked == true ? "Locked" : (entry.isLocked == false ? "Unlocked" : "--"))
                        .font(.headline)
                    Text(entry.engineRunning == true ? "Running" : (entry.engineRunning == false ? "Off" : "--"))
                        .font(.caption)
                }
                Spacer()
                Button(intent: JeepControlIntent(action: .lock)) {
                    Image(systemName: "lock.fill")
                }
                Button(intent: JeepControlIntent(action: .unlock)) {
                    Image(systemName: "lock.open.fill")
                }
                Button(intent: JeepControlIntent(action: .start)) {
                    Image(systemName: "fanblades.fill")
                }
            }
        default:
            Text("Jeep")
        }
    }
}
