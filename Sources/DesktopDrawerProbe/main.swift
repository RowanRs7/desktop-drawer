import AppKit
import DesktopDrawerCore
import Foundation

private struct ProbeReport: Codable {
    let hiddenAttribute: Bool
    let finderPositionRoundTrip: Bool
    let panelAcrossSpaces: Bool
}

private enum ProbeError: Error, CustomStringConvertible {
    case usage
    case desktopUnavailable
    case appleScript(String)
    case invalidPosition(String)

    var description: String {
        switch self {
        case .usage:
            return "Usage: swift run DesktopDrawerProbe <all|space-panel> --apply"
        case .desktopUnavailable:
            return "The user Desktop directory could not be resolved."
        case let .appleScript(message):
            return "Finder automation failed: \(message)"
        case let .invalidPosition(value):
            return "Finder returned an invalid desktop position: \(value)"
        }
    }
}

private func setHidden(_ hidden: Bool, at url: URL) throws {
    var mutableURL = url
    var values = URLResourceValues()
    values.isHidden = hidden
    try mutableURL.setResourceValues(values)
}

private func isHidden(at url: URL) throws -> Bool {
    try url.resourceValues(forKeys: [.isHiddenKey]).isHidden == true
}

private func runAppleScript(_ source: String) throws -> String {
    guard let script = NSAppleScript(source: source) else {
        throw ProbeError.appleScript("Unable to compile script")
    }

    var details: NSDictionary?
    let result = script.executeAndReturnError(&details)
    if let details {
        throw ProbeError.appleScript(details.description)
    }
    return result.stringValue ?? ""
}

private func escapedAppleScriptString(_ value: String) -> String {
    value
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
}

private func readFinderPosition(itemName: String) throws -> (Int, Int) {
    let name = escapedAppleScriptString(itemName)
    let output = try runAppleScript("""
    tell application "Finder"
        set itemPosition to desktop position of item "\(name)" of desktop
        return (item 1 of itemPosition as text) & "," & (item 2 of itemPosition as text)
    end tell
    """)
    let parts = output.split(separator: ",", omittingEmptySubsequences: false)
    guard parts.count == 2,
          let x = Int(parts[0].trimmingCharacters(in: .whitespaces)),
          let y = Int(parts[1].trimmingCharacters(in: .whitespaces)) else {
        throw ProbeError.invalidPosition(output)
    }
    return (x, y)
}

private func waitForFinderPosition(itemName: String) throws -> (Int, Int) {
    var lastError: Error?
    for _ in 0..<30 {
        do {
            return try readFinderPosition(itemName: itemName)
        } catch {
            lastError = error
            Thread.sleep(forTimeInterval: 0.2)
        }
    }
    throw lastError ?? ProbeError.invalidPosition("no result")
}

private func writeFinderPosition(itemName: String, x: Int, y: Int) throws {
    let name = escapedAppleScriptString(itemName)
    _ = try runAppleScript("""
    tell application "Finder"
        set desktop position of item "\(name)" of desktop to {\(x), \(y)}
    end tell
    """)
}

private func probeHiddenAttribute(at url: URL) throws -> Bool {
    try setHidden(true, at: url)
    let becameHidden = try isHidden(at: url)
    try setHidden(false, at: url)
    let becameVisible = try !isHidden(at: url)
    return becameHidden && becameVisible
}

private func probeFinderPosition(at url: URL) throws -> Bool {
    let original = try waitForFinderPosition(itemName: url.lastPathComponent)
    let moved = (original.0 + 40, original.1 + 20)
    defer { try? writeFinderPosition(itemName: url.lastPathComponent, x: original.0, y: original.1) }

    try writeFinderPosition(itemName: url.lastPathComponent, x: moved.0, y: moved.1)
    Thread.sleep(forTimeInterval: 0.5)
    let observed = try readFinderPosition(itemName: url.lastPathComponent)
    return observed == moved
}

private struct ProbeScanner: DesktopScanning {
    let candidates: [DesktopCandidate]
    func scanVisibleItems() async throws -> [DesktopCandidate] { candidates }
}

@MainActor
private func verifyDesktopRoundTrip() async throws {
    let fm = FileManager.default
    let desktop = try fm.url(for: .desktopDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
    let name = "DesktopDrawer-Probe-" + UUID().uuidString
    let folder = desktop.appending(path: name, directoryHint: .isDirectory)
    let file = desktop.appending(path: name + ".txt")
    let support = fm.temporaryDirectory.appending(path: name, directoryHint: .isDirectory)
    try ProbeSafety.validate(candidate: folder, desktopURL: desktop)
    try ProbeSafety.validate(candidate: file, desktopURL: desktop)
    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: folder) }
    let bytes = Data(name.utf8)
    try bytes.write(to: file, options: .withoutOverwriting)
    defer { try? fm.removeItem(at: file) }
    defer { try? fm.removeItem(at: support) }
    let candidates = try [folder, file].map { url in
        DesktopCandidate(id: UUID(), url: url, bookmarkData: try url.bookmarkData(options: [.withSecurityScope]), isDirectory: url == folder)
    }
    let positions = [(384, 296), (584, 396)]
    for (candidate, expected) in zip(candidates, positions) {
        let name = candidate.url.lastPathComponent
        _ = try waitForFinderPosition(itemName: name)
        try writeFinderPosition(itemName: name, x: expected.0, y: expected.1)
        guard try readFinderPosition(itemName: name) == expected else {
            throw ProbeError.invalidPosition("could not establish fixture coordinates")
        }
    }
    let flags = LiveHiddenAttributeController()
    let markers = LiveManagedMarkerController()
    func makeCoordinator() -> DesktopCoordinator {
        DesktopCoordinator(scanner: ProbeScanner(candidates: candidates), hiddenController: flags,
            markerController: markers, store: FileStateStore(directoryURL: support),
            positionProvider: FinderPositionProvider(), desktopURL: desktop,
            topologyProvider: LiveDisplayTopologyProvider())
    }
    try await makeCoordinator().collapse()
    for candidate in candidates {
        guard try await flags.isHidden(candidate.url) else { throw ProbeError.invalidPosition("collapse did not hide fixture") }
    }
    let reopened = makeCoordinator()
    try await reopened.recoverIfNeeded()
    try await reopened.restore()
    for (candidate, expected) in zip(candidates, positions) {
        guard try await !flags.isHidden(candidate.url), try await markers.marker(for: candidate.url) == nil,
              try waitForFinderPosition(itemName: candidate.url.lastPathComponent) == expected else {
            throw ProbeError.invalidPosition("fixture not restored at original position")
        }
    }
    guard try Data(contentsOf: file) == bytes else { throw CocoaError(.fileReadCorruptFile) }
    print("PASS file + folder: hidden, persisted, reopened, restored, positions and content match")
}

@MainActor
private func runAllProbe() throws -> ProbeReport {
    guard let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first else {
        throw ProbeError.desktopUnavailable
    }

    let candidate = desktopURL.appending(path: "DesktopDrawer-Probe-\(UUID().uuidString).txt")
    try ProbeSafety.validate(candidate: candidate, desktopURL: desktopURL)
    try Data("Desktop Drawer disposable platform probe\n".utf8).write(to: candidate, options: .atomic)

    defer {
        try? setHidden(false, at: candidate)
        try? FileManager.default.removeItem(at: candidate)
    }

    let hiddenAttribute = try probeHiddenAttribute(at: candidate)
    let finderPositionRoundTrip = try probeFinderPosition(at: candidate)
    let panelAcrossSpaces = ProbePanelController().run()

    return ProbeReport(
        hiddenAttribute: hiddenAttribute,
        finderPositionRoundTrip: finderPositionRoundTrip,
        panelAcrossSpaces: panelAcrossSpaces
    )
}

do {
    NSApplication.shared.setActivationPolicy(.accessory)
    let arguments = Array(CommandLine.arguments.dropFirst())
    guard arguments.contains("--apply") else { throw ProbeError.usage }

    let report: ProbeReport
    switch arguments.first {
    case "roundtrip":
        try await verifyDesktopRoundTrip()
        exit(EXIT_SUCCESS)
    case "all":
        report = try runAllProbe()
    case "space-panel":
        report = ProbeReport(
            hiddenAttribute: true,
            finderPositionRoundTrip: true,
            panelAcrossSpaces: ProbePanelController().run(timeout: 120)
        )
    default:
        throw ProbeError.usage
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    print(String(decoding: try encoder.encode(report), as: UTF8.self))
    exit(report.hiddenAttribute && report.finderPositionRoundTrip && report.panelAcrossSpaces ? EXIT_SUCCESS : EXIT_FAILURE)
} catch {
    fputs("DesktopDrawerProbe: \(error)\n", stderr)
    exit(EXIT_FAILURE)
}
