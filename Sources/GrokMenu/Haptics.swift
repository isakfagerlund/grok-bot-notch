import AppKit

/// A short tap on every haptic trackpad, including an external Magic Trackpad.
///
/// `NSHapticFeedbackManager` is too faint to notice and is often dropped for apps that are not
/// frontmost, so this drives the trackpad actuator directly through the private
/// MultitouchSupport framework (the same route other notch and gesture utilities take). If the
/// framework ever changes shape it falls back to the public API.
enum Haptics {
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias GetDeviceID = @convention(c) (UnsafeRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias CreateActuator = @convention(c) (UInt64) -> Unmanaged<AnyObject>?
    private typealias OpenClose = @convention(c) (AnyObject) -> Int32
    private typealias Actuate = @convention(c) (AnyObject, Int32, UInt32, Float, Float) -> Int32

    private static let handle = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY)

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    private static let queue = DispatchQueue(label: "haptics")

    private static var lastStrongTap = Date.distantPast

    /// Fires the tap without blocking the caller. `soft` is the light tick used when the pointer
    /// moves onto a row; it is skipped right after a full tap so opening the panel onto a row
    /// does not tap twice.
    static func tap(soft: Bool = false) {
        queue.async {
            if soft {
                guard Date().timeIntervalSince(lastStrongTap) > 0.35 else { return }
            } else {
                lastStrongTap = Date()
            }
            if actuate(pattern: soft ? 1 : 6) == 0 {
                DispatchQueue.main.async {
                    NSHapticFeedbackManager.defaultPerformer.perform(soft ? .alignment : .levelChange, performanceTime: .now)
                }
            }
        }
    }

    /// Returns how many trackpads accepted the tap.
    @discardableResult
    static func actuate(pattern: Int32 = 6) -> Int {
        guard let createList = symbol("MTDeviceCreateList", as: CreateList.self),
              let deviceID = symbol("MTDeviceGetDeviceID", as: GetDeviceID.self),
              let create = symbol("MTActuatorCreateFromDeviceID", as: CreateActuator.self),
              let open = symbol("MTActuatorOpen", as: OpenClose.self),
              let actuate = symbol("MTActuatorActuate", as: Actuate.self),
              let close = symbol("MTActuatorClose", as: OpenClose.self),
              let devices = createList()?.takeRetainedValue() else { return 0 }

        var fired = 0
        for index in 0..<CFArrayGetCount(devices) {
            guard let device = CFArrayGetValueAtIndex(devices, index) else { continue }
            var id: UInt64 = 0
            guard deviceID(device, &id) == 0, let actuator = create(id)?.takeRetainedValue() else { continue }
            guard open(actuator) == 0 else { continue }
            if actuate(actuator, pattern, 0, 0, 0) == 0 { fired += 1 }
            _ = close(actuator)
        }
        return fired
    }
}
