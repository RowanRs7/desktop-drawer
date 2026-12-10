import Foundation
import Darwin

public struct LiveHiddenAttributeController: HiddenAttributeControlling {
    public init() {}

    public func setHidden(_ hidden: Bool, for url: URL) async throws {
        var info = try fileStatus(for: url)
        let hiddenFlag = UInt32(UF_HIDDEN)
        info.st_flags = hidden
            ? info.st_flags | hiddenFlag
            : info.st_flags & ~hiddenFlag

        try withFileSystemPath(for: url) { path in
            guard chflags(path, info.st_flags) == 0 else {
                throw currentPOSIXError()
            }
        }
    }

    public func isHidden(_ url: URL) async throws -> Bool {
        let info = try fileStatus(for: url)
        return info.st_flags & UInt32(UF_HIDDEN) != 0
    }

    private func fileStatus(for url: URL) throws -> stat {
        var info = stat()
        try withFileSystemPath(for: url) { path in
            guard lstat(path, &info) == 0 else {
                throw currentPOSIXError()
            }
        }
        return info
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
