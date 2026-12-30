import Cocoa
import ServiceManagement
import SwiftUI

final class MenuActions: NSObject {
    @objc func undo() { undoSnap() }
    @objc func applyPresetItem(_ item: NSMenuItem) { if item.tag < presets.count { applyPreset(presets[item.tag]) } }
    @objc func showPrefs() {
        NSApp.unhide(nil); NSApp.activate(ignoringOtherApps: true)   // accessory apps only come forward when forced (cooperative activate is often refused)
        if !prefs.isVisible { prefs.center() }
        prefs.makeKeyAndOrderFront(nil)
    }
    @objc func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}
let actions = MenuActions()

final class LoginItem: ObservableObject {
    var enabled: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            try? (newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister())
            refresh()
        }
    }
    func refresh() { objectWillChange.send() }
}
let loginItem = LoginItem()

final class ThemeChoice: ObservableObject {
    @Published private(set) var files = userThemes
    @Published private(set) var problem = themeProblem(themeID)
    @Published private(set) var revision = 0
    var id: String {
        get { themeID }
        set { defaults.set(newValue, forKey: "theme"); refresh() }
    }
    func refresh() { files = userThemes; problem = themeProblem(themeID); revision += 1 }   // the folder can change behind our back
    func openFolder() {
        try? FileManager.default.createDirectory(at: themesFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(themesFolder)
        refresh()
    }
    func edit() {
        if isBuiltin(id) {   // built-in themes cannot change: edit a copy and switch to that
            do { id = try copyTheme(id) } catch { alert(error.localizedDescription); return }
        }
        let file = themesFolder.appendingPathComponent(id)
        if !NSWorkspace.shared.open(file) { NSWorkspace.shared.activateFileViewerSelecting([file]) }
    }
}
let themeChoice = ThemeChoice()

func saveShortcut(_ b: ShortcutButton, isMain: Bool) {
    guard let c = b.combo else { return }
    if let why = conflict(c.code, c.mods, checkMain: !isMain, checkUndo: isMain) { alert(why); b.combo = isMain ? mainCombo : undoCombo; return }
    let keys = isMain ? ("keyCode", "keyMods", "keyLabel") : ("undoCode", "undoMods", "undoLabel")
    defaults.set(c.code, forKey: keys.0); defaults.set(c.mods, forKey: keys.1); defaults.set(c.label, forKey: keys.2)
    refreshUndoItem()
}

struct ShortcutField: NSViewRepresentable {
    let isMain: Bool
    func makeNSView(context: Context) -> ShortcutButton {
        let b = ShortcutButton.make(isMain ? mainCombo : undoCombo)
        b.name = isMain ? "Show grid" : "Undo snap"
        b.setContentHuggingPriority(.defaultLow, for: .horizontal)
        b.onChange = { [unowned b] in saveShortcut(b, isMain: isMain) }
        return b
    }
    func updateNSView(_ b: ShortcutButton, context: Context) {}
}

final class FittedPopUp: NSPopUpButton {
    override var intrinsicContentSize: NSSize {
        func width(_ s: String) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: font ?? .systemFont(ofSize: NSFont.systemFontSize)]).width) }
        var size = super.intrinsicContentSize
        size.width -= (itemTitles.map(width).max() ?? 0) - width(titleOfSelectedItem ?? "")
        return size
    }
}

struct PopUp: NSViewRepresentable {
    let title: String, groups: [[String]], selected: Int
    let pick: (Int) -> Void
    final class Target: NSObject {
        var pick: (Int) -> Void = { _ in }
        @objc func picked(_ b: NSPopUpButton) { pick(b.selectedTag()) }
    }
    func makeCoordinator() -> Target { Target() }
    func makeNSView(context: Context) -> FittedPopUp {
        let b = FittedPopUp()
        b.target = context.coordinator; b.action = #selector(Target.picked); b.setAccessibilityLabel(title)
        return b
    }
    func updateNSView(_ b: FittedPopUp, context: Context) {
        context.coordinator.pick = pick
        let menu = NSMenu()
        var tag = 0
        for g in groups where !g.isEmpty {
            if tag > 0 { menu.addItem(.separator()) }
            for t in g { menu.addItem(withTitle: t, action: nil, keyEquivalent: "").tag = tag; tag += 1 }
        }
        b.menu = menu; b.selectItem(withTag: selected); b.invalidateIntrinsicContentSize()
    }
}

struct SettingRow<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control
    var body: some View { HStack { Text(title); Spacer(); control } }
}

struct NumberField: View {
    let title: String, range: ClosedRange<Double>, step: Double
    @Binding var value: Double
    var body: some View {
        Stepper(title, value: Binding(get: { value }, set: { value = min(max($0.rounded(), range.lowerBound), range.upperBound) }),
                in: range, step: step, format: .number).labelsHidden()
    }
}

struct NumberRow: View {
    let title: String, range: ClosedRange<Double>, step: Double
    @Binding var value: Double
    var body: some View { SettingRow(title: title) { NumberField(title: title, range: range, step: step, value: $value) } }
}

struct EdgeField: View {
    let edge: String
    @Binding var value: Double
    var body: some View {
        VStack(spacing: 4) {
            NumberField(title: "\(edge) edge margin", range: 0...200, step: 5, value: $value)
            Text(edge).font(.subheadline).foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }
}

extension View {
    func settingsPane() -> some View { formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true).frame(width: 520) }
    func previewFrame(height: CGFloat) -> some View {
        frame(maxWidth: .infinity).frame(height: min(height, max(120, (NSScreen.main?.visibleFrame.height ?? 900) - 500))).clipShape(RoundedRectangle(cornerRadius: 12)).padding([.horizontal, .top], 20)
    }
}

struct GeneralPane: View {
    @AppStorage("underCursor") private var underCursor = false
    @AppStorage("livePreview") private var livePreview = true
    @ObservedObject private var login = loginItem
    var body: some View {
        Form {
            Section("Shortcuts") {
                SettingRow(title: "Show grid") {
                    ShortcutField(isMain: true).frame(width: 140)
                }
                SettingRow(title: "Undo snap") {
                    ShortcutField(isMain: false).frame(width: 140)
                }
            }
            Section("Window") {
                LabeledContent {
                    PopUp(title: "Target", groups: [["Focused window", "Window under cursor"]], selected: underCursor ? 1 : 0) { underCursor = $0 == 1 }.fixedSize()
                } label: {
                    Text("Target")
                    Text("The window that GridSnap moves.")
                }
                Toggle(isOn: $livePreview) {
                    Text("Move the window while you select")
                    Text("When off, the window moves once, when you release the mouse or press Return.")
                }
            }
            Section { Toggle("Launch at login", isOn: $login.enabled) } footer: {
                Text("GridSnap \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")").frame(maxWidth: .infinity)
            }
        }.settingsPane()
    }
}

struct GridPane: View {
    @AppStorage("cols") private var cols = 12.0
    @AppStorage("rows") private var rows = 8.0
    @AppStorage("gap") private var gap = 0.0
    @AppStorage("edgeMode") private var edgeMode = 0
    @AppStorage("edgeMargin") private var edgeMargin: Double?
    @AppStorage("edgeMarginTop") private var top = 0.0
    @AppStorage("edgeMarginLeft") private var left = 0.0
    @AppStorage("edgeMarginBottom") private var bottom = 0.0
    @AppStorage("edgeMarginRight") private var right = 0.0
    private var current: NSEdgeInsets {
        margins(mode: edgeMode, gap: gap, all: edgeMargin, each: NSEdgeInsets(top: top, left: left, bottom: bottom, right: right))
    }
    private var mode: Binding<Int> {
        Binding(get: { edgeMode }, set: {
            if $0 == 1, edgeMargin == nil { edgeMargin = gap }
            if $0 == 2, Set([top, left, bottom, right]).count == 1 { let m = current.top; top = m; left = m; bottom = m; right = m }
            edgeMode = $0
        })
    }
    var body: some View {
        VStack(spacing: 0) {
            DisplayPreview(cols: Int(min(max(cols, 1), 24)), rows: Int(min(max(rows, 1), 24)), gap: max(gap, 0), margins: current).previewFrame(height: 250)
            Form {
                Section("Size") {
                    NumberRow(title: "Columns", range: 1...24, step: 1, value: $cols)
                    NumberRow(title: "Rows", range: 1...24, step: 1, value: $rows)
                }
                Section("Spacing") {
                    NumberRow(title: "Gap", range: 0...64, step: 2, value: $gap)
                    VStack(spacing: 12) {
                        SettingRow(title: "Edge margin") {
                            Picker("Edge margin", selection: mode) {
                                Text("Same as gap").tag(0)
                                Text("One value").tag(1)
                                Text("Each edge").tag(2)
                            }.pickerStyle(.segmented).labelsHidden().fixedSize()
                        }
                        if edgeMode == 1 {
                            NumberRow(title: "All edges", range: 0...200, step: 5, value: Binding(get: { edgeMargin ?? gap }, set: { edgeMargin = $0 }))
                        }
                        if edgeMode == 2 {
                            HStack {
                                EdgeField(edge: "Left", value: $left)
                                Spacer()
                                EdgeField(edge: "Top", value: $top)
                                Spacer()
                                EdgeField(edge: "Bottom", value: $bottom)
                                Spacer()
                                EdgeField(edge: "Right", value: $right)
                            }
                        }
                    }
                }
            }.settingsPane()
        }
    }
}

struct AppearancePane: View {
    @AppStorage("appearance") private var appearance = 0
    @AppStorage("showHeader") private var showHeader = true
    @AppStorage("showList") private var showList = true
    @AppStorage("showMarks") private var showMarks = true
    @AppStorage("cols") private var cols = 12.0
    @AppStorage("rows") private var rows = 8.0
    @AppStorage("presets") private var presetData = Data()
    @ObservedObject private var theme = themeChoice
    @Environment(\.colorScheme) private var systemScheme
    private var ids: [String] { builtinThemes.map(\.name) + theme.files }
    var body: some View {
        VStack(spacing: 0) {
            PanelPreview(inputs: [appearance, showHeader, showList, showMarks, cols, rows, presetData, theme.id, theme.revision, systemScheme]).previewFrame(height: 270)
            Form {
                Section {
                    SettingRow(title: "Appearance") {
                        Picker("Appearance", selection: $appearance) {
                            Text("Match System").tag(0)
                            Text("Light").tag(1)
                            Text("Dark").tag(2)
                        }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                    LabeledContent {
                        PopUp(title: "Theme", groups: [builtinThemes.map(\.name), theme.files.map { String($0.dropLast(5)) }, ["Open Themes Folder"]],
                              selected: ids.firstIndex(of: theme.id) ?? 0) { if $0 < ids.count { theme.id = ids[$0] } else { theme.openFolder() } }.fixedSize()
                    } label: {
                        Text("Theme")
                        if let p = theme.problem { Text("Not in use: \(p)").foregroundStyle(.red) }
                    }
                    LabeledContent {
                        Button(isBuiltin(theme.id) ? "Edit a Copy…" : "Edit…") { theme.edit() }
                    } label: {
                        Text("Customize")
                        Text("A theme is a file that you change in a text editor.")
                    }
                }
                Section("Show") {
                    Toggle("App icon and name", isOn: $showHeader)
                    Toggle(isOn: $showList) {
                        Text("Preset list")
                        Text("Keys 1 to 9 apply presets whether or not the list is shown.")
                    }
                    Toggle("Wider gaps at halves, thirds and quarters", isOn: $showMarks)
                }
            }.settingsPane()
        }
    }
}

struct PresetsPane: View {
    @AppStorage("presets") private var data = Data()
    @ObservedObject private var selection = presetSelection
    private var stored: [Preset] { decodePresets(data) }
    var body: some View {
        Form {
            Section {
                VStack(spacing: 0) {
                    PresetList().frame(height: 398).overlay {
                        if stored.isEmpty { Text("No presets").foregroundStyle(.secondary) }
                    }
                    Divider()
                    HStack(spacing: 0) {
                        Button { recordMode = true; showGrid() } label: { Image(systemName: "plus").frame(width: 28, height: 24).contentShape(Rectangle()) }
                            .help("Opens the grid. Drag across an area to save it as a preset.").accessibilityLabel("Add preset")
                        Divider().frame(height: 14)
                        Button { presets.remove(at: selection.row) } label: { Image(systemName: "minus").frame(width: 28, height: 24).contentShape(Rectangle()) }
                            .disabled(!stored.indices.contains(selection.row)).help("Removes the selected preset.").accessibilityLabel("Remove preset")
                        Spacer()
                    }.buttonStyle(.borderless).padding(.horizontal, 10).padding(.top, 5)
                }.padding([.horizontal, .top], -10)
            } footer: {
                Text("With the grid open, keys 1 to 9 apply the first nine presets. Drag a preset to change its number.")
            }
        }.settingsPane()
    }
}

final class SettingsTabs: NSTabViewController {
    override func tabView(_ tabView: NSTabView, willSelect item: NSTabViewItem?) {
        ShortcutButton.active?.cancelRecording()
        super.tabView(tabView, willSelect: item)
    }
    override func tabView(_ tabView: NSTabView, didSelect item: NSTabViewItem?) {
        super.tabView(tabView, didSelect: item)
        fitWindow()
    }
    override func preferredContentSizeDidChange(for c: NSViewController) {
        super.preferredContentSizeDidChange(for: c)
        fitWindow()
    }
    func fitWindow() {
        guard let w = view.window, tabViewItems.indices.contains(selectedTabViewItemIndex),
              let size = tabViewItems[selectedTabViewItemIndex].viewController?.preferredContentSize, size.height > 0 else { return }
        let f = w.frameRect(forContentRect: NSRect(origin: .zero, size: size)).size
        let y = max(w.frame.maxY - f.height, w.screen?.visibleFrame.minY ?? -.infinity)
        w.setFrame(NSRect(x: w.frame.midX - f.width / 2, y: y, width: f.width, height: f.height), display: true, animate: w.isVisible)
    }
}

let prefs: NSWindow = {
    let tabs = SettingsTabs()
    tabs.tabStyle = .toolbar
    func add(_ title: String, _ symbol: String, _ pane: some View) {
        let c = NSHostingController(rootView: pane)
        c.sizingOptions = .preferredContentSize; c.title = title
        let item = NSTabViewItem(viewController: c)
        item.label = title; item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        tabs.addTabViewItem(item)
    }
    add("General", "gearshape", GeneralPane())
    add("Grid", "square.grid.3x2", GridPane())
    add("Appearance", "paintpalette", AppearancePane())
    add("Presets", "rectangle.lefthalf.inset.filled", PresetsPane())
    let w = NSWindow(contentViewController: tabs)
    w.styleMask = [.titled, .closable]; w.toolbarStyle = .preference
    w.isReleasedWhenClosed = false; w.autorecalculatesKeyViewLoop = true
    tabs.fitWindow()
    NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: w, queue: nil) { [unowned w] _ in
        guard let v = w.screen?.visibleFrame, w.frame.minY < v.minY else { return }
        w.setFrameOrigin(NSPoint(x: w.frame.minX, y: min(v.minY, v.maxY - w.frame.height)))
    }
    NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: w, queue: nil) { _ in themeChoice.refresh(); loginItem.refresh() }
    NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: w, queue: nil) { _ in ShortcutButton.active?.cancelRecording() }
    NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: nil) { _ in
        ShortcutButton.active?.cancelRecording(); NSApp.hide(nil)   // give focus back
    }
    return w
}()
