import Foundation

public enum RuntimeDependency: String, CaseIterable, Identifiable, Codable, Sendable {
    case ffmpeg

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ffmpeg: return "ffmpeg"
        }
    }

    public var executableName: String {
        switch self {
        case .ffmpeg: return "ffmpeg"
        }
    }

    public var installCommand: String {
        switch self {
        case .ffmpeg:
            return "内嵌精简版 ffmpeg 由构建脚本生成，不在应用内安装"
        }
    }

    /// 内嵌在 App Bundle Resources 中的相对路径。
    public var bundledRelativePath: String? {
        switch self {
        case .ffmpeg:
            return "ffmpeg/ffmpeg"
        }
    }

    public var sortPriority: Int {
        switch self {
        case .ffmpeg: return 10
        }
    }
}

public struct DependencyStatus: Identifiable, Equatable, Sendable {
    public var id: String { dependency.id }
    public var dependency: RuntimeDependency
    public var isInstalled: Bool
    public var resolvedPath: String?
    public var detail: String

    public init(dependency: RuntimeDependency, isInstalled: Bool, resolvedPath: String?, detail: String) {
        self.dependency = dependency
        self.isInstalled = isInstalled
        self.resolvedPath = resolvedPath
        self.detail = detail
    }
}

public enum BundledComponent: String, CaseIterable, Identifiable, Codable, Sendable {
    case ncmdump
    case appleMusicDownloader

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ncmdump: return "ncmdump"
        case .appleMusicDownloader: return "apple-music-downloader"
        }
    }

    public var expectedRelativePath: String {
        switch self {
        case .ncmdump:
            return "ncmdump/bin/ncmdump"
        case .appleMusicDownloader:
            return "apple-music-downloader/apple-music-downloader"
        }
    }

    public var upstreamURL: URL {
        switch self {
        case .ncmdump:
            return URL(string: "https://github.com/taurusxin/ncmdump")!
        case .appleMusicDownloader:
            return URL(string: "https://github.com/zhaarey/apple-music-downloader")!
        }
    }
}

public struct BundledComponentStatus: Identifiable, Equatable, Sendable {
    public var id: String { component.id }
    public var component: BundledComponent
    public var isEmbedded: Bool
    public var resolvedURL: URL?
    public var detail: String

    public init(component: BundledComponent, isEmbedded: Bool, resolvedURL: URL?, detail: String) {
        self.component = component
        self.isEmbedded = isEmbedded
        self.resolvedURL = resolvedURL
        self.detail = detail
    }
}
