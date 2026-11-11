import CoreAudio

@MainActor
final class SystemMic {
    var onChange: ((Bool) -> Void)?
    private(set) var isMuted = false
    private var device = AudioDeviceID(kAudioObjectUnknown)
    private var deviceListener: AudioObjectPropertyListenerBlock?

    func start() {
        var address = Self.address(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.rebind() }
        }
        rebind()
    }

    private func rebind() {
        if let deviceListener, device != kAudioObjectUnknown {
            for selector in Self.watched {
                var address = Self.address(selector, kAudioDevicePropertyScopeInput)
                AudioObjectRemovePropertyListenerBlock(device, &address, .main, deviceListener)
            }
        }
        var id = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = Self.address(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        device = id
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.update() }
        }
        deviceListener = listener
        for selector in Self.watched {
            var address = Self.address(selector, kAudioDevicePropertyScopeInput)
            AudioObjectAddPropertyListenerBlock(device, &address, .main, listener)
        }
        update()
    }

    private func update() {
        var mute = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = Self.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
        let hasMute = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &mute) == noErr
        var volume = Float32(1)
        size = UInt32(MemoryLayout<Float32>.size)
        address = Self.address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeInput)
        let hasVolume = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume) == noErr
        let muted = (hasMute && mute != 0) || (hasVolume && volume < 0.001)
        guard muted != isMuted else { return }
        isMuted = muted
        onChange?(muted)
    }

    private static let watched = [kAudioDevicePropertyMute, kAudioDevicePropertyVolumeScalar]

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
