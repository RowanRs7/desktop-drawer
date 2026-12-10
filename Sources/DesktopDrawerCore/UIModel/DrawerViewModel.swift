import Foundation

public struct DrawerItem: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let name: String
    public let url: URL
    public let isDirectory: Bool
    public let modificationDate: Date?

    public init(id: UUID, name: String, url: URL, isDirectory: Bool, modificationDate: Date?) {
        self.id = id
        self.name = name
        self.url = url
        self.isDirectory = isDirectory
        self.modificationDate = modificationDate
    }
}

public actor DrawerViewModel {
    private let allItems: [DrawerItem]
    private let opener: any ItemOpening
    private var query = ""

    public init(items: [DrawerItem], opener: any ItemOpening) {
        self.allItems = items
        self.opener = opener
    }

    public func setQuery(_ query: String) { self.query = query }

    public func filteredItems() -> [DrawerItem] {
        allItems
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
            .sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    public func open(itemID: UUID) async throws {
        guard let item = allItems.first(where: { $0.id == itemID }) else { return }
        try await opener.open(item.url)
    }
}
