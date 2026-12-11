import Testing
@testable import ConverterCore

@Test func convertsBetweenUnits() {
    #expect(Length.convert(1, from: .inch, to: .mm) == 25.4)
    #expect(abs(Length.convert(25.4, from: .mm, to: .inch) - 1) < 1e-12)
    #expect(Length.convert(2.5, from: .cm, to: .mm) == 25)
    #expect(abs(Length.convert(1, from: .inch, to: .cm) - 2.54) < 1e-12)
    #expect(Length.convert(7, from: .mm, to: .mm) == 7)
}

@Test(arguments: [
    ("25", 25.0), ("2.5", 2.5), (".5", 0.5), ("5.", 5.0), ("0", 0.0),
    ("3/8", 0.375), ("1 3/8", 1.375), ("1-3/8", 1.375), ("1 - 3/8", 1.375),
    ("1  3/8", 1.375), ("3 / 8", 0.375), ("-1 1/2", -1.5), ("+2", 2.0),
    ("1 3/8\"", 1.375), ("1.5″", 1.5), ("2,5", 2.5), ("  12  ", 12.0), ("−3", -3.0),
])
func parsesValidInput(input: String, expected: Double) {
    #expect(InputParser.parse(input) == expected)
}

@Test(arguments: ["", " ", "abc", "1/0", "1/", "/8", "1..2", "inf", "nan", "1e5", "3/8/2", "-", ".", "12mm", "1 3"])
func rejectsInvalidInput(_ input: String) {
    #expect(InputParser.parse(input) == nil)
}

@Test func formatsWithTrimmedZerosAndHalfUpRounding() {
    #expect(Length.format(2.5, decimals: 3) == "2.5")
    #expect(Length.format(25.0, decimals: 2) == "25")
    #expect(Length.format(25.0 / 25.4, decimals: 3) == "0.984")
    #expect(Length.format(9.525, decimals: 2) == "9.53")
    #expect(Length.format(3.175, decimals: 2) == "3.18")
    #expect(Length.format(-0.0001, decimals: 3) == "0")
    #expect(Length.format(-1.5, decimals: 3) == "-1.5")
    #expect(Length.format(12345.678, decimals: 2) == "12345.68")
    #expect(Length.format(.infinity, decimals: 2) == "")
}

@Test func findsNearestInchFraction() {
    #expect(InchFraction.nearest(to: 0.375, maxDenominator: 64)?.display == "3/8")
    #expect(InchFraction.nearest(to: 25 / 25.4, maxDenominator: 64)?.display == "63/64")
    #expect(InchFraction.nearest(to: 25 / 25.4, maxDenominator: 16)?.display == "1")
    #expect(InchFraction.nearest(to: 1.375, maxDenominator: 16)?.display == "1 3/8")
    #expect(InchFraction.nearest(to: 2.0, maxDenominator: 64)?.display == "2")
    #expect(InchFraction.nearest(to: -1.5, maxDenominator: 64)?.display == "-1 1/2")
    #expect(InchFraction.nearest(to: 0.001, maxDenominator: 64)?.display == "0")
    #expect(InchFraction.nearest(to: 9.525 / 25.4, maxDenominator: 32)?.value == 0.375)
    #expect(InchFraction.nearest(to: .nan, maxDenominator: 64) == nil)
}
