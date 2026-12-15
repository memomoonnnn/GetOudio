import Darwin
import Foundation

public enum AppleMusicRuntimeComponent: String, CaseIterable, Codable, Identifiable, Sendable {
    case wrapperQEMU
    case appleMusicDownloader

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .wrapperQEMU: return "Apple Music wrapper-lite QEMU"
        case .appleMusicDownloader: return "Apple-Music-Downloader"
        }
    }
}

public struct AppleMusicRuntimeComponentStatus: Codable, Identifiable, Equatable, Sendable {
    public var id: String { component.id }
    public var component: AppleMusicRuntimeComponent
    public var isReady: Bool
    public var resolvedPath: String?
    public var detail: String
    public var installedVersion: String?
    public var targetVersion: String?
    public var updateState: ManagedRuntimeComponentUpdateState?

    public init(
        component: AppleMusicRuntimeComponent,
        isReady: Bool,
        resolvedPath: String?,
        detail: String,
        installedVersion: String? = nil,
        targetVersion: String? = nil,
        updateState: ManagedRuntimeComponentUpdateState? = nil
    ) {
        self.component = component
        self.isReady = isReady
        self.resolvedPath = resolvedPath
        self.detail = detail
        self.installedVersion = installedVersion
        self.targetVersion = targetVersion
        self.updateState = updateState
    }
}

public struct AppleMusicRuntimeInstallResult: Codable, Equatable, Sendable {
    public var installedComponents: [AppleMusicRuntimeComponent]
    public var messages: [String]

    public init(installedComponents: [AppleMusicRuntimeComponent], messages: [String]) {
        self.installedComponents = installedComponents
        self.messages = messages
    }
}

public final class AppleMusicRuntimeManager {
    public enum InstallError: Error, LocalizedError {
        case unsupportedArchitecture(String)
        case invalidPackage(String)

        public var errorDescription: String? {
            switch self {
            case .unsupportedArchitecture(let arch):
                return "暂不支持当前架构：\(arch)"
            case .invalidPackage(let message):
                return message
            }
        }
    }

    public static let qemuVersion = "lite-qemu-3c05cb7"
    public static let qemuArtifactURL = URL(
        string: "https://github.com/memomoonnnn/wrapper/releases/download/\(qemuVersion)/wrapper-lite-qemu-macos-aarch64.zip"
    )!
    public static let qemuArtifactSHA256 = "a1f7f0b85454417a621a3e94b58ed95bb019f3a8a7e12eb68a6ac64133a125d5"
    static let downloadAttemptCount = 9

    private let fileManager: FileManager
    private let runner: ProcessRunner
    private let settingsStore: SettingsStore?
    private let enabledStateURL: URL?
    private let resourceRoot: URL?
    private let qemuArtifactURL: URL
    private let qemuArtifactSHA256: String
    private let progressHandler: @Sendable (AppleMusicRuntimeProgress) -> Void
    private let receiptStore: ManagedRuntimeComponentReceiptStore

    public let rootURL: URL

    public init(
        rootURL: URL,
        runner: ProcessRunner = ProcessRunner(),
        settingsStore: SettingsStore?,
        resourceRoot: URL? = Bundle.main.resourceURL,
        qemuArtifactURL: URL = AppleMusicRuntimeManager.qemuArtifactURL,
        qemuArtifactSHA256: String = AppleMusicRuntimeManager.qemuArtifactSHA256,
        progressHandler: @escaping @Sendable (AppleMusicRuntimeProgress) -> Void = { _ in },
        enabledStateURL: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.rootURL = rootURL
        self.progressHandler = progressHandler
        self.runner = runner
        self.settingsStore = settingsStore
        self.enabledStateURL = enabledStateURL
        self.resourceRoot = resourceRoot
        self.qemuArtifactURL = qemuArtifactURL
        self.qemuArtifactSHA256 = qemuArtifactSHA256
        self.fileManager = fileManager
        self.receiptStore = ManagedRuntimeComponentReceiptStore(rootURL: rootURL, fileManager: fileManager)
    }

    public convenience init(
        container: AgentDataStore,
        runner: ProcessRunner = ProcessRunner(),
        resourceRoot: URL? = Bundle.main.resourceURL,
        progressHandler: (@Sendable (AppleMusicRuntimeProgress) -> Void)? = nil,
        fileManager: FileManager = .default
    ) {
        self.init(
            rootURL: container.url(for: .appleMusicRuntime),
            runner: runner,
            settingsStore: nil,
            resourceRoot: resourceRoot,
            progressHandler: progressHandler ?? { _ in },
            enabledStateURL: container.url(for: .appleMusicRuntimeIPC).appendingPathComponent("runtime-enabled"),
            fileManager: fileManager
        )
    }

    public var downloadsDirectory: URL { rootURL.appendingPathComponent("downloads", isDirectory: true) }
    public var wrapperDataDirectory: URL { rootURL.appendingPathComponent("wrapper-data", isDirectory: true) }
    public var qemuPackageDirectory: URL { rootURL.appendingPathComponent(Self.qemuVersion, isDirectory: true) }
    public var qemuDirectory: URL { qemuPackageDirectory.appendingPathComponent("qemu", isDirectory: true) }
    public var qemuURL: URL { qemuDirectory.appendingPathComponent("bin/qemu-system-x86_64") }
    public var qemuDataImageURL: URL { wrapperDataDirectory.appendingPathComponent("data.img") }
    public var downloaderWorkDirectory: URL { rootURL.appendingPathComponent("downloader-work", isDirectory: true) }

    public static let managedComponentSpecs: [ManagedRuntimeComponentSpec] = [
        ManagedRuntimeComponentSpec(
            component: .wrapperQEMU,
            targetVersion: qemuVersion,
            artifactURL: qemuArtifactURL,
            artifactSHA256: qemuArtifactSHA256
        )
    ]

    public static func managedComponentSpec(for component: AppleMusicRuntimeComponent) -> ManagedRuntimeComponentSpec? {
        managedComponentSpecs.first { $0.component == component }
    }

    public func managedComponentUpdateState(
        _ component: AppleMusicRuntimeComponent,
        isInstalled: Bool
    ) -> ManagedRuntimeComponentUpdateState {
        guard let spec = Self.managedComponentSpec(for: component) else {
            return isInstalled ? .current : .missing
        }
        return receiptStore.updateState(for: spec, isInstalled: isInstalled)
    }

    public var isEnabled: Bool {
        get {
            guard let enabledStateURL else { return settingsStore?.isAppleMusicDownloadEnabled ?? false }
            return fileManager.fileExists(atPath: enabledStateURL.path)
        }
        set {
            guard let enabledStateURL else {
                settingsStore?.isAppleMusicDownloadEnabled = newValue
                return
            }
            if newValue {
                try? fileManager.createDirectory(at: enabledStateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? Data().write(to: enabledStateURL, options: .atomic)
            } else {
                try? fileManager.removeItem(at: enabledStateURL)
            }
        }
    }

    private static func isQEMUVersion(_ name: String) -> Bool {
        name.range(of: #"\Alite-qemu-[0-9a-f]{7,40}\z"#, options: .regularExpression) != nil
    }

    private var qemuUpdateState: ManagedRuntimeComponentUpdateState {
        var directory = qemuDirectory
        if let version = receiptStore.receipt(for: .wrapperQEMU)?.version,
           version != Self.qemuVersion,
           Self.isQEMUVersion(version) {
            directory = rootURL.appendingPathComponent(version).appendingPathComponent("qemu")
        }
        let installed = validProgram(at: directory) && validDisk(at: qemuDataImageURL)
        return managedComponentUpdateState(.wrapperQEMU, isInstalled: installed)
    }

    private func validProgram(at directory: URL) -> Bool {
        let executable = directory.appendingPathComponent("bin/qemu-system-x86_64")
        return fileManager.isExecutableFile(atPath: executable.path)
            && regularFileSize(executable) > 0
            && regularFileSize(directory.appendingPathComponent("vmlinuz-lite-qemu")) > 0
            && regularFileSize(directory.appendingPathComponent("lite-initramfs.cpio.gz")) > 0
    }

    private func validDisk(at url: URL) -> Bool {
        regularFileSize(url) >= 64 * 1024 * 1024
    }

    private func regularFileSize(_ url: URL) -> Int {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true else { return 0 }
        return values.fileSize ?? 0
    }

    public func localComponentStatuses() -> [AppleMusicRuntimeComponentStatus] {
        let state = qemuUpdateState
        let downloader = BundledComponentManager(resourceRoot: resourceRoot).check(.appleMusicDownloader)
        return [
            AppleMusicRuntimeComponentStatus(
                component: .wrapperQEMU,
                isReady: state == .current,
                resolvedPath: qemuURL.path,
                detail: state == .current ? "已安装；服务就绪状态在使用时检查" : "缺少或需要更新 wrapper-lite QEMU",
                installedVersion: receiptStore.receipt(for: .wrapperQEMU)?.version,
                targetVersion: Self.qemuVersion,
                updateState: state
            ),
            AppleMusicRuntimeComponentStatus(
                component: .appleMusicDownloader,
                isReady: downloader.isEmbedded,
                resolvedPath: downloader.resolvedURL?.path,
                detail: downloader.detail
            )
        ]
    }

    public func uninstallManagedRuntime() async throws {
        try await stopManagedRuntime()
        if fileManager.fileExists(atPath: rootURL.path) {
            try fileManager.removeItem(at: rootURL)
        }
        isEnabled = false
    }

    public func stopManagedRuntime() async throws {
        try AppleMusicQEMUProcess(runtimeManager: self).stop()
    }

    public func ensureEnabledAndInstalled() throws {
        guard isEnabled else {
            throw ProcessRunnerError.processFailed("Apple Music 下载功能尚未启用。请先在 Downloader 设置中启用并安装 Runtime。")
        }
        guard qemuUpdateState == .current else {
            throw ProcessRunnerError.processFailed("wrapper-lite QEMU 尚未安装或需要更新。")
        }
    }

    public func installManagedRuntime(useSystemProxy: Bool = false) async throws -> AppleMusicRuntimeInstallResult {
        let previousEnabled = isEnabled
        writeProgress("正在准备 wrapper-lite QEMU...", completed: 0, total: 1, isActive: true)
        do {
            guard Self.hostArchitecture() == "arm64" else {
                throw InstallError.unsupportedArchitecture(Self.hostArchitecture())
            }
            try fileManager.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
            try fileManager.createDirectory(at: wrapperDataDirectory, withIntermediateDirectories: true)
            let runtime = AppleMusicQEMUProcess(runtimeManager: self)
            if qemuUpdateState == .current {
                isEnabled = true
                // An explicit install also retires leftovers from older installers.
                pruneQEMUArtifacts(removeOldPrograms: runtime.canRemoveOldPrograms)
                writeProgress("wrapper-lite QEMU 已就绪", completed: 1, total: 1, isActive: false)
                return AppleMusicRuntimeInstallResult(installedComponents: [], messages: ["wrapper-lite QEMU 已就绪，跳过下载"])
            }

            let archive = try await download(qemuArtifactURL, named: "\(Self.qemuVersion).zip")
            let actualHash = try ManagedRuntimeArtifactVerifier.sha256(of: archive)
            guard actualHash.caseInsensitiveCompare(qemuArtifactSHA256) == .orderedSame else {
                if !qemuArtifactURL.isFileURL { try? fileManager.removeItem(at: archive) }
                throw InstallError.invalidPackage("wrapper-lite QEMU 下载包校验失败。")
            }

            let staging = downloadsDirectory.appendingPathComponent("qemu-stage-\(UUID().uuidString)", isDirectory: true)
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
            defer { try? fileManager.removeItem(at: staging) }
            let extraction = try await runner.run(
                executablePath: "/usr/bin/ditto",
                arguments: ["-x", "-k", archive.path, staging.path]
            )
            guard extraction.succeeded else {
                throw InstallError.invalidPackage("无法解包 wrapper-lite QEMU。")
            }
            let sourceQEMU = staging.appendingPathComponent("qemu", isDirectory: true)
            let blankDisk = sourceQEMU.appendingPathComponent("data.img")
            guard validProgram(at: sourceQEMU), validDisk(at: blankDisk) else {
                throw InstallError.invalidPackage("wrapper-lite QEMU 发布包缺少必要文件。")
            }

            // The account disk is mutable and deliberately lives outside the versioned package.
            if !fileManager.fileExists(atPath: qemuDataImageURL.path) {
                let temporaryDisk = wrapperDataDirectory.appendingPathComponent(".data-\(UUID().uuidString).img")
                defer { try? fileManager.removeItem(at: temporaryDisk) }
                try fileManager.copyItem(at: blankDisk, to: temporaryDisk)
                try runtime.clearAuthenticationState()
                try fileManager.moveItem(at: temporaryDisk, to: qemuDataImageURL)
            }
            guard validDisk(at: qemuDataImageURL) else {
                throw InstallError.invalidPackage("现有 Apple Music 数据镜像不完整，已保留原文件。")
            }
            // An older release can still own the disk and port even when the target directory is new.
            try Task.checkCancellation()
            let resumeServer = try runtime.prepareForUpdate()
            let previousPackage = rootURL.appendingPathComponent(".qemu-previous-\(UUID().uuidString)", isDirectory: true)
            if fileManager.fileExists(atPath: qemuPackageDirectory.path) {
                try fileManager.moveItem(at: qemuPackageDirectory, to: previousPackage)
            }
            do {
                try fileManager.moveItem(at: staging, to: qemuPackageDirectory)
                do {
                    try receiptStore.save(ManagedRuntimeComponentReceipt(
                        component: .wrapperQEMU,
                        version: Self.qemuVersion,
                        artifactSHA256: actualHash
                    ))
                } catch {
                    try fileManager.moveItem(at: qemuPackageDirectory, to: staging)
                    throw error
                }
            } catch {
                if fileManager.fileExists(atPath: previousPackage.path) {
                    try fileManager.moveItem(at: previousPackage, to: qemuPackageDirectory)
                }
                throw error
            }
            if fileManager.fileExists(atPath: previousPackage.path) {
                try? fileManager.removeItem(at: previousPackage)
            }
            isEnabled = true
            // Only restore a service that was already running. Fresh installs and
            // status queries must not boot a guest.
            var removeOldPrograms = true
            if resumeServer {
                writeProgress("正在恢复 wrapper-lite QEMU 服务...", completed: 0, total: 1, isActive: true)
                do {
                    try await runtime.ensureServerRunning(useSystemProxy: useSystemProxy)
                } catch {
                    removeOldPrograms = false
                    DiagnosticLog.append("[Install] QEMU 已更新，服务将在下次下载时重试启动。")
                }
            }
            pruneQEMUArtifacts(removeOldPrograms: removeOldPrograms)
            writeProgress("wrapper-lite QEMU 安装完成", completed: 1, total: 1, isActive: false)
            return AppleMusicRuntimeInstallResult(
                installedComponents: [.wrapperQEMU],
                messages: ["wrapper-lite QEMU 已安装"]
            )
        } catch {
            isEnabled = previousEnabled
            writeProgress("wrapper-lite QEMU 安装失败：\(error.localizedDescription)", completed: 0, total: 1, isActive: false)
            throw error
        }
    }

    // Only called after an install has committed. Cleanup failures must not
    // invalidate the receipt or undo a working installation.
    private func pruneQEMUArtifacts(removeOldPrograms: Bool) {
        guard qemuUpdateState == .current else { return }
        let source = qemuArtifactURL.isFileURL ? qemuArtifactURL.resolvingSymlinksInPath().path : nil
        removeManagedItems(in: downloadsDirectory) { url, type in
            type == .typeRegular && url.pathExtension == "zip"
                && Self.isQEMUVersion(url.deletingPathExtension().lastPathComponent)
                && url.resolvingSymlinksInPath().path != source
        }
        guard removeOldPrograms else { return }
        let current = qemuURL.resolvingSymlinksInPath().path
        removeManagedItems(in: rootURL) { url, type in
            guard type == .typeDirectory, url.lastPathComponent != Self.qemuVersion,
                  Self.isQEMUVersion(url.lastPathComponent) else { return false }
            let prefix = url.resolvingSymlinksInPath().path + "/"
            return !current.hasPrefix(prefix) && source?.hasPrefix(prefix) != true
                && validProgram(at: url.appendingPathComponent("qemu"))
        }
    }

    private func removeManagedItems(in directory: URL, matching shouldRemove: (URL, FileAttributeType) -> Bool) {
        do {
            // Never follow a symlinked downloads directory into another location.
            let attributes = try fileManager.attributesOfItem(atPath: directory.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory else { return }
            for url in try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                do {
                    guard let type = try fileManager.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType,
                          shouldRemove(url, type) else { continue }
                    try fileManager.removeItem(at: url)
                } catch {
                    DiagnosticLog.append("[Install] 清理 QEMU 旧文件失败，错误码 \((error as NSError).code)")
                }
            }
        } catch {
            DiagnosticLog.append("[Install] 检查 QEMU 清理目录失败，错误码 \((error as NSError).code)")
        }
    }

    public static func hostArchitecture() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        return mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(String(UnicodeScalar(UInt8(value))))
        }
    }

    private func download(_ url: URL, named name: String) async throws -> URL {
        if url.isFileURL {
            DiagnosticLog.append("[Install] 使用本地文件：\(url.path)")
            return url
        }

        let destination = downloadsDirectory.appendingPathComponent(name)
        let partial = downloadsDirectory.appendingPathComponent("\(name).part")
        DiagnosticLog.append("[Install] 开始下载：\(url.absoluteString) → \(destination.path)")
        if fileManager.fileExists(atPath: destination.path) {
            let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > 0 {
                DiagnosticLog.append("[Install] 使用已下载缓存：\(destination.path) (\(size) bytes)")
                return destination
            }
            try fileManager.removeItem(at: destination)
        }

        let existingBytes = (try? partial.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if existingBytes > 0 {
            DiagnosticLog.append("[Install] 从 \(existingBytes) bytes 继续下载：\(partial.path)")
        }

        var lastError = "下载中断：\(url.absoluteString)"
        for attempt in 1...Self.downloadAttemptCount {
            let bytesBeforeAttempt = (try? partial.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let result = try await runner.run(
                executablePath: "/usr/bin/curl",
                arguments: Self.downloadArguments(url: url, partial: partial)
            )
            let bytesAfterAttempt = (try? partial.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0

            guard bytesAfterAttempt >= bytesBeforeAttempt else {
                throw ProcessRunnerError.processFailed(
                    "下载缓存异常缩小：\(bytesBeforeAttempt) → \(bytesAfterAttempt) bytes"
                )
            }
            if result.succeeded {
                break
            }

            lastError = result.standardError.isEmpty ? lastError : result.standardError
            DiagnosticLog.append(
                "[Install] 下载中断 attempt=\(attempt)/\(Self.downloadAttemptCount) "
                    + "exit=\(result.exitCode) partial=\(bytesAfterAttempt) "
                    + "advanced=\(bytesAfterAttempt - bytesBeforeAttempt) "
                    + "stderr=\(trimForLog(result.standardError))"
            )
            guard attempt < Self.downloadAttemptCount else {
                throw ProcessRunnerError.processFailed(lastError)
            }
            try await Task.sleep(for: .seconds(2))
        }

        let fileSize = (try? partial.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard fileSize > 0 else {
            throw ProcessRunnerError.processFailed("下载完成但文件为空：\(url.absoluteString)")
        }
        removeQuarantine(from: partial)
        try fileManager.moveItem(at: partial, to: destination)
        DiagnosticLog.append("[Install] 下载完成：\(name) (\(fileSize) bytes)")
        return destination
    }

    static func downloadArguments(url: URL, partial: URL) -> [String] {
        [
            "--location",
            "--fail",
            "--silent",
            "--show-error",
            "--continue-at", "-",
            "--connect-timeout", "30",
            "--speed-limit", "1",
            "--speed-time", "120",
            "--output", partial.path,
            url.absoluteString
        ]
    }

    private func writeProgress(
        _ message: String,
        completed: Int,
        total: Int,
        isActive: Bool
    ) {
        let progress = AppleMusicRuntimeProgress(
            message: message,
            completedUnitCount: completed,
            totalUnitCount: total,
            isActive: isActive,
            statuses: localComponentStatuses()
        )
        progressHandler(progress)
    }

    /// Removes Gatekeeper quarantine from an externally managed executable.
    /// The runtime worker is deliberately outside the App Sandbox, so it can use
    /// the supported xattr removal path instead of relying on inode replacement.
    private func removeQuarantine(from url: URL) {
        let attribute = "com.apple.quarantine"
        if removexattr(url.path, attribute, 0) == 0 {
            DiagnosticLog.append("[Install] 已移除 quarantine：\(url.path)")
            return
        }
        if errno == ENOATTR {
            return
        }

        let xattrError = errno
        DiagnosticLog.append("[Install] removexattr 失败 errno=\(xattrError)，尝试重建：\(url.path)")
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else {
            DiagnosticLog.append("[Install] 无法读取文件以重建：\(url.path)")
            return
        }

        let dir = url.deletingLastPathComponent()
        let tmp = dir.appendingPathComponent(".\(url.lastPathComponent).clean")

        do {
            try data.write(to: tmp, options: .atomic)
            try FileManager.default.removeItem(at: url)
            try FileManager.default.moveItem(at: tmp, to: url)
            DiagnosticLog.append("[Install] 已重建（无 quarantine）：\(url.path)")
        } catch {
            DiagnosticLog.append("[Install] 重建文件失败：\(error.localizedDescription)")
            try? FileManager.default.removeItem(at: tmp)
        }
    }

    private func trimForLog(_ text: String, limit: Int = 600) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        return String(trimmed.prefix(limit)) + "...<truncated>"
    }
}
