@testable import Go_Map__
import XCTest

class OpeningHoursFixUpTestCase: XCTestCase {
	func testFixUpOpeningHours() {
		let complex = "Mo-Su 10:00-22:00; Nov Th[4] off; Dec 24 10:00-16:00; Dec 25 off; Dec 31,Jan 01 10:00-20:00"
		let cases: [(String, String)] = [
			("Mo-Su 8-20", "Mo-Su 08:00-20:00"),
			("Mo-Fr 17", "Mo-Fr 17:00"),
			(complex, complex), // issue #1051
			("Su[-1] 10-14", "Su[-1] 10:00-14:00"),
			("week 1-20 Mo 9-17", "week 1-20 Mo 09:00-17:00"),
			("Dec 24-26 10-16", "Dec 24-26 10:00-16:00"),
			("Dec 24,26 10-16", "Dec 24,26 10:00-16:00"),
			("Dec 24-Jan 02 off", "Dec 24-Jan 02 off"),
			("Jan-Mar 10-16", "Jan-Mar 10:00-16:00"),
			("2026 Dec 24 off", "2026 Dec 24 off"),
			("mo-fr 8-12, 13-17, sa 9-12", "Mo-Fr 08:00-12:00,13:00-17:00, Sa 09:00-12:00"),
			("Mo-Fr 08:00-12:00,Sa 10:00-14:00", "Mo-Fr 08:00-12:00, Sa 10:00-14:00"),
			("Mo-Fr 10-18, PH off", "Mo-Fr 10:00-18:00, PH off"),
			("Mo 8-20;tu 9-17", "Mo 08:00-20:00; Tu 09:00-17:00"),
			("Mo,  We   10:30-12", "Mo,We 10:30-12:00"),
			("Sa 18+", "Sa 18:00+"),
			("Mo 22:00-26:00", "Mo 22:00-26:00"),
			("10:00-16:00/90", "10:00-16:00/90"),
			("PH +1 day off", "PH +1 day off"),
			("easter -2 days off", "easter -2 days off"),
			("sunrise-sunset", "sunrise-sunset"),
			("24/7", "24/7"),
			("Mo 10-16 \"call 555 1234, mo\"", "Mo 10:00-16:00 \"call 555 1234, mo\""),
			("Mo 10-12 \"a\" tu 9-12 \"unclosed mo 8", "Mo 10:00-12:00 \"a\" Tu 09:00-12:00 \"unclosed mo 8")
		]
		for (input, expected) in cases {
			XCTAssertEqual(OsmTags.fixUpOpeningHours(withType: .schedule, value: input), expected, input)
		}
		XCTAssertNil(OsmTags.fixUpOpeningHours(withType: .text, value: "Mo 8-20"))
	}
}
