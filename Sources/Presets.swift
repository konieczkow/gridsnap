import Cocoa
import Carbon

struct Preset: Codable {
    var name: String; var x, y, w, h: Double; var keyCode, keyMods: Int?; var keyLabel: String?
    var rect: NSRect { NSRect(x: x, y: y, width: w, height: h) }
    var combo: (code: Int, mods: Int, label: String)? {
        get { if let c = keyCode, let m = keyMods, let l = keyLabel { (c, m, l) } else { nil } }
        set { keyCode = newValue?.code; keyMods = newValue?.mods; keyLabel = newValue?.label }
    }
}
func movePreset(_ from: Int, to row: Int) {
    var p = presets
    guard p.indices.contains(from), (0...p.count).contains(row) else { return }
    p.insert(p.remove(at: from), at: row > from ? row - 1 : row)
    presets = p
}
func decodePresets(_ d: Data?) -> [Preset] { d.flatMap { try? JSONDecoder().decode([Preset].self, from: $0) } ?? [] }
var presets: [Preset] {   // region as fractions of the screen, so grid-size changes don't move it
    get { decodePresets(defaults.data(forKey: "presets")) }
    set {
        ShortcutButton.active?.cancelRecording()
        defaults.set(try? JSONEncoder().encode(newValue), forKey: "presets"); registerAll(); rebuildPresetMenu()
        presetTable.reloadData(); presetSelection.row = presetTable.selectedRow
    }
}
var mainCombo: (code: Int, mods: Int, label: String) {
    (defaults.object(forKey: "keyCode") as? Int ?? kVK_ANSI_D, defaults.object(forKey: "keyMods") as? Int ?? (optionKey | controlKey),
     defaults.string(forKey: "keyLabel") ?? "⌃⌥D")
}
var undoCombo: (code: Int, mods: Int, label: String) {
    (defaults.object(forKey: "undoCode") as? Int ?? kVK_ANSI_Z, defaults.object(forKey: "undoMods") as? Int ?? (optionKey | controlKey),
     defaults.string(forKey: "undoLabel") ?? "⌃⌥Z")
}
func conflict(_ code: Int, _ mods: Int, excluding row: Int? = nil, checkMain: Bool = true, checkUndo: Bool = true) -> String? {
    if checkMain, code == mainCombo.code, mods == mainCombo.mods { return "That shortcut already shows the grid." }
    if checkUndo, code == undoCombo.code, mods == undoCombo.mods { return "That shortcut is Undo." }
    if let p = presets.enumerated().first(where: { $0.offset != row && $0.element.keyCode == code && $0.element.keyMods == mods }) {
        return "That shortcut is used by “\(p.element.name)”."
    }
    return nil
}
func applyPreset(_ p: Preset) {
    cancelGrid()
    guard let win = pickTarget() else { return }
    if let o = axFrame(win) { lastSnap = (win, o.0, o.1) }
    applyFrame(win, screenFrame(fraction: p.rect, on: screenOf(win)))
    remember(win)
}
func alert(_ text: String) { let a = NSAlert(); a.messageText = text; a.runModal() }

func modifierFlags(_ mods: Int) -> NSEvent.ModifierFlags {
    var f: NSEvent.ModifierFlags = []
    if mods & controlKey != 0 { f.insert(.control) }; if mods & optionKey != 0 { f.insert(.option) }
    if mods & shiftKey != 0 { f.insert(.shift) }; if mods & cmdKey != 0 { f.insert(.command) }
    return f
}

func newPreset(_ f: NSRect) {
    NSApp.unhide(nil); NSApp.activate(ignoringOtherApps: true)   // same reason as showPrefs
    let dialog = NSAlert()
    dialog.messageText = "New preset"
    dialog.addButton(withTitle: "Save"); dialog.addButton(withTitle: "Cancel")
    let box = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 66))
    let name = NSTextField(frame: NSRect(x: 0, y: 40, width: 260, height: 24))
    name.placeholderString = "Name"; name.stringValue = "Preset \(presets.count + 1)"
    let key = ShortcutButton.make(nil, clearable: true)
    if presets.count < 9 { dialog.informativeText = "Press \(presets.count + 1) on the grid to apply it. A global shortcut is optional." }
    key.frame = NSRect(x: 0, y: 0, width: 260, height: 32)
    box.addSubview(name); box.addSubview(key)
    dialog.accessoryView = box
    dialog.window.initialFirstResponder = name
    while dialog.runModal() == .alertFirstButtonReturn {
        let n = name.stringValue.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { dialog.informativeText = "Give it a name."; continue }
        if let c = key.combo, let why = conflict(c.code, c.mods) { dialog.informativeText = why; continue }
        var p = Preset(name: n, x: f.minX, y: f.minY, w: f.width, h: f.height)
        p.combo = key.combo
        presets.append(p)
        break
    }
    key.cancelRecording()   // Cancel mid-recording must not leave every hotkey unregistered
    if !prefs.isVisible { NSApp.hide(nil) }   // give focus back
}
