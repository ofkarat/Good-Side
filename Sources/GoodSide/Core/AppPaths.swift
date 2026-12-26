// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// GOODSIDE_DRY_RUN=1: every step runs, but instead of touching the Mac the log says what would have happened.
enum DryRun {
    private static let environment = ProcessInfo.processInfo.environment
    static let isOn = environment["GOODSIDE_DRY_RUN"] == "1"

    /// Only with GOODSIDE_DRY_RUN=1: a stand-in for /Applications.
    static let applicationsFolder: URL? = isOn ? environment["GOODSIDE_TEST_APPLICATIONS"].map { URL(fileURLWithPath: $0, isDirectory: true) } : nil

    /// Only with GOODSIDE_DRY_RUN=1: an answer about a new version that does not come from GitHub.
    static let updates: URL? = isOn ? environment["GOODSIDE_TEST_UPDATES"].flatMap(URL.init(string:)) : nil

    /// Only with GOODSIDE_DRY_RUN=1: behaves as if macOS had opened the app at login.
    static let opensAtLogin = isOn && environment["GOODSIDE_TEST_LOGIN"] == "1"
}

/// Where Good Side keeps its own files. The tests point "root" at a temporary folder.
enum AppPaths {
    static var root: URL?

    /// The trial mode has settings of its own, so a trial never changes the real ones.
    static var defaults: UserDefaults = DryRun.isOn ? (UserDefaults(suiteName: "com.ofkarat.goodside.dryrun") ?? .standard) : .standard

    static var logs: URL {
        if let root { return root.appendingPathComponent("Logs", isDirectory: true) }
        return FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Good Side", isDirectory: true)
    }

    static var logFile: URL { logs.appendingPathComponent("Good Side.log") }

    static var support: URL {
        if let root { return root.appendingPathComponent("Support", isDirectory: true) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Good Side", isDirectory: true)
    }

    /// The picture that is used as a watermark: a copy, so that the original may be moved or thrown away.
    static var logo: URL { support.appendingPathComponent(DryRun.isOn ? "Watermark (dry run).png" : "Watermark.png") }
    static var lockFile: URL { support.appendingPathComponent(DryRun.isOn ? "Good Side (dry run).lock" : "Good Side.lock") }
}
