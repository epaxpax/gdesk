import CoreAudio
import Foundation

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

    private var pending: DispatchWorkItem?

    private func update() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.apply() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func apply() {
        var mute = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = Self.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &mute) == noErr else { return }
        let muted = mute != 0
        guard muted != isMuted else { return }
        isMuted = muted
        onChange?(muted)
    }

    private static let watched = [kAudioDevicePropertyMute]

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
