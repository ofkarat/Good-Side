// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

// Runs every automatic test: Scripts/test.sh
// The Command Line Tools have no XCTest, so this is a small runner of its own. The tests make their own photos, videos and
// documents in a temporary folder and never touch the user's settings or files.

// Whatever a test sets going, the Mac stays as it is.
setenv("GOODSIDE_DRY_RUN", "1", 1)
let testRoot = FileManager.default.temporaryDirectory.appendingPathComponent("GoodSideTests-\(getpid())", isDirectory: true)
AppPaths.root = testRoot
AppPaths.defaults = UserDefaults(suiteName: "com.ofkarat.goodside.tests.app.\(getpid())")!
try FileManager.default.createDirectory(at: testRoot, withIntermediateDirectories: true)
// test.sh builds the resources first; they are the same as in the app.
let repository = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
Loc.resources = Bundle(path: CommandLine.arguments[1])!

var checks = 0
var failures: [String] = []
private var currentTest = ""

func expect(_ condition: Bool, _ message: @autoclosure () -> String = "", file: String = #file, line: Int = #line) {
    checks += 1
    if !condition { failures.append("\(currentTest): \((file as NSString).lastPathComponent):\(line) \(message())") }
}

func equal<T: Equatable>(_ a: T, _ b: T, _ message: @autoclosure () -> String = "", file: String = #file, line: Int = #line) {
    expect(a == b, "\(message()) got \(a), expected \(b)", file: file, line: line)
}

func near(_ a: Double, _ b: Double, _ far: Double, _ message: @autoclosure () -> String = "", file: String = #file, line: Int = #line) {
    expect(abs(a - b) <= far, "\(message()) got \(a), expected \(b) ± \(far)", file: file, line: line)
}

/// What the code says in quotes after the given words.
func quoted(after start: String) throws -> Set<String> {
    let pattern = try NSRegularExpression(pattern: "(?:\(start))\"((?:[^\"\\\\]|\\\\.)*)\"")
    var found: Set<String> = []
    for (_, code) in try sources() {
        for match in pattern.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
            found.insert(code[Range(match.range(at: 1), in: code)!].replacingOccurrences(of: "\\\"", with: "\""))
        }
    }
    return found
}

/// All the code of the app, by file.
func sources() throws -> [String: String] {
    let files = FileManager.default.enumerator(at: repository.appendingPathComponent("Sources"), includingPropertiesForKeys: nil)!
    var found: [String: String] = [:]
    for case let file as URL in files where file.pathExtension == "swift" { found[file.lastPathComponent] = try String(contentsOf: file, encoding: .utf8) }
    return found
}

@MainActor func test(_ name: String, _ body: () async throws -> Void) async {
    currentTest = name
    let before = failures.count
    do { try await body() } catch { failures.append("\(name): threw \(error)") }
    print(failures.count == before ? "  ok    \(name)" : "  FAIL  \(name)")
}

print("Covers")
await areaTests()
await trackTests()
print("People and words")
await bodyTests()
await sceneTests()
print("Background")
await groundTests()
print("New versions")
await framingTests()
await lookTests()
await filmTests()
print("GIF")
await gifTests()
print("Watermark")
await markTests()
print("Files")
await photoTests()
await videoTests()
await documentTests()
await savingTests()
await deedTests()
print("Settings")
await settingsTests()
await windowTests()
print("Updates")
await updateTests()
print("Languages")
await languageTests()
print("Addresses")
await addressTests()
print("Themes")
await themeTests()

try? FileManager.default.removeItem(at: testRoot)
AppPaths.defaults.removePersistentDomain(forName: "com.ofkarat.goodside.tests.app.\(getpid())")

if failures.isEmpty {
    print("\nAll tests passed (\(checks) checks)")
    exit(0)
}
print("\n\(failures.count) failure(s):")
failures.forEach { print("  " + $0) }
exit(1)
