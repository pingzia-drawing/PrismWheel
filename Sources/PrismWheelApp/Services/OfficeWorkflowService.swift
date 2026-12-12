import AppKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import PrismWheelCore
import UniformTypeIdentifiers
import Vision

/// Native macOS Office & Academic Document Automation Engine:
/// - Batch image conversion & resizing (`sips` / `ImageIO`)
/// - Batch archive extraction (`ditto` / `tar` / `Keka`) & ZIP packaging
/// - Word (.docx/.doc/.pages/.rtf) -> PDF batch export (LibreOffice / Apple Pages)
/// - Deterministic Chinese University / Official `.docx` auto-formatter (Python 3 stdlib XML, non-destructive)
/// - Native `PDFKit` multi-file merge & JPEG-recompressed PDF shrinking
/// - Native Apple `Vision` offline Chinese/English screenshot OCR
/// - Finder batch date-prefixing, dated-folder archiving & path list copy
@MainActor
final class OfficeWorkflowService {
    static let shared = OfficeWorkflowService()
    private init() {}

    func execute(_ kind: OfficeActionKind) async {
        switch kind {
        case .convertImages(let format, let maxWidth):
            await convertImages(format: format, maxWidth: maxWidth)
        case .batchUnzip:
            await batchUnzip()
        case .compressToZip:
            await compressToZip()
        case .wordToPDF:
            await convertWordToPDF()
        case .formatDocx(let spec):
            await formatDocxFiles(spec: spec)
        case .mergePDFsAndImages:
            await mergePDFsAndImages()
        case .compressPDF(let quality):
            await compressPDFs(quality: quality)
        case .screenshotOCR(let cleanLineBreaks):
            await performScreenshotOCR(cleanLineBreaks: cleanLineBreaks)
        case .batchPrefixDate:
            await batchPrefixDate()
        case .archiveToDatedFolder:
            await archiveToDatedFolder()
        case .copySelectedPaths:
            await copySelectedPaths()
        }
    }

    // MARK: - Finder Selection Resolver (with NSOpenPanel smart fallback)

    private func resolveTargetFiles(
        allowedExtensions: Set<String>?,
        allowedContentTypes: [UTType],
        prompt: String,
        allowDirectories: Bool = false
    ) async -> [URL] {
        let finderURLs = await fetchFinderSelectionURLs()
        if !finderURLs.isEmpty {
            if let allowedExtensions {
                let matched = finderURLs.filter { allowedExtensions.contains($0.pathExtension.lowercased()) }
                if !matched.isEmpty { return matched }
            } else {
                return finderURLs
            }
        }

        // Smart fallback: prompt user cleanly with native NSOpenPanel
        let panel = NSOpenPanel()
        panel.message = prompt
        panel.prompt = "开始处理"
        panel.canChooseFiles = true
        panel.canChooseDirectories = allowDirectories
        panel.allowsMultipleSelection = true
        if !allowedContentTypes.isEmpty {
            panel.allowedContentTypes = allowedContentTypes
        }
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return [] }
        return panel.urls
    }

    private func fetchFinderSelectionURLs() async -> [URL] {
        let script = """
        tell application "System Events"
            if not (exists process "Finder") then return ""
        end tell
        tell application "Finder"
            set sel to selection
            if (count of sel) is 0 then return ""
            set outPaths to ""
            repeat with f in sel
                set outPaths to outPaths & POSIX path of (f as alias) & linefeed
            end repeat
            return outPaths
        end tell
        """
        let output = await runCommandCapture(executable: "/usr/bin/osascript", arguments: ["-e", script])
        return output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0) }
    }

    // MARK: - 1. Batch Image Format Conversion & Resize

    private func convertImages(format: ImageOutputFormat, maxWidth: Int?) async {
        let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "heif", "webp", "tif", "tiff", "bmp", "gif"]
        let urls = await resolveTargetFiles(
            allowedExtensions: imageExts,
            allowedContentTypes: [.image],
            prompt: "选择要批量转换格式的图片"
        )
        guard !urls.isEmpty else { return }

        FeedbackHUDController.shared.show(message: "正在转换 \(urls.count) 张图片...", symbol: "photo.stack.fill", durationMs: 1800)

        let convertedCount = await Task.detached { () -> Int in
            var ok = 0
            let sipsFormat: String
            switch format {
            case .jpeg: sipsFormat = "jpeg"
            case .png: sipsFormat = "png"
            case .heic: sipsFormat = "heic"
            case .webp: sipsFormat = "webp"
            }

            for url in urls {
                let dir = url.deletingLastPathComponent()
                let stem = url.deletingPathExtension().lastPathComponent
                let suffix = maxWidth != nil ? "_\(maxWidth!)" : ""
                let outURL = Self.uniqueFileURL(in: dir, stem: "\(stem)\(suffix)", ext: format.rawValue)

                if format == .webp, Self.convertImageWithImageIO(source: url, dest: outURL, uti: "org.webmproject.webp", maxWidth: maxWidth) {
                    ok += 1
                    continue
                }

                var args = ["-s", "format", sipsFormat]
                if format == .jpeg {
                    args += ["-s", "formatOptions", "88"]
                }
                if let maxWidth {
                    args += ["--resampleWidth", "\(maxWidth)"]
                }
                args += [url.path, "--out", outURL.path]

                let exitCode = Self.runSync(executable: "/usr/bin/sips", arguments: args)
                if exitCode == 0 && FileManager.default.fileExists(atPath: outURL.path) {
                    ok += 1
                } else if format == .webp {
                    // Graceful fallback to JPEG if OS sips/ImageIO lacks WebP encoder
                    let fallbackURL = Self.uniqueFileURL(in: dir, stem: "\(stem)_compressed", ext: "jpg")
                    var fbArgs = ["-s", "format", "jpeg", "-s", "formatOptions", "84"]
                    if let maxWidth { fbArgs += ["--resampleWidth", "\(maxWidth)"] }
                    fbArgs += [url.path, "--out", fallbackURL.path]
                    if Self.runSync(executable: "/usr/bin/sips", arguments: fbArgs) == 0 {
                        ok += 1
                    }
                }
            }
            return ok
        }.value

        if convertedCount > 0 {
            FeedbackHUDController.shared.show(
                message: "已转换 \(convertedCount) 张图片为 \(format.rawValue.uppercased())",
                symbol: "checkmark.circle.fill"
            )
        } else {
            FeedbackHUDController.shared.show(message: "图片转换失败，请检查文件格式", symbol: "exclamationmark.triangle.fill", isWarning: true)
        }
    }

    private nonisolated static func convertImageWithImageIO(source: URL, dest: URL, uti: String, maxWidth: Int?) -> Bool {
        guard let src = CGImageSourceCreateWithURL(source as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(src, 0, nil)
        else { return false }

        let targetImage: CGImage
        if let maxWidth, cgImage.width > maxWidth {
            let scale = CGFloat(maxWidth) / CGFloat(cgImage.width)
            let newH = max(1, Int(round(CGFloat(cgImage.height) * scale)))
            guard let ctx = CGContext(
                data: nil,
                width: maxWidth,
                height: newH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: maxWidth, height: newH))
            guard let scaled = ctx.makeImage() else { return false }
            targetImage = scaled
        } else {
            targetImage = cgImage
        }

        guard let dst = CGImageDestinationCreateWithURL(dest as CFURL, uti as CFString, 1, nil) else {
            return false
        }
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85]
        CGImageDestinationAddImage(dst, targetImage, props as CFDictionary)
        return CGImageDestinationFinalize(dst)
    }

    // MARK: - 2. Batch Unzip & Compress to ZIP

    private func batchUnzip() async {
        let archiveExts: Set<String> = ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz"]
        let urls = await resolveTargetFiles(
            allowedExtensions: archiveExts,
            allowedContentTypes: [.archive, .zip, .gzip],
            prompt: "选择要批量解压的压缩包"
        )
        guard !urls.isEmpty else { return }

        FeedbackHUDController.shared.show(message: "正在批量解压 \(urls.count) 个压缩包...", symbol: "shippingbox.and.arrow.backward.fill", durationMs: 1800)

        let kekaPath = "/Applications/Keka.app"
        let hasKeka = FileManager.default.fileExists(atPath: kekaPath)

        let result = await Task.detached { () -> (extracted: Int, delegatedToKeka: Int) in
            var extracted = 0
            var kekaFiles: [String] = []

            for url in urls {
                let ext = url.pathExtension.lowercased()
                let dir = url.deletingLastPathComponent()
                var stem = url.deletingPathExtension().lastPathComponent
                if stem.lowercased().hasSuffix(".tar") {
                    stem = String(stem.dropLast(4))
                }
                let outDir = Self.uniqueDirectoryURL(in: dir, name: stem)

                if ext == "zip" {
                    try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
                    if Self.runSync(executable: "/usr/bin/ditto", arguments: ["-x", "-k", url.path, outDir.path]) == 0 {
                        extracted += 1
                    }
                } else if ["tar", "gz", "tgz", "bz2", "xz"].contains(ext) {
                    try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
                    if Self.runSync(executable: "/usr/bin/tar", arguments: ["-xf", url.path, "-C", outDir.path]) == 0 {
                        extracted += 1
                    }
                } else if hasKeka {
                    kekaFiles.append(url.path)
                }
            }

            if !kekaFiles.isEmpty {
                _ = Self.runSync(executable: "/usr/bin/open", arguments: ["-a", kekaPath] + kekaFiles)
            }
            return (extracted, kekaFiles.count)
        }.value

        if result.extracted > 0 || result.delegatedToKeka > 0 {
            let msg: String
            if result.delegatedToKeka > 0 && result.extracted > 0 {
                msg = "已解压 \(result.extracted) 个 + 交由 Keka 处理 \(result.delegatedToKeka) 个"
            } else if result.delegatedToKeka > 0 {
                msg = "已交由 Keka 解压 \(result.delegatedToKeka) 个压缩包"
            } else {
                msg = "已批量解压 \(result.extracted) 个压缩包到独立目录"
            }
            FeedbackHUDController.shared.show(message: msg, symbol: "checkmark.circle.fill")
        } else {
            FeedbackHUDController.shared.show(message: "未找到支持解压的文件", symbol: "exclamationmark.triangle.fill", isWarning: true)
        }
    }

    private func compressToZip() async {
        let urls = await resolveTargetFiles(
            allowedExtensions: nil,
            allowedContentTypes: [],
            prompt: "选择要打包为 ZIP 的文件或文件夹",
            allowDirectories: true
        )
        guard !urls.isEmpty else { return }

        let parentDir = urls[0].deletingLastPathComponent()
        let zipStem: String
        if urls.count == 1 {
            zipStem = urls[0].deletingPathExtension().lastPathComponent
        } else {
            zipStem = "归档_\(Self.compactDateTimeString())"
        }
        let zipURL = Self.uniqueFileURL(in: parentDir, stem: zipStem, ext: "zip")

        let success = await Task.detached { () -> Bool in
            // Stage selected items inside a clean temporary directory so both single files
            // and multi-item selections zip cleanly without wrapping an unwanted parent folder (e.g. Desktop/).
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("prismwheel_zip_\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: tmpDir) }
            try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            for item in urls {
                let target = tmpDir.appendingPathComponent(item.lastPathComponent)
                try? FileManager.default.copyItem(at: item, to: target)
            }
            return Self.runSync(
                executable: "/usr/bin/ditto",
                arguments: ["-c", "-k", "--sequesterRsrc", tmpDir.path, zipURL.path]
            ) == 0
        }.value

        if success {
            FeedbackHUDController.shared.show(message: "已打包为 \(zipURL.lastPathComponent)", symbol: "doc.zipper")
        } else {
            FeedbackHUDController.shared.show(message: "ZIP 打包失败", symbol: "exclamationmark.triangle.fill", isWarning: true)
        }
    }

    // MARK: - 3. Word (.docx/.doc/.pages/.rtf) -> PDF Batch Export

    private func convertWordToPDF() async {
        let docExts: Set<String> = ["docx", "doc", "pages", "rtf", "odt"]
        let urls = await resolveTargetFiles(
            allowedExtensions: docExts,
            allowedContentTypes: [.rtf, .data],
            prompt: "选择要导出为 PDF 的 Word / Pages 文档"
        )
        guard !urls.isEmpty else { return }

        FeedbackHUDController.shared.show(message: "正在将 \(urls.count) 份文档导出为 PDF...", symbol: "doc.badge.arrow.up", durationMs: 2200)

        let sofficeCandidates = [
            "/Applications/LibreOffice.app/Contents/MacOS/soffice",
            "/opt/homebrew/bin/soffice",
            "/usr/local/bin/soffice"
        ]
        let sofficePath = sofficeCandidates.first { FileManager.default.isExecutableFile(atPath: $0) }

        let pagesAppName: String?
        if FileManager.default.fileExists(atPath: "/Applications/Pages Creator Studio.app") {
            pagesAppName = "Pages Creator Studio"
        } else if FileManager.default.fileExists(atPath: "/Applications/Pages.app") {
            pagesAppName = "Pages"
        } else {
            pagesAppName = nil
        }

        let exportedCount = await Task.detached { () -> Int in
            var ok = 0
            if let sofficePath {
                for url in urls {
                    let outDir = url.deletingLastPathComponent().path
                    if Self.runSync(executable: sofficePath, arguments: ["--headless", "--convert-to", "pdf", "--outdir", outDir, url.path]) == 0 {
                        ok += 1
                    }
                }
                return ok
            }

            if let pagesAppName {
                for url in urls {
                    let outURL = Self.uniqueFileURL(
                        in: url.deletingLastPathComponent(),
                        stem: url.deletingPathExtension().lastPathComponent,
                        ext: "pdf"
                    )
                    let escapedIn = url.path.replacingOccurrences(of: "\"", with: "\\\"")
                    let escapedOut = outURL.path.replacingOccurrences(of: "\"", with: "\\\"")
                    let script = """
                    tell application "\(pagesAppName)"
                        set doc to open POSIX file "\(escapedIn)"
                        export doc to POSIX file "\(escapedOut)" as PDF
                        close doc saving no
                    end tell
                    """
                    if Self.runSync(executable: "/usr/bin/osascript", arguments: ["-e", script]) == 0,
                       FileManager.default.fileExists(atPath: outURL.path)
                    {
                        ok += 1
                    }
                }
                return ok
            }
            return 0
        }.value

        if exportedCount > 0 {
            FeedbackHUDController.shared.show(message: "已成功导出 \(exportedCount) 份 PDF 到原目录", symbol: "checkmark.circle.fill")
        } else {
            FeedbackHUDController.shared.show(
                message: "导出失败：请确认已授权 Pages 自动化权限或安装 LibreOffice",
                symbol: "exclamationmark.triangle.fill",
                isWarning: true,
                durationMs: 2600
            )
        }
    }

    // MARK: - 4. Deterministic School/Official Standard `.docx` Auto-Formatter (Zero Dependencies!)

    private func formatDocxFiles(spec: DocxFormatSpec) async {
        let urls = await resolveTargetFiles(
            allowedExtensions: ["docx"],
            allowedContentTypes: [UTType(filenameExtension: "docx") ?? .data],
            prompt: "选择要按学校规范一键排版的 .docx 文档"
        )
        guard !urls.isEmpty else { return }

        FeedbackHUDController.shared.show(message: "正在按「\(spec.presetName)」排版 \(urls.count) 份文档...", symbol: "text.alignleft", durationMs: 2000)

        guard let specJSONData = try? JSONEncoder().encode(spec),
              let specJSON = String(data: specJSONData, encoding: .utf8)
        else { return }

        let formattedCount = await Task.detached { () -> Int in
            let scriptURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("prismwheel_docx_fmt_\(UUID().uuidString).py")
            defer { try? FileManager.default.removeItem(at: scriptURL) }
            do {
                try Self.docxFormatterPythonScript.write(to: scriptURL, atomically: true, encoding: .utf8)
            } catch {
                return 0
            }

            var ok = 0
            for url in urls {
                let outURL = Self.uniqueFileURL(
                    in: url.deletingLastPathComponent(),
                    stem: "\(url.deletingPathExtension().lastPathComponent)_已规范排版",
                    ext: "docx"
                )
                let code = Self.runSync(
                    executable: "/usr/bin/python3",
                    arguments: [scriptURL.path, url.path, outURL.path, specJSON]
                )
                if code == 0 && FileManager.default.fileExists(atPath: outURL.path) {
                    ok += 1
                }
            }
            return ok
        }.value

        if formattedCount > 0 {
            FeedbackHUDController.shared.show(
                message: "已完成 \(formattedCount) 份规范排版（已保存为 *_已规范排版.docx）",
                symbol: "checkmark.circle.fill",
                durationMs: 2200
            )
        } else {
            FeedbackHUDController.shared.show(message: "Word 排版失败，请确认文件为标准 .docx 格式", symbol: "exclamationmark.triangle.fill", isWarning: true)
        }
    }

    // MARK: - 5. Native PDFKit Merge (PDFs + Images) & Compress PDF

    private func mergePDFsAndImages() async {
        let allowed: Set<String> = ["pdf", "png", "jpg", "jpeg", "heic", "heif", "tiff", "tif", "webp", "bmp"]
        let urls = await resolveTargetFiles(
            allowedExtensions: allowed,
            allowedContentTypes: [.pdf, .image],
            prompt: "选择要合订为单个 PDF 的 PDF 或图片文件"
        )
        guard !urls.isEmpty else { return }

        let parentDir = urls[0].deletingLastPathComponent()
        let outURL = Self.uniqueFileURL(in: parentDir, stem: "合订文档_\(Self.compactDateTimeString())", ext: "pdf")

        let pageCount = await Task.detached { () -> Int in
            let merged = PDFDocument()
            var totalPages = 0

            for url in urls {
                if url.pathExtension.lowercased() == "pdf" {
                    if let doc = PDFDocument(url: url) {
                        for i in 0..<doc.pageCount {
                            if let page = doc.page(at: i) {
                                merged.insert(page, at: totalPages)
                                totalPages += 1
                            }
                        }
                    }
                } else if let img = NSImage(contentsOf: url), let page = PDFPage(image: img) {
                    merged.insert(page, at: totalPages)
                    totalPages += 1
                }
            }

            guard totalPages > 0, merged.write(to: outURL) else { return 0 }
            return totalPages
        }.value

        if pageCount > 0 {
            FeedbackHUDController.shared.show(
                message: "已合订为 \(outURL.lastPathComponent)（共 \(pageCount) 页）",
                symbol: "doc.on.doc.fill",
                durationMs: 2000
            )
        } else {
            FeedbackHUDController.shared.show(message: "PDF 合订失败，请检查选中文件", symbol: "exclamationmark.triangle.fill", isWarning: true)
        }
    }

    private func compressPDFs(quality: Double) async {
        let urls = await resolveTargetFiles(
            allowedExtensions: ["pdf"],
            allowedContentTypes: [.pdf],
            prompt: "选择要瘦身压缩的 PDF 文件"
        )
        guard !urls.isEmpty else { return }

        FeedbackHUDController.shared.show(message: "正在压缩 \(urls.count) 份 PDF...", symbol: "arrow.down.doc.fill", durationMs: 2000)

        let clampedQ = min(max(quality, 0.3), 0.92)
        let summary = await Task.detached { () -> (count: Int, beforeBytes: Int64, afterBytes: Int64) in
            var ok = 0
            var beforeTotal: Int64 = 0
            var afterTotal: Int64 = 0

            for url in urls {
                guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { continue }
                let origSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
                let outURL = Self.uniqueFileURL(
                    in: url.deletingLastPathComponent(),
                    stem: "\(url.deletingPathExtension().lastPathComponent)_已压缩",
                    ext: "pdf"
                )

                let compressed = PDFDocument()
                let dpiScale: CGFloat = 150.0 / 72.0

                for i in 0..<doc.pageCount {
                    guard let page = doc.page(at: i) else { continue }
                    let bounds = page.bounds(for: .mediaBox)
                    let pixelW = max(1, Int(bounds.width * dpiScale))
                    let pixelH = max(1, Int(bounds.height * dpiScale))

                    guard let ctx = CGContext(
                        data: nil,
                        width: pixelW,
                        height: pixelH,
                        bitsPerComponent: 8,
                        bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                    ) else { continue }

                    ctx.setFillColor(CGColor.white)
                    ctx.fill(CGRect(x: 0, y: 0, width: pixelW, height: pixelH))
                    ctx.scaleBy(x: dpiScale, y: dpiScale)
                    page.draw(with: .mediaBox, to: ctx)

                    guard let cgImg = ctx.makeImage() else { continue }
                    let jpegData = NSMutableData()
                    guard let dest = CGImageDestinationCreateWithData(jpegData, UTType.jpeg.identifier as CFString, 1, nil) else { continue }
                    CGImageDestinationAddImage(dest, cgImg, [kCGImageDestinationLossyCompressionQuality: clampedQ] as CFDictionary)
                    guard CGImageDestinationFinalize(dest),
                          let nsImg = NSImage(data: jpegData as Data),
                          let newPage = PDFPage(image: nsImg)
                    else { continue }

                    compressed.insert(newPage, at: compressed.pageCount)
                }

                if compressed.pageCount > 0, compressed.write(to: outURL) {
                    let newSize = (try? FileManager.default.attributesOfItem(atPath: outURL.path)[.size] as? Int64) ?? 0
                    beforeTotal += origSize
                    afterTotal += newSize
                    ok += 1
                }
            }
            return (ok, beforeTotal, afterTotal)
        }.value

        if summary.count > 0 {
            let beforeMB = String(format: "%.1fMB", Double(summary.beforeBytes) / 1_048_576.0)
            let afterMB = String(format: "%.1fMB", Double(summary.afterBytes) / 1_048_576.0)
            FeedbackHUDController.shared.show(
                message: "已压缩 \(summary.count) 份 PDF：\(beforeMB) → \(afterMB)",
                symbol: "checkmark.circle.fill",
                durationMs: 2200
            )
        } else {
            FeedbackHUDController.shared.show(message: "PDF 压缩失败", symbol: "exclamationmark.triangle.fill", isWarning: true)
        }
    }

    // MARK: - 6. Native Apple Vision Offline Screenshot OCR

    private func performScreenshotOCR(cleanLineBreaks: Bool) async {
        let tmpPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("prismwheel_ocr_\(UUID().uuidString).png").path

        let recognizedText: String? = await Task.detached { () -> String? in
            defer { try? FileManager.default.removeItem(atPath: tmpPath) }

            let code = Self.runSync(executable: "/usr/sbin/screencapture", arguments: ["-i", tmpPath])
            guard code == 0,
                  FileManager.default.fileExists(atPath: tmpPath),
                  let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: tmpPath) as CFURL, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(src, 0, nil)
            else {
                return nil
            }

            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                let joined = lines.joined(separator: "\n")
                guard !joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
                return cleanLineBreaks
                    ? TextTransformEngine.transform(joined, using: .cleanPDFLineBreaks)
                    : joined
            } catch {
                return nil
            }
        }.value

        guard let text = recognizedText else { return } // User cancelled screenshot with Esc
        if text.isEmpty {
            FeedbackHUDController.shared.show(message: "未识别到文字", symbol: "text.viewfinder", isWarning: true)
            return
        }

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        FeedbackHUDController.shared.show(message: "已离线识别 \(text.count) 字并复制", symbol: "text.viewfinder")
    }

    // MARK: - 7. Finder Batch Prefix Date, Archive to Dated Folder & Copy Paths

    private func batchPrefixDate() async {
        let urls = await resolveTargetFiles(
            allowedExtensions: nil,
            allowedContentTypes: [],
            prompt: "选择要批量添加今日日期前缀的文件",
            allowDirectories: true
        )
        guard !urls.isEmpty else { return }

        let prefix = Self.compactDateString() + "_"
        var renamed = 0
        for url in urls {
            let name = url.lastPathComponent
            if name.hasPrefix(prefix) { continue }
            let dest = url.deletingLastPathComponent().appendingPathComponent(prefix + name)
            if !FileManager.default.fileExists(atPath: dest.path) {
                do {
                    try FileManager.default.moveItem(at: url, to: dest)
                    renamed += 1
                } catch {}
            }
        }
        FeedbackHUDController.shared.show(message: "已为 \(renamed) 个项目添加 \(prefix) 前缀", symbol: "calendar.badge.plus")
    }

    private func archiveToDatedFolder() async {
        let urls = await resolveTargetFiles(
            allowedExtensions: nil,
            allowedContentTypes: [],
            prompt: "选择要一键归档到今日文件夹的项目",
            allowDirectories: true
        )
        guard !urls.isEmpty else { return }

        let parent = urls[0].deletingLastPathComponent()
        let folderName = "\(Self.isoDateString())_归档"
        let folderURL = parent.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)

        var moved = 0
        for url in urls {
            if url == folderURL { continue }
            let dest = folderURL.appendingPathComponent(url.lastPathComponent)
            if !FileManager.default.fileExists(atPath: dest.path) {
                do {
                    try FileManager.default.moveItem(at: url, to: dest)
                    moved += 1
                } catch {}
            }
        }
        FeedbackHUDController.shared.show(message: "已归档 \(moved) 项至「\(folderName)」", symbol: "folder.badge.plus")
    }

    private func copySelectedPaths() async {
        let urls = await resolveTargetFiles(
            allowedExtensions: nil,
            allowedContentTypes: [],
            prompt: "选择要复制路径的文件或文件夹",
            allowDirectories: true
        )
        guard !urls.isEmpty else { return }
        let joined = urls.map(\.path).joined(separator: "\n")
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(joined, forType: .string)
        FeedbackHUDController.shared.show(message: "已复制 \(urls.count) 条文件路径", symbol: "list.bullet.rectangle")
    }

    // MARK: - Helpers & Embedded Stdlib Python .docx Formatter

    private func runCommandCapture(executable: String, arguments: [String]) async -> String {
        await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()
            do {
                try process.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                return String(data: data, encoding: .utf8) ?? ""
            } catch {
                return ""
            }
        }.value
    }

    private nonisolated static func runSync(executable: String, arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        } catch {
            return -1
        }
    }

    private nonisolated static func uniqueFileURL(in dir: URL, stem: String, ext: String) -> URL {
        var candidate = dir.appendingPathComponent("\(stem).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(stem)_\(n).\(ext)")
            n += 1
        }
        return candidate
    }

    private nonisolated static func uniqueDirectoryURL(in dir: URL, name: String) -> URL {
        var candidate = dir.appendingPathComponent(name, isDirectory: true)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(name)_\(n)", isDirectory: true)
            n += 1
        }
        return candidate
    }

    private nonisolated static func compactDateString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        return f.string(from: Date())
    }

    private nonisolated static func isoDateString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private nonisolated static func compactDateTimeString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd_HHmm"
        return f.string(from: Date())
    }

    /// Zero-dependency Python 3 stdlib OOXML formatter:
    /// Safely rewrites page margins, fonts, sizes, line spacing, 2-char indents, and heading hierarchy inside `word/document.xml`
    /// while preserving all tables, images, media, headers, footers, and relationships verbatim.
    nonisolated static let docxFormatterPythonScript = #"""
import json, re, sys, zipfile
import xml.etree.ElementTree as ET

W_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
W = f"{{{W_NS}}}"
ET.register_namespace("w", W_NS)

def cm_to_twips(cm):
    return str(int(round(float(cm) * 566.929)))

def pt_to_half_pt(pt):
    return str(int(round(float(pt) * 2.0)))

def pt_to_twips(pt):
    return str(int(round(float(pt) * 20.0)))

def get_or_create(parent, tag):
    el = parent.find(W + tag)
    if el is None:
        el = ET.SubElement(parent, W + tag)
    return el

def remove_children(parent, tags):
    for t in tags:
        for child in list(parent.findall(W + t)):
            parent.remove(child)

def paragraph_text(p):
    return "".join(t.text or "" for t in p.findall(f".//{W}t")).strip()

def has_non_text_object(p):
    return (
        p.find(f".//{W}drawing") is not None
        or p.find(f".//{W}pict") is not None
        or p.find(f".//{W}object") is not None
        or p.find(f".//{W}br") is not None
    )

def format_run(r, font_name, size_pt, bold):
    rPr = get_or_create(r, "rPr")
    # Clean messy pasted shading/highlighting/colors
    remove_children(rPr, ["shd", "highlight", "rFonts", "sz", "szCs", "b", "bCs", "color"])
    rFonts = ET.SubElement(rPr, W + "rFonts")
    rFonts.set(W + "ascii", "Times New Roman")
    rFonts.set(W + "hAnsi", "Times New Roman")
    rFonts.set(W + "eastAsia", font_name)
    rFonts.set(W + "cs", "Times New Roman")

    half_pt = pt_to_half_pt(size_pt)
    sz = ET.SubElement(rPr, W + "sz")
    sz.set(W + "val", half_pt)
    szCs = ET.SubElement(rPr, W + "szCs")
    szCs.set(W + "val", half_pt)

    color = ET.SubElement(rPr, W + "color")
    color.set(W + "val", "000000")

    if bold:
        ET.SubElement(rPr, W + "b")
        ET.SubElement(rPr, W + "bCs")

def format_paragraph(p, role, spec):
    pPr = get_or_create(p, "pPr")
    remove_children(pPr, ["shd", "spacing", "ind", "jc"])

    spacing = ET.SubElement(pPr, W + "spacing")
    spacing.set(W + "before", "120" if role == "title" else "0")
    spacing.set(W + "after", "200" if role == "title" else "0")
    spacing.set(W + "line", pt_to_twips(spec["lineSpacingPt"]))
    spacing.set(W + "lineRule", "exact")

    jc = ET.SubElement(pPr, W + "jc")
    ind = ET.SubElement(pPr, W + "ind")

    indent_chars = str(max(0, int(spec.get("firstLineIndentChars", 2))) * 100)

    if role == "title":
        jc.set(W + "val", "center")
        ind.set(W + "firstLineChars", "0")
        ind.set(W + "firstLine", "0")
        font_name, size_pt, bold = spec["titleFont"], spec["titleSizePt"], True
    elif role == "h1":
        jc.set(W + "val", "left")
        ind.set(W + "firstLineChars", indent_chars)
        font_name, size_pt, bold = spec["heading1Font"], spec["heading1SizePt"], True
    elif role == "h2":
        jc.set(W + "val", "left")
        ind.set(W + "firstLineChars", indent_chars)
        font_name, size_pt, bold = spec["heading2Font"], spec["heading2SizePt"], True
    elif role == "h3":
        jc.set(W + "val", "left")
        ind.set(W + "firstLineChars", indent_chars)
        font_name, size_pt, bold = spec["bodyFont"], spec["bodySizePt"], True
    else:
        jc.set(W + "val", "both")
        ind.set(W + "firstLineChars", indent_chars)
        font_name, size_pt, bold = spec["bodyFont"], spec["bodySizePt"], False

    for r in p.findall(W + "r"):
        format_run(r, font_name, size_pt, bold)

def classify_role(text, is_first_non_empty):
    if re.match(r"^[一二三四五六七八九十百]+[、．.]", text):
        return "h1"
    if re.match(r"^[（(][一二三四五六七八九十百]+[)）]", text):
        return "h2"
    if re.match(r"^\d+[.、．]\s*\S+", text) and len(text) <= 45 and not text.endswith("。"):
        return "h3"
    if is_first_non_empty and len(text) <= 48 and not text.endswith(("。", "；", "：", ":")):
        return "title"
    return "body"

def main():
    in_path, out_path, spec_json = sys.argv[1], sys.argv[2], sys.argv[3]
    spec = json.loads(spec_json)

    with zipfile.ZipFile(in_path, "r") as zin:
        xml_bytes = zin.read("word/document.xml")
        root = ET.fromstring(xml_bytes)
        body = root.find(W + "body")
        if body is None:
            raise RuntimeError("Invalid docx: missing w:body")

        # Update page margins on all sectPr nodes
        for sectPr in body.findall(f".//{W}sectPr"):
            pgMar = get_or_create(sectPr, "pgMar")
            pgMar.set(W + "top", cm_to_twips(spec["marginTopCm"]))
            pgMar.set(W + "bottom", cm_to_twips(spec["marginBottomCm"]))
            pgMar.set(W + "left", cm_to_twips(spec["marginLeftCm"]))
            pgMar.set(W + "right", cm_to_twips(spec["marginRightCm"]))

        first_seen = False
        remove_blanks = bool(spec.get("removeBlankLines", True))

        for child in list(body):
            if child.tag != W + "p":
                continue
            txt = paragraph_text(child)
            if not txt:
                if remove_blanks and not has_non_text_object(child):
                    body.remove(child)
                continue
            role = classify_role(txt, not first_seen)
            first_seen = True
            format_paragraph(child, role, spec)

        new_xml = ET.tostring(root, encoding="utf-8", xml_declaration=True)

        with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as zout:
            for item in zin.infolist():
                if item.filename == "word/document.xml":
                    zout.writestr(item, new_xml)
                else:
                    zout.writestr(item, zin.read(item.filename))

if __name__ == "__main__":
    main()
"""#
}
