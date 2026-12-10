import Foundation
import IOKit.hid

/// Reads generic USB/Bluetooth gamepads straight from HID: the ones GameController ignores,
/// such as PDP or HORI pads for Switch. It never seizes the device, so a game in Wine still gets it.
/// Callbacks arrive on the main run loop.
final class HIDGamepadReader {
    enum Event {
        case button(usage: Int, pressed: Bool)
        case hat(value: Int, min: Int, max: Int)
        case axis(usage: Int, value: Int, min: Int, max: Int)
        /// A right stick, trigger or slider: no action, but it counts as input.
        case otherAxis(usage: Int, value: Int, min: Int, max: Int)
    }

    var onEvent: (Event) -> Void = { _ in }
    /// The product names of the connected pads, refreshed on every plug or unplug.
    var onDevicesChanged: ([String]) -> Void = { _ in }

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var devices: [IOHIDDevice] = []
    private var listening = true

    init() {
        let matches = [kHIDUsage_GD_GamePad, kHIDUsage_GD_Joystick].map {
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: $0] as CFDictionary
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)

        // The manager lives exactly as long as self (closed in deinit), so an unretained pointer is safe.
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<HIDGamepadReader>.fromOpaque(context).takeUnretainedValue().added(device)
            }
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<HIDGamepadReader>.fromOpaque(context).takeUnretainedValue().removed(device)
            }
        }, context)
        IOHIDManagerRegisterInputValueCallback(manager, { context, _, _, value in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<HIDGamepadReader>.fromOpaque(context).takeUnretainedValue().received(value)
            }
        }, context)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    isolated deinit {
        if listening {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        }
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    /// Off while another app (a game) is in front: Unbound isn't even woken by the pad.
    /// Back on, the pad list is refreshed, since plugs and unplugs went unheard meanwhile.
    func setListening(_ on: Bool) {
        guard on != listening else { return }
        listening = on
        if on {
            IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            devices = Array((IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? [])
            onDevicesChanged(devices.map(Self.name(of:)))
        } else {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        }
    }

    private func added(_ device: IOHIDDevice) {
        guard !devices.contains(device) else { return }
        devices.append(device)
        onDevicesChanged(devices.map(Self.name(of:)))
    }

    private func removed(_ device: IOHIDDevice) {
        devices.removeAll { $0 == device }
        onDevicesChanged(devices.map(Self.name(of:)))
    }

    private func received(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let page = Int(IOHIDElementGetUsagePage(element))
        let usage = Int(IOHIDElementGetUsage(element))
        let raw = IOHIDValueGetIntegerValue(value)
        let min = IOHIDElementGetLogicalMin(element)
        let max = IOHIDElementGetLogicalMax(element)

        switch (page, usage) {
        case (kHIDPage_Button, _):
            onEvent(.button(usage: usage, pressed: raw != 0))
        case (kHIDPage_GenericDesktop, kHIDUsage_GD_Hatswitch):
            onEvent(.hat(value: raw, min: min, max: max))
        case (kHIDPage_GenericDesktop, kHIDUsage_GD_X), (kHIDPage_GenericDesktop, kHIDUsage_GD_Y):
            onEvent(.axis(usage: usage, value: raw, min: min, max: max))
        case (kHIDPage_GenericDesktop, kHIDUsage_GD_Z), (kHIDPage_GenericDesktop, kHIDUsage_GD_Rx),
             (kHIDPage_GenericDesktop, kHIDUsage_GD_Ry), (kHIDPage_GenericDesktop, kHIDUsage_GD_Rz),
             (kHIDPage_GenericDesktop, kHIDUsage_GD_Slider), (kHIDPage_GenericDesktop, kHIDUsage_GD_Dial):
            onEvent(.otherAxis(usage: usage, value: raw, min: min, max: max))
        default:
            break
        }
    }

    private static func name(of device: IOHIDDevice) -> String {
        IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? ""
    }
}
