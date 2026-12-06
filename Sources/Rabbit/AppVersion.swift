import Foundation

/// The version stamped into Info.plist by Support/scripts/build-app.sh.
/// A plain `swift run` has no bundle Info.plist, so it reports a development build.
enum AppVersion {
    static var version: String? {
        let value = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        return (value == nil || value == "0.0.0") ? nil : value
    }

    static var revision: String? {
        Bundle.main.infoDictionary?["RabbitSourceRevision"] as? String
    }

    /// e.g. "Rabbit 0.32.0" or "Rabbit (development build)"
    static var display: String {
        guard let version else { return "Rabbit (development build)" }
        return "Rabbit \(version)"
    }
}
