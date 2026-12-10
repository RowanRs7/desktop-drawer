import CoreGraphics
import Foundation
@testable import DesktopDrawerCore

actor CallRecorder {
    private var calls: [String] = []

    func record(_ call: String) {
        calls.append(call)
    }

    func values() -> [String] {
        calls
    }

    func reset() {
        calls.removeAll()
    }
}

struct FakeDesktopScanner: DesktopScanning {
    let candidates: [DesktopCandidate]
    let recorder: CallRecorder

    func scanVisibleItems() async throws -> [DesktopCandidate] {
        await recorder.record("scan")
        return candidates
    }
}

struct FakePositionProvider: DesktopPositionProviding {
    let positions: [String: CGPoint]
    let recorder: CallRecorder

    func capturePosition(itemName: String) async throws -> CGPoint {
        await recorder.record("capture:\(itemName)")
        return positions[itemName] ?? .zero
    }

    func restorePosition(itemName: String, position: CGPoint) async throws {
        await recorder.record("restorePosition:\(itemName)")
    }
}

enum FakeCoordinatorFailure: Error {
    case hiddenMutation
}

actor FakeHiddenAttributeController: HiddenAttributeControlling {
    let recorder: CallRecorder
    let failWhenHidingName: String?
    let failWhenUnhidingName: String?
    private var hiddenNames: Set<String>

    init(
        recorder: CallRecorder,
        failWhenHidingName: String? = nil,
        failWhenUnhidingName: String? = nil,
        initiallyHiddenNames: Set<String> = []
    ) {
        self.recorder = recorder
        self.failWhenHidingName = failWhenHidingName
        self.failWhenUnhidingName = failWhenUnhidingName
        self.hiddenNames = initiallyHiddenNames
    }

    func setHidden(_ hidden: Bool, for url: URL) async throws {
        await recorder.record("hidden:\(hidden):\(url.lastPathComponent)")
        if hidden, url.lastPathComponent == failWhenHidingName {
            throw FakeCoordinatorFailure.hiddenMutation
        }
        if !hidden, url.lastPathComponent == failWhenUnhidingName {
            throw FakeCoordinatorFailure.hiddenMutation
        }
        if hidden {
            hiddenNames.insert(url.lastPathComponent)
        } else {
            hiddenNames.remove(url.lastPathComponent)
        }
    }

    func isHidden(_ url: URL) async throws -> Bool {
        hiddenNames.contains(url.lastPathComponent)
    }
}

actor FakeManagedMarkerController: ManagedMarkerControlling {
    let recorder: CallRecorder
    private var markersByPath: [String: ManagedMarker]

    init(recorder: CallRecorder, markersByURL: [URL: ManagedMarker] = [:]) {
        self.recorder = recorder
        self.markersByPath = Dictionary(
            uniqueKeysWithValues: markersByURL.map { (Self.canonicalPath($0.key), $0.value) }
        )
    }

    func writeMarker(_ marker: ManagedMarker, for url: URL) async throws {
        await recorder.record("marker:write:\(url.lastPathComponent)")
        markersByPath[Self.canonicalPath(url)] = marker
    }

    func removeMarker(for url: URL) async throws {
        await recorder.record("marker:remove:\(url.lastPathComponent)")
        markersByPath.removeValue(forKey: Self.canonicalPath(url))
    }

    func marker(for url: URL) async throws -> ManagedMarker? {
        markersByPath[Self.canonicalPath(url)]
    }

    func managedItems(in desktopURL: URL) async throws -> [(URL, ManagedMarker)] {
        markersByPath.map { (URL(fileURLWithPath: $0.key), $0.value) }
    }

    private nonisolated static func canonicalPath(_ url: URL) -> String {
        url.resolvingSymlinksInPath().path
    }
}

actor FakeStateStore: StateStoring {
    let recorder: CallRecorder
    private var stableState: DesktopVisibilityState
    private var snapshot: LayoutSnapshot?
    private var journal: OperationJournal?

    init(
        recorder: CallRecorder,
        stableState: DesktopVisibilityState = .expanded,
        snapshot: LayoutSnapshot? = nil,
        journal: OperationJournal? = nil
    ) {
        self.recorder = recorder
        self.stableState = stableState
        self.snapshot = snapshot
        self.journal = journal
    }

    func loadStableState() async throws -> DesktopVisibilityState {
        stableState
    }

    func saveStableState(_ state: DesktopVisibilityState) async throws {
        await recorder.record("state:\(state.rawValue)")
        stableState = state
    }

    func loadSnapshot() async throws -> LayoutSnapshot? {
        snapshot
    }

    func saveSnapshot(_ snapshot: LayoutSnapshot) async throws {
        await recorder.record("snapshot:save")
        self.snapshot = snapshot
    }

    func loadJournal() async throws -> OperationJournal? {
        journal
    }

    func saveJournal(_ journal: OperationJournal) async throws {
        let progress = journal.itemProgress.last
        await recorder.record(
            "journal:\(journal.kind.rawValue):\(journal.itemProgress.count):\(progress?.hiddenChanged ?? false)"
        )
        self.journal = journal
    }

    func clearJournal() async throws {
        await recorder.record("journal:clear")
        journal = nil
    }

    func persistedState() -> DesktopVisibilityState {
        stableState
    }
}
