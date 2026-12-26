import Foundation

/// Handoff keeps the last playback point on the Emby profile so another Loona
/// device can offer to continue the same title.
struct HandoffState: Equatable {
    let itemID: String
    let title: String
    let subtitle: String
    let position: Double
    let duration: Double
    let deviceID: String
    let deviceName: String
    let updatedAt: Date
    let playing: Bool

    var prefs: [String: String] {
        [
            "itemId": itemID,
            "title": title,
            "subtitle": subtitle,
            "position": String(format: "%.2f", position),
            "duration": String(format: "%.2f", duration),
            "deviceId": deviceID,
            "deviceName": deviceName,
            "updatedAt": String(Int64(updatedAt.timeIntervalSince1970 * 1000)),
            "playing": playing ? "true" : "false"
        ]
    }

    static func from(prefs: [String: String]) -> HandoffState? {
        let itemID = (prefs["itemId"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !itemID.isEmpty, let millis = Int64(prefs["updatedAt"] ?? ""), millis > 0 else { return nil }
        let position = max(0, Double(prefs["position"] ?? "") ?? 0)
        let duration = max(0, Double(prefs["duration"] ?? "") ?? 0)
        let name = (prefs["deviceName"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return HandoffState(
            itemID: itemID,
            title: (prefs["title"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            subtitle: (prefs["subtitle"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            position: position,
            duration: duration,
            deviceID: (prefs["deviceId"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            deviceName: name.isEmpty ? "Dispositivo Loona" : name,
            updatedAt: Date(timeIntervalSince1970: Double(millis) / 1000),
            playing: prefs["playing"] == "true"
        )
    }

    var isFinished: Bool { duration > 0 && position >= duration - 20 }

    /// True when this handoff comes from another device and is still fresh.
    func isActive(currentDeviceID: String, now: Date = Date(), maxAge: TimeInterval = 12 * 3600) -> Bool {
        guard !itemID.isEmpty, !deviceID.isEmpty, deviceID != currentDeviceID else { return false }
        let age = now.timeIntervalSince(updatedAt)
        if age > maxAge { return false }
        // Ignore far-future timestamps caused by a wrong device clock.
        if age < -3600 { return false }
        return !isFinished
    }

    var positionLabel: String { HandoffIdentity.clock(position) }
}

enum HandoffIdentity {
    static let path = "DisplayPreferences/loona-handoff"
    static let preferenceID = "loona-handoff"

    static var deviceID: String {
        let defaults = UserDefaults.standard
        if let saved = defaults.string(forKey: "handoffDeviceId"), !saved.isEmpty { return saved }
        let fresh = UUID().uuidString
        defaults.set(fresh, forKey: "handoffDeviceId")
        return fresh
    }

    static var deviceName: String {
        let host = Host.current().localizedName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !host.isEmpty && host.lowercased() != "localhost" { return host }
        return "Mac"
    }

    static func clock(_ seconds: Double) -> String {
        let total = seconds.isFinite && seconds > 0 ? Int(seconds) : 0
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
