//
//  OSMMapDataTestCase.swift
//  GoMapTests
//
//  Created by Wolfgang Timme on 4/15/19.
//  Copyright © 2019 Bryce Cogswell. All rights reserved.
//

@testable import Go_Map__
import XCTest

class OSMMapDataTestCase: XCTestCase {
	var mapData: OsmMapData!
	var userDefaults: UserDefaults!

	override func setUp() {
		userDefaults = createDedicatedUserDefaults()
		mapData = OsmMapData()
	}

	override func tearDown() {
		mapData = nil
		userDefaults = nil
	}

	func testSetServerShouldAddThePathSeparatorSuffixIfItDoesNotExist() {
		let hostname = "https://example.com"
		let hostnameWithPathSeparatorSuffix = "\(hostname)/"
		XCTAssertEqual(OsmServer.serverForUrl(string: hostname)?.serverURL.absoluteString,
		               hostnameWithPathSeparatorSuffix)
	}

	func testSetServerShouldNotAddThePathSeparatorSuffixIfItAlreadyExists() {
		let hostname = "https://example.com/"
		XCTAssertEqual(OsmServer.serverForUrl(string: hostname)?.serverURL.absoluteString,
		               hostname)
	}

	// MARK: - Untagged ways in relations

	/// Create an untagged way that is an outer member of a relation with the given tags
	private func untaggedWay(inRelationWithTags tags: [String: String]) throws -> OsmWay {
		let nodes: [[String: Any]] = [
			["id": 1, "lat": 0, "lon": 0],
			["id": 2, "lat": 0, "lon": 1]
		]
		let ways: [[String: Any]] = [["id": 10, "nodes": [1, 2]]]
		let members: [[String: Any]] = [["type": "way", "ref": 10, "role": "outer"]]
		let relations: [[String: Any]] = [["id": 100, "members": members, "tags": tags]]
		try mapData.initWith(dict: ["nodes": nodes, "ways": ways, "relations": relations])
		return try XCTUnwrap(mapData.ways[10])
	}

	func testUntaggedWayInBoundaryShouldNotNeedTags() throws {
		let way = try untaggedWay(inRelationWithTags: ["type": "boundary", "boundary": "place"])
		XCTAssertTrue(way.isMultipolygonOrBoundaryMember())
	}

	func testUntaggedWayInMultipolygonShouldNotNeedTags() throws {
		let way = try untaggedWay(inRelationWithTags: ["type": "multipolygon", "landuse": "residential"])
		XCTAssertTrue(way.isMultipolygonOrBoundaryMember())
	}

	func testUntaggedWayInRouteShouldNeedTags() throws {
		let way = try untaggedWay(inRelationWithTags: ["type": "route", "route": "bus"])
		XCTAssertFalse(way.isMultipolygonOrBoundaryMember())
	}
}
