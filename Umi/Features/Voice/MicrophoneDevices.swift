import AVFoundation
import CoreAudio

struct MicrophoneDevices {
    func inputs() -> [MicrophoneDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
        )
        .devices
        .filter { !isPrivateAggregate(uid: $0.uniqueID) }
        .map { MicrophoneDevice(id: $0.uniqueID, name: $0.localizedName) }
    }

    func systemDefault() -> MicrophoneDevice? {
        guard let device = audioDeviceID(of: kAudioHardwarePropertyDefaultInputDevice),
              let uid = text(of: device, selector: kAudioDevicePropertyDeviceUID),
              let name = text(of: device, selector: kAudioObjectPropertyName) else { return nil }
        return MicrophoneDevice(id: uid, name: name)
    }

    // Nil when no input device has this id now.
    func audioDeviceID(forUID uid: String) -> AudioDeviceID? {
        guard inputs().contains(where: { $0.id == uid }) else { return nil }
        return translatedDeviceID(forUID: uid)
    }

    private func translatedDeviceID(forUID uid: String) -> AudioDeviceID? {
        var address = Self.address(kAudioHardwarePropertyTranslateUIDToDevice)
        var uid: CFString = uid as CFString
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = withUnsafeMutablePointer(to: &uid) { qualifier in
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &address, UInt32(MemoryLayout<CFString>.size), qualifier,
                &size, &device
            )
        }
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    // The system makes a private aggregate device of its own while an audio engine runs; it is not a microphone to pick.
    private func isPrivateAggregate(uid: String) -> Bool {
        guard let device = translatedDeviceID(forUID: uid) else { return false }
        var address = Self.address(kAudioAggregateDevicePropertyComposition)
        var composition: CFDictionary?
        var size = UInt32(MemoryLayout<CFDictionary?>.size)
        let status = withUnsafeMutablePointer(to: &composition) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0)
        }
        guard status == noErr, let composition = composition as? [String: Any] else { return false }
        return (composition[kAudioAggregateDeviceIsPrivateKey] as? Int) == 1
    }

    private func audioDeviceID(of selector: AudioObjectPropertySelector) -> AudioDeviceID? {
        var address = Self.address(selector)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let system = AudioObjectID(kAudioObjectSystemObject)
        let status = AudioObjectGetPropertyData(system, &address, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    private func text(of device: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = Self.address(selector)
        var value: CFString?
        var size = UInt32(MemoryLayout<CFString?>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0)
        }
        return status == noErr ? value as String? : nil
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
    }
}
