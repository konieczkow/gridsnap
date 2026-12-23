import Cocoa
import SwiftUI

final class PresetSelection: ObservableObject { @Published var row = -1 }
let presetSelection = PresetSelection()

final class RegionIcon: NSView {
    let region: NSRect
    init(_ r: NSRect) { region = r; super.init(frame: .zero) }
    required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: NSSize { NSSize(width: 36, height: 24) }
    override func draw(_ dirty: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5), display = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
        NSColor.quaternaryLabelColor.setFill(); display.fill()
        let inner = r.insetBy(dx: 2, dy: 2)
        let area = NSRect(x: inner.minX + region.minX * inner.width, y: inner.minY + region.minY * inner.height,
                          width: max(region.width * inner.width, 2), height: max(region.height * inner.height, 2))
        NSColor.controlAccentColor.setFill(); NSBezierPath(roundedRect: area, xRadius: 2, yRadius: 2).fill()
        NSColor.tertiaryLabelColor.setStroke(); display.stroke()
    }
}

final class PresetRow: NSTableRowView {
    override var isEmphasized: Bool { get { false } set {} }
}

final class PresetTable: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in t: NSTableView) -> Int { presets.count }
    func tableView(_ t: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { PresetRow() }
    func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        // a bare control is stretched to the row and draws its text at the top, so it sits centred in a container
        let cell = NSView(), v = control(col, row)
        v.translatesAutoresizingMaskIntoConstraints = false; cell.addSubview(v)
        NSLayoutConstraint.activate([v.leadingAnchor.constraint(equalTo: cell.leadingAnchor), v.trailingAnchor.constraint(equalTo: cell.trailingAnchor),
                                     v.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
        return cell
    }
    func control(_ col: NSTableColumn?, _ row: Int) -> NSView {
        let p = presets[row]
        switch col?.identifier.rawValue {
        case "n":
            let f = NSTextField(labelWithString: row < 9 ? "\(row + 1)" : "")
            f.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
            f.alignment = .center; f.textColor = .secondaryLabelColor; return f
        case "region":
            let icon = RegionIcon(p.rect)
            icon.toolTip = String(format: "%.0f×%.0f%% at %.0f,%.0f", p.w * 100, p.h * 100, p.x * 100, (1 - p.y - p.h) * 100)
            return icon
        case "name":
            let f = NSTextField(string: p.name)
            f.isBordered = false; f.drawsBackground = false; f.cell?.sendsActionOnEndEditing = true; f.lineBreakMode = .byTruncatingTail
            f.target = self; f.action = #selector(rename)
            let size = NSTextField(labelWithString: String(format: "%.0f%% wide, %.0f%% high", p.w * 100, p.h * 100))
            size.font = .systemFont(ofSize: NSFont.smallSystemFontSize); size.textColor = .secondaryLabelColor
            let stack = NSStackView(views: [f, size])
            stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 1
            f.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            return stack
        default:
            let b = ShortcutButton.make(p.combo, clearable: true)
            b.name = "Shortcut for \(p.name)"
            b.showsBorderOnlyWhileMouseInside = p.combo == nil
            if p.combo == nil { b.contentTintColor = .secondaryLabelColor }
            b.onChange = { [unowned b] in
                if let c = b.combo, let why = conflict(c.code, c.mods, excluding: row) { alert(why); b.combo = p.combo; return }
                presets[row].combo = b.combo
            }
            return b
        }
    }
    func tableViewSelectionDidChange(_ n: Notification) { presetSelection.row = presetTable.selectedRow }
    func tableView(_ t: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? { String(row) as NSString }
    func tableView(_ t: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
        info.draggingSource as? NSTableView === t && op == .above ? .move : []
    }
    func tableView(_ t: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation op: NSTableView.DropOperation) -> Bool {
        guard let from = info.draggingPasteboard.string(forType: .string).flatMap({ Int($0) }) else { return false }
        movePreset(from, to: row); return true
    }
    @objc func rename(_ f: NSTextField) {
        let row = presetTable.row(for: f)
        guard row >= 0, row < presets.count, presets[row].name != f.stringValue else { return }
        presets[row].name = f.stringValue
    }
}
let tableSource = PresetTable()
let presetTable: NSTableView = {
    let t = NSTableView()
    for (id, w) in [("n", 20), ("region", 36), ("name", 220), ("key", 130)] as [(String, CGFloat)] {
        let c = NSTableColumn(identifier: .init(id)); c.width = w; t.addTableColumn(c)
        if id != "name" { c.minWidth = w; c.maxWidth = w }
    }
    t.registerForDraggedTypes([.string])
    t.dataSource = tableSource; t.delegate = tableSource
    t.headerView = nil; t.rowHeight = 42; t.style = .inset; t.intercellSpacing = NSSize(width: 12, height: 0)
    t.columnAutoresizingStyle = .uniformColumnAutoresizingStyle; t.backgroundColor = .clear
    return t
}()

struct PresetList: NSViewRepresentable {
    func makeNSView(context: Context) -> NSScrollView {
        let s = NSScrollView()
        s.documentView = presetTable; s.hasVerticalScroller = true; s.drawsBackground = false; s.autohidesScrollers = true
        return s
    }
    func updateNSView(_ s: NSScrollView, context: Context) {}
}
