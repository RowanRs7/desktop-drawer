import Darwin
import Foundation

/// Files which reject extended attributes keep their ownership marker in app storage.
/// Device, inode and birth time bind the marker to the file, including after a rename.
public actor PersistentManagedMarkerController: ManagedMarkerControlling {
    private struct Identity: Codable, Equatable {
        let device: Int32
        let inode: UInt64
        let birthSeconds: Int64
        let birthNanoseconds: Int64

        var key: String { "\(device)-\(inode)-\(birthSeconds)-\(birthNanoseconds).json" }
    }

    private struct Entry: Codable {
        let identity: Identity
        let marker: ManagedMarker
    }

    private let directoryURL: URL
    private let attributes = LiveManagedMarkerController()

    public init(directoryURL: URL) {
        self.directoryURL = directoryURL
    }

    public func writeMarker(_ marker: ManagedMarker, for url: URL) async throws {
        do {
            try await attributes.writeMarker(marker, for: url)
        } catch let error as POSIXError where [.EACCES, .EPERM, .ENOTSUP].contains(error.code) {
            let identity = try identity(of: url)
            let data = try JSONEncoder().encode(Entry(identity: identity, marker: marker))
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            try data.write(to: directoryURL.appendingPathComponent(identity.key), options: .atomic)
        }
    }

    public func marker(for url: URL) async throws -> ManagedMarker? {
        let identity = try identity(of: url)
        let path = directoryURL.appendingPathComponent(identity.key)
        if FileManager.default.fileExists(atPath: path.path) {
            let entry = try JSONDecoder().decode(Entry.self, from: Data(contentsOf: path))
            guard entry.identity == identity else { throw CocoaError(.fileReadCorruptFile) }
            return entry.marker
        }
        return try await attributes.marker(for: url)
    }

    public func removeMarker(for url: URL) async throws {
        let identity = try identity(of: url)
        let path = directoryURL.appendingPathComponent(identity.key)
        if try await attributes.marker(for: url) != nil {
            try await attributes.removeMarker(for: url)
        }
        if FileManager.default.fileExists(atPath: path.path) {
            try FileManager.default.removeItem(at: path)
        }
    }

    public func managedItems(in desktopURL: URL) async throws -> [(URL, ManagedMarker)] {
        let urls = try FileManager.default.contentsOfDirectory(at: desktopURL,
                                                             includingPropertiesForKeys: nil)
        var result: [(URL, ManagedMarker)] = []
        for url in urls {
            do {
                if let marker = try await marker(for: url) { result.append((url, marker)) }
            } catch let error as POSIXError where error.code == .ENOENT {
                continue // The directory can change while recovery enumerates it.
            }
        }
        return result
    }

    private func identity(of url: URL) throws -> Identity {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        return Identity(device: info.st_dev, inode: info.st_ino,
                        birthSeconds: Int64(info.st_birthtimespec.tv_sec),
                        birthNanoseconds: Int64(info.st_birthtimespec.tv_nsec))
    }
}
