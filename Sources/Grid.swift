import Cocoa
import Carbon

func cellRange(_ lo: CGFloat, _ hi: CGFloat, _ n: Int) -> ClosedRange<Int> {
    let a = Int((lo * CGFloat(n)).rounded()), b = Int((hi * CGFloat(n)).rounded()) - 1
    let c = min(max(Int((lo + hi) / 2 * CGFloat(n)), 0), n - 1)
    return a <= b ? max(a, 0)...min(b, n - 1) : c...c
}

// One grid panel per display while the grid is open, index matching NSScreen.screens. Only one panel holds a
// selection at a time; the window snaps to that panel's display, so a drag on another display moves it there.
var grids: [GridView] = [], spare: [GridView] = []
var gridActive = false
var original: (CGPoint, CGSize)?   // target window frame when the grid opened, restored on cancel
var moved = false, dragging: GridView?
var selected: GridView? { grids.first { $0.selection != nil } }
let presetKeys = [[kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9],
                  [kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4, kVK_ANSI_Keypad5,
                   kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9]]

func preview() {   // live: the window follows the selection and snaps back when there is none
    guard let win = targetWindow, !gridActive || defaults.bool(forKey: "livePreview") else { return }   // with it off, the window waits for the commit, which clears gridActive first
    if let r = selected?.selectionFrame { applyFrame(win, r); moved = true } else if moved, let o = original { axSet(win, o.0, o.1) }
}
func commitGrid(save: Bool) {
    guard gridActive else { return }
    gridActive = false
    preview()
    if selected != nil, let w = targetWindow { remember(w); if let o = original { lastSnap = (w, o.0, o.1) } }
    let f = (save || recordMode) ? selected?.selectionFraction : nil   // shift saves a preset
    hideGrid()
    if let f { newPreset(f) }
}
func commitGrid(preset p: Preset, on screen: NSScreen) {
    guard gridActive, !recordMode else { return }
    gridActive = false
    if let w = targetWindow {
        applyFrame(w, screenFrame(fraction: p.rect, on: screen)); remember(w)
        if let o = original { lastSnap = (w, o.0, o.1) }
    }
    hideGrid()
}
func cancelGrid() {
    guard gridActive else { return }
    gridActive = false
    grids.forEach { $0.clear() }
    preview(); hideGrid()
}

final class GridView: NSView {
    var screen: NSScreen = .main!
    lazy var panel = makePanel(self)
    var start: (Int, Int)?, end: (Int, Int)?, pending = false
    override var acceptsFirstResponder: Bool { window is Panel }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }

    // the sizes come from the theme's "layout" (Themes.swift)
    var hover: (Int, Int)?   // the cell under the cursor, drawn when the theme styles "hover"
    var app: NSRunningApplication?
    var showsHeader = false   // the target app's icon and name; set when the grid opens, off without a target or with the header turned off
    var pad: CGFloat { look.layout.padding }
    var list: [Preset] = [], pressed: Int?
    var listHeight: CGFloat { list.isEmpty ? 0 : CGFloat((list.count + 2) / 3) * 20 + 8 }
    var cellsHeight: CGFloat = 0   // set when the grid opens, from the theme or the display's aspect
    var grid: NSRect { NSRect(x: pad, y: pad + listHeight, width: look.layout.width - 2 * pad, height: cellsHeight) }
    var headerHeight: CGFloat { max(look.layout.iconSize, look.layout.nameSize * 1.2) }   // the icon, or the app's name if that is taller
    var cellArea: NSRect { NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - (showsHeader ? look.layout.headerTop + headerHeight : 0)) }   // the panel minus the icon and name
    func fit(to display: NSSize) -> NSSize {
        let lay = look.layout
        cellsHeight = lay.cellsHeight ?? (lay.width - 2 * lay.padding) * display.height / display.width   // without "cellsHeight" the cells keep the display's aspect
        return NSSize(width: lay.width, height: cellsHeight + 2 * lay.padding + listHeight
            + (showsHeader ? lay.headerTop + headerHeight + lay.headerGap - lay.padding : 0))   // the list and the header add to the cells
    }
    func entryRect(_ i: Int) -> NSRect {
        let w = grid.width / 3
        return NSRect(x: grid.minX + CGFloat(i % 3) * w, y: pad + CGFloat((list.count - 1) / 3 - i / 3) * 20, width: w, height: 20)
    }
    func entry(_ e: NSEvent) -> Int? { list.indices.first { entryRect($0).contains(convert(e.locationInWindow, from: nil)) } }
    func cell(_ e: NSEvent) -> (Int, Int) { cell(at: convert(e.locationInWindow, from: nil)) }
    func cell(at p: NSPoint) -> (Int, Int) {
        func index(_ v: CGFloat, _ lo: CGFloat, _ size: CGFloat, _ n: Int) -> Int {
            if v < lo || size <= 0 { return 0 }
            if v >= lo + size { return n - 1 }
            let f = (v - lo) / size * CGFloat(n)
            return f.isFinite ? Int(min(max(f, 0), CGFloat(n - 1))) : 0
        }
        return (index(p.x, grid.minX, grid.width, cols), index(p.y, grid.minY, grid.height, rows))
    }
    var selection: (x: ClosedRange<Int>, y: ClosedRange<Int>)? {
        guard let s = start, let e = end else { return nil }
        return (min(s.0, e.0)...max(s.0, e.0), min(s.1, e.1)...max(s.1, e.1))
    }
    var selectionFraction: NSRect? {
        guard let s = selection else { return nil }
        return NSRect(x: Double(s.x.lowerBound) / Double(cols), y: Double(s.y.lowerBound) / Double(rows),
                      width: Double(s.x.count) / Double(cols), height: Double(s.y.count) / Double(rows))
    }
    var selectionFrame: NSRect? { selectionFraction.map { screenFrame(fraction: $0, on: screen) } }

    var ghosts: [NSRect] = []
    func clear() { start = nil; end = nil; pending = false; pressed = nil; needsDisplay = true; onPanel() }
    // A drag that leaves the panel keeps its edge cells for the grace time, so overshooting the edge and releasing still snaps.
    // After that the selection lapses as it always did: the window goes back, and releasing cancels.
    var leftAt: TimeInterval?, lapse: Timer?
    func onPanel() { leftAt = nil; lapse?.invalidate(); lapse = nil }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    func hoverCell(at p: NSPoint) -> (Int, Int)? {
        let styled = look.hover.fill != nil || look.hover.stroke != nil
        return styled && grid.contains(p) ? cell(at: p) : nil
    }
    override func mouseMoved(with e: NSEvent) {
        let c = hoverCell(at: convert(e.locationInWindow, from: nil))
        if c?.0 != hover?.0 || c?.1 != hover?.1 { hover = c; needsDisplay = true }
    }
    override func mouseEntered(with e: NSEvent) { mouseMoved(with: e) }
    override func mouseExited(with e: NSEvent) { if hover != nil { hover = nil; needsDisplay = true } }
    func claim() { for g in grids where g !== self { g.clear() } }   // a selection here drops any on another display

    override func mouseDown(with e: NSEvent) {
        guard gridActive else { return }
        let p = convert(e.locationInWindow, from: nil)
        guard cellArea.contains(p) else { return }   // a click on the header selects nothing
        if !list.isEmpty, p.y < grid.minY - 4 { pressed = entry(e); needsDisplay = true; return }
        dragging = self; claim(); onPanel(); start = cell(e); end = start; pending = false; hover = nil; needsDisplay = true   // no preview yet: one cell is a tiny window, wait for the drag
    }
    func track(_ e: NSEvent) {   // anywhere on the panel, header included, a drag keeps the edge cell; outside the panel it does so for the grace time, then = no selection, so releasing there cancels
        guard gridActive else { return }
        let grace = defaults.double(forKey: "grace")
        var new: (Int, Int)? = cell(e)
        if bounds.contains(convert(e.locationInWindow, from: nil)) { onPanel() }
        else if let t = leftAt { if e.timestamp - t >= grace { new = nil } }
        else if grace > 0 {   // just left: the timer drops the selection even if the pointer then stays still
            leftAt = e.timestamp
            // counted from when the pointer left, not from now, so that the timer and a release's timestamp agree on when the time is up
            let timer = Timer(timeInterval: max(grace - (ProcessInfo.processInfo.systemUptime - e.timestamp), 0), repeats: false) { [weak self] _ in
                guard let self, dragging === self else { return }
                self.leftAt = -.infinity   // lapsed for good: a late-delivered drag event from before the timer must not select again
                self.set(end: nil)
            }
            RunLoop.main.add(timer, forMode: .common); lapse = timer
        } else { new = nil }
        set(end: new)
    }
    func set(end new: (Int, Int)?) {
        guard gridActive, new?.0 != end?.0 || new?.1 != end?.1 else { return }   // only hit AX when the cell changes
        end = new; needsDisplay = true; preview()
    }
    override func mouseDragged(with e: NSEvent) { if dragging === self { track(e) } }
    override func mouseUp(with e: NSEvent) {
        if let i = pressed, entry(e) == i { commitGrid(preset: list[i], on: screen) }
        pressed = nil; needsDisplay = true
        guard dragging === self else { return }
        dragging = nil; track(e); commitGrid(save: e.modifierFlags.contains(.shift))
    }
    override func keyDown(with e: NSEvent) {
        guard gridActive else { return }
        if e.keyCode == 53 { cancelGrid(); return }   // esc, also mid-drag
        let shift = e.modifierFlags.contains(.shift)
        if e.modifierFlags.intersection([.command, .control, .option]).isEmpty,
           let i = presetKeys.lazy.compactMap({ $0.firstIndex(of: Int(e.keyCode)) }).first {
            if i < presets.count { commitGrid(preset: presets[i], on: screen) }
            return
        }
        switch e.specialKey {
        case .carriageReturn?, .enter?: commitGrid(save: shift)
        case .tab?: focus(1)
        case .backTab?: focus(-1)
        case .leftArrow?: step(-1, 0, resize: shift)
        case .rightArrow?: step(1, 0, resize: shift)
        case .downArrow?: step(0, -1, resize: shift)
        case .upArrow?: step(0, 1, resize: shift)
        default: break
        }
    }
    func focus(_ by: Int) {   // tab moves the selection and the keyboard to the next display's grid; not mid-drag
        guard dragging == nil, let i = grids.firstIndex(where: { $0 === self }) else { return }
        let g = grids[(i + by + grids.count) % grids.count]
        if g !== self, let src = selected, src !== g { g.start = src.start; g.end = src.end; g.claim(); g.needsDisplay = true; preview() }
        g.panel.makeKey(); g.panel.makeFirstResponder(g)
    }
    func step(_ dx: Int, _ dy: Int, resize: Bool) {
        var lo = (0, 0), hi = (cols - 1, rows - 1)   // no selection on this display yet: start from the whole of it
        if let s = selection {
            lo = (s.x.lowerBound, s.y.lowerBound); hi = (s.x.upperBound, s.y.upperBound)
            if resize {
                hi = (min(max(hi.0 + dx, lo.0), cols - 1), min(max(hi.1 + dy, lo.1), rows - 1))
            } else {
                let mx = min(max(dx, -lo.0), cols - 1 - hi.0), my = min(max(dy, -lo.1), rows - 1 - hi.1)
                lo = (lo.0 + mx, lo.1 + my); hi = (hi.0 + mx, hi.1 + my)
            }
            if !pending, lo == (s.x.lowerBound, s.y.lowerBound), hi == (s.x.upperBound, s.y.upperBound) { return }
        }
        claim(); start = lo; end = hi; pending = false; needsDisplay = true; preview()
    }

    override func draw(_ dirty: NSRect) {
        guard !grid.isEmpty else { return }   // layer-backed views get drawn at zero size before the panel is shown
        let style = NSMutableParagraphStyle(); style.lineBreakMode = .byTruncatingTail
        // every element is drawn from its Style in the theme (Themes.swift): a rounded box, filled then stroked, and a text colour
        func box(_ r: NSRect, _ s: Style) -> NSBezierPath {
            let radius = min(max(s.radius ?? 0, 0), r.width / 2, r.height / 2)
            return NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
        }
        func paint(_ p: NSBezierPath, _ s: Style) {
            if let f = s.fill { f.color.setFill(); p.fill() }
            if let c = s.stroke, case let w = s.lineWidth ?? 1, w > 0 { c.color.setStroke(); p.lineWidth = w; p.stroke() }
        }
        func ink(_ s: Style) -> NSColor { s.text?.color ?? .labelColor }
        func rim(_ s: Style) -> NSBezierPath {   // the panel's outline, moved in so that a stroke stays inside it
            var s = s
            let i = s.stroke == nil ? 0 : max(s.lineWidth ?? 1, 0) / 2
            s.radius = (look.panel.radius ?? 0) - i
            return box(bounds.insetBy(dx: i, dy: i), s)
        }
        paint(rim(look.panel), look.panel)
        if showsHeader, let app {   // header: the app the window belongs to, same on every display
            let size = look.layout.iconSize, icon = NSRect(x: grid.minX + 2, y: cellArea.maxY + (headerHeight - size) / 2, width: size, height: size)
            app.icon?.draw(in: icon, from: .zero, operation: .sourceOver, fraction: 1)
            let name = NSAttributedString(string: app.localizedName ?? "", attributes: [
                .font: NSFont.systemFont(ofSize: look.layout.nameSize, weight: .medium), .foregroundColor: ink(look.header), .paragraphStyle: style])
            let s = name.size()
            name.draw(in: NSRect(x: icon.maxX + 12, y: icon.midY - s.height / 2, width: grid.maxX - icon.maxX - 12, height: s.height))
        }
        let cw = grid.width / CGFloat(cols), ch = grid.height / CGFloat(rows), inset = max(look.spacing, 0) / 2
        let marks = defaults.bool(forKey: "showMarks")
        // extra gap at boundary i of n: halves widest, thirds/quarters narrower, everything else uniform; none at all with the marks turned off
        func gap(_ i: Int, _ n: Int) -> CGFloat {
            !marks || i == 0 || i == n ? 0 : (i * 2) % n == 0 ? 3 : (i * 3) % n == 0 || (i * 4) % n == 0 ? 1.5 : 0
        }
        func edge(_ c: CGFloat, _ n: Int, _ size: CGFloat, _ tol: CGFloat, _ sign: CGFloat) -> CGFloat {
            let i = c.rounded()
            return abs(c - i) <= tol ? i * size + sign * (inset + gap(Int(i), n)) : c * size
        }
        func cells(_ r: NSRect, _ s: Style, tolX: CGFloat = 0, tolY: CGFloat = 0) {   // r in cell units
            let x0 = grid.minX + edge(r.minX, cols, cw, tolX, 1), x1 = grid.minX + edge(r.maxX, cols, cw, tolX, -1)
            let y0 = grid.minY + edge(r.minY, rows, ch, tolY, 1), y1 = grid.minY + edge(r.maxY, rows, ch, tolY, -1)
            paint(box(NSRect(x: x0, y: y0, width: max(x1 - x0, 0), height: max(y1 - y0, 0)), s), s)
        }
        for x in 0..<cols { for y in 0..<rows { cells(NSRect(x: x, y: y, width: 1, height: 1), look.cell) } }
        let v = screen.visibleFrame, c = CGFloat(cols), r = CGFloat(rows)
        for u in ghosts {
            cells(NSRect(x: u.minX * c, y: u.minY * r, width: u.width * c, height: u.height * r), look.ghost, tolX: 2 * c / v.width, tolY: 2 * r / v.height)
        }
        if let s = selection {
            cells(NSRect(x: s.x.lowerBound, y: s.y.lowerBound, width: s.x.count, height: s.y.count), pending ? look.pending : look.selection)
        }
        for (i, p) in list.enumerated() {
            let r = entryRect(i), cap = NSRect(x: r.minX + 2, y: r.midY - 8, width: 16, height: 16)
            if pressed == i { paint(box(r, look.preset), look.preset) }
            paint(box(cap, look.keycap), look.keycap)
            let n = NSAttributedString(string: "\(i + 1)", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold), .foregroundColor: ink(look.keycap)])
            n.draw(at: NSPoint(x: cap.midX - n.size().width / 2, y: cap.midY - n.size().height / 2))
            (p.name as NSString).draw(in: NSRect(x: cap.maxX + 6, y: r.minY + 2, width: r.maxX - cap.maxX - 12, height: 15),
                                      withAttributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: ink(look.preset), .paragraphStyle: style])
        }
        if let h = hover, dragging !== self, gridActive {   // under the cursor, until a drag starts
            cells(NSRect(x: h.0, y: h.1, width: 1, height: 1), look.hover)
        }
        if grids.count > 1, window is Panel, window?.isKeyWindow == true {
            var ring = look.focusRing; ring.fill = nil
            paint(rim(ring), ring)
        }
    }
}

// a theme can fade the panels that do not have the keyboard ("dimOthers") instead of, or as well as, drawing the focus ring
func dimAlpha(_ g: GridView) -> CGFloat { g.panel.isKeyWindow ? 1 : look.layout.dimOthers.value }
func refreshDim() { NSAnimationContext.runAnimationGroup { c in c.duration = 0.12; grids.forEach { $0.panel.animator().alphaValue = dimAlpha($0) } } }

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    var hasGlass = true
    func useGlass(_ glass: Bool, around view: GridView) {
        guard glass != hasGlass else { return }
        if #available(macOS 26, *) { (contentView as? NSGlassEffectView)?.contentView = nil }
        view.removeFromSuperview()
        contentView = backdrop(view, glass: glass); hasGlass = glass
    }
    var grid: GridView? { grids.first { $0.panel === self } }
    override func becomeKey() { super.becomeKey(); grid?.needsDisplay = true; if gridActive { refreshDim() } }
    override func resignKey() {   // the keyboard moving to another grid panel (Tab, a click on it) keeps the grid; anywhere else dismisses
        super.resignKey()
        grid?.needsDisplay = true
        DispatchQueue.main.async { if !grids.contains(where: { $0.panel.isKeyWindow }) { cancelGrid() } }
    }
}

func backdrop(_ view: GridView, glass hasGlass: Bool) -> NSView {
    let glass: NSView
    if !hasGlass {   // a theme with "glass": false gets a clear backdrop, so its panel fill is all there is behind the cells
        glass = NSView(); glass.wantsLayer = true; glass.layer?.masksToBounds = true; glass.addSubview(view)
        glass.layer?.backgroundColor = NSColor(white: 0, alpha: 1 / 255).cgColor   // invisible, but not fully clear, so that a click there reaches the grid
    } else if #available(macOS 26, *) {
        let g = NSGlassEffectView(); g.contentView = view; glass = g
        g.wantsLayer = true; g.layer?.masksToBounds = true  // clip the backdrop too
    } else {
        let v = NSVisualEffectView(); v.material = .hudWindow; v.state = .active
        v.wantsLayer = true; v.addSubview(view); glass = v
    }
    return glass
}

func makePanel(_ view: GridView) -> Panel {
    let panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.contentView = backdrop(view, glass: true)   // showGrid gives it the theme's corner radius and light or dark appearance
    panel.hasShadow = false  // a shadow is computed on the square bounds and leaks through the corners
    panel.level = .floating
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary]
    return panel
}

func shownPresets() -> [Preset] { defaults.bool(forKey: "showList") ? Array(presets.prefix(9)) : [] }   // hiding the list leaves keys 1 to 9 working
func currentLook() -> Look {
    let theme = (try? loadTheme(themeID)) ?? (try! loadTheme("Default"))   // read on every open, so an edited theme file shows at once; a broken one falls back
    return darkMode ? theme.dark : theme.light
}

func showGrid() {
    targetWindow = recordMode ? nil : pickTarget()   // before the panels appear; record mode moves nothing
    original = targetWindow.flatMap(axFrame)
    if original == nil { targetWindow = nil }
    moved = false; dragging = nil
    let screens = NSScreen.screens, ghosts = ghostFrames(), top = NSScreen.screens[0].frame.maxY
    let list = recordMode ? [] : shownPresets()
    let header = targetApp != nil && defaults.bool(forKey: "showHeader")
    let dark = darkMode
    look = currentLook()
    let radius = max(look.panel.radius ?? 0, 0), lay = look.layout
    while grids.count < screens.count { grids.append(spare.popLast() ?? GridView()) }
    while grids.count > screens.count { let g = grids.removeLast(); g.clear(); g.panel.orderOut(nil); spare.append(g) }
    let frame = original.map { NSRect(x: $0.0.x, y: top - $0.0.y - $0.1.height, width: $0.1.width, height: $0.1.height) }
    let home = frame.flatMap { r in screens.first { NSMouseInRect(NSPoint(x: r.midX, y: r.midY), $0.frame, false) } }   // this display's grid outlines the window and takes the keyboard
    let keyFrame = (home ?? screenUnderCursor()).frame
    var key = grids[0]
    for (g, s) in zip(grids, screens) {
        g.screen = s; g.list = list; g.app = targetApp; g.showsHeader = header; g.clear()
        g.ghosts = ghosts.map { screenFraction(of: $0, on: s) }.filter { !$0.isEmpty }
        if s.frame == keyFrame { key = g }
        if let r = frame, s.frame == home?.frame {
            let u = screenFraction(of: r, on: s)
            if !u.isEmpty {
                let x = cellRange(u.minX, u.maxX, cols), y = cellRange(u.minY, u.maxY, rows)
                g.start = (x.lowerBound, y.lowerBound); g.end = (x.upperBound, y.upperBound); g.pending = true
            }
        }
        let f = s.visibleFrame, size = g.fit(to: f.size), w = size.width, h = size.height
        let fit = min(1, f.width / w, f.height / h)   // a panel larger than the display is drawn smaller as a whole
        g.panel.useGlass(lay.glass, around: g)
        g.panel.hasShadow = lay.shadow
        g.panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        g.panel.contentView?.layer?.cornerRadius = radius * fit
        if #available(macOS 26, *) { (g.panel.contentView as? NSGlassEffectView)?.cornerRadius = radius * fit }
        g.panel.setFrame(NSRect(x: f.midX - w * fit / 2, y: f.midY - h * fit / 2, width: w * fit, height: h * fit), display: true)
        g.frame = g.panel.contentView!.bounds
        g.bounds = NSRect(x: 0, y: 0, width: w, height: h)
        g.hover = g.hoverCell(at: g.convert(g.panel.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil))   // the pointer may not move when the grid opens
        g.panel.alphaValue = 0
        g.panel.orderFront(nil)
        if lay.shadow { g.panel.display(); g.panel.invalidateShadow() }
    }
    gridActive = true
    grids.forEach { $0.needsDisplay = true }
    key.panel.makeKeyAndOrderFront(nil)
    key.panel.makeFirstResponder(key)
    refreshDim()
}
func hideGrid() {
    recordMode = false
    grids.forEach { $0.hover = nil; $0.needsDisplay = true }
    NSAnimationContext.runAnimationGroup({ c in c.duration = 0.10; grids.forEach { $0.panel.animator().alphaValue = 0 } }) {
        if !gridActive { grids.forEach { $0.panel.orderOut(nil) } }
    }
}
