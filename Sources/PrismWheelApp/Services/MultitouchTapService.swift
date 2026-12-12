import Darwin
import Foundation

/// Safe runtime-loaded wrapper around macOS `MultitouchSupport.framework` for optional Three-Finger Tap detection.
/// Uses `dlopen`/`dlsym` so builds have zero private-framework link dependencies and degrade gracefully if unavailable.
final class MultitouchTapService: @unchecked Sendable {
    private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias MTContactCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
    private typealias MTRegisterCallbackFn = @convention(c) (UnsafeMutableRawPointer?, MTContactCallback) -> Void
    private typealias MTUnregisterCallbackFn = @convention(c) (UnsafeMutableRawPointer?, MTContactCallback) -> Void
    private typealias MTDeviceStartFn = @convention(c) (UnsafeMutableRawPointer?, Int32) -> Void
    private typealias MTDeviceStopFn = @convention(c) (UnsafeMutableRawPointer?) -> Void

    private static let lock = NSLock()
    nonisolated(unsafe) private static var activeHandler: (@Sendable () -> Void)?
    nonisolated(unsafe) private static var peakFingerCount: Int32 = 0
    nonisolated(unsafe) private static var touchStartTime: Double = 0
    nonisolated(unsafe) private static var lastTriggerTime: Double = 0

    private var handle: UnsafeMutableRawPointer?
    private var devices: [UnsafeMutableRawPointer] = []
    private var unregisterFn: MTUnregisterCallbackFn?
    private var stopFn: MTDeviceStopFn?

    private static let frameCallback: MTContactCallback = { _, _, numFingers, timestamp, _ in
        lock.lock()
        defer { lock.unlock() }

        if numFingers > 0 {
            if peakFingerCount == 0 {
                touchStartTime = timestamp
            }
            if numFingers > peakFingerCount {
                peakFingerCount = numFingers
            }
        } else if peakFingerCount > 0 {
            let duration = timestamp - touchStartTime
            let peakedAtThree = (peakFingerCount == 3)
            peakFingerCount = 0

            // Clean brief 3-finger tap (< 0.28s) with 0.35s cooldown
            if peakedAtThree && duration > 0.015 && duration < 0.28 && (timestamp - lastTriggerTime) > 0.35 {
                lastTriggerTime = timestamp
                let callback = activeHandler
                DispatchQueue.main.async {
                    callback?()
                }
            }
        }
        return 0
    }

    @discardableResult
    func start(onThreeFingerTap: @escaping @Sendable () -> Void) -> Bool {
        stop()

        let frameworkPath = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let dl = dlopen(frameworkPath, RTLD_NOW) else {
            return false
        }

        guard let createListSym = dlsym(dl, "MTDeviceCreateList"),
              let registerSym = dlsym(dl, "MTRegisterContactFrameCallback"),
              let unregisterSym = dlsym(dl, "MTUnregisterContactFrameCallback"),
              let startSym = dlsym(dl, "MTDeviceStart"),
              let stopSym = dlsym(dl, "MTDeviceStop")
        else {
            dlclose(dl)
            return false
        }

        let createList = unsafeBitCast(createListSym, to: MTDeviceCreateListFn.self)
        let register = unsafeBitCast(registerSym, to: MTRegisterCallbackFn.self)
        let unregister = unsafeBitCast(unregisterSym, to: MTUnregisterCallbackFn.self)
        let startDevice = unsafeBitCast(startSym, to: MTDeviceStartFn.self)
        let stopDevice = unsafeBitCast(stopSym, to: MTDeviceStopFn.self)

        guard let listUnmanaged = createList() else {
            dlclose(dl)
            return false
        }
        let array = listUnmanaged.takeRetainedValue()
        let count = CFArrayGetCount(array)
        guard count > 0 else {
            dlclose(dl)
            return false
        }

        Self.lock.lock()
        Self.activeHandler = onThreeFingerTap
        Self.peakFingerCount = 0
        Self.lock.unlock()

        var startedDevices: [UnsafeMutableRawPointer] = []
        for i in 0..<count {
            guard let ptr = CFArrayGetValueAtIndex(array, i) else { continue }
            let dev = UnsafeMutableRawPointer(mutating: ptr)
            register(dev, Self.frameCallback)
            startDevice(dev, 0)
            startedDevices.append(dev)
        }

        self.handle = dl
        self.devices = startedDevices
        self.unregisterFn = unregister
        self.stopFn = stopDevice
        return !startedDevices.isEmpty
    }

    func stop() {
        Self.lock.lock()
        Self.activeHandler = nil
        Self.peakFingerCount = 0
        Self.lock.unlock()

        if let unregisterFn, let stopFn {
            for dev in devices {
                unregisterFn(dev, Self.frameCallback)
                stopFn(dev)
            }
        }
        devices.removeAll()
        unregisterFn = nil
        stopFn = nil

        if let handle {
            dlclose(handle)
            self.handle = nil
        }
    }

    deinit {
        stop()
    }
}
