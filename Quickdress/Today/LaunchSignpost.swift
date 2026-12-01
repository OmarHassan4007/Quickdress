import os

/// Times launch to the first outfit on screen (NFR-01: under 2 seconds).
/// Open Instruments > os_signpost and look for "LaunchToOutfit" in the subsystem below.
@MainActor
enum LaunchSignpost {
    private static let signposter = OSSignposter(subsystem: "com.quickdress.app", category: "launch")
    private static var state: OSSignpostIntervalState?

    /// Called first thing in `QuickdressApp.init`.
    static func begin() {
        state = signposter.beginInterval("LaunchToOutfit")
    }

    /// Called when the first outfit comes back. Later calls do nothing.
    static func end() {
        guard let state else { return }
        signposter.endInterval("LaunchToOutfit", state)
        self.state = nil
    }
}
