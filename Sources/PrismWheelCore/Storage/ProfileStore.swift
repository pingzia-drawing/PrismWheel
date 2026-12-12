import Foundation

public enum ProfileStoreError: Error, LocalizedError, Equatable {
    case invalidProfileCount
    case unsupportedSchemaVersion(Int)
    case encodingFailed
    case decodingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidProfileCount:
            return "至少需要保留一个轮盘配置。"
        case .unsupportedSchemaVersion(let version):
            return "不支持的配置文件版本：v\(version)"
        case .encodingFailed:
            return "配置序列化失败。"
        case .decodingFailed(let detail):
            return "配置解析失败：\(detail)"
        }
    }
}

public struct ProfileStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            self.fileURL = appSupport
                .appendingPathComponent("PrismWheel", isDirectory: true)
                .appendingPathComponent("profiles.json")
        }
    }

    public func loadOrCreateDefault() -> WheelConfiguration {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            let starter = WheelConfiguration.starterDefault()
            try? save(starter)
            return starter
        }
        do {
            let data = try Data(contentsOf: fileURL)
            return try decodeConfiguration(from: data)
        } catch {
            return WheelConfiguration.starterDefault()
        }
    }

    public func save(_ config: WheelConfiguration) throws {
        guard !config.profiles.isEmpty else {
            throw ProfileStoreError.invalidProfileCount
        }
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try encodeConfiguration(config)
        try data.write(to: fileURL, options: [.atomic])
    }

    public func encodeConfiguration(_ config: WheelConfiguration) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            return try encoder.encode(config)
        } catch {
            throw ProfileStoreError.encodingFailed
        }
    }

    public func decodeConfiguration(from data: Data) throws -> WheelConfiguration {
        let decoder = JSONDecoder()
        var config: WheelConfiguration
        do {
            config = try decoder.decode(WheelConfiguration.self, from: data)
        } catch {
            throw ProfileStoreError.decodingFailed(error.localizedDescription)
        }
        guard config.schemaVersion <= WheelConfiguration.currentSchemaVersion else {
            throw ProfileStoreError.unsupportedSchemaVersion(config.schemaVersion)
        }
        guard !config.profiles.isEmpty else {
            throw ProfileStoreError.invalidProfileCount
        }
        // Migrate legacy v1/v2 defaults smoothly to v3 (0.5s Command long-press + Concentric Arc defaults)
        if config.schemaVersion < 3 {
            if config.schemaVersion < 2
                && config.trigger.kind == .hotkeyCombo
                && config.trigger.keyCode == 49
                && config.trigger.modifiers == (ModifierMask.option | ModifierMask.control)
            {
                config.trigger.kind = .longPressModifier
                config.trigger.modifiers = ModifierMask.command
            }
            if config.trigger.kind == .longPressModifier && config.trigger.holdDurationMs == 1000 {
                config.trigger.holdDurationMs = 500
            }
            if config.trigger.deadZoneRadius < 32 {
                config.trigger.deadZoneRadius = 34.0
            }
            if config.trigger.ringRadius < 104 {
                config.trigger.ringRadius = 110.0
            }
            config.schemaVersion = WheelConfiguration.currentSchemaVersion
        }
        return config
    }
}
