import Foundation

public final class AppleMusicWrapperRuntime {
    private let process: AppleMusicQEMUProcess

    public init(runtimeManager: AppleMusicRuntimeManager) {
        process = AppleMusicQEMUProcess(runtimeManager: runtimeManager)
    }

    public func writeVerificationCode(_ code: String) throws {
        try process.writeVerificationCode(code)
    }

    public func initialize(
        username: String,
        password: String,
        verificationCode: String?
    ) async throws -> ProcessResult {
        try await process.initialize(
            username: username,
            password: password,
            verificationCode: verificationCode
        )
    }

    public func logLoginDiagnostics(stage: String) async {
        DiagnosticLog.append("[WrapperLogin][\(stage)] phase=\(process.loginStatus().phase.rawValue)")
    }

    public func loginStatus() async -> AppleMusicWrapperLoginStatus {
        process.loginStatus()
    }

    func verifySession() async throws {
        try await process.verifySession()
    }

    public func ensureServerRunning() async throws {
        try await process.ensureServerRunning()
    }
}
