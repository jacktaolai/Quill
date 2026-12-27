import AppKit
import Carbon

func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
    return value
}

func selection(_ element: AXUIElement) -> CFRange? {
    guard let obj = attribute(element, kAXSelectedTextRangeAttribute), CFGetTypeID(obj) == AXValueGetTypeID() else { return nil }
    var result = CFRange()
    guard AXValueGetValue(obj as! AXValue, .cfRange, &result) else { return nil }
    return result
}

func copyText(_ text: String) {
    let board = NSPasteboard.general
    board.clearContents()
    board.setString(text, forType: .string)
}

struct Target {
    let app: NSRunningApplication
    let element: AXUIElement
    let range: CFRange
    let text: String
    var typedRange: CFRange? = nil
    var name: String { app.localizedName ?? "原应用" }

    static func capture() -> Target? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(owner, 0.35)
        guard let item = attribute(owner, kAXFocusedUIElementAttribute),
              CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        let field = item as! AXUIElement
        guard (attribute(field, kAXSubroleAttribute) as? String) != kAXSecureTextFieldSubrole,
              attribute(field,"AXProtectedContent") as? Bool != true,
              let range = selection(field), range.location >= 0, (0...4000).contains(range.length) else { return nil }
        let selected = range.length == 0 ? "" : attribute(field, kAXSelectedTextAttribute) as? String
        guard let selected, selected.utf16.count == range.length else { return nil }
        return Target(app: app, element: field, range: range, text: selected)
    }

    @MainActor
    func write(_ output: String) async -> Bool {
        guard app.isActive || app.activate(options: []) else { return false }
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(45))
            if app.isActive { break }
        }
        guard app.isActive, let active = Self.capture(), app.processIdentifier == active.app.processIdentifier,
              CFEqual(element, active.element), range.location == active.range.location,
              range.length == active.range.length else { return false }
        if var typed = typedRange {
            guard stringInRange(element, typed) == text else { return false }
            if output == text { return true }
            guard let axRange = AXValueCreate(.cfRange, &typed),
                  AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, axRange) == .success,
                  let selected = selection(element), selected.location == typed.location,
                  selected.length == typed.length,
                  attribute(element, kAXSelectedTextAttribute) as? String == text else { return false }
        } else {
            guard text == active.text else { return false }
            if output == text { return true }
        }
        var writable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &writable) == .success,
           writable.boolValue {
            return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, output as CFString) == .success
        }
        // Some web editors expose only a read-only selection. Paste only into a verified text control.
        guard let role = attribute(element, kAXRoleAttribute) as? String,
              [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole].contains(role),
              let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false),
              app.isActive else { return false }
        copyText(output)
        for event in [down, up] {
            event.flags = .maskCommand
            event.postToPid(app.processIdentifier)
        }
        return true
    }
}

class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    let action: () -> Void
    var registered: Bool { ref != nil }

    init(action: @escaping () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let status = InstallEventHandler(target, { _, _, raw in
            guard let raw else { return OSStatus(eventNotHandledErr) }
            Unmanaged<HotKey>.fromOpaque(raw).takeUnretainedValue().action()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        if status == noErr {
            RegisterEventHotKey(UInt32(kVK_ANSI_W), UInt32(controlKey | optionKey),
                EventHotKeyID(signature: 0x5155494C, id: 1), target, 0, &ref)
        }
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
