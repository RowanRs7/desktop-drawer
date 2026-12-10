import Foundation
import Darwin

public struct LiveManagedMarkerController: ManagedMarkerControlling {
    public static let attributeName = "dev.local.desktopdrawer.managed"

    public init() {}

    public func writeMarker(_ marker: ManagedMarker, for url: URL) async throws {
        let data = try JSONEncoder().encode(marker)
        try withFileSystemPath(for: url) { path in
            try Self.attributeName.withCString { name in
                try data.withUnsafeBytes { bytes in
                    guard setxattr(path, name, bytes.baseAddress, bytes.count, 0, XATTR_NOFOLLOW) == 0 else {
                        throw currentPOSIXError()
                    }
                }
            }
        }
    }

    public func removeMarker(for url: URL) async throws {
        try withFileSystemPath(for: url) { path in
            try Self.attributeName.withCString { name in
                guard removexattr(path, name, XATTR_NOFOLLOW) == 0 else {
                    if errno == ENOATTR { return }
                    throw currentPOSIXError()
                }
            }
        }
    }

    public func marker(for url: URL) async throws -> ManagedMarker? {
        let data: Data? = try withFileSystemPath(for: url) { path in
            try Self.attributeName.withCString { name in
                let length = getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW)
                guard length >= 0 else {
                    if errno == ENOATTR { return nil }
                    throw currentPOSIXError()
                }

                var data = Data(count: length)
                let bytesRead = try data.withUnsafeMutableBytes { bytes in
                    let result = getxattr(path, name, bytes.baseAddress, bytes.count, 0, XATTR_NOFOLLOW)
                    guard result >= 0 else { throw currentPOSIXError() }
                    return result
                }
                data.count = bytesRead
                return data
            }
        }

        guard let data else { return nil }
        return try JSONDecoder().decode(ManagedMarker.self, from: data)
    }

    public func managedItems(in desktopURL: URL) async throws -> [(URL, ManagedMarker)] {
        let urls = try FileManager.default.contentsOfDirectory(
            at: desktopURL,
            includingPropertiesForKeys: nil,
            options: []
        )
        var managed: [(URL, ManagedMarker)] = []
        for url in urls {
            if let marker = try await marker(for: url) {
                managed.append((url, marker))
            }
        }
        return managed.sorted { $0.0.path.localizedStandardCompare($1.0.path) == .orderedAscending }
    }

    private func withFileSystemPath<T>(for url: URL, _ body: (UnsafePointer<CChar>) throws -> T) throws -> T {
        try url.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw CocoaError(.fileReadInvalidFileName) }
            return try body(path)
        }
    }

    private func currentPOSIXError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
