import Foundation

public struct LiveDesktopScanner: DesktopScanning {
    private let desktopURL: URL

    public init(desktopURL: URL) {
        self.desktopURL = desktopURL
    }

    public func scanVisibleItems() async throws -> [DesktopCandidate] {
        let fileManager = FileManager.default
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isHiddenKey,
            .nameKey
        ]
        let urls = try fileManager.contentsOfDirectory(
            at: desktopURL,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        )

        return try urls.compactMap { url -> DesktopCandidate? in
            guard url.lastPathComponent != ".DS_Store" else { return nil }
            let values = try url.resourceValues(forKeys: keys)
            guard values.isHidden != true else { return nil }
            let isDirectory = values.isDirectory == true
            guard isDirectory || values.isRegularFile == true else { return nil }

            let bookmarkData = try url.bookmarkData(
                options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                includingResourceValuesForKeys: keys,
                relativeTo: nil
            )
            return DesktopCandidate(
                id: UUID(),
                url: url,
                bookmarkData: bookmarkData,
                isDirectory: isDirectory
            )
        }
        .sorted { $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending }
    }
}
