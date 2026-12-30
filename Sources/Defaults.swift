import Cocoa
import Carbon

// grid, gap, hotkey (keyCode/keyMods/keyLabel, default ⌃⌥D), target rule, what the panel shows (showHeader, showList, showMarks), its theme
// (theme: a built-in name or a file name; appearance: 0 match system, 1 light, 2 dark),
// whether the window follows the selection before it is committed (livePreview) and presets live in UserDefaults.
// So does grace, the seconds a drag keeps its selection after leaving the panel; it has no control in Settings.
// The space at the screen edges follows edgeMode: 0 the same as gap, 1 edgeMargin at every edge, 2 edgeMarginTop, edgeMarginLeft, edgeMarginBottom and edgeMarginRight.
// Versions up to 0.1.18 had no edgeMode and used edgeMargin whenever it was stored, so its default depends on that.
let defaultPresets = [
    Preset(name: "Full screen", x: 0, y: 0, w: 1, h: 1, keyCode: kVK_ANSI_F, keyMods: optionKey | controlKey, keyLabel: "⌃⌥F"),
    Preset(name: "Left half", x: 0, y: 0, w: 0.5, h: 1),
    Preset(name: "Right half", x: 0.5, y: 0, w: 0.5, h: 1),
    Preset(name: "Left two thirds", x: 0, y: 0, w: 2.0 / 3, h: 1),
    Preset(name: "Right third", x: 2.0 / 3, y: 0, w: 1.0 / 3, h: 1),
    Preset(name: "Centre", x: 1.0 / 6, y: 0.125, w: 2.0 / 3, h: 0.75),
    Preset(name: "Top right quarter", x: 0.5, y: 0.5, w: 0.5, h: 0.5),
    Preset(name: "Bottom half", x: 0, y: 0, w: 1, h: 0.5),
    Preset(name: "Top half", x: 0, y: 0.5, w: 1, h: 0.5),
]
let defaults: UserDefaults = {
    let d = UserDefaults.standard
    if !d.bool(forKey: "seeded") {   // once: a list that is empty or holds only Full screen gains the other defaults
        d.set(true, forKey: "seeded")
        if let old = d.data(forKey: "presets").flatMap({ try? JSONDecoder().decode([Preset].self, from: $0) }),
           old.isEmpty || old.count == 1 && old[0].rect == defaultPresets[0].rect {
            d.set(try! JSONEncoder().encode(old + defaultPresets.dropFirst(old.count)), forKey: "presets")
        }
    }
    d.register(defaults: ["cols": 12, "rows": 8, "gap": 0, "showHeader": true, "showList": true, "showMarks": true, "livePreview": true, "theme": "Default", "appearance": 0, "grace": 1.0,
                          "edgeMode": d.object(forKey: "edgeMargin") as? Double == nil ? 0 : 1,
                          "presets": try! JSONEncoder().encode(defaultPresets)])
    return d
}()
var gap: Double { max(defaults.double(forKey: "gap"), 0) }
func margins(mode: Int, gap: Double, all: Double?, each: NSEdgeInsets) -> NSEdgeInsets {
    if mode == 2 { return NSEdgeInsets(top: max(each.top, 0), left: max(each.left, 0), bottom: max(each.bottom, 0), right: max(each.right, 0)) }
    let m = max(mode == 1 ? all ?? gap : gap, 0)
    return NSEdgeInsets(top: m, left: m, bottom: m, right: m)
}
var edgeMargins: NSEdgeInsets {
    margins(mode: defaults.integer(forKey: "edgeMode"), gap: gap, all: defaults.object(forKey: "edgeMargin") as? Double,
            each: NSEdgeInsets(top: defaults.double(forKey: "edgeMarginTop"), left: defaults.double(forKey: "edgeMarginLeft"),
                               bottom: defaults.double(forKey: "edgeMarginBottom"), right: defaults.double(forKey: "edgeMarginRight")))
}
var cols: Int { min(max(defaults.integer(forKey: "cols"), 1), 24) }
var rows: Int { min(max(defaults.integer(forKey: "rows"), 1), 24) }
