//
//  MenuBarFields.swift
//  ThermalForge
//
//  The menu bar label's text as data rather than views: what the fans read, what
//  the temperature reads, and how wide each field must be. Kept here (no AppKit,
//  no status item) so the field widths are unit-testable.
//
//  Why the label used to slide sideways: a status item sizes itself to its
//  content, so every time a reading gained or lost a digit the item resized and
//  everything inside it moved. These builders always return the SAME number of
//  characters — numbers are right-padded with spaces to a per-machine width — and
//  the label draws them in SF Mono, where a space, a digit and the degree sign
//  all have the same advance (7 pt at 10 pt). Constant character count, therefore
//  constant width, therefore nothing to slide.
//

import Foundation

public enum MenuBarFields {

    /// Smallest RPM field, in digits. Fans spend most of their life in the
    /// thousands, and a floor at 4 stops the label resizing when a fan crosses
    /// 999 → 1000 RPM on its way up from stopped.
    public static let minRPMFieldDigits = 4

    /// Digits the temperature field reserves: 3 in °C, 4 in °F.
    ///
    /// Sized from the widest reading in the unit actually on screen, measured over
    /// the whole span these sensors can report (-40…999 °C, i.e. up to 1830 °F).
    /// A single 3-digit constant would be a hole in the fixed-width guarantee the
    /// moment someone switches to Fahrenheit — 996 °C renders as 1824 °F.
    public static func tempFieldDigits(fahrenheit: Bool) -> Int {
        fahrenheit ? 4 : 3
    }

    /// Digits the RPM field reserves for this machine.
    ///
    /// Sized from what the fans can report — their maxima, plus any current
    /// reading, floored at `minRPMFieldDigits` — never from the current reading.
    /// Sizing to the current value is exactly what makes the menu bar jump.
    public static func rpmFieldDigits(_ fans: [ThermalStatus.FanStatus]) -> Int {
        let widest = Swift.max(
            fans.map(\.maxRPM).max() ?? 0,
            fans.map(\.actualRPM).max() ?? 0
        )
        return Swift.max(digitCount(widest), minRPMFieldDigits)
    }

    /// The reading the label shows: the midpoint of what the fans are actually
    /// turning at. One number rather than one per fan keeps the label narrow enough
    /// for a crowded menu bar; the dropdown still lists every fan separately.
    ///
    /// nil when there is nothing to read — no fans detected, or no sample yet.
    public static func averageRPM(_ fans: [ThermalStatus.FanStatus]) -> Int? {
        guard !fans.isEmpty else { return nil }
        let total = fans.reduce(0) { $0 + $1.actualRPM }
        // Stopped fans report 0 because that is what the SMC's tach returns, so a
        // fan that is not turning pulls the midpoint down honestly rather than
        // being skipped.
        return Int((Float(total) / Float(fans.count)).rounded())
    }

    /// The RPM field, padded to the machine's field width: `"1120"`, `"   0"`.
    /// Right-aligned, so the number sits directly against the temperature that
    /// follows it and its trailing edge never moves.
    public static func rpmField(_ fans: [ThermalStatus.FanStatus]) -> String {
        pad(averageRPM(fans), digits: rpmFieldDigits(fans))
    }

    /// The temperature field, right-padded then suffixed with `°`: `" 56°"`,
    /// `"100°"`, `" 132°"`. Right-aligned, so the degree sign holds one column
    /// and the digits grow away from it rather than dragging it sideways.
    /// Before the first reading it is blank at the same width.
    public static func tempField(_ tempC: Float?, fahrenheit: Bool) -> String {
        let digits = tempFieldDigits(fahrenheit: fahrenheit)
        guard let tempC else { return String(repeating: " ", count: digits + 1) }
        let display = fahrenheit ? tempC * 9 / 5 + 32 : tempC
        return pad(Int(display), digits: digits) + "°"
    }

    private static func pad(_ value: Int?, digits: Int) -> String {
        guard let value else { return String(repeating: " ", count: digits) }
        return String(format: "%\(digits)d", value)
    }

    private static func digitCount(_ value: Int) -> Int {
        var remaining = Swift.max(abs(value), 1)
        var digits = 1
        while remaining >= 10 {
            remaining /= 10
            digits += 1
        }
        return digits
    }
}
