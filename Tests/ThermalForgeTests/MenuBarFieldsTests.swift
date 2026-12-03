//
//  MenuBarFieldsTests.swift
//  ThermalForge
//

import Foundation
import Testing

@testable import ThermalForgeCore

@Suite("Menu bar fields")
struct MenuBarFieldsTests {

    /// A two-fan M1 Max-class machine: stopped fans report 0, running ones report tach.
    private func fans(_ readings: [(actual: Int, max: Int)]) -> [ThermalStatus.FanStatus] {
        readings.enumerated().map { index, reading in
            ThermalStatus.FanStatus(index: index, actualRPM: reading.actual, targetRPM: 0,
                                    minRPM: 1499, maxRPM: reading.max, mode: "auto")
        }
    }

    // MARK: - Midpoint reading

    @Test("averageRPM is the midpoint of what the fans are actually turning at")
    func midpoint() {
        #expect(MenuBarFields.averageRPM(fans([(1120, 5348), (1100, 5776)])) == 1110)
        #expect(MenuBarFields.averageRPM(fans([(2000, 5348)])) == 2000)
        // One fan up and one down averages honestly rather than skipping the stopped one.
        #expect(MenuBarFields.averageRPM(fans([(0, 5348), (3000, 5776)])) == 1500)
    }

    @Test("a machine with its fans stopped reads 0 — the value the SMC reports")
    func stoppedFansReadZero() {
        #expect(MenuBarFields.averageRPM(fans([(0, 5348), (0, 5776)])) == 0)
    }

    @Test("averageRPM rounds to a whole RPM rather than showing a fraction")
    func midpointRounds() {
        #expect(MenuBarFields.averageRPM(fans([(1120, 5348), (1101, 5776)])) == 1111)
    }

    @Test("averageRPM is nil with nothing to read, so the field stays blank, not zero")
    func noFansIsNil() {
        #expect(MenuBarFields.averageRPM([]) == nil)
    }

    // MARK: - Constant field width (the menu bar must not resize)

    @Test("the RPM field is the same width stopped, running and flat out")
    func rpmFieldWidthIsConstant() {
        let idling = fans([(0, 5348), (0, 5776)])
        let running = fans([(1120, 5348), (1100, 5776)])
        let flatOut = fans([(5348, 5348), (5776, 5776)])
        #expect(MenuBarFields.rpmField(idling) == "   0")
        #expect(MenuBarFields.rpmField(running) == "1110")
        #expect(MenuBarFields.rpmField(flatOut).count == MenuBarFields.rpmField(idling).count)
    }

    @Test("the RPM number sits against the temperature, padding in front")
    func rpmFieldHugsTheTemperature() {
        // Right-aligned: the number's trailing edge is the fixed column, so it
        // reads as one tight group with the degrees — `   0 56°`, `1506 58°`.
        #expect(MenuBarFields.rpmField(fans([(1500, 5348), (1500, 5776)])) == "1500")
        #expect(MenuBarFields.rpmField(fans([(7, 5348), (7, 5776)])).hasSuffix("7"))
        // Padding leads, so the temperature that follows always starts in the
        // same column however wide the number itself is.
        #expect(MenuBarFields.rpmField(fans([(7, 5348), (7, 5776)])).count
                == MenuBarFields.rpmField(fans([(5776, 5348), (5776, 5776)])).count)
    }

    @Test("field width comes from what the fans can report, not the current reading")
    func fieldWidthIsMachineScoped() {
        let idling = fans([(0, 5348), (0, 5776)])
        let running = fans([(4800, 5348), (5200, 5776)])
        #expect(MenuBarFields.rpmFieldDigits(idling) == MenuBarFields.rpmFieldDigits(running))
        #expect(MenuBarFields.rpmFieldDigits(idling) == 4)
    }

    @Test("field width has a 4-digit floor so crossing 999→1000 RPM cannot resize it")
    func fieldWidthFloor() {
        #expect(MenuBarFields.rpmFieldDigits(fans([(0, 900), (0, 999)])) == MenuBarFields.minRPMFieldDigits)
        #expect(MenuBarFields.rpmFieldDigits([]) == MenuBarFields.minRPMFieldDigits)
    }

    @Test("a tach reading above the recorded maximum still fits the field")
    func fieldWidthCoversCurrentReadings() {
        #expect(MenuBarFields.rpmFieldDigits(fans([(12345, 9999)])) == 5)
        // And the field really is that wide, so the padded value cannot overflow it.
        #expect(MenuBarFields.rpmField(fans([(12345, 9999)])).count == 5)
    }

    @Test("no fans at all leaves a blank field of the same width, keeping the layout")
    func blankFieldKeepsWidth() {
        #expect(MenuBarFields.rpmField([]) == String(repeating: " ", count: 4))
    }

    // MARK: - Temperature field

    @Test("tempField truncates to whole degrees and right-pads to a fixed width")
    func tempFieldPadding() {
        #expect(MenuBarFields.tempField(55.9, fahrenheit: false) == " 55°")
        #expect(MenuBarFields.tempField(100.0, fahrenheit: false) == "100°")
        #expect(MenuBarFields.tempField(55.6, fahrenheit: true) == " 132°")
        #expect(MenuBarFields.tempField(0.0, fahrenheit: true) == "  32°")
    }

    @Test("tempField is blank at its full width before the first reading")
    func tempFieldBeforeFirstReading() {
        #expect(MenuBarFields.tempField(nil, fahrenheit: false) == "    ")
        #expect(MenuBarFields.tempField(nil, fahrenheit: false).count ==
                MenuBarFields.tempField(25, fahrenheit: false).count)
    }

    @Test("every temperature these sensors can report fits its unit's field")
    func tempFieldNeverResizes() {
        for tempC in stride(from: Float(-40), through: 999, by: 37) {
            for fahrenheit in [false, true] {
                let shown = MenuBarFields.tempField(tempC, fahrenheit: fahrenheit)
                #expect(shown.count == MenuBarFields.tempFieldDigits(fahrenheit: fahrenheit) + 1,
                        "\(shown) from \(tempC) °C (°F: \(fahrenheit)) is not field width")
            }
        }
    }

    @Test("the Fahrenheit view reserves the digit the Celsius view doesn't need")
    func tempFieldSizedPerUnit() {
        #expect(MenuBarFields.tempFieldDigits(fahrenheit: false) == 3)
        #expect(MenuBarFields.tempFieldDigits(fahrenheit: true) == 4)
        // 996 °C is the case that breaks a single 3-digit constant: 1824 °F.
        #expect(MenuBarFields.tempField(996, fahrenheit: true) == "1824°")
    }

    // MARK: - The composed label

    @Test("the whole label keeps its character count as readings change")
    // The status item sizes itself to its content and the label draws in SF Mono,
    // where a space and a digit have the same advance — so a constant character
    // count is a constant width, which is what stops the icon sliding.
    func composedLabelWidthIsConstant() {
        let machine = fans([(0, 5348), (0, 5776)])
        var seen: [Int] = []
        for rpm in [0, 999, 1000, 1110, 5776] {
            let status = fans([(rpm, 5348), (rpm, 5776)])
            for tempC: Float in [9, 55, 100] {
                let label = MenuBarFields.rpmField(status) + " "
                    + MenuBarFields.tempField(tempC, fahrenheit: false)
                seen.append(label.count)
            }
        }
        #expect(Set(seen).count == 1, "label width varied across readings: \(seen)")
    }

    @Test("the label without the RPM readout is also width-stable")
    func composedLabelWithoutRPM() {
        var seen: [Int] = []
        for tempC: Float in [0, 9, 55, 100, 999] {
            seen.append(MenuBarFields.tempField(tempC, fahrenheit: false).count)
        }
        #expect(Set(seen).count == 1, "temperature field varied: \(seen)")
    }
}
