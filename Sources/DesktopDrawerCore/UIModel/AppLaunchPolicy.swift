public enum AppLaunchOutcome: Equatable, Sendable {
    case ready
    case recoveryBlocked
}

public struct AppLaunchPolicy: Sendable {
    private let recover: @Sendable () async throws -> Void
    private let startMonitor: @Sendable () async -> Void
    private let showHandles: @Sendable () async -> Void
    private let presentRecoveryFailure: @Sendable (any Error) async -> Void

    public init(
        recover: @escaping @Sendable () async throws -> Void,
        startMonitor: @escaping @Sendable () async -> Void,
        showHandles: @escaping @Sendable () async -> Void,
        presentRecoveryFailure: @escaping @Sendable (any Error) async -> Void
    ) {
        self.recover = recover
        self.startMonitor = startMonitor
        self.showHandles = showHandles
        self.presentRecoveryFailure = presentRecoveryFailure
    }

    public func launch() async -> AppLaunchOutcome {
        do {
            try await recover()
            await startMonitor()
            await showHandles()
            return .ready
        } catch {
            await presentRecoveryFailure(error)
            return .recoveryBlocked
        }
    }
}
