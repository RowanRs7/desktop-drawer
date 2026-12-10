# Desktop Drawer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a personal macOS utility that hides all visible Desktop files and folders with one click, restores them to their original displays and coordinates with another click, and exposes hidden items in a right-side drawer.

**Architecture:** A Swift Package produces a native SwiftUI + AppKit application and a disposable integration probe. An actor-isolated coordinator owns a transaction-backed state machine; small protocol-based adapters handle desktop scanning, hidden attributes, Finder positions, screen topology, directory monitoring, item opening, and login launch.

**Tech Stack:** Swift 6, Swift Package Manager, SwiftUI, AppKit, Foundation, ServiceManagement, Swift Testing, AppleScript through `NSAppleScript`

**Spec:** `docs/superpowers/specs/2026-12-03-desktop-drawer-design.md`

## Global Constraints

- Target macOS 14.0 or later; the current development host is macOS 27.2.1 with Swift 6.4.2 command-line tools.
- Keep real files at their existing Desktop paths; never move, rename, overwrite, delete, or edit file contents.
- Only items visible when collapse begins are targets; pre-existing hidden items remain hidden and unmanaged.
- New items created while collapsed stay visible until the next explicit collapse.
- Persist a complete snapshot before changing any hidden attribute.
- On interrupted work, prefer restoring visibility over completing a collapse.
- Keep all user state local; add no network dependency, account system, analytics, or cloud service.
- Use one focused type per file and inject protocols at file-system, Finder, screen, monitor, opener, and login-item boundaries.
- Initialize Git in Task 1 because the current directory is not yet a repository.

## Official API References

- [`URLResourceKey.isHiddenKey`](https://developer.apple.com/documentation/foundation/urlresourcekey/ishiddenkey) is read-write and is the supported hidden-resource property.
- [`NSWindow.CollectionBehavior`](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct) provides `canJoinAllSpaces` and `fullScreenAuxiliary` for the edge panels.
- [`NSApplication.didChangeScreenParametersNotification`](https://developer.apple.com/documentation/appkit/nsapplication/didchangescreenparametersnotification) reports display topology changes.
- [`SMAppService.mainApp`](https://developer.apple.com/documentation/servicemanagement/smappservice/mainapp) controls launch at login on macOS 13 and later.

---

### Task 1: Bootstrap the package and prove the three platform risks

**Files:**
- Create: `Package.swift`
- Create: `Sources/DesktopDrawerCore/Probe/ProbeSafety.swift`
- Create: `Sources/DesktopDrawerProbe/main.swift`
- Create: `Sources/DesktopDrawerProbe/ProbePanelController.swift`
- Create: `Tests/DesktopDrawerCoreTests/ProbeSafetyTests.swift`
- Create: `.gitignore`

**Interfaces:**
- Produces: `ProbeSafety.validate(candidate:desktopURL:) throws`
- Produces: executable commands `hidden-attribute`, `finder-position`, `space-panel`, and `all`
- Produces: JSON report `{ hiddenAttribute, finderPositionRoundTrip, panelAcrossSpaces }`

- [ ] **Step 1: Initialize version control and ignore generated state**

Run:

```bash
git init -b main
```

Create `.gitignore` with:

```gitignore
.build/
.swiftpm/
.DS_Store
.superpowers/
.worktrees/
DesktopDrawer.app/
```

- [ ] **Step 2: Define the Swift package**

Create `Package.swift` with one library, one app executable, one probe executable, and one test target:

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DesktopDrawer",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "DesktopDrawerCore", targets: ["DesktopDrawerCore"]),
        .executable(name: "DesktopDrawer", targets: ["DesktopDrawerApp"]),
        .executable(name: "DesktopDrawerProbe", targets: ["DesktopDrawerProbe"])
    ],
    targets: [
        .target(name: "DesktopDrawerCore"),
        .executableTarget(name: "DesktopDrawerApp", dependencies: ["DesktopDrawerCore"]),
        .executableTarget(name: "DesktopDrawerProbe", dependencies: ["DesktopDrawerCore"]),
        .testTarget(
            name: "DesktopDrawerCoreTests",
            dependencies: ["DesktopDrawerCore"],
            swiftSettings: [
                .unsafeFlags([
                    "-load-plugin-library",
                    "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
                ])
            ]
        )
    ]
)
```

- [ ] **Step 3: Write the failing probe safety tests**

Create `Tests/DesktopDrawerCoreTests/ProbeSafetyTests.swift`:

```swift
import Foundation
import Testing
@testable import DesktopDrawerCore

@Suite("ProbeSafetyTests")
struct ProbeSafetyTests {
    @Test("A non-probe Desktop item is rejected")
    func rejectsNonProbeDesktopItem() {
        let desktop = URL(fileURLWithPath: "/tmp/Desktop")
        let candidate = desktop.appending(path: "report.pdf")
        #expect(throws: ProbeSafetyError.unsafeName) {
            try ProbeSafety.validate(candidate: candidate, desktopURL: desktop)
        }
    }

    @Test("An owned probe name directly inside Desktop is accepted")
    func acceptsOwnedProbeName() throws {
        let desktop = URL(fileURLWithPath: "/tmp/Desktop")
        let candidate = desktop.appending(path: "DesktopDrawer-Probe-123.txt")
        try ProbeSafety.validate(candidate: candidate, desktopURL: desktop)
    }
}
```

- [ ] **Step 4: Run the test and verify the expected failure**

Run: `swift test --filter ProbeSafetyTests`

Expected: compilation fails because `ProbeSafety` is undefined.

- [ ] **Step 5: Implement the hard probe guard**

Create `Sources/DesktopDrawerCore/Probe/ProbeSafety.swift`:

```swift
import Foundation

public enum ProbeSafetyError: Error { case outsideDesktop, unsafeName }

public enum ProbeSafety {
    public static func validate(candidate: URL, desktopURL: URL) throws {
        guard candidate.deletingLastPathComponent().standardizedFileURL == desktopURL.standardizedFileURL else {
            throw ProbeSafetyError.outsideDesktop
        }
        guard candidate.lastPathComponent.hasPrefix("DesktopDrawer-Probe-") else {
            throw ProbeSafetyError.unsafeName
        }
    }
}
```

- [ ] **Step 6: Implement the disposable integration probe**

In `Sources/DesktopDrawerProbe/main.swift`, require `--apply` before creating one owned Desktop test file. The probe must:

```swift
struct ProbeReport: Codable {
    let hiddenAttribute: Bool
    let finderPositionRoundTrip: Bool
    let panelAcrossSpaces: Bool
}
```

For `hidden-attribute`, create `DesktopDrawer-Probe-<UUID>.txt`, set `URLResourceValues.isHidden = true`, read it back, then set it to `false`. Do not use a dot-prefixed filename because Finder treats that as name-based hiding and `isHidden` cannot reverse it. For `finder-position`, use `NSAppleScript` to read `position of desktop item "<name>"`, move it by 20 points, read it again, restore the original coordinate, and compare. Always remove only the guarded probe file in `defer`. For `space-panel`, show a borderless `NSPanel` for 30 seconds with:

```swift
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
panel.level = .floating
panel.hidesOnDeactivate = false
```

Print the encoded `ProbeReport` to stdout. Do not reuse this probe code in the product target.

- [ ] **Step 7: Run automated and manual validation**

Run: `swift test --filter ProbeSafetyTests`

Expected: 2 tests pass.

Run: `swift run DesktopDrawerProbe all --apply`

Expected after manually switching Spaces and opening a full-screen app:

```json
{"hiddenAttribute":true,"finderPositionRoundTrip":true,"panelAcrossSpaces":true}
```

If any field is `false`, stop execution and return to the design before continuing to Task 2.

- [ ] **Step 8: Commit the validated bootstrap**

```bash
git add .gitignore Package.swift Sources/DesktopDrawerCore/Probe Sources/DesktopDrawerProbe Tests/DesktopDrawerCoreTests/ProbeSafetyTests.swift
git commit -m "chore: bootstrap macOS integration probe"
```

---

### Task 2: Define state, snapshots, journals, and atomic persistence

**Files:**
- Create: `Sources/DesktopDrawerCore/Model/DesktopVisibilityState.swift`
- Create: `Sources/DesktopDrawerCore/Model/DesktopItemRecord.swift`
- Create: `Sources/DesktopDrawerCore/Model/LayoutSnapshot.swift`
- Create: `Sources/DesktopDrawerCore/Model/OperationJournal.swift`
- Create: `Sources/DesktopDrawerCore/Persistence/StateStoring.swift`
- Create: `Sources/DesktopDrawerCore/Persistence/FileStateStore.swift`
- Create: `Tests/DesktopDrawerCoreTests/ModelCodingTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/FileStateStoreTests.swift`

**Interfaces:**
- Produces: `DesktopVisibilityState`, `DesktopItemRecord`, `DisplayRecord`, `LayoutSnapshot`, `OperationJournal`
- Produces: `actor FileStateStore: StateStoring`
- Produces: `loadStableState()`, `saveStableState(_:)`, `loadSnapshot()`, `saveSnapshot(_:)`, `loadJournal()`, `saveJournal(_:)`, `clearJournal()`

- [ ] **Step 1: Write failing Codable round-trip tests**

Test exact equality for a snapshot containing two displays and two items, including bookmark data, original hidden state, display UUID, and coordinates. Test journal encoding with one item whose marker and hidden phases are both complete.

```swift
func testSnapshotRoundTrip() throws {
    let data = try JSONEncoder().encode(Fixtures.snapshot)
    #expect(try JSONDecoder().decode(LayoutSnapshot.self, from: data) == Fixtures.snapshot)
}
```

- [ ] **Step 2: Run the model tests**

Run: `swift test --filter ModelCodingTests`

Expected: compilation fails because the model types are undefined.

- [ ] **Step 3: Add the concrete value types**

Use these signatures:

```swift
public enum DesktopVisibilityState: String, Codable, Sendable {
    case expanded, collapsing, collapsed, restoring, recoveryRequired
}

public struct DesktopItemRecord: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let originalPath: String
    public let bookmarkData: Data
    public let displayUUID: String
    public let x: Double
    public let y: Double
    public let originallyHidden: Bool
}

public struct LayoutSnapshot: Codable, Equatable, Sendable {
    public let version: Int
    public let id: UUID
    public let createdAt: Date
    public let displays: [DisplayRecord]
    public let items: [DesktopItemRecord]
}

public struct OperationJournal: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case collapse, restore }
    public let snapshotID: UUID
    public let kind: Kind
    public var itemProgress: [ItemMutationProgress]
    public let startedAt: Date
}

public struct ItemMutationProgress: Codable, Equatable, Sendable {
    public let itemID: UUID
    public var markerWritten: Bool
    public var hiddenChanged: Bool
}
```

Set snapshot `version` to `1`.

Define the persistence boundary exactly:

```swift
public protocol StateStoring: Sendable {
    func loadStableState() async throws -> DesktopVisibilityState
    func saveStableState(_ state: DesktopVisibilityState) async throws
    func loadSnapshot() async throws -> LayoutSnapshot?
    func saveSnapshot(_ snapshot: LayoutSnapshot) async throws
    func loadJournal() async throws -> OperationJournal?
    func saveJournal(_ journal: OperationJournal) async throws
    func clearJournal() async throws
}
```

- [ ] **Step 4: Write failing atomic-store tests**

Use a temporary directory. Assert that saving twice leaves valid `state.json`, `snapshot.json`, `snapshot.backup.json`, and no `.tmp` file; assert corrupt primary snapshot falls back to the backup.

- [ ] **Step 5: Implement atomic JSON persistence**

`FileStateStore` must encode to a sibling temporary URL, call `FileManager.replaceItemAt` when the destination exists, and copy the last valid snapshot to `snapshot.backup.json` before replacement. All public methods run through the actor.

- [ ] **Step 6: Run tests**

Run: `swift test --filter 'ModelCodingTests|FileStateStoreTests'`

Expected: all model and persistence tests pass.

- [ ] **Step 7: Commit**

```bash
git add Sources/DesktopDrawerCore/Model Sources/DesktopDrawerCore/Persistence Tests/DesktopDrawerCoreTests
git commit -m "feat: add transaction state persistence"
```

---

### Task 3: Scan Desktop items and toggle hidden attributes safely

**Files:**
- Create: `Sources/DesktopDrawerCore/Files/DesktopScanning.swift`
- Create: `Sources/DesktopDrawerCore/Files/LiveDesktopScanner.swift`
- Create: `Sources/DesktopDrawerCore/Files/HiddenAttributeControlling.swift`
- Create: `Sources/DesktopDrawerCore/Files/LiveHiddenAttributeController.swift`
- Create: `Sources/DesktopDrawerCore/Files/ManagedMarkerControlling.swift`
- Create: `Sources/DesktopDrawerCore/Files/LiveManagedMarkerController.swift`
- Create: `Tests/DesktopDrawerCoreTests/LiveDesktopScannerTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/HiddenAttributeControllerTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/ManagedMarkerControllerTests.swift`

**Interfaces:**
- Produces: `DesktopScanning.scanVisibleItems() async throws -> [DesktopCandidate]`
- Produces: `HiddenAttributeControlling.setHidden(_:for:) async throws`
- Produces: `HiddenAttributeControlling.isHidden(_:) async throws -> Bool`
- Produces: `ManagedMarkerControlling.writeMarker(_:for:)`, `removeMarker(for:)`, and `managedItems(in:)`

- [x] **Step 1: Write scanner tests against a temporary Desktop fixture**

Create a normal file, a folder, `.DS_Store`, and a pre-hidden file. Assert only the normal file and folder are returned, sorted by path.

- [x] **Step 2: Run the scanner test and verify failure**

Run: `swift test --filter LiveDesktopScannerTests`

Expected: compilation fails because `LiveDesktopScanner` is undefined.

- [x] **Step 3: Implement visible-item scanning**

Use `FileManager.contentsOfDirectory(at:includingPropertiesForKeys:options:)` with `.skipsHiddenFiles`. Request `.isRegularFileKey`, `.isDirectoryKey`, `.isHiddenKey`, and `.nameKey`. Create bookmark data with `.withSecurityScope` and exclude `.DS_Store` defensively.

The scanner boundary and candidate are:

```swift
public struct DesktopCandidate: Sendable, Equatable {
    public let id: UUID
    public let url: URL
    public let bookmarkData: Data
    public let isDirectory: Bool
}

public protocol DesktopScanning: Sendable {
    func scanVisibleItems() async throws -> [DesktopCandidate]
}
```

- [x] **Step 4: Write hidden-attribute tests**

Assert `setHidden(true)` makes the item hidden without changing its path, and `setHidden(false)` restores it. Assert a missing URL throws and no sibling path changes.

- [x] **Step 5: Implement the controller using a path-preserving Finder hidden flag**

The implementation probe found that setting `URLResourceValues.isHidden` can change the file path on the active macOS SDK, which violates the approved no-rename invariant. Preserve every existing file flag and set or clear only Darwin's public `UF_HIDDEN` bit with `lstat` + `chflags`. Do not call `defaults` or `killall Finder`.

- [x] **Step 6: Run tests and commit**

Before running, add marker tests using the extended-attribute key `dev.local.desktopdrawer.managed`. The value is UTF-8 JSON containing `snapshotID` and `itemID`. Assert write/read round-trip, removal, no changes to file bytes, and discovery of a marked hidden file when directory enumeration does not use `.skipsHiddenFiles`.

Implement the marker boundary as:

```swift
public struct ManagedMarker: Codable, Equatable, Sendable {
    public let snapshotID: UUID
    public let itemID: UUID
}

public protocol ManagedMarkerControlling: Sendable {
    func writeMarker(_ marker: ManagedMarker, for url: URL) async throws
    func removeMarker(for url: URL) async throws
    func marker(for url: URL) async throws -> ManagedMarker?
    func managedItems(in desktopURL: URL) async throws -> [(URL, ManagedMarker)]
}
```

Use Darwin `setxattr`, `getxattr`, and `removexattr`; remove the marker after every successful restore or rollback. This metadata is recovery-only and must never remain on an expanded item.

Run: `swift test --filter 'LiveDesktopScannerTests|HiddenAttributeControllerTests|ManagedMarkerControllerTests'`

Expected: all tests pass.

```bash
git add Sources/DesktopDrawerCore/Files Tests/DesktopDrawerCoreTests
git commit -m "feat: scan and hide desktop items safely"
```

---

### Task 4: Implement the transactional coordinator and recovery policy

**Files:**
- Create: `Sources/DesktopDrawerCore/Coordination/DesktopCoordinating.swift`
- Create: `Sources/DesktopDrawerCore/Coordination/DesktopCoordinator.swift`
- Create: `Sources/DesktopDrawerCore/Coordination/CoordinatorError.swift`
- Create: `Sources/DesktopDrawerCore/Layout/DesktopPositionProviding.swift`
- Create: `Tests/DesktopDrawerCoreTests/DesktopCoordinatorCollapseTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/DesktopCoordinatorRestoreTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/DesktopCoordinatorRecoveryTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/Support/CoordinatorFakes.swift`

**Interfaces:**
- Consumes: `DesktopScanning`, `HiddenAttributeControlling`, `ManagedMarkerControlling`, `StateStoring`
- Produces: `actor DesktopCoordinator`
- Produces: `func collapse() async throws`, `func restore() async throws`, `func recoverIfNeeded() async throws`, `func currentState() async -> DesktopVisibilityState`
- Produces: `DesktopPositionProviding.capturePosition(itemName:)` and `restorePosition(itemName:position:)`

- [x] **Step 1: Write collapse-order and rollback tests**

The success test records calls and requires this order: scan → capture positions → save snapshot → save collapse journal → hide each item → save stable `collapsed` → clear journal. A failure on item 2 must unhide item 1 and leave stable state `expanded`.

- [x] **Step 2: Run collapse tests**

Run: `swift test --filter DesktopCoordinatorCollapseTests`

Expected: compilation fails because `DesktopCoordinator` is undefined.

- [x] **Step 3: Implement minimal collapse logic**

Use an actor to reject a second command while state is `collapsing` or `restoring`. Persist `markerWritten` immediately after the extended attribute succeeds, then persist `hiddenChanged` after the hidden attribute succeeds. On error, reverse only recorded phases and surface `CoordinatorError.collapseRolledBack(failedPath:)`.

Define the position boundary before using it:

```swift
public protocol DesktopPositionProviding: Sendable {
    func capturePosition(itemName: String) async throws -> CGPoint
    func restorePosition(itemName: String, position: CGPoint) async throws
}
```

The collapse body follows this concrete order:

```swift
state = .collapsing
let candidates = try await scanner.scanVisibleItems()
let snapshot = try await makeSnapshot(from: candidates)
try await store.saveSnapshot(snapshot)
var journal = OperationJournal(snapshotID: snapshot.id, kind: .collapse, itemProgress: [], startedAt: Date())
try await store.saveJournal(journal)
do {
    for item in snapshot.items {
        let url = try resolveBookmark(item.bookmarkData)
        try await markerController.writeMarker(.init(snapshotID: snapshot.id, itemID: item.id), for: url)
        journal.itemProgress.append(.init(itemID: item.id, markerWritten: true, hiddenChanged: false))
        try await store.saveJournal(journal)
        try await hiddenController.setHidden(true, for: url)
        journal.itemProgress[journal.itemProgress.count - 1].hiddenChanged = true
        try await store.saveJournal(journal)
    }
    try await store.saveStableState(.collapsed)
    try await store.clearJournal()
    state = .collapsed
} catch {
    try await rollbackCollapse(snapshot: snapshot, progress: journal.itemProgress)
    try await store.saveStableState(.expanded)
    try await store.clearJournal()
    state = .expanded
    throw error
}
```

Keep `makeSnapshot(from:)`, `resolveBookmark(_:)`, and `rollbackCollapse(snapshot:progress:)` as private coordinator methods. `makeSnapshot` calls the injected `DesktopPositionProviding` once per candidate; `resolveBookmark` uses `URL(resolvingBookmarkData:options:relativeTo:bookmarkDataIsStale:)` and rejects stale unresolved bookmarks. Rollback walks progress in reverse, unhides only entries with `hiddenChanged == true`, and removes every entry with `markerWritten == true`.

- [x] **Step 4: Write restore and recovery tests**

Cover bookmark resolution, missing files, pre-existing hidden items, restoring all remaining items after one failure, an interrupted collapse journal, and a corrupt primary snapshot with valid backup.

- [x] **Step 5: Implement restore and conservative startup recovery**

Resolve each bookmark, verify its managed marker matches the active snapshot, clear hidden, restore coordinates after visibility, remove the marker, and continue after missing items. When a journal exists at launch, undo its recorded phases rather than finishing the interrupted operation. If both primary and backup snapshots are unreadable, enumerate `managedItems(in:)`, clear hidden, remove the marker, and leave state `recoveryRequired` with a recovery report.

- [x] **Step 6: Run coordinator tests and commit**

Run: `swift test --filter DesktopCoordinator`

Expected: collapse, restore, and recovery suites pass.

```bash
git add Sources/DesktopDrawerCore/Coordination Tests/DesktopDrawerCoreTests
git commit -m "feat: add crash-safe desktop coordinator"
```

---

### Task 5: Capture Finder positions and map multi-display layouts

**Files:**
- Modify: `Sources/DesktopDrawerCore/Layout/DesktopPositionProviding.swift`
- Create: `Sources/DesktopDrawerCore/Layout/AppleScriptRunning.swift`
- Create: `Sources/DesktopDrawerCore/Layout/FinderPositionProvider.swift`
- Create: `Sources/DesktopDrawerCore/Layout/DisplayTopology.swift`
- Create: `Sources/DesktopDrawerCore/Layout/LayoutMapper.swift`
- Create: `Tests/DesktopDrawerCoreTests/FinderPositionProviderTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/LayoutMapperTests.swift`

**Interfaces:**
- Produces: `capturePosition(itemName:) async throws -> CGPoint`
- Produces: `restorePosition(itemName:position:) async throws`
- Produces: `LayoutMapper.map(_:from:to:) -> CGPoint`

- [x] **Step 1: Write AppleScript adapter tests with a fake runner**

Assert capture parses `"320, 180"` into `CGPoint(x: 320, y: 180)`. Assert restore escapes backslashes and quotes in an item name before executing `set position of desktop item ...`.

- [x] **Step 2: Implement the Finder adapter**

Wrap `NSAppleScript` behind:

```swift
public protocol AppleScriptRunning: Sendable {
    func run(_ source: String) async throws -> String
}
```

Map script errors to a typed error containing the AppleScript message and number. Keep all name escaping in one tested function.

- [x] **Step 3: Write display mapping tests**

Cover unchanged display UUID, a scaled display frame, an absent display, negative-coordinate secondary screens, and clamping an icon into the primary screen visible frame with a 24-point margin.

- [x] **Step 4: Implement topology capture and pure mapping**

Represent each `NSScreen` using UUID, frame, visible frame, and backing scale factor. Derive the UUID from `NSScreenNumber` with `CGDisplayCreateUUIDFromDisplayID`, never from a localized screen name. If a display disappears, preserve relative x/y within its old visible frame and map that ratio into the primary display visible frame.

- [x] **Step 5: Connect the position provider to the coordinator**

Replace the Task 4 fake-only position dependency with `FinderPositionProvider` in the live composition; keep the protocol so coordinator tests remain deterministic.

- [x] **Step 6: Run and commit**

Run: `swift test --filter 'FinderPositionProviderTests|LayoutMapperTests|DesktopCoordinator'`

Expected: all selected tests pass.

```bash
git add Sources/DesktopDrawerCore/Layout Sources/DesktopDrawerCore/Coordination Tests/DesktopDrawerCoreTests
git commit -m "feat: preserve finder positions across displays"
```

---

### Task 6: Monitor Desktop changes without auto-hiding new items

**Files:**
- Create: `Sources/DesktopDrawerCore/Monitoring/DesktopMonitoring.swift`
- Create: `Sources/DesktopDrawerCore/Monitoring/DirectoryDesktopMonitor.swift`
- Create: `Sources/DesktopDrawerCore/Monitoring/DesktopInventory.swift`
- Create: `Tests/DesktopDrawerCoreTests/DirectoryDesktopMonitorTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/DesktopInventoryTests.swift`

**Interfaces:**
- Consumes: Desktop directory URL and `DesktopScanning`
- Produces: `DesktopMonitoring.events() -> AsyncStream<DesktopChange>`
- Produces: `actor DesktopInventory` with `refresh()` and `items()`

- [x] **Step 1: Write an integration test for directory change events**

Start the monitor on a temporary directory, create a file, and await one coalesced `.contentsChanged` event with a two-second timeout.

- [x] **Step 2: Implement the directory monitor**

Open the directory with `O_EVTONLY`, create a `DispatchSourceFileSystemObject` for `.write`, `.rename`, and `.delete`, yield one event after a 150 ms debounce, and close the file descriptor in the cancel handler.

- [x] **Step 3: Write inventory policy tests**

While coordinator state is `collapsed`, a newly scanned visible item must appear in `pendingVisibleItems` and must never call `setHidden`. Deleted items disappear from the drawer inventory; renamed items resolve through refreshed bookmarks.

- [x] **Step 4: Implement inventory refresh**

Keep drawer records from the active snapshot separate from newly visible candidates. The monitor only requests a rescan; it never invokes `collapse()`.

- [x] **Step 5: Run and commit**

Run: `swift test --filter 'DirectoryDesktopMonitorTests|DesktopInventoryTests'`

Expected: all tests pass.

```bash
git add Sources/DesktopDrawerCore/Monitoring Tests/DesktopDrawerCoreTests
git commit -m "feat: monitor desktop inventory changes"
```

---

### Task 7: Build the multi-screen right-edge handle

**Files:**
- Create: `Sources/DesktopDrawerApp/DesktopDrawerApp.swift`
- Create: `Sources/DesktopDrawerApp/AppDelegate.swift`
- Create: `Sources/DesktopDrawerApp/UI/EdgeHandle/EdgeHandleController.swift`
- Create: `Sources/DesktopDrawerApp/UI/EdgeHandle/EdgeHandlePanel.swift`
- Create: `Sources/DesktopDrawerApp/UI/EdgeHandle/EdgeHandleView.swift`
- Create: `Sources/DesktopDrawerCore/UIModel/HandleInteractionInterpreter.swift`
- Create: `Sources/DesktopDrawerCore/UIModel/EdgePlacementCalculator.swift`
- Create: `Tests/DesktopDrawerCoreTests/HandleInteractionInterpreterTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/EdgePlacementCalculatorTests.swift`

**Interfaces:**
- Consumes: `DesktopCoordinating`
- Produces: `.toggleVisibility` for a click and `.openDrawer` for a left drag of at least 24 points
- Produces: one nonactivating handle panel per `NSScreen`

- [x] **Step 1: Write pure interaction tests**

Assert movement below 6 points is a click, leftward movement of at least 24 points opens the drawer, rightward movement does nothing, and repeated mouse-up events emit only one action.

- [x] **Step 2: Implement the interpreter and placement calculator**

Place a `22 x 58` handle at the vertical center of each screen’s visible frame, flush with its right edge. Keep geometry logic free of AppKit window creation so it is unit-testable.

- [x] **Step 3: Create the AppKit panels**

Use `NSPanel(contentRect:styleMask:backing:defer:)` with `.borderless` and `.nonactivatingPanel`; set transparent background, `isOpaque = false`, `.floating` level, and:

```swift
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
panel.hidesOnDeactivate = false
```

Host `EdgeHandleView` in `NSHostingView`.

In `AppDelegate.applicationDidFinishLaunching`, call `NSApp.setActivationPolicy(.accessory)` so `swift run DesktopDrawer` also stays out of the Dock before app-bundle packaging exists.

- [x] **Step 4: Rebuild panels when screens change**

Observe `NSApplication.didChangeScreenParametersNotification`, close stale panels, and create one panel for every current `NSScreen`. Never cache `NSScreen.screens` between notifications.

- [x] **Step 5: Add a right-click safety menu**

Provide `Restore All`, `Settings…`, and `Quit Desktop Drawer`. Disable `Restore All` unless state is `collapsed` or `recoveryRequired`.

- [x] **Step 6: Run tests and manually inspect**

Run: `swift test --filter 'HandleInteractionInterpreterTests|EdgePlacementCalculatorTests'`

Run: `swift run DesktopDrawer`

Expected: a handle appears on every connected display, stays visible across Spaces, and emits toggle/open actions without activating a Dock icon.

- [x] **Step 7: Commit**

```bash
git add Sources/DesktopDrawerApp Sources/DesktopDrawerCore/UIModel Tests/DesktopDrawerCoreTests
git commit -m "feat: add multi-screen edge handle"
```

---

### Task 8: Build the searchable right-side drawer

**Files:**
- Create: `Sources/DesktopDrawerApp/UI/Drawer/DrawerPanelController.swift`
- Create: `Sources/DesktopDrawerApp/UI/Drawer/DrawerView.swift`
- Create: `Sources/DesktopDrawerCore/UIModel/DrawerViewModel.swift`
- Create: `Sources/DesktopDrawerCore/Files/ItemOpening.swift`
- Create: `Sources/DesktopDrawerCore/Files/WorkspaceItemOpener.swift`
- Create: `Tests/DesktopDrawerCoreTests/DrawerViewModelTests.swift`
- Create: `Tests/DesktopDrawerCoreTests/WorkspaceItemOpenerTests.swift`

**Interfaces:**
- Consumes: active snapshot items and `DesktopInventory`
- Produces: `DrawerViewModel.filteredItems`, `setQuery(_:)`, `open(itemID:)`
- Produces: a panel occupying 34% of the selected screen width, clamped to 360...520 points

- [x] **Step 1: Write filtering and ordering tests**

Assert case-insensitive name filtering, folders before files, then localized name order. Assert an empty query returns every snapshot item and excludes pending visible items.

- [x] **Step 2: Implement the view model**

Expose immutable `DrawerItem` rows with ID, name, URL, kind, modification date, and system icon. Inject `ItemOpening` so tests never launch real apps.

- [x] **Step 3: Write and implement opener tests**

Verify `WorkspaceItemOpener` calls an injected `WorkspaceOpening.open(_:)` with the resolved URL. The live adapter delegates to `NSWorkspace.shared.open(url)`.

- [x] **Step 4: Build the SwiftUI drawer**

Use `searchable(text:)`, `LazyVGrid`, system file icons, and double-click to open. Display an empty state when the snapshot has no resolvable items and an inline warning for missing items.

- [x] **Step 5: Build the sliding panel**

Create a nonactivating `NSPanel` on the screen whose handle was dragged. Animate from the screen’s right edge to the final frame; close on Escape, outside click, or a second left drag. Opening and closing must not change collapse state.

- [x] **Step 6: Run and commit**

Run: `swift test --filter 'DrawerViewModelTests|WorkspaceItemOpenerTests'`

Expected: all tests pass.

```bash
git add Sources/DesktopDrawerApp/UI/Drawer Sources/DesktopDrawerCore/UIModel Sources/DesktopDrawerCore/Files Tests/DesktopDrawerCoreTests
git commit -m "feat: add searchable desktop drawer"
```

---

### Task 9: Compose startup recovery, permissions, settings, login launch, and app packaging

**Files:**
- Create: `Sources/DesktopDrawerApp/Composition/AppContainer.swift`
- Create: `Sources/DesktopDrawerApp/Settings/SettingsView.swift`
- Create: `Sources/DesktopDrawerApp/Settings/LoginItemController.swift`
- Create: `Sources/DesktopDrawerApp/Permissions/PermissionPresenter.swift`
- Create: `Resources/Info.plist`
- Create: `scripts/build-app.sh`
- Create: `Tests/DesktopDrawerCoreTests/AppLaunchPolicyTests.swift`

**Interfaces:**
- Consumes: all live adapters from Tasks 2–8
- Produces: startup order `load → recoverIfNeeded → start monitor → show handles`
- Produces: login-item toggle backed by `SMAppService.mainApp`
- Produces: `.build/DesktopDrawer.app`

- [x] **Step 1: Write startup policy tests**

Assert handles are not shown before recovery completes. Assert recovery failure shows a blocking recovery action rather than starting a new collapse. Assert stable `collapsed` remains collapsed when there is no unfinished journal.

- [x] **Step 2: Implement `AppContainer` composition**

Create exactly one state store, scanner, hidden controller, Finder provider, monitor, inventory, coordinator, handle controller, and drawer controller. Start them in the tested order from `AppDelegate.applicationDidFinishLaunching`.

- [x] **Step 3: Add permission failure presentation**

Classify Desktop access denial and Finder Apple Events denial into separate messages. Include buttons to retry, open System Settings, and restore visibility when possible. Do not request Full Disk Access or Accessibility permission.

- [x] **Step 4: Implement login launch settings**

`LoginItemController` reads `SMAppService.mainApp.status`, calls `register()` or `unregister()`, and opens Login Items settings when status is `.requiresApproval`. The Settings view shows the actual resulting state, not an optimistic toggle.

- [x] **Step 5: Add the application property list**

Create `Resources/Info.plist` with bundle identifier `dev.local.desktopdrawer`, `LSUIElement = true`, `NSAppleEventsUsageDescription = "Desktop Drawer uses Finder automation only to preserve and restore desktop icon positions."`, and minimum system version `14.0`.

- [x] **Step 6: Package and ad-hoc sign the app**

`scripts/build-app.sh` must run `swift build -c release`, create `.build/DesktopDrawer.app/Contents/{MacOS,Resources}`, copy the binary and plist, then run:

```bash
codesign --force --deep --sign - .build/DesktopDrawer.app
codesign --verify --deep --strict .build/DesktopDrawer.app
```

- [x] **Step 7: Run automated and packaged smoke tests**

Run: `swift test`

Run: `bash scripts/build-app.sh`

Run: `open .build/DesktopDrawer.app`

Expected: tests pass, codesign verification succeeds, the app launches without a Dock icon, recovery completes before handles appear, and permission errors are actionable.

- [x] **Step 8: Commit**

```bash
git add Sources/DesktopDrawerApp/Composition Sources/DesktopDrawerApp/Settings Sources/DesktopDrawerApp/Permissions Resources scripts Tests/DesktopDrawerCoreTests
git commit -m "feat: package recoverable desktop drawer app"
```

---

### Task 10: Verify the complete safety and acceptance matrix

**Files:**
- Create: `README.md`
- Create: `docs/manual-test-matrix.md`
- Create: `scripts/run-checks.sh`
- Modify: `docs/superpowers/specs/2026-12-03-desktop-drawer-design.md`

**Interfaces:**
- Consumes: packaged app and every automated suite
- Produces: one reproducible verification command and a completed manual acceptance record

- [x] **Step 1: Add the reproducible check script**

`scripts/run-checks.sh` must execute, in order:

```bash
swift test
bash scripts/build-app.sh
codesign --verify --deep --strict .build/DesktopDrawer.app
```

Exit immediately on the first failure with `set -euo pipefail`.

- [x] **Step 2: Document installation and recovery**

`README.md` must explain building, launching, required Desktop/Finder permissions, enabling login launch, normal restore, recovery after forced quit, and the fact that the app never moves or deletes user files.

- [x] **Step 3: Create the exact manual matrix**

`docs/manual-test-matrix.md` must include checkboxes for:

- one display collapse/restore with coordinate comparison;
- two displays with negative coordinates and mixed scale factors;
- disconnect and reconnect the secondary display;
- three Spaces and one full-screen application;
- new Desktop item created while collapsed;
- rename and delete while collapsed;
- permission revocation;
- force quit after the first hidden item;
- corrupt primary state with valid backup;
- iCloud Desktop enabled and disabled;
- 500 mixed files and folders;
- repeated rapid clicks and repeated drawer drags.

For every row record expected result, observed result, pass/fail, and the path to the captured log.

- [x] **Step 4: Run all automated checks**

Run: `bash scripts/run-checks.sh`

Expected: zero exit status, all Swift Testing suites pass, app bundle builds, and signature verification succeeds.

- [ ] **Step 5: Execute the manual matrix using copies only**

Use a dedicated test macOS account or a backed-up Desktop populated with copies. Confirm no file path, content hash, name, or original hidden state changes after every collapse/restore cycle.

- [x] **Step 6: Record the verified implementation status**

Append an `Implementation Verification` section to the design spec with the check date, app build hash from `shasum -a 256 .build/DesktopDrawer.app/Contents/MacOS/DesktopDrawer`, automated result, and manual matrix result.

- [ ] **Step 7: Commit the verified release candidate**

```bash
git add README.md docs scripts/run-checks.sh docs/superpowers/specs/2026-12-03-desktop-drawer-design.md
git commit -m "docs: verify desktop drawer acceptance matrix"
```

## Coverage Check

- One-click collapse/restore: Tasks 3, 4, and 7.
- Original coordinates: Tasks 1, 5, and 10.
- Drawer browsing/search/opening: Task 8.
- New items remain visible: Task 6.
- Single/multiple displays and Spaces: Tasks 1, 5, 7, and 10.
- State persistence and crash recovery: Tasks 2, 4, 9, and 10.
- Required permissions and login launch: Task 9.
- No move/delete/rename/content mutation: Tasks 3, 4, and 10.
- iCloud Desktop and high-volume behavior: Task 10.
