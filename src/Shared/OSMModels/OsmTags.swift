//
//  OsmTags.swift
//  Go Map!!
//
//  Created by Bryce Cogswell on 12/14/20.
//  Copyright © 2020 Bryce Cogswell. All rights reserved.
//

import Foundation

// not used as a class yet, maybe someday
final class OsmTags {
	private static let PrettyTagExpr = try! NSRegularExpression(pattern: "^[abcdefghijklmnopqrstuvwxyz_:;]+$",
	                                                            options: [])

	class func PrettyTag(_ tag: String) -> String {
		if PrettyTagExpr.matches(in: tag, options: [], range: NSRange(location: 0, length: tag.utf16.count)).count > 0 {
			return tag.replacingOccurrences(of: "_", with: " ").capitalized
		}
		return tag
	}

	class func isOsmBooleanTrue(_ value: String?) -> Bool {
		switch value {
		case "true", "yes", "1":
			return true
		default:
			return false
		}
	}

	class func isOsmBooleanFalse(_ value: String?) -> Bool {
		switch value {
		case "false", "no", "0":
			return true
		default:
			return false
		}
	}

	class func isKey(_ key: String, variantOf baseKey: String) -> Bool {
		return key == baseKey || key.hasSuffix(":" + baseKey) || key.hasPrefix(baseKey + ":")
	}

	class func isFixme(_ key: String) -> Bool {
		return Self.isKey(key, variantOf: "fixme") || Self.isKey(key, variantOf: "FIXME")
	}

	class func isFreeformText(_ key: String) -> Bool {
		return isKey(key, variantOf: "note")
			|| isKey(key, variantOf: "comment")
			|| isKey(key, variantOf: "description")
			|| isFixme(key)
			|| isKey(key, variantOf: "inscription")
			|| isKey(key, variantOf: "source")
	}

	class func isName(_ key: String) -> Bool {
		switch key {
		case "name", "alt_name", "old_name":
			return true
		default:
			return key.hasPrefix("name:")
		}
	}

	static let _surveyDateSynonyms: Set<String> = [
		"survey_date",
		"survey:date",
		"survey",
		"lastcheck",
		"last_checked",
		"updated",
		"checked_exists:date"
	]
	static func isKeySurveyDate(_ key: String) -> Bool {
		if _surveyDateSynonyms.contains(key) {
			return true
		}
		if isKey(key, variantOf: "check_date") {
			return true
		}
		return false
	}

	// editing
	static let tagsToAutomaticallyStrip: Set<String> =
		["tiger:upload_uuid",
		 "tiger:tlid",
		 "tiger:source",
		 "tiger:separated",
		 "geobase:datasetName",
		 "geobase:uuid",
		 "sub_sea:type",
		 "odbl",
		 "odbl:note",
		 "yh:LINE_NAME",
		 "yh:LINE_NUM",
		 "yh:STRUCTURE",
		 "yh:TOTYUMONO",
		 "yh:TYPE",
		 "yh:WIDTH_RANK"]

	static func IsInterestingKey(_ key: String) -> Bool {
		if key == "attribution" ||
			key == "created_by" ||
			key == "source" ||
			key == "odbl" ||
			key.hasPrefix("tiger:") ||
			key.hasPrefix("source:") ||
			key.hasPrefix("source_ref") ||
			OsmTags.tagsToAutomaticallyStrip.contains(key)
		{
			return false
		}
		return true
	}

	static func StringTruncatedTo255(_ s: String) -> String {
		if s.count < 256 {
			return s
		} else {
			return String(s.prefix(255))
		}
	}

	static func DictWithTagsTruncatedTo255(_ tags: [String: String]) -> [String: String] {
		var newDict = [String: String](minimumCapacity: tags.count)
		for (key, value) in tags {
			let keyInternal = StringTruncatedTo255(key)
			let valueInternal = StringTruncatedTo255(value)
			newDict[keyInternal] = valueInternal
		}
		return newDict
	}

	enum MergeOutcome {
		case identical // No differences at all
		case trivial([String: String]) // One side empty, or differences only on non-interesting keys
		case merged([String: String]) // Merged without conflicts, but interesting keys were combined
		case conflicted // Interesting-key conflicts need user resolution
	}

	static func mergeTags(current: [String: String], incoming: [String: String]) -> MergeOutcome {
		if current == incoming { return .identical }
		guard !current.isEmpty else { return .trivial(incoming) }
		guard !incoming.isEmpty else { return .trivial(current) }

		var merged = current
		var hasInterestingDifference = false
		for (key, incomingValue) in incoming {
			let currentValue = merged[key]
			if currentValue == nil {
				merged[key] = incomingValue
				if IsInterestingKey(key) {
					hasInterestingDifference = true
				}
			} else if currentValue == incomingValue {
				// already have the same value
			} else if IsInterestingKey(key) {
				return .conflicted
			} else {
				// uninteresting key with different values — keep current
			}
		}
		return hasInterestingDifference ? .merged(merged) : .trivial(merged)
	}

	static func convertWikiUrlToReference(withKey key: String, value url: String) -> String? {
		if key.hasPrefix("wikipedia") || key.hasSuffix(":wikipedia") {
			// if the value is for wikipedia then convert the URL to the correct format
			// format is https://en.wikipedia.org/wiki/Nova_Scotia
			let scanner = Scanner(string: url)
			if scanner.scanString("https://") != nil || scanner.scanString("http://") != nil,
			   let languageCode = scanner.scanUpToString("."),
			   scanner.scanString(".m") != nil || true,
			   scanner.scanString(".wikipedia.org/wiki/") != nil,
			   let pageName = scanner.scanUpToString("/"),
			   scanner.isAtEnd,
			   languageCode.count == 2, pageName.count > 0
			{
				return "\(languageCode):\(pageName)"
			}
		} else if key.hasPrefix("wikidata") || key.hasSuffix(":wikidata") {
			// https://www.wikidata.org/wiki/Q90000000
			let scanner = Scanner(string: url)
			if scanner.scanString("https://") != nil || scanner.scanString("http://") != nil,
			   scanner.scanString("www.wikidata.org/wiki/") != nil
			   || scanner.scanString("m.wikidata.org/wiki/") != nil,
			   let pageName = scanner.scanUpToString("/"),
			   scanner.isAtEnd,
			   pageName.count > 0
			{
				return pageName
			}
		}
		return nil
	}

	static func stripContactPrefix(withKey key: String, value: String) -> String? {
		let mailto = "mailto:"
		let tel = "tel:"
		if isKey(key, variantOf: "email"),
		   value.hasPrefix(mailto)
		{
			return String(value.dropFirst(mailto.count))
		}
		if isKey(key, variantOf: "phone") || isKey(key, variantOf: "fax"),
		   value.hasPrefix(tel)
		{
			return String(value.dropFirst(tel.count))
		}
		return nil
	}

	static func convertWebsiteValueToHttps(withKey key: String, value url: String) -> String? {
		guard isKey(key, variantOf: "website") else {
			// not a website value
			return nil
		}
		if url.hasPrefix("http://") || url.hasPrefix("https://") {
			// great
			return nil
		}
		if url.contains("://") {
			// weird, so we'll ignore it
			return nil
		}
		return "https://" + url
	}

	static func fixUpOpeningHours(withType type: PresetField.FieldType?, value: String) -> String? {
		guard type == .schedule else {
			return nil
		}
		// Odd-numbered pieces are inside quotes (comments) and are left untouched.
		// An unbalanced quote leaves the rest of the string untouched.
		var pieces = value.components(separatedBy: "\"")
		for i in stride(from: 0, to: pieces.count, by: 2) {
			pieces[i] = fixUpOpeningHoursUnquoted(pieces[i])
		}
		return pieces.joined(separator: "\"")
	}

	private static let openingHoursMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
	                                         "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	private static let openingHoursKeywords: [String: String] = {
		let words = openingHoursMonths + ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su", "PH", "SH",
		                                  "off", "closed", "open", "unknown", "week",
		                                  "sunrise", "sunset", "dawn", "dusk", "easter"]
		return Dictionary(uniqueKeysWithValues: words.map { ($0.lowercased(), $0) })
	}()

	private static func fixUpOpeningHoursUnquoted(_ text: String) -> String {
		// Split into words and the separators "," and ";". Whitespace is discarded and re-inserted below.
		var tokens: [String] = []
		var word = ""
		for c in text {
			if c.isWhitespace || c == "," || c == ";" {
				if !word.isEmpty {
					tokens.append(word)
					word = ""
				}
				if !c.isWhitespace {
					tokens.append(String(c))
				}
			} else {
				word.append(c)
			}
		}
		if !word.isEmpty {
			tokens.append(word)
		}

		var result = ""
		var lastSep: String? = nil // separator between the previous word and this one
		var lastWord = ""
		var lastWordIsDate = false
		var lastWordIsTime = false
		for token in tokens {
			if token == "," || token == ";" {
				result += token
				lastSep = token
				continue
			}
			var word = fixOpeningHoursKeywordCase(token)

			// A number following a month or "week" (or continuing a comma list of them)
			// is a day of month or week number, not a time.
			let isDate = lastSep != ";"
				&& (isOpeningHoursDateSelector(lastWord) || (lastSep == "," && lastWordIsDate))
			var isTime = false
			if !isDate, let time = fixOpeningHoursTimeRange(word) {
				word = time
				isTime = true
			}

			switch lastSep {
			case nil:
				break
			case ",":
				// A comma between a time and a day starts a new rule, so keep the space
				if lastWordIsTime, word.first?.isLetter == true {
					result += " "
				}
			default:
				result += " "
			}
			result += word
			lastSep = " "
			lastWord = word
			lastWordIsDate = isDate
			lastWordIsTime = isTime
		}

		if result.isEmpty {
			return text.isEmpty ? "" : " "
		}
		let lead = text.first!.isWhitespace ? " " : ""
		let trail = text.last!.isWhitespace ? " " : ""
		return lead + result + trail
	}

	/// Fix capitalization of each run of letters that is an opening_hours keyword: "mo-fr" -> "Mo-Fr"
	private static func fixOpeningHoursKeywordCase(_ word: String) -> String {
		var result = ""
		var letters = ""
		func flush() {
			result += openingHoursKeywords[letters.lowercased()] ?? letters
			letters = ""
		}
		for c in word {
			if c.isLetter {
				letters.append(c)
			} else {
				flush()
				result.append(c)
			}
		}
		flush()
		return result
	}

	/// Returns true if the word is followed by a day of month ("Dec", "24-Jan") or week number ("week")
	private static func isOpeningHoursDateSelector(_ word: String) -> Bool {
		if word == "week" {
			return true
		}
		let parts = word.components(separatedBy: "-")
		guard let last = parts.last,
		      openingHoursMonths.contains(last)
		else {
			return false
		}
		// "Jan-Mar" is a month range and isn't followed by a day
		return parts.count == 1 || parts[parts.count - 2].last?.isNumber == true
	}

	/// Normalize "8", "8:30", "8-20" or "8+" to "08:00", "08:30", "08:00-20:00", "08:00+".
	/// Returns nil if the word isn't entirely a time or time range.
	private static func fixOpeningHoursTimeRange(_ word: String) -> String? {
		var word = word
		var suffix = ""
		if word.hasSuffix("+") {
			word.removeLast()
			suffix = "+"
		}
		let parts = word.components(separatedBy: "-")
		guard parts.count <= 2 else {
			return nil
		}
		var times: [String] = []
		for part in parts {
			let a = part.components(separatedBy: ":")
			guard a.count <= 2,
			      a.allSatisfy({ !$0.isEmpty && $0.count <= 2 && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
			      let hour = Int(a[0]),
			      hour <= 24
			else {
				return nil
			}
			let min = a.count == 2 ? Int(a[1])! : 0
			guard a.count == 1 || (a[1].count == 2 && min < 60) else {
				return nil
			}
			times.append(String(format: "%02d:%02d", hour, min))
		}
		return times.joined(separator: "-") + suffix
	}

	static func numericPortionOf(text: String?) -> String? {
		if let number = text?.split(separator: " ").first(where: { Double($0) != nil }) {
			return number.isEmpty ? nil : String(number)
		}
		return nil
	}

	static func alphabeticPortionOf(text: String?) -> String? {
		if let alphaList = text?.split(separator: " ").filter({ $0 != "" && Double($0) == nil }),
		   alphaList.count > 0
		{
			return alphaList.joined(separator: " ")
		}
		return nil
	}

	struct UnitValue {
		let label: String // localized label that will appear on a button (e.g. "m" or "ft")
		let values: [String] // possible OSM values, in order of preference
	}

	static func unitsFor(key: String) -> [UnitValue]? {
		switch key {
		case "distance":
			return [UnitValue(label: NSLocalizedString("km", comment: "Distance in kilometers, please abbreviate"),
			                  values: ["", "km"]),
			        UnitValue(label: NSLocalizedString("mi", comment: "Distance in miles, please abbreviate"),
			                  values: ["mi"])]

		case "ele",
		     "height",
		     "maxheight",
		     "building:height",
		     "roof:height",
		     "width",
		     "maxwidth",
		     "length",
		     "maxlength":
			return [UnitValue(label: NSLocalizedString("m", comment: "Height or width in meters, please abbreviate"),
			                  values: ["", "m"]),
			        UnitValue(label: NSLocalizedString("ft", comment: "Height or width in feet, please abbreviate"),
			                  values: ["ft"])]

		case "seamark:light:range",
		     "siren:range":
			return nil // defaults to nmi: nautical miles

		case "maxspeed",
		     "maxspeed:forward",
		     "maxspeed:backward":
			return [UnitValue(label: NSLocalizedString("km/h", comment: "kilometers per hour speed, please abbreviate"),
			                  values: [""]),
			        UnitValue(label: NSLocalizedString("mph", comment: "miles per hour speed, please abbreviate"),
			                  values: ["mph"])]

		case "maxweight":
			return [UnitValue(label: NSLocalizedString("t", comment: "Weight in metric tons, please abbreviate"),
			                  values: ["", "t"]),
			        UnitValue(label: NSLocalizedString("lbs", comment: "Weight in pounds, please abbreviate"),
			                  values: ["lbs"]),
			        UnitValue(label: NSLocalizedString("kg", comment: "Weight in kilograms, please abbreviate"),
			                  values: ["kg"]),
			        UnitValue(label: NSLocalizedString("st", comment: "Weight in short tons, please abbreviate"),
			                  values: ["st"]),
			        UnitValue(label: NSLocalizedString("lt", comment: "Weight in long tons, please abbreviate"),
			                  values: ["lt"])]

		case "power":
			return nil

		case "pressure":
			return nil

		default:
			return nil
		}
	}

	static func stringForTags(_ tags: [String: String]) -> String {
		let text = tags.map { "\($0.key)=\($0.value)\n" }.joined()
		return text
	}

	static func tagsForString(_ text: String) -> [String: String]? {
		var result: [String: String] = [:]
		let lines = text.split(separator: "\n")
		for line in lines {
			// ignore lines with only whitespace
			if line.trimmingCharacters(in: .whitespaces).isEmpty {
				continue
			}

			// divide line by '=', but allow RHS to contain '=' (happens in URLs)
			let parts = line.split(separator: "=", maxSplits: 1)
			guard parts.count == 2 else {
				return nil
			}
			var k = parts[0]
			var v = parts[1]
			// allow k = v (with spaces)
			if k.hasSuffix(" "), v.hasPrefix(" ") {
				k = k.dropLast()
				v = v.dropFirst()
			}
			result[String(k)] = String(v)
		}

		// This function detects strings that look like a key/value pair, but in fact is just a regular value
		func isFakeKeyValuePaste(_ string: String) -> Bool {
			// It's a URL that contains '='
			if let url = URLComponents(string: string),
			   url.scheme != nil,
			   url.host != nil
			{
				return true
			}
			return false
		}

		// Sanity checks:
		guard
			result.count > 0,
			result.keys.allSatisfy({ !$0.isEmpty && $0.count < 256 }),
			result.values.allSatisfy({ !$0.isEmpty && $0.count < 256 }),
			result.keys.allSatisfy({ $0.range(of: "^[a-zA-Z0-9_:-]+$", options: .regularExpression) != nil }),
			result.keys.allSatisfy({ $0.first?.isLetter == true || $0.first?.isNumber == true }),
			result.values.allSatisfy({ $0 == $0.trimmingCharacters(in: .whitespaces) }),
			!isFakeKeyValuePaste(text)
		else {
			return nil
		}

		return result
	}
}
