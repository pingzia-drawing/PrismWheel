import AppKit
import Observation
import PrismWheelCore
import SwiftUI
import UniformTypeIdentifiers

/// Loads Apple's built-in SF Symbols catalog directly from macOS `CoreGlyphs.bundle`
/// (with graceful fallback to a rich curated set).
@MainActor
final class AppleSymbolCatalog {
    static let shared = AppleSymbolCatalog()

    enum Category: String, CaseIterable, Identifiable {
        case featured = "精选"
        case design = "设计"
        case people = "人物与沟通"
        case office = "文档与办公"
        case system = "设备与系统"
        case arrows = "箭头与媒体"
        case all = "全部"
        var id: String { rawValue }
    }

    private let featuredSymbols: [String] = [
        "sparkles", "paintbrush.fill", "eyedropper", "camera.viewfinder",
        "wand.and.stars", "lasso", "crop", "square.on.circle",
        "rectangle.lefthalf.filled", "rectangle.righthalf.filled", "rectangle.split.2x1", "bolt.fill",
        "magnifyingglass", "plus.square", "xmark.square", "arrow.uturn.backward",
        "folder.fill", "doc.on.clipboard", "doc.text.fill", "text.alignleft",
        "square.stack.3d.up", "terminal.fill", "safari.fill", "globe",
        "menubar.rectangle", "paperplane.fill", "star.fill", "bookmark.fill",
        "command", "keyboard", "scissors", "trash",
        "gearshape.fill", "cpu", "brain.head.profile", "photo.fill"
    ]

    private var allSymbols: [String] = []
    private var byCategory: [Category: [String]] = [:]
    private var isLoaded = false

    private init() {}

    func ensureLoaded() {
        guard !isLoaded else { return }
        isLoaded = true
        byCategory[.featured] = featuredSymbols

        let plistPath = "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/symbol_categories.plist"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: plistPath)),
              let raw = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: [String]]
        else {
            allSymbols = featuredSymbols
            for cat in Category.allCases where cat != .featured {
                byCategory[cat] = featuredSymbols
            }
            return
        }

        let excludedSuffixes = [".ar", ".hi", ".he", ".rtl", ".zh", ".ja", ".ko", ".th", ".el", ".km", ".my", ".bn", ".gu", ".kn", ".ml", ".or", ".pa", ".si", ".ta", ".te"]

        var buckets: [Category: [String]] = [
            .featured: featuredSymbols,
            .design: [],
            .people: [],
            .office: [],
            .system: [],
            .arrows: []
        ]
        var filteredAll: [String] = []
        filteredAll.reserveCapacity(4000)

        for (name, cats) in raw {
            if excludedSuffixes.contains(where: { name.hasSuffix($0) }) { continue }
            filteredAll.append(name)

            let catSet = Set(cats)
            if !catSet.isDisjoint(with: ["draw", "editing", "shapes", "cameraandphotos", "multicolor"]) {
                buckets[.design, default: []].append(name)
            }
            if !catSet.isDisjoint(with: ["human", "communication"]) {
                buckets[.people, default: []].append(name)
            }
            if !catSet.isDisjoint(with: ["objectsandtools", "textformatting", "commerce"]) {
                buckets[.office, default: []].append(name)
            }
            if !catSet.isDisjoint(with: ["devices", "connectivity", "privacyandsecurity", "keyboard"]) {
                buckets[.system, default: []].append(name)
            }
            if !catSet.isDisjoint(with: ["arrows", "media", "nature", "weather"]) {
                buckets[.arrows, default: []].append(name)
            }
        }

        filteredAll.sort()
        allSymbols = filteredAll
        for key in buckets.keys where key != .featured {
            buckets[key]?.sort()
        }
        buckets[.all] = filteredAll
        byCategory = buckets
    }

    func symbols(in category: Category, query: String, limit: Int = 180) -> [String] {
        ensureLoaded()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let pool = trimmed.isEmpty ? (byCategory[category] ?? featuredSymbols) : allSymbols
        if trimmed.isEmpty {
            return Array(pool.prefix(limit))
        }
        return Array(pool.lazy.filter { $0.lowercased().contains(trimmed) }.prefix(limit))
    }
}

@MainActor
@Observable
final class IconColorPickerState {
    enum IconTab: String, CaseIterable, Identifiable {
        case appleSymbols = "苹果图标"
        case emoji = "Emoji"
        case svg = "SVG 代码"
        case custom = "图片/App"
        var id: String { rawValue }
    }

    var selectedTab: IconTab = .appleSymbols
    var selectedCategory: AppleSymbolCatalog.Category = .featured
    var searchQuery: String = ""
    var emojiInput: String = ""
    var svgDraft: String = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\"><polygon points=\"12 2 15 9 22 9 16.5 14 18.5 21 12 17 5.5 21 7.5 14 2 9 9 9 12 2\"/></svg>"
}

/// Apple macOS 26 Finder-inspired Icon & Highlight Color Picker:
/// - 8 Apple Tag Colors + native macOS ColorPicker
/// - Built-in searchable Apple SF Symbols library (6,000+ icons)
/// - Emoji quick grid + system Emoji palette trigger
/// - Native SVG code paste & preview
/// - Local PNG/JPG/SVG/ICNS upload & App icon extraction
struct AppleIconColorPickerView: View {
    @Binding var icon: IconSource
    @Binding var tintHex: String?
    @Bindable var state: IconColorPickerState
    let onPickAppIcon: () -> Void

    private let appleSwatches: [(name: String, hex: String)] = [
        ("红", "#FF3B30"),
        ("橙", "#FF9500"),
        ("黄", "#FFCC00"),
        ("绿", "#34C759"),
        ("蓝", "#007AFF"),
        ("紫", "#AF52DE"),
        ("灰", "#8E8E93")
    ]

    private let curatedEmojis: [String] = [
        "🎨", "✨", "⚡", "🚀", "🧠", "🤖", "🎯", "🔥",
        "📐", "🖌️", "✂️", "📷", "🎬", "🎵", "📁", "📋",
        "🔍", "🔗", "🌐", "💻", "⌨️", "🖱️", "🛠️", "⚙️",
        "📝", "📌", "🔖", "💡", "🌈", "💎", "🧩", "📦",
        "🗂️", "🖼️", "📊", "📈", "💬", "📧", "🔒", "🌙",
        "☀️", "🔇", "🔊", "⭐", "❤️", "🟢", "🔵", "🟣"
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 1. Apple Finder-style Color Swatches + System Color Wheel
            VStack(alignment: .leading, spacing: 6) {
                Text("高亮颜色（预设 + 系统色盘）")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    // None / follow system accent
                    Button {
                        tintHex = nil
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Color.primary.opacity(0.08))
                                .frame(width: 22, height: 22)
                            Image(systemName: "line.diagonal")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .overlay {
                            Circle()
                                .strokeBorder(tintHex == nil ? Color.accentColor : Color.primary.opacity(0.18), lineWidth: tintHex == nil ? 2 : 0.75)
                        }
                    }
                    .buttonStyle(.plain)
                    .help("无自定义色（跟随系统强调色）")

                    ForEach(appleSwatches, id: \.hex) { swatch in
                        let isSelected = tintHex?.uppercased() == swatch.hex.uppercased()
                        Button {
                            tintHex = swatch.hex
                        } label: {
                            Circle()
                                .fill(Color(hex: swatch.hex) ?? .accentColor)
                                .frame(width: 22, height: 22)
                                .overlay {
                                    if isSelected {
                                        Circle()
                                            .strokeBorder(Color.white, lineWidth: 2)
                                            .padding(1)
                                    }
                                }
                                .overlay {
                                    Circle()
                                        .strokeBorder(isSelected ? Color.primary : Color.black.opacity(0.12), lineWidth: isSelected ? 1.5 : 0.5)
                                }
                        }
                        .buttonStyle(.plain)
                        .help(swatch.name)
                    }

                    Spacer(minLength: 4)

                    // Native macOS Color Wheel Picker
                    ColorPicker(
                        "",
                        selection: Binding<Color>(
                            get: { tintHex.flatMap { Color(hex: $0) } ?? Color.accentColor },
                            set: { newColor in
                                if let hex = newColor.toHexString() {
                                    tintHex = hex
                                }
                            }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .help("调出 macOS 系统调色盘自由选色")
                }
            }

            Divider()

            // 2. Icon Source Mode Tabs
            Picker("", selection: $state.selectedTab) {
                ForEach(IconColorPickerState.IconTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .controlSize(.small)

            // 3. Tab Content
            switch state.selectedTab {
            case .appleSymbols:
                appleSymbolsTab
            case .emoji:
                emojiTab
            case .svg:
                svgTab
            case .custom:
                customImageAndAppTab
            }
        }
    }

    // MARK: - Apple SF Symbols Browser

    private var appleSymbolsTab: some View {
        let results = AppleSymbolCatalog.shared.symbols(in: state.selectedCategory, query: state.searchQuery, limit: 150)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("搜索苹果内置 SF Symbols（如 brush / arrow / star）", text: $state.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.caption)
                if !state.searchQuery.isEmpty {
                    Button {
                        state.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .textBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.12), lineWidth: 0.75))

            if state.searchQuery.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(AppleSymbolCatalog.Category.allCases) { cat in
                            let active = state.selectedCategory == cat
                            Button(cat.rawValue) {
                                state.selectedCategory = cat
                            }
                            .font(.caption2.weight(active ? .semibold : .regular))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(active ? Color.accentColor.opacity(0.20) : Color.primary.opacity(0.06)))
                            .foregroundStyle(active ? Color.accentColor : Color.primary)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                    ForEach(results, id: \.self) { sym in
                        let active = icon == .sfSymbol(sym)
                        Button {
                            icon = .sfSymbol(sym)
                        } label: {
                            Image(systemName: sym)
                                .font(.system(size: 14))
                                .frame(width: 34, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(active ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.045))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(active ? Color.accentColor : Color.clear, lineWidth: 1.2)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(sym)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(height: 155)
        }
    }

    // MARK: - Emoji Picker

    private var emojiTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("输入任意 Emoji", text: $state.emojiInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.body)
                    .frame(width: 110)
                    .onChange(of: state.emojiInput) { _, newValue in
                        if let firstChar = newValue.trimmingCharacters(in: .whitespacesAndNewlines).first {
                            icon = .emoji(String(firstChar))
                        }
                    }

                Button {
                    NSApp.orderFrontCharacterPalette(nil)
                } label: {
                    Label("系统 Emoji 面板", systemImage: "face.smiling")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 8), spacing: 5) {
                    ForEach(curatedEmojis, id: \.self) { em in
                        let active = icon == .emoji(em)
                        Button {
                            icon = .emoji(em)
                            state.emojiInput = em
                        } label: {
                            Text(em)
                                .font(.system(size: 17))
                                .frame(width: 32, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(active ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.04))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(active ? Color.accentColor : Color.clear, lineWidth: 1.2)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: 145)
        }
    }

    // MARK: - SVG Code Editor & Live Preview

    private var svgTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.primary.opacity(0.06))
                    if let preview = IconCache.shared.svgImage(code: currentSVGCode) {
                        Image(nsImage: preview)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 28, height: 28)
                    } else {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Button("应用此 SVG 图标") {
                            icon = .svgCode(state.svgDraft)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button("导入 .svg 文件...") {
                            importSVGFile()
                        }
                        .controlSize(.small)
                    }
                    Text("直接粘贴 <svg>...</svg> 代码即可原生高清渲染")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            TextEditor(text: $state.svgDraft)
                .font(.system(size: 11, design: .monospaced))
                .frame(height: 110)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.15)))
                .onAppear {
                    if case .svgCode(let existing) = icon {
                        state.svgDraft = existing
                    }
                }
        }
    }

    private var currentSVGCode: String {
        state.svgDraft
    }

    // MARK: - Custom Image Upload & App Icon Extraction

    private var customImageAndAppTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    importCustomImageFile()
                } label: {
                    Label("上传本地图片 (PNG/JPG/SVG/ICNS)", systemImage: "photo.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            Button {
                onPickAppIcon()
            } label: {
                Label("从「应用程序」提取任意 App 图标...", systemImage: "app.dashed")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if case .customImage(let path) = icon {
                Text("当前图片：\(URL(fileURLWithPath: path).lastPathComponent)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text("提示：上传的图片会自动复制到应用私有图标目录，移动或删除原文件也不会丢失图标。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }

    private func importSVGFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.svg]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return }
        state.svgDraft = text
        icon = .svgCode(text)
    }

    private func importCustomImageFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .svg, .icns, .webP, .tiff]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        if url.pathExtension.lowercased() == "svg",
           let svgText = try? String(contentsOf: url, encoding: .utf8)
        {
            state.svgDraft = svgText
            icon = .svgCode(svgText)
            return
        }

        // Copy into persistent Application Support/PrismWheel/CustomIcons/
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let iconDir = appSupport.appendingPathComponent("PrismWheel/CustomIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: iconDir, withIntermediateDirectories: true)
        let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension
        let dest = iconDir.appendingPathComponent("\(UUID().uuidString).\(ext)")
        do {
            try FileManager.default.copyItem(at: url, to: dest)
            icon = .customImage(dest.path)
        } catch {
            icon = .customImage(url.path)
        }
    }
}

extension Color {
    func toHexString() -> String? {
        let nsColor = NSColor(self)
        guard let srgb = nsColor.usingColorSpace(.sRGB) else { return nil }
        let r = Int(round(srgb.redComponent * 255))
        let g = Int(round(srgb.greenComponent * 255))
        let b = Int(round(srgb.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
