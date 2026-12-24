import Foundation
import CoreAudio
import CoreGraphics
import AppKit

/// System actions the pad can run: volume, brightness, media keys, key shortcuts, Mission Control.
enum SystemControls {

    // MARK: - Volume (CoreAudio, default output device)

    private static func defaultOutputDevice() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr ? device : nil
    }

    // Four-char code 'volm' (kAudioHardwareServiceDeviceProperty_VirtualMainVolume), not exported to Swift.
    private static let virtualMainVolumeSelector = AudioObjectPropertySelector(0x766f6c6d)

    private static func volumeAddresses() -> [AudioObjectPropertyAddress] {
        [
            AudioObjectPropertyAddress(mSelector: virtualMainVolumeSelector,
                                       mScope: kAudioDevicePropertyScopeOutput,
                                       mElement: kAudioObjectPropertyElementMain),
            AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                                       mScope: kAudioDevicePropertyScopeOutput,
                                       mElement: kAudioObjectPropertyElementMain),
            AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                                       mScope: kAudioDevicePropertyScopeOutput,
                                       mElement: 1),
            AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                                       mScope: kAudioDevicePropertyScopeOutput,
                                       mElement: 2)
        ]
    }

    static func getVolume() -> Float {
        guard let device = defaultOutputDevice() else { return 0 }
        for var address in volumeAddresses() where AudioObjectHasProperty(device, &address) {
            var value: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
            if status == noErr { return value }
        }
        return 0
    }

    @discardableResult
    static func setVolume(_ volume: Float) -> Bool {
        guard let device = defaultOutputDevice() else { return false }
        var value = Float32(max(0, min(1, volume)))
        var changed = false
        for var address in volumeAddresses() where AudioObjectHasProperty(device, &address) {
            let status = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
            if status == noErr { changed = true }
        }
        // Raising the volume should also undo mute.
        if changed && value > 0.005 {
            var muteAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain)
            if AudioObjectHasProperty(device, &muteAddress) {
                var muted: UInt32 = 0
                _ = AudioObjectSetPropertyData(device, &muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &muted)
            }
        }
        return changed
    }

    // MARK: - Brightness (DisplayServices, built-in display)

    private typealias DSGet = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias DSSet = @convention(c) (UInt32, Float) -> Int32

    private static let displayHandle: UnsafeMutableRawPointer? = {
        dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    }()

    private static func dsGet() -> DSGet? {
        guard let handle = displayHandle, let sym = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(sym, to: DSGet.self)
    }

    private static func dsSet() -> DSSet? {
        guard let handle = displayHandle, let sym = dlsym(handle, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(sym, to: DSSet.self)
    }

    static func getBrightness() -> Float? {
        guard let fn = dsGet() else { return nil }
        var value: Float = 0
        let status = fn(CGMainDisplayID(), &value)
        return status == 0 ? value : nil
    }

    @discardableResult
    static func setBrightness(_ brightness: Float) -> Bool {
        guard let fn = dsSet() else { return false }
        let status = fn(CGMainDisplayID(), max(0, min(1, brightness)))
        return status == 0
    }

    // MARK: - Media keys

    static func mediaPrev() { postMediaKey(18) }     // NX_KEYTYPE_PREVIOUS
    static func mediaPlayPause() { postMediaKey(16) } // NX_KEYTYPE_PLAY
    static func mediaNext() { postMediaKey(17) }      // NX_KEYTYPE_NEXT

    private static func postMediaKey(_ key: Int) {
        for isDown in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: 0xa00)
            let data1 = (key << 16) | (isDown ? 0xa : 0xb)
            if let event = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                              modifierFlags: flags, timestamp: 0, windowNumber: 0,
                                              context: nil, subtype: 8, data1: data1, data2: -1) {
                event.cgEvent?.post(tap: .cghidEventTap)
            }
            if isDown { usleep(12_000) }
        }
    }

    // MARK: - Keyboard shortcuts

    static func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        down?.flags = flags
        down?.post(tap: .cghidEventTap)
        let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        up?.flags = flags
        up?.post(tap: .cghidEventTap)
    }

    static func copySelection() { postKey(8, flags: .maskCommand) }  // C
    static func pasteClipboard() { postKey(9, flags: .maskCommand) } // V
    static func undoLast() { postKey(6, flags: .maskCommand) }       // Z

    // MARK: - Mission Control

    static func missionControl() {
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: - Self test

    static func runSelfTest() {
        print("[SelfTest] Volume before: \(Int(getVolume() * 100))%")
        let originalVolume = getVolume()
        setVolume(0.37)
        usleep(150_000)
        print("[SelfTest] Volume after set 37%: \(Int(getVolume() * 100))%")
        setVolume(originalVolume)
        usleep(100_000)
        print("[SelfTest] Volume restored: \(Int(getVolume() * 100))%")

        if let before = getBrightness() {
            print("[SelfTest] Brightness before: \(Int(before * 100))%")
            let ok = setBrightness(0.5)
            usleep(150_000)
            let after = getBrightness() ?? -1
            print("[SelfTest] Brightness after set 50%: \(Int(after * 100))% (set ok: \(ok))")
            setBrightness(before)
            print("[SelfTest] Brightness restored: \(Int((getBrightness() ?? 0) * 100))%")
        } else {
            print("[SelfTest] Brightness API not available")
        }
    }
}
