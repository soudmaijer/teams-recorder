import AppKit

enum AppRelaunch {
    /// Passed when the app starts again by itself, so it stays in the menu bar without a window.
    static let backgroundArgument = "--background"

    /// Quits the app and opens `app` again once this process has exited.
    /// With `inBackground`, the app starts again without showing its window, as after an update.
    static func relaunch(_ app: URL = Bundle.main.bundleURL, inBackground: Bool = false) {
        let pid = ProcessInfo.processInfo.processIdentifier
        let arguments = inBackground ? " --args \(backgroundArgument)" : ""
        let script = "while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"\(app.path)\"\(arguments)"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        try? process.run()
        NSApp.terminate(nil)
    }
}
