import AppKit

// SwiftTerm reads debugging switches from the environment (SWIFTTERM_MOUSE_LOG logs mouse input,
// SWIFTTERM_PROFILE profiles, others change the renderer). `launchctl setenv` or whatever launched
// Rabbit could set them, so they're cleared before anything else runs.
for name in ProcessInfo.processInfo.environment.keys where name.hasPrefix("SWIFTTERM_") {
    unsetenv(name)
}

// Rabbit is a regular app: a Dock icon (with the running dot), a menu bar item and the drop-down.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let appDelegate = AppDelegate()
    app.delegate = appDelegate
    app.setActivationPolicy(.regular)
    app.run()
}
