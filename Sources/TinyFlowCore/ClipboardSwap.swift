import AppKit

/// Puts text on the clipboard for a paste, then gives back what was there before.
@MainActor
public final class ClipboardSwap {
    private let pasteboard: NSPasteboard
    private var saved: [NSPasteboardItem]?
    private var ownChangeCount = -1

    public init(pasteboard: NSPasteboard = .general) { self.pasteboard = pasteboard }

    public func put(_ text: String) {
        // If our previous text is still there, the original is already saved: keep that one.
        if saved == nil || pasteboard.changeCount != ownChangeCount {
            saved = snapshot()
        }
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        // Convention that asks clipboard managers not to record this entry.
        item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
        ownChangeCount = pasteboard.changeCount
    }

    /// Nil if macOS would not let us read it. Then nothing is restored, rather than wiping what we could not copy.
    private func snapshot() -> [NSPasteboardItem]? {
        let items = pasteboard.pasteboardItems ?? []
        if items.isEmpty { return pasteboard.types?.isEmpty == false ? nil : [] }
        let copies = items.map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
        return copies.contains { $0.types.isEmpty } ? nil : copies
    }

    /// Does nothing if something else was copied in the meantime.
    public func restore() {
        guard let items = saved else { return }
        saved = nil
        guard pasteboard.changeCount == ownChangeCount else { return }
        pasteboard.clearContents()
        if !items.isEmpty { pasteboard.writeObjects(items) }
    }
}
