import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("DirectoryDesktopMonitorTests")
struct DirectoryDesktopMonitorTests {
    @Test("A directory write emits one coalesced contents-changed event")
    func emitsChangeEvent() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "DesktopDrawer-Monitor-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let monitor = DirectoryDesktopMonitor(directoryURL: directory, debounce: .milliseconds(50))
        let stream = monitor.events()
        let eventTask = Task { () -> DesktopChange? in
            for await event in stream { return event }
            return nil
        }

        try Data("new".utf8).write(to: directory.appending(path: "New.txt"))
        let event = try await withThrowingTaskGroup(of: DesktopChange?.self) { group in
            group.addTask { await eventTask.value }
            group.addTask {
                try await Task.sleep(for: .seconds(2))
                return nil
            }
            let first = try await group.next() ?? nil
            group.cancelAll()
            return first
        }

        #expect(event == .contentsChanged)
        eventTask.cancel()
    }
}
