import Foundation
import OSLog

/// High-precision `os_signpost` + in-memory latency tracker for Task Book Stage 6 SLA verification.
@MainActor
final class SignpostMetrics {
    static let shared = SignpostMetrics()

    private let signposter = OSSignposter(subsystem: "com.prismwheel.app", category: "Performance")
    private var keyDownUptimeNs: UInt64?
    private(set) var recentHotLatenciesMs: [Double] = []
    private let maxSamples = 100

    private init() {}

    func markTriggerKeyDown() {
        keyDownUptimeNs = DispatchTime.now().uptimeNanoseconds
        signposter.emitEvent("TriggerKeyDown")
    }

    func markPanelOrderedFront() {
        signposter.emitEvent("PanelOrderFront")
    }

    func markFirstFramePresented() {
        signposter.emitEvent("FirstFramePresented")
        guard let start = keyDownUptimeNs else { return }
        keyDownUptimeNs = nil
        let elapsedNs = DispatchTime.now().uptimeNanoseconds &- start
        let elapsedMs = Double(elapsedNs) / 1_000_000.0
        recentHotLatenciesMs.append(elapsedMs)
        if recentHotLatenciesMs.count > maxSamples {
            recentHotLatenciesMs.removeFirst(recentHotLatenciesMs.count - maxSamples)
        }
    }

    func markActionDispatched(label: String) {
        signposter.emitEvent("ActionDispatched", "\(label, privacy: .public)")
    }

    var p95LatencyMs: Double? {
        guard !recentHotLatenciesMs.isEmpty else { return nil }
        let sorted = recentHotLatenciesMs.sorted()
        let idx = min(sorted.count - 1, Int(Double(sorted.count) * 0.95))
        return sorted[idx]
    }

    var averageLatencyMs: Double? {
        guard !recentHotLatenciesMs.isEmpty else { return nil }
        return recentHotLatenciesMs.reduce(0, +) / Double(recentHotLatenciesMs.count)
    }
}
