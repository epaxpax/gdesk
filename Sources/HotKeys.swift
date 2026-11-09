import AppKit
import Carbon.HIToolbox

final class HotKeys {
    struct Binding {
        let keyCode: Int
        let modifiers: Int
        let action: () -> Void
    }

    private var bindings: [UInt32: Binding] = [:]
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    static let shared = HotKeys()

    func register(_ list: [Binding]) {
        installHandler()
        for (index, binding) in list.enumerated() {
            let id = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: OSType(0x4744_534B), id: id)
            let status = RegisterEventHotKey(UInt32(binding.keyCode), UInt32(binding.modifiers), hotKeyID,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                bindings[id] = binding
            }
        }
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            let id = hotKeyID.id
            DispatchQueue.main.async { HotKeys.shared.bindings[id]?.action() }
            return noErr
        }, 1, &spec, nil, &handler)
    }

    static let optionCommand = Int(optionKey | cmdKey)
}
