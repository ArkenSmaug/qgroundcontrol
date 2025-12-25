/****************************************************************************
 *
 * (c) 2009-2024 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick
import QtPositioning

import QGroundControl
import QGroundControl.KMLMapLayerPlugin

Item {
    id: _root

    property var missionController
    property var kmlParser
    property real safetyHeightMeters: 36.576 // 120 feet

    // Violation data
    property var zoneViolations: [] // Array of {seqNum, zoneType: "yellow"|"red", zoneName}
    property var altitudeViolations: [] // Array of {seqNum, altitude, terrainAlt, excess}

    signal violationsChanged()

    function checkWaypoints() {
        if (!missionController || !kmlParser) {
            zoneViolations = []
            altitudeViolations = []
            violationsChanged()
            return
        }

        var visualItems = missionController.visualItems
        if (!visualItems || visualItems.count === 0) {
            zoneViolations = []
            altitudeViolations = []
            violationsChanged()
            return
        }

        var newZoneViolations = []
        var newAltitudeViolations = []

        // Check each waypoint
        for (var i = 0; i < visualItems.count; i++) {
            var item = visualItems.get(i)
            if (!item || !item.specifiesCoordinate) {
                continue
            }

            var coord = item.coordinate
            if (!coord || !coord.isValid) {
                continue
            }

            var seqNum = item.sequenceNumber
            if (seqNum === undefined || isNaN(seqNum)) {
                continue
            }

            // Check zone violations
            var polygonCount = kmlParser.polygonCount
            for (var j = 0; j < polygonCount; j++) {
                var polygonCoords = kmlParser.getPolygonCoordinates(j)
                if (polygonCoords.length < 3) {
                    continue
                }

                if (isPointInPolygon(coord, polygonCoords)) {
                    var zoneType = kmlParser.getPolygonZoneType(j)
                    var polygonName = kmlParser.getPolygonName(j)

                    if (zoneType && zoneType !== "") {
                        newZoneViolations.push({
                            seqNum: seqNum || 0,
                            zoneType: zoneType,
                            zoneName: polygonName || "Zone " + (j + 1)
                        })
                        break // Only report first matching zone
                    }
                }
            }

            // Check altitude violations
            var terrainAlt = item.terrainAltitude
            var waypointAlt = item.amslEntryAlt
            if (!isNaN(terrainAlt) && !isNaN(waypointAlt)) {
                var maxAllowedAlt = terrainAlt + safetyHeightMeters
                if (waypointAlt > maxAllowedAlt) {
                    var excess = waypointAlt - maxAllowedAlt
                    newAltitudeViolations.push({
                        seqNum: seqNum || 0,
                        altitude: waypointAlt,
                        terrainAlt: terrainAlt,
                        excess: excess
                    })
                }
            }
        }

        zoneViolations = newZoneViolations
        altitudeViolations = newAltitudeViolations
        violationsChanged()
    }

    function isPointInPolygon(point, polygonCoords) {
        if (polygonCoords.length < 3) {
            return false
        }

        var x = point.longitude
        var y = point.latitude
        var inside = false

        for (var i = 0, j = polygonCoords.length - 1; i < polygonCoords.length; j = i++) {
            var coordI = polygonCoords[i]
            var coordJ = polygonCoords[j]
            
            if (!coordI || !coordJ) {
                continue
            }

            var xi = coordI.longitude
            var yi = coordI.latitude
            var xj = coordJ.longitude
            var yj = coordJ.latitude

            var intersect = ((yi > y) !== (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)
            if (intersect) {
                inside = !inside
            }
        }

        return inside
    }

    function hasViolation(sequenceNumber) {
        for (var i = 0; i < zoneViolations.length; i++) {
            if (zoneViolations[i].seqNum === sequenceNumber) {
                return true
            }
        }
        for (var i = 0; i < altitudeViolations.length; i++) {
            if (altitudeViolations[i].seqNum === sequenceNumber) {
                return true
            }
        }
        return false
    }

    Connections {
        target: missionController
        function onVisualItemsChanged() {
            Qt.callLater(checkWaypoints)
        }
        function onRecalcTerrainProfile() {
            Qt.callLater(checkWaypoints)
        }
    }

    // Also check when individual waypoint terrain altitudes change
    Repeater {
        model: missionController ? missionController.visualItems : null
        delegate: Connections {
            target: object
            function onTerrainAltitudeChanged() {
                Qt.callLater(checkWaypoints)
            }
            function onCoordinateChanged() {
                Qt.callLater(checkWaypoints)
            }
            function onAmslEntryAltChanged() {
                Qt.callLater(checkWaypoints)
            }
        }
    }

    Connections {
        target: kmlParser
        function onPolygonCountChanged() {
            Qt.callLater(checkWaypoints)
        }
    }

    Timer {
        id: checkTimer
        interval: 1000
        running: missionController && kmlParser
        repeat: true
        onTriggered: checkWaypoints()
    }

    Component.onCompleted: {
        checkWaypoints()
    }
}

