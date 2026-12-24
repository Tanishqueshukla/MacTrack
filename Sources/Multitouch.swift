import Foundation

/// One finger contact from the trackpad driver.
/// x: 0 = left edge, 1 = right edge. y: 0 = bottom edge (near the user), 1 = top edge.
struct TouchPoint {
    let id: Int32      // stable for the life of one contact
    let state: Int32   // 3 = touch began, 4 = touching, 5 = lifted
    let x: Double
    let y: Double
    let size: Float
}

/// Reads raw trackpad touches through Apple's private MultitouchSupport framework.
/// Loaded with dlopen so a missing framework gives a clean error, not a crash at launch.
final class TouchEngine {
    static let shared = TouchEngine()

    var onTouches: (([TouchPoint]) -> Void)?
    private(set) var started = false
    private(set) var deviceCount = 0
    private var devices: [UnsafeMutableRawPointer] = []

    private typealias CreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias RegisterFn = @convention(c) (UnsafeMutableRawPointer, TouchCallback?) -> Void
    private typealias StartFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
    private typealias IsBuiltInFn = @convention(c) (UnsafeMutableRawPointer) -> Bool

    @discardableResult
    func start() -> Bool {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW) else {
            print("[Touch] Could not open MultitouchSupport.framework")
            return false
        }
        guard let createListSym = dlsym(handle, "MTDeviceCreateList"),
              let registerSym = dlsym(handle, "MTRegisterContactFrameCallback"),
              let startSym = dlsym(handle, "MTDeviceStart") else {
            print("[Touch] Missing symbols in MultitouchSupport.framework")
            return false
        }
        let createList = unsafeBitCast(createListSym, to: CreateListFn.self)
        let register = unsafeBitCast(registerSym, to: RegisterFn.self)
        let startDevice = unsafeBitCast(startSym, to: StartFn.self)
        let isBuiltIn: IsBuiltInFn? = dlsym(handle, "MTDeviceIsBuiltIn").map { unsafeBitCast($0, to: IsBuiltInFn.self) }

        guard let cfList = createList()?.takeRetainedValue() else {
            print("[Touch] No trackpad devices found")
            return false
        }
        let count = CFArrayGetCount(cfList)
        deviceCount = count
        for i in 0..<count {
            guard let raw = CFArrayGetValueAtIndex(cfList, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            devices.append(device)
            let builtIn = isBuiltIn?(device) ?? false
            register(device, touchCallback)
            let result = startDevice(device, 0)
            print("[Touch] Device \(i + 1)/\(count) started (built-in: \(builtIn), result: \(result))")
        }
        gTouchEngine = self
        started = !devices.isEmpty
        print("[Touch] Reader \(started ? "running" : "FAILED") — \(devices.count) device(s)")
        return started
    }

    fileprivate func handle(touches: UnsafeMutableRawPointer?, count: Int32) {
        var points: [TouchPoint] = []
        if let ptr = touches, count > 0 {
            let typed = ptr.assumingMemoryBound(to: MTTouch.self)
            points.reserveCapacity(Int(count))
            for i in 0..<Int(count) {
                let t = typed[i]
                points.append(TouchPoint(id: t.pathIndex, state: t.state,
                                         x: Double(t.normalized.x), y: Double(t.normalized.y),
                                         size: t.size))
            }
        }
        // Hop to the main thread so the pad state is only touched in one place.
        DispatchQueue.main.async { [weak self] in
            self?.onTouches?(points)
        }
    }
}

// MARK: - Private framework layout (96 bytes, unchanged for years)

struct MTVector {
    var x: Float = 0
    var y: Float = 0
    var vx: Float = 0
    var vy: Float = 0
}

struct MTTouch {
    var frame: Int32 = 0
    var timestamp: Double = 0
    var pathIndex: Int32 = 0
    var state: Int32 = 0
    var fingerID: Int32 = 0
    var handID: Int32 = 0
    var normalized = MTVector()
    var size: Float = 0
    var field9: Int32 = 0
    var angle: Float = 0
    var majorAxis: Float = 0
    var minorAxis: Float = 0
    var absolute = MTVector()
    var field14: Int32 = 0
    var field15: Int32 = 0
    var density: Float = 0
}

typealias TouchCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

private var gTouchEngine: TouchEngine?

private let touchCallback: TouchCallback = { _, touches, count, _, _ in
    gTouchEngine?.handle(touches: touches, count: count)
    return 0
}
