import Testing
@testable import DesktopDrawerCore

@Suite("AppLaunchPolicyTests")
struct AppLaunchPolicyTests {
    @Test("Recovery completes before monitoring and handles start")
    func startupOrder() async {
        let recorder = LaunchRecorder()
        let policy = AppLaunchPolicy(
            recover: { await recorder.add("recover") },
            startMonitor: { await recorder.add("monitor") },
            showHandles: { await recorder.add("handles") },
            presentRecoveryFailure: { _ in await recorder.add("failure") }
        )

        #expect(await policy.launch() == .ready)
        #expect(await recorder.values() == ["recover", "monitor", "handles"])
    }

    @Test("Recovery failure blocks monitoring and handles")
    func failureBlocksStartup() async {
        let recorder = LaunchRecorder()
        let policy = AppLaunchPolicy(
            recover: { throw LaunchTestError.failed },
            startMonitor: { await recorder.add("monitor") },
            showHandles: { await recorder.add("handles") },
            presentRecoveryFailure: { _ in await recorder.add("failure") }
        )

        #expect(await policy.launch() == .recoveryBlocked)
        #expect(await recorder.values() == ["failure"])
    }

    @Test("A stable collapsed state is not changed during startup")
    func preservesCollapsedState() async {
        let state = LaunchState(.collapsed)
        let policy = AppLaunchPolicy(
            recover: { _ = await state.value() },
            startMonitor: {},
            showHandles: {},
            presentRecoveryFailure: { _ in }
        )

        _ = await policy.launch()

        #expect(await state.value() == .collapsed)
    }
}

private enum LaunchTestError: Error { case failed }
private actor LaunchRecorder {
    private var entries: [String] = []
    func add(_ value: String) { entries.append(value) }
    func values() -> [String] { entries }
}
private actor LaunchState {
    private var state: DesktopVisibilityState
    init(_ state: DesktopVisibilityState) { self.state = state }
    func value() -> DesktopVisibilityState { state }
}
