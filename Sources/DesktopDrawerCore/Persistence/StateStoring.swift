public protocol StateStoring: Sendable {
    func loadStableState() async throws -> DesktopVisibilityState
    func saveStableState(_ state: DesktopVisibilityState) async throws
    func loadSnapshot() async throws -> LayoutSnapshot?
    func saveSnapshot(_ snapshot: LayoutSnapshot) async throws
    func loadJournal() async throws -> OperationJournal?
    func saveJournal(_ journal: OperationJournal) async throws
    func clearJournal() async throws
}
