import AppKit
import Foundation
import PrismWheelCore

@main
enum PrismWheelMain {
    static func main() {
        // Optional CLI helper to export the canonical static community index.json for GitHub Pages / Raw hosting.
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--export-community-index"), idx + 1 < args.count {
            let outPath = args[idx + 1]
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            do {
                let data = try encoder.encode(CommunityTemplateIndex.builtInShowcase())
                try data.write(to: URL(fileURLWithPath: outPath), options: [.atomic])
                print("Exported community index.json (\(data.count) bytes) to \(outPath)")
                exit(0)
            } catch {
                fputs("Failed to export community index: \(error)\n", stderr)
                exit(1)
            }
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
