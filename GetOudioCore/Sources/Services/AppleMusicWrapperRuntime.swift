import Foundation

public final class AppleMusicWrapperRuntime {
    private let process: AppleMusicQEMUProcess
    private let settingsStore: SettingsStore?
    private let systemProxyEnabled: Bool?

    public init(
        runtimeManager: AppleMusicRuntimeManager,
        settingsStore: SettingsStore? = nil,
        systemProxyEnabled: Bool? = nil
    ) {
        process = AppleMusicQEMUProcess(runtimeManager: runtimeManager)
        self.settingsStore = settingsStore
        self.systemProxyEnabled = systemProxyEnabled
    }

    public func writeVerificationCode(_ code: String) throws {
        try process.writeVerificationCode(code)
    }

    public func initialize(
        username: String,
        password: String,
        verificationCode: String?,
        useSystemProxy: Bool
    ) async throws -> ProcessResult {
        try await process.initialize(
            username: username,
            password: password,
            verificationCode: verificationCode,
            useSystemProxy: useSystemProxy
        )
    }

    public func logLoginDiagnostics(stage: String) async {
        DiagnosticLog.append("[WrapperLogin][\(stage)] phase=\(process.loginStatus().phase.rawValue)")
    }

    public func loginStatus() async -> AppleMusicWrapperLoginStatus {
        process.loginStatus()
    }

    public func ensureServerRunning() async throws {
        try await process.ensureServerRunning(
            useSystemProxy: systemProxyEnabled ?? settingsStore?.appleMusicUseSystemProxy ?? false
        )
    }
}
