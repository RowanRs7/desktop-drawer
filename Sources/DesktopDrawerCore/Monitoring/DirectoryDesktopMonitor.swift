import Darwin
import Dispatch
import Foundation

public struct DirectoryDesktopMonitor: DesktopMonitoring {
    private let directoryURL: URL
    private let debounce: Duration

    public init(directoryURL: URL, debounce: Duration = .milliseconds(150)) {
        self.directoryURL = directoryURL
        self.debounce = debounce
    }

    public func events() -> AsyncStream<DesktopChange> {
        AsyncStream { continuation in
            let descriptor = open(directoryURL.path, O_EVTONLY)
            guard descriptor >= 0 else {
                continuation.finish()
                return
            }

            let queue = DispatchQueue(label: "dev.local.desktopdrawer.monitor")
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor,
                eventMask: [.write, .rename, .delete],
                queue: queue
            )
            let session = MonitorSession(source: source, descriptor: descriptor)
            source.setEventHandler {
                session.schedule(after: debounce) {
                    continuation.yield(.contentsChanged)
                }
            }
            source.setCancelHandler {
                close(descriptor)
                continuation.finish()
            }
            continuation.onTermination = { _ in session.cancel() }
            source.resume()
        }
    }
}

private final class MonitorSession: @unchecked Sendable {
    private let source: DispatchSourceFileSystemObject
    private let descriptor: Int32
    private let lock = NSLock()
    private var pending: DispatchWorkItem?

    init(source: DispatchSourceFileSystemObject, descriptor: Int32) {
        self.source = source
        self.descriptor = descriptor
    }

    func schedule(after duration: Duration, action: @escaping @Sendable () -> Void) {
        lock.lock()
        pending?.cancel()
        let work = DispatchWorkItem(block: action)
        pending = work
        lock.unlock()

        let components = duration.components
        let nanoseconds = components.seconds * 1_000_000_000
            + Int64(components.attoseconds / 1_000_000_000)
        DispatchQueue.global(qos: .utility).asyncAfter(
            deadline: .now() + .nanoseconds(Int(nanoseconds)),
            execute: work
        )
    }

    func cancel() {
        lock.lock()
        pending?.cancel()
        pending = nil
        lock.unlock()
        source.cancel()
    }
}
