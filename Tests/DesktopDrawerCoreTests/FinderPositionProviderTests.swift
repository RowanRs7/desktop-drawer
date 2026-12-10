import CoreGraphics
import Testing
@testable import DesktopDrawerCore

@Suite("FinderPositionProviderTests")
struct FinderPositionProviderTests {
    @Test("Capture parses Finder's comma-separated position")
    func captureParsesPosition() async throws {
        let runner = FakeAppleScriptRunner(result: "320, 180")
        let provider = FinderPositionProvider(runner: runner)

        let position = try await provider.capturePosition(itemName: "Report.pdf")

        #expect(position == CGPoint(x: 320, y: 180))
        let source = try #require(await runner.sources().first)
        #expect(source.contains("desktop position of item \"Report.pdf\" of desktop"))
        #expect(source.contains("return (item 1 of iconPoint as text)"))
    }

    @Test("Restore escapes backslashes and quotes before executing AppleScript")
    func restoreEscapesItemName() async throws {
        let runner = FakeAppleScriptRunner(result: "")
        let provider = FinderPositionProvider(runner: runner)

        try await provider.restorePosition(
            itemName: "A\\\"B.txt",
            position: CGPoint(x: 12.5, y: 40)
        )

        let source = try #require(await runner.sources().first)
        #expect(source.contains("item \"A\\\\\\\"B.txt\" of desktop"))
        #expect(source.contains("to {12.5, 40.0}"))
        #expect(source.contains("set desktop position"))
    }
}

private actor FakeAppleScriptRunner: AppleScriptRunning {
    private let result: String
    private var recordedSources: [String] = []

    init(result: String) {
        self.result = result
    }

    func run(_ source: String) async throws -> String {
        recordedSources.append(source)
        return result
    }

    func sources() -> [String] {
        recordedSources
    }
}
