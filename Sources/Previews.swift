import Cocoa
import SwiftUI

func wallpaper(dark: Bool) -> [NSColor] {
    dark ? [NSColor(srgbRed: 0.13, green: 0.22, blue: 0.33, alpha: 1), NSColor(srgbRed: 0.07, green: 0.10, blue: 0.17, alpha: 1)]
         : [NSColor(srgbRed: 0.62, green: 0.79, blue: 0.90, alpha: 1), NSColor(srgbRed: 0.36, green: 0.56, blue: 0.75, alpha: 1)]
}

struct DisplayPreview: View {
    let cols, rows: Int
    let gap, margin: Double
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Canvas { c, size in
            let dark = scheme == .dark, screen = NSScreen.main?.frame.size ?? NSSize(width: 1440, height: 900)
            let points = NSSize(width: 1200, height: 1200 * screen.height / screen.width)
            let k = min(size.width / points.width, size.height / points.height)
            let origin = CGPoint(x: (size.width - points.width * k) / 2, y: (size.height - points.height * k) / 2)
            func place(_ r: NSRect) -> CGRect {
                CGRect(x: origin.x + r.minX * k, y: origin.y + (points.height - r.maxY) * k, width: r.width * k, height: r.height * k)
            }
            let display = place(NSRect(origin: .zero, size: points)), shape = Path(roundedRect: display, cornerRadius: 8)
            let visible = NSRect(x: 0, y: 0, width: points.width, height: points.height - 32)
            c.fill(shape, with: .linearGradient(Gradient(colors: wallpaper(dark: dark).map(Color.init(nsColor:))),
                                                startPoint: display.origin, endPoint: CGPoint(x: display.maxX, y: display.maxY)))
            var inside = c
            inside.clip(to: shape)
            inside.fill(Path(place(NSRect(x: 0, y: visible.maxY, width: points.width, height: 32))), with: .color(.white.opacity(dark ? 0.12 : 0.35)))
            func region(_ x: ClosedRange<Int>, _ y: ClosedRange<Int>) -> CGRect {
                let f = NSRect(x: Double(x.lowerBound) / Double(cols), y: Double(y.lowerBound) / Double(rows),
                               width: Double(x.count) / Double(cols), height: Double(y.count) / Double(rows))
                return place(snapFrame(fraction: f, in: visible, gap: gap, margin: margin))
            }
            for x in 0..<cols { for y in 0..<rows {
                let r = region(x...x, y...y).insetBy(dx: 0.75, dy: 0.75)
                if r.width > 0, r.height > 0 { inside.fill(Path(roundedRect: r, cornerRadius: 1.5), with: .color(.white.opacity(dark ? 0.10 : 0.25))) }
            } }
            func window(_ r: CGRect) {
                guard r.width > 0, r.height > 0 else { return }
                let p = Path(roundedRect: r, cornerRadius: 5)
                inside.fill(p, with: .color(dark ? Color(white: 0.20) : .white))
                inside.stroke(p, with: .color(dark ? .white.opacity(0.22) : .black.opacity(0.18)), lineWidth: 0.5)
                for (i, light) in [Color.red, .yellow, .green].enumerated() where r.width > 30 && r.height > 14 {
                    inside.fill(Path(ellipseIn: CGRect(x: r.minX + 6 + CGFloat(i) * 7, y: r.minY + 6, width: 4, height: 4)), with: .color(light.opacity(0.85)))
                }
            }
            window(region(cellRange(0, 0.5, cols), 0...(rows - 1)))
            if cols > 1 { window(region((cols + 1) / 2...(cols - 1), cellRange(0.5, 1, rows))) }
            c.stroke(shape, with: .color(.primary.opacity(0.25)), lineWidth: 1)
        }.accessibilityLabel("A display with \(cols) columns and \(rows) rows, and two windows snapped to them")
    }
}

final class PanelPreviewView: NSView {
    private let view = GridView()
    private var box: NSView?, glass: Bool?
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    override func draw(_ dirty: NSRect) { NSGradient(colors: wallpaper(dark: darkMode))?.draw(in: bounds, angle: -45) }
    func refresh() {
        look = currentLook()
        appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
        if glass != look.layout.glass {
            view.removeFromSuperview(); box?.removeFromSuperview()
            let b = backdrop(view, glass: look.layout.glass)
            (b as? NSVisualEffectView)?.blendingMode = .withinWindow
            addSubview(b); box = b; glass = look.layout.glass
        }
        view.app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first ?? .current
        view.showsHeader = defaults.bool(forKey: "showHeader")
        view.list = shownPresets()
        view.ghosts = [NSRect(x: 0, y: 0, width: 0.5, height: 1)]
        let x = cellRange(0.5, 1, cols), y = cellRange(0.5, 1, rows)
        view.start = (x.lowerBound, y.lowerBound); view.end = (x.upperBound, y.upperBound)
        needsLayout = true; needsDisplay = true; view.needsDisplay = true
    }
    override func layout() {
        super.layout()
        guard let box else { return }
        let size = view.fit(to: NSScreen.main?.visibleFrame.size ?? NSSize(width: 1440, height: 900))
        let k = min(1, (bounds.width - 40) / size.width, (bounds.height - 32) / size.height), radius = max(look.panel.radius ?? 0, 0) * k
        box.frame = NSRect(x: bounds.midX - size.width * k / 2, y: bounds.midY - size.height * k / 2, width: size.width * k, height: size.height * k)
        box.layer?.cornerRadius = radius
        if #available(macOS 26, *) { (box as? NSGlassEffectView)?.cornerRadius = radius }
        view.frame = box.bounds
        view.bounds = NSRect(origin: .zero, size: size)
    }
}

struct PanelPreview: NSViewRepresentable {
    let inputs: [AnyHashable]
    func makeNSView(context: Context) -> PanelPreviewView {
        let v = PanelPreviewView()
        v.setAccessibilityElement(true); v.setAccessibilityRole(.image); v.setAccessibilityLabel("Preview of the grid panel")
        return v
    }
    func updateNSView(_ v: PanelPreviewView, context: Context) { v.refresh() }
}
