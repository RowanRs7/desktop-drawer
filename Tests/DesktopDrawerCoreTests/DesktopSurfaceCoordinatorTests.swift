import CoreGraphics
import Foundation
import Testing
@testable import DesktopDrawerCore

@MainActor
final class TestDesktopSurface: DesktopSurfaceControlling {
    var covered: [CGPoint] = []
    var shows = 0
    var shouldFail = false
    func cover(at positions: [CGPoint]) throws {
        if shouldFail { throw CocoaError(.fileReadNoPermission) }
        covered = positions
        shows += 1
    }
    func uncover() async { covered = [] }
    func clear() { covered = [] }
}

@Suite("DesktopSurfaceCoordinatorTests")
struct DesktopSurfaceCoordinatorTests {
    @Test("Only display state changes; Finder-visible files and permissions survive restart")
    @MainActor
    func finderRemainsVisible() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("DesktopDrawer-Surface-" + UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let desktop = root.appendingPathComponent("Desktop")
        try fm.createDirectory(at: desktop, withIntermediateDirectories: true)
        let file = desktop.appendingPathComponent("readonly.mp4")
        try Data([1, 2, 3]).write(to: file)
        try fm.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        let surface = TestDesktopSurface()
        let store = FileStateStore(directoryURL: root.appendingPathComponent("DisplayState"))
        func coordinator() -> DesktopSurfaceCoordinator {
            DesktopSurfaceCoordinator(scanner: LiveDesktopScanner(desktopURL: desktop), store: store,
                positions: FakePositionProvider(positions: ["readonly.mp4": CGPoint(x: 100, y: 200)], recorder: CallRecorder()),
                surface: surface)
        }
        let first = coordinator()
        try await first.collapse()
        #expect(surface.covered == [CGPoint(x: 100, y: 200)])
        #expect(try await !LiveHiddenAttributeController().isHidden(file))
        #expect(try fm.contentsOfDirectory(atPath: desktop.path) == ["readonly.mp4"])
        let second = coordinator()
        try await second.recoverIfNeeded()
        #expect(await second.currentState() == .collapsed)
        try await second.restore()
        #expect(surface.covered.isEmpty)
        #expect(try Data(contentsOf: file) == Data([1, 2, 3]))
        #expect(try fm.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o444)
        surface.shouldFail = true
        await #expect(throws: CocoaError.self) { try await second.collapse() }
        #expect(await second.currentState() == .expanded)
    }
}
