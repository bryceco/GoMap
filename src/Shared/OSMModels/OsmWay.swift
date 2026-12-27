//
//  OsmWay.swift
//  Go Map!!
//
//  Created by Wolfgang Timme on 1/18/20.
//  Copyright © 2020 Bryce Cogswell. All rights reserved.
//

import UIKit

final class OsmWay: OsmBaseObject {

	var nodeRefs: [OsmIdentifier]? // only used during construction
	private(set) var nodes: [OsmNode]
	/// The last state received from the server, kept only while the object has local edits
	private(set) var serverObject: OsmServerWay?

	override var description: String {
		return "OsmWay \(super.description)"
	}

	func nodeRefCount() -> Int {
		return nodeRefs?.count ?? 0
	}

	override func isWay() -> OsmWay? {
		return self
	}

	func resolveToMapData(_ mapData: OsmMapData) throws {
		guard let nodeRefs else {
			throw OsmMapData.Error.osmWayResolveToMapDataFoundNilNodeRefs
		}
		assert(nodes.count == 0)
		// look up everything before changing anything, so a failure has no side effects
		nodes = try nodeRefs.map { ref -> OsmNode in
			guard let node = mapData.nodes[ref] else {
				throw OsmMapData.Error.osmWayResolveToMapDataCouldntFindNodeRef
			}
			return node
		}
		for node in nodes {
			node.wayCount += 1
		}
		self.nodeRefs = nil
	}

	func removeNodeAtIndex(_ index: Int, _ token: EditToken) {
		let node = nodes[index]
		nodes.remove(at: index)
		node.wayCount -= 1
		computeBoundingBox()
	}

	func addNode(_ node: OsmNode, atIndex index: Int, _ token: EditToken) {
		nodes.insert(node, at: index)
		node.wayCount += 1
		computeBoundingBox()
	}

	/// After calling this the caller must call resolveToMapData() to rebuild `nodes`
	func serverUpdate(with data: OsmServerWay) {
		super.serverUpdate(header: data)
		// undo wayCount in contained nodes
		for node in nodes {
			node.wayCount -= 1
		}
		nodes = []
		nodeRefs = data.nodeRefs
		serverObject = nil
	}

	override func captureServerCopy() {
		if ident > 0, serverObject == nil {
			serverObject = OsmServerWay(self)
		}
	}

	override func clearServerCopy() {
		serverObject = nil
	}

	convenience init(_ data: OsmServerWay) {
		self.init(withVersion: data.version, changeset: data.changeset, user: data.user, uid: data.uid,
		          ident: data.ident, timestamp: data.timestamp, tags: data.tags, nodeRefs: data.nodeRefs)
	}

	func isArea() -> Bool {
		return PresetArea.shared.isArea(self)
	}

	func isClosed() -> Bool {
		return nodes.count > 2 && nodes[0] === nodes.last
	}

	static let computeIsOneWayOneWayTags: [String: [String: Bool]] = [
		"aerialway": [
			"chair_lift": true,
			"mixed_lift": true,
			"t-bar": true,
			"j-bar": true,
			"platter": true,
			"rope_tow": true,
			"magic_carpet": true,
			"yes": true
		],
		"barrier": [
			"retaining_wall": true
		],
		"highway": [
			"motorway": true,
			"motorway_link": true,
			"steps": true
		],
		"junction": [
			"roundabout": true
		],
		"man_made": [
			"piste:halfpipe": true,
			"embankment": true
		],
		"natural": [
			"cliff": true,
			"coastline": true
		],
		"piste:type": [
			"downhill": true,
			"sled": true,
			"yes": true
		],
		"waterway": [
			"brook": true,
			"canal": true,
			"ditch": true,
			"drain": true,
			"fairway": true,
			"river": true,
			"stream": true,
			"weir": true
		]
	]

	func computeIsOneWay() -> ONEWAY {
		if let oneWayVal = tags["oneway"] {
			if (oneWayVal == "yes") || (oneWayVal == "1") {
				return .FORWARD
			}
			if (oneWayVal == "no") || (oneWayVal == "0") {
				return .NONE
			}
			if oneWayVal == "-1" {
				return .BACKWARD
			}
		}
		for (tag, value) in tags {
			if let valueDict = OsmWay.computeIsOneWayOneWayTags[tag],
			   valueDict[value] != nil
			{
				return .FORWARD
			}
		}
		return .NONE
	}

	func sharesNodes(with way: OsmWay) -> Bool {
		if nodes.count * way.nodes.count < 100 {
			for n in way.nodes {
				if nodes.contains(n) {
					return true
				}
			}
			return false
		} else {
			let set1 = Set<NSObject>(way.nodes)
			let set2 = Set<NSObject>(nodes)
			return !set1.isDisjoint(with: set2)
		}
	}

	func isMultipolygonMember() -> Bool {
		for parent in parentRelations {
			if parent.isMultipolygon(),
			   !parent.tags.isEmpty
			{
				return true
			}
		}
		return false
	}

	/// Returns true if the way may legitimately have no tags of its own because
	/// it outlines a multipolygon or boundary relation that carries the tags.
	func isMultipolygonOrBoundaryMember() -> Bool {
		return isMultipolygonMember() || parentRelations.contains(where: { $0.isBoundary() })
	}

	func isSimpleMultipolygonOuterMember() -> Bool {
		if parentRelations.count != 1 {
			return false
		}

		let parent = parentRelations[0]
		if !parent.isMultipolygon() {
			return false
		}

		for member in parent.members {
			if member.obj === self {
				if member.role != "outer" {
					return false // Not outer member
				}
			} else {
				if member.role == nil || member.role == "outer" {
					return false // Not a simple multipolygon
				}
			}
		}
		return true
	}

	func isSelfIntersection(_ node: OsmNode) -> Bool {
		if nodes.count < 3 {
			return false
		}
		guard let first = nodes.firstIndex(of: node),
		      first + 1 < nodes.count
		else { return false }

		if nodes[(first + 1)...].contains(node) {
			return true
		}
		return false
	}

	func needsNoNameHighlight() -> Bool {
		switch tags["highway"] {
		case nil,
		     "bridleway",
		     "footway",
		     "path",
		     "pedestrian",
		     "proposed",
		     "service",
		     "steps",
		     "track"
		     : return false
		default:
			break
		}
		if givenName() != nil {
			return false
		}
		if tags["noname"] == "yes" {
			return false
		}
		return true
	}

	override func clearCachedProperties() {
		_isOneWay = nil
		super.clearCachedProperties()
	}

	private var _isOneWay: ONEWAY?
	var isOneWay: ONEWAY {
		if _isOneWay == nil {
			_isOneWay = self.computeIsOneWay()
		}
		return _isOneWay!
	}

	// https://wiki.openstreetmap.org/wiki/Key:oneway:bicycle
	/// True when the way is one-way for general traffic but cyclists may use the opposite direction.
	func allowsBicycleContraflow() -> Bool {
		guard isOneWay != .NONE else {
			return false
		}
		return tags["oneway:bicycle"] == "no"
	}

	// return the point on the way closest to the supplied point
	override func latLonOnObject(forLatLon target: LatLon) -> LatLon {
		switch nodes.count {
		case 0:
			return target
		case 1:
			return nodes.last!.latLon
		default:
			break
		}
		let target = OSMPoint(target)
		var bestPoint = OSMPoint(x: 0, y: 0)
		var bestDist = Double.greatestFiniteMagnitude
		for i in 1..<nodes.count {
			let p1 = nodes[i - 1].location()
			let p2 = nodes[i].location()
			let linePoint = target.nearestPointOnLineSegment(lineA: p1, lineB: p2)
			let dist = MagSquared(Sub(linePoint, target))
			if dist < bestDist {
				bestDist = dist
				bestPoint = linePoint
			}
		}
		return LatLon(bestPoint)
	}

	override func distanceToLineSegment(from latLon1: LatLon, to latLon2: LatLon) -> Double {
		if nodes.count == 1 {
			return nodes.last!.distanceToLineSegment(from: latLon1, to: latLon2)
		}
		var dist = 1_000000.0
		var prevNode: OsmNode?
		let osmPoint1 = OSMPoint(latLon1)
		let osmPoint2 = OSMPoint(latLon2)
		for node in nodes {
			if let prevNode = prevNode,
			   LineSegmentsIntersect(prevNode.location(), node.location(), osmPoint1, osmPoint2)
			{
				return 0.0
			}
			let d = node.distanceToLineSegment(from: latLon1, to: latLon2)
			if d < dist {
				dist = d
			}
			prevNode = node
		}
		return dist
	}

	override func nodeSet() -> Set<OsmNode> {
		return Set<OsmNode>(nodes)
	}

	override func computeBoundingBox() {
		guard let firstLatLon = nodes.first?.location() else {
			_boundingBox = OSMRect.zero
			return
		}
		let first = firstLatLon

		var minX = first.x
		var maxX = first.x
		var minY = first.y
		var maxY = first.y
		for node in nodes.dropFirst() {
			let loc = node.location()
			if loc.y < minY {
				minY = loc.y
			}
			if loc.x < minX {
				minX = loc.x
			}
			if loc.y > maxY {
				maxY = loc.y
			}
			if loc.x > maxX {
				maxX = loc.x
			}
		}
		_boundingBox = OSMRect(origin: OSMPoint(x: minX, y: minY),
		                       size: OSMSize(width: maxX - minX, height: maxY - minY))
	}

	override func centerPoint() -> LatLon {
		if isClosed() {
			// isClosed guarantees nodes.count > 2, so no need to check nodeCount here
			var sum: Double = 0
			var sumX: Double = 0
			var sumY: Double = 0
			let offset = nodes.first!.location()
			var previous = OSMPoint(x: 0.0, y: 0.0)
			for node in nodes.dropFirst() {
				let current = OSMPoint(x: node.latLon.lon - offset.x,
				                       y: node.latLon.lat - offset.y)
				let partialSum = previous.x * current.y - previous.y * current.x
				sum += partialSum
				sumX += (previous.x + current.x) * partialSum
				sumY += (previous.y + current.y) * partialSum
				previous = current
			}
			let area = sum / 2
			guard area != 0 else {
				// Degenerate polygon (zero area): fall back to bounding box center
				let rc = boundingBox
				return LatLon(x: rc.origin.x + rc.size.width / 2,
				              y: rc.origin.y + rc.size.height / 2)
			}
			var point = OSMPoint(x: sumX / 6 / area,
			                     y: sumY / 6 / area)
			point.x += offset.x
			point.y += offset.y
			return LatLon(point)
		}

		switch nodes.count {
		case let n where n > 2:
			var sumX: Double = 0
			var sumY: Double = 0
			for node in nodes {
				sumX += node.latLon.lon
				sumY += node.latLon.lat
			}
			let point = OSMPoint(x: sumX / Double(n), y: sumY / Double(n))
			return LatLon(point)
		case 2:
			let n1 = nodes[0]
			let n2 = nodes[1]
			return LatLon(x: (n1.latLon.lon + n2.latLon.lon) / 2,
			              y: (n1.latLon.lat + n2.latLon.lat) / 2)
		case 1:
			return nodes[0].latLon
		default:
			return LatLon.zero
		}
	}

	func lengthInMeters() -> Double {
		var first = true
		var len: Double = 0
		var prev = LatLon.zero
		for node in nodes {
			let pt = node.latLon
			if !first {
				len += pt.greatCircleDistance(to: prev)
			}
			first = false
			prev = pt
		}
		return len
	}

	func areaInSquareMeters() -> Double? {
		let points = nodes.map { $0.latLon }
		return AreaInSquareMeters(points: points)
	}

	// pick a point close to the center of the way
	override func selectionPoint() -> LatLon {
		switch nodes.count {
		case 0:
			return LatLon.zero
		case 1:
			return nodes[0].latLon
		default:
			// midway between the first 2 nodes
			return LatLon(latitude: (nodes[0].latLon.lat + nodes[1].latLon.lat) / 2,
			              longitude: (nodes[0].latLon.lon + nodes[1].latLon.lon) / 2)
		}
	}

	class func isClockwiseArrayOfNodes(_ nodes: [OsmNode]) -> Bool {
		if nodes.count < 4 || nodes[0] != nodes.last {
			return false
		}
		var sum: Double = 0
		let offset = nodes.first!.location()
		var previous = OSMPoint(x: 0.0, y: 0.0)
		for node in nodes.dropFirst() {
			let point = node.location()
			let current = Sub(point, offset)
			sum += previous.x * current.y - previous.y * current.x
			previous = current
		}
		return sum >= 0
	}

	func isClockwise() -> Bool {
		return OsmWay.isClockwiseArrayOfNodes(nodes)
	}

	class func shapePath(
		forNodes nodes: [OsmNode],
		forward: Bool) -> (path: CGPath, refPoint: OSMPoint)?
	{
		if nodes.count == 0 || nodes[0] != nodes.last {
			return nil
		}
		let path = CGMutablePath()
		var refPoint = OSMPoint.zero
		var first = true
		// want loops to run clockwise
		for n in forward ? nodes : nodes.reversed() {
			let pt = MapTransform.mapPoint(forLatLon: n.latLon)
			if first {
				first = false
				refPoint = pt
				path.move(to: CGPoint(x: 0, y: 0))
			} else {
				path.addLine(to: CGPoint(x: CGFloat((pt.x - refPoint.x) * PATH_SCALING),
				                         y: CGFloat((pt.y - refPoint.y) * PATH_SCALING)))
			}
		}
		return (path, refPoint)
	}

	override func shapePathForObject() -> (path: CGPath, refPoint: OSMPoint)? {
		return OsmWay.shapePath(forNodes: nodes, forward: isClockwise())
	}

	func hasDuplicatedNode() -> Bool {
		var prev: OsmNode?
		for node in nodes {
			if node == prev {
				return true
			}
			prev = node
		}
		return false
	}

	func connectsTo(way: OsmWay) -> OsmNode? {
		if nodes.count > 0, way.nodes.count > 0 {
			if nodes[0] == way.nodes[0] || nodes[0] == way.nodes.last! {
				return nodes[0]
			}
			if nodes.last! == way.nodes[0] || nodes.last == way.nodes.last! {
				return nodes.last
			}
		}
		return nil
	}

	func segmentClosestToPoint(_ point: LatLon) -> Int {
		let point = OSMPoint(point)
		var best = -1
		var bestDist = 100_000000.0
		for index in nodes.indices.dropLast() {
			let this = nodes[index]
			let next = nodes[index + 1]
			let dist = point.distanceToLineSegment(this.location(), next.location())
			if dist < bestDist {
				bestDist = dist
				best = index
			}
		}
		return best
	}

	init(
		withVersion version: Int,
		changeset: Int64,
		user: String,
		uid: Int,
		ident: Int64,
		timestamp: String,
		tags: [String: String],
		nodeRefs: [OsmIdentifier] = [],
		deleted: Bool = false)
	{
		nodes = []
		self.nodeRefs = nodeRefs.isEmpty ? nil : nodeRefs
		super.init(
			withVersion: version,
			changeset: changeset,
			user: user,
			uid: uid,
			ident: ident,
			timestamp: timestamp,
			tags: tags,
			deleted: deleted)
	}

	convenience init(asUserCreated userName: String) {
		let ident = OsmBaseObject.nextUnusedIdentifier()
		self.init(withVersion: 1, changeset: 0, user: userName, uid: 0, ident: ident, timestamp: "", tags: [:], deleted: true)
	}

	override class var supportsSecureCoding: Bool { true }

	required init?(coder: NSCoder) {
		guard let nodes = coder.decodeObject(of: [NSArray.self, OsmNode.self], forKey: "nodes") as? [OsmNode] else {
			return nil
		}
		self.nodes = nodes
		if let data = coder.decodeObject(of: NSData.self, forKey: "server") as Data? {
			serverObject = OsmServerWay(serializedData: data)
		}
		super.init(coder: coder)
		for node in nodes {
			node.wayCount += 1
		}
	}

	override func encode(with coder: NSCoder) {
		super.encode(with: coder)
		coder.encode(nodes, forKey: "nodes")
		if let data = serverObject?.serializedData() {
			coder.encode(data, forKey: "server")
		}
	}
}
