//
//  MenuBarLabelImage.swift
//  ThermalForge
//
//  The menu bar label, drawn once into a fixed-size template image.
//

import AppKit
import ThermalForgeCore

/// Renders the status-item label — the fan glyph plus the padded readout — into a
/// single image of a size this code fixes.
///
/// Why not just `Image` + `Text` in the `MenuBarExtra` label: the status item
/// sizes itself from whatever the label view measures, and that measurement
/// drifts by a point or two between renders *even when the content is identical*.
/// Measured on an M1 Max with a constant label string and a constant glyph, the
/// item's window alternated 65 / 64 / 63 pt and its origin slid 1109 ↔ 1111 every
/// few seconds — the left-right wobble users see. Padded, constant-width text and
/// layout frames on the subviews do not stop it, because the drift is in SwiftUI's
/// own measurement, not in the content. Drawing the label once, at a width we
/// compute from the font's advances, makes the item's size ours to fix.
enum MenuBarLabelImage {

    /// Digits are drawn at 12 pt in SF Mono: monospaced, so the padded fields the
    /// label composes land on exact columns and never shuffle as readings change.
    static let fontSize: CGFloat = 12
    static let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .medium)

    /// The glyph, when the label shows one, is drawn at the size an SF Symbol
    /// wants alongside text this large.
    static let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)

    static let gap: CGFloat = 4

    /// Space reserved for the glyph: the largest of the three the label can show.
    /// `fan`/`fan.fill` measure 17×16 at this size while `exclamationmark.triangle.fill`
    /// measures 17×15, and at the previous 11 pt text their *widths* differed too
    /// (16 vs 15), so sizing the image to the current glyph made the safety
    /// override shift the item by a point as well.
    static let glyphSlot: NSSize = {
        let sizes = ["fan", "fan.fill", "exclamationmark.triangle.fill"].map { symbol(named: $0).size }
        return NSSize(width: ceil(sizes.map(\.width).max() ?? 17),
                      height: ceil(sizes.map(\.height).max() ?? 16))
    }()

    /// Width of the image this produces — the value the status item is locked to,
    /// and the reason nothing downstream can shift the label. A nil glyph reserves
    /// no slot at all, which is how the RPM readout drops the fan icon.
    static func width(for text: String, glyph: String?) -> CGFloat {
        textWidth(text) + (glyph == nil ? 0 : glyphSlot.width + gap)
    }

    /// The label image for this glyph + text. `glyph` is nil when the label is
    /// text only — the RPM readout says more than the icon did. Cached on the last
    /// key: the label changes one reading at a time, so a single entry covers the
    /// redraw cadence without letting a long-running app accumulate images.
    static func make(glyph: String?, text: String) -> NSImage {
        let key = (glyph ?? "none") + "|" + text
        if cacheKey == key { return cacheValue }

        let textAttributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let textSize = (text as NSString).size(withAttributes: textAttributes)

        // Height stays the same with and without the glyph, so switching the
        // readout on cannot nudge the label's vertical centring either.
        let height = ceil(max(glyphSlot.height, textSize.height, fontSize * 1.25))
        let width = width(for: text, glyph: glyph)

        let image = NSImage(size: NSSize(width: width, height: height))
        image.lockFocus()
        let textX: CGFloat
        if let glyph {
            // The glyph sits centred in its reserved slot, not at its own size, so
            // swapping it never moves the text or resizes the item.
            let symbol = symbol(named: glyph)
            symbol.draw(in: NSRect(x: (glyphSlot.width - symbol.size.width) / 2,
                                   y: (height - symbol.size.height) / 2,
                                   width: symbol.size.width,
                                   height: symbol.size.height))
            textX = glyphSlot.width + gap
        } else {
            textX = 0
        }
        (text as NSString).draw(in: NSRect(x: textX,
                                           y: (height - textSize.height) / 2,
                                           width: ceil(textSize.width),
                                           height: textSize.height),
                                withAttributes: textAttributes)
        image.unlockFocus()
        // Template: the system tints it, so the label follows the menu bar's
        // light/dark appearance and its selection highlight like any other extra.
        image.isTemplate = true
        image.accessibilityDescription = accessibilityLabel(glyph: glyph, text: text)

        cacheKey = key
        cacheValue = image
        return image
    }

    /// `"fan"`, `"fan.fill"`, `"exclamationmark.triangle.fill"` — the label's unit
    /// marker. A missing symbol leaves a blank slot rather than collapsing layout.
    private static func symbol(named name: String) -> NSImage {
        let fallback = NSImage(size: NSSize(width: 17, height: 16))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(symbolConfig) ?? fallback
    }

    private static func textWidth(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    /// The text the label's image should expose to VoiceOver, which an image of
    /// drawn glyphs otherwise cannot. `glyph` is the label's state, whether or not
    /// this particular label drew it as a picture.
    static func accessibilityLabel(glyph: String?, text: String) -> String {
        let state: String
        switch glyph {
        case "exclamationmark.triangle.fill": state = "thermal safety override active"
        case "fan.fill": state = "fans running"
        default: state = "fans stopped"
        }
        return "ThermalForge: \(state), \(text.replacingOccurrences(of: "°", with: " degrees"))"
    }

    private static var cacheKey = ""
    private static var cacheValue = NSImage(size: NSSize(width: 1, height: 1))
}
