/****************************************************************************
 *
 * (c) 2009-2024 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick
import QtQuick.Controls
import QtLocation
import QtPositioning

import QGroundControl
import QGroundControl.Controls
import QGroundControl.KMLMapLayerPlugin

Rectangle {
    id:             statusMessage
    anchors.left:   parent.left
    anchors.bottom: parent.bottom
    anchors.leftMargin:   ScreenTools.defaultFontPixelWidth
    anchors.bottomMargin: ScreenTools.defaultFontPixelHeight * 2
    z:              QGroundControl.zOrderTopMost
    visible:        QGroundControl.multiVehicleManager.activeVehicle !== null && !QGroundControl.videoManager.fullScreen

    property var _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    property var _map: null  // Will be set from FlyView
    
    // Nearest point on the nearest polygon edge
    property var _nearestPoint: null

    // Zone context for warnings
    property int    _insidePolygonIndex:   -1
    property int    _nearestPolygonIndex:  -1
    property string _insideZoneType:       ""   // "red", "yellow", or ""
    property string _nearestZoneType:      ""
    property string _insideZoneName:       ""
    property string _nearestZoneName:      ""
    
    // KML Map Layer Parser for accessing KML polygons
    KMLMapLayerParser {
        id: _kmlParser
        
        function findAndParseKMLFile() {
            // Try to load from ShapeFileTest folder first (red/yellow folders)
            var folderName = "ShapeFileTest"
            var foundFolder = _kmlParser.findSHPFolder(folderName)
            
            if (foundFolder !== "" && _kmlParser.parseSHPFolder(foundFolder)) {
                return true
            }
            
            // Fallback to single shapefile
            var shpFile = "TestMap.shp"
            var foundFile = _kmlParser.findSHPFile(shpFile)
            
            if (foundFile !== "" && _kmlParser.parseSHPFile(foundFile)) {
                return true
            }
            
            return false
        }
        
        Component.onCompleted: {
            findAndParseKMLFile()
        }
    }

    // Check if a point is inside a polygon using ray casting algorithm
    function isPointInPolygon(point, polygonCoords) {
        if (polygonCoords.length < 3) {
            return false
        }

        var x = point.longitude
        var y = point.latitude
        var inside = false

        for (var i = 0, j = polygonCoords.length - 1; i < polygonCoords.length; j = i++) {
            var xi = polygonCoords[i].longitude
            var yi = polygonCoords[i].latitude
            var xj = polygonCoords[j].longitude
            var yj = polygonCoords[j].latitude

            var intersect = ((yi > y) !== (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)
            if (intersect) {
                inside = !inside
            }
        }

        return inside
    }

    // Calculate distance and nearest point to nearest zone (KML polygon boundary)
    function calculateDistanceToNearestPolygon() {
        // Reset zone context
        _nearestPoint = null
        _insidePolygonIndex = -1
        _nearestPolygonIndex = -1
        _insideZoneType = ""
        _nearestZoneType = ""
        _insideZoneName = ""
        _nearestZoneName = ""

        if (!_activeVehicle) {
            return NaN
        }

        if (!_kmlParser) {
            return NaN
        }

        var vehicleCoord = _activeVehicle.coordinate
        if (!vehicleCoord || !vehicleCoord.isValid) {
            _nearestPoint = null
            return NaN
        }

        var polygonCount = _kmlParser.polygonCount
        if (polygonCount === 0) {
            return NaN
        }

        var minDistance = Number.MAX_VALUE
        var foundPolygon = false
        var insidePolygon = null
        var insidePolygonCoords = null
        var nearestPointOnEdge = null
        var nearestPolygonIndex = -1

        // First, check if the drone is inside any polygon.
        // If multiple polygons overlap, prefer red zones over yellow zones, and yellow over others.
        var bestInsideIndex = -1
        var bestInsidePriority = -1    // 2 = red, 1 = yellow, 0 = other

        for (var i = 0; i < polygonCount; i++) {
            var polygonCoords = _kmlParser.getPolygonCoordinates(i)
            if (polygonCoords.length < 3) {
                continue
            }

            // Check if vehicle is inside this polygon
            if (!isPointInPolygon(vehicleCoord, polygonCoords)) {
                continue
            }

            var zoneType = _kmlParser.getPolygonZoneType(i)
            var priority = 0
            if (zoneType === "red") {
                priority = 2
            } else if (zoneType === "yellow") {
                priority = 1
            }

            if (priority > bestInsidePriority) {
                bestInsidePriority = priority
                bestInsideIndex = i
                insidePolygonCoords = polygonCoords
                // If we hit a red zone, that's the highest priority; we can still
                // continue the loop to validate, but no other zone can override it.
            }
        }

        if (bestInsideIndex >= 0) {
            insidePolygon = bestInsideIndex
        }

        // If inside a polygon, calculate distance to nearest edge (distance to exit the zone)
        if (insidePolygon !== null && insidePolygonCoords) {
            var pathLength = insidePolygonCoords.length

            for (var j = 0; j < pathLength; j++) {
                var coord1 = insidePolygonCoords[j]
                var coord2 = insidePolygonCoords[(j + 1) % pathLength] // Wrap around to close the polygon

                if (!coord1 || !coord2 || !coord1.isValid || !coord2.isValid) {
                    continue
                }

                // Calculate distance and nearest point from point to line segment
                var result = distanceAndPointToLineSegment(vehicleCoord, coord1, coord2)
                var distance = result.distance
                var nearestPoint = result.point
                if (!isNaN(distance) && distance < minDistance) {
                    minDistance = distance
                    nearestPointOnEdge = nearestPoint
                    foundPolygon = true
                    nearestPolygonIndex = insidePolygon
                }
            }
        } else {
            // If outside all polygons, calculate distance to nearest polygon edge (distance to enter the zone)
            for (var i = 0; i < polygonCount; i++) {
                var polygonCoords = _kmlParser.getPolygonCoordinates(i)
                if (polygonCoords.length < 3) {
                    continue
                }

                var pathLength = polygonCoords.length

                // Check distance to each edge of the polygon
                for (var j = 0; j < pathLength; j++) {
                    var coord1 = polygonCoords[j]
                    var coord2 = polygonCoords[(j + 1) % pathLength] // Wrap around to close the polygon

                    if (!coord1 || !coord2 || !coord1.isValid || !coord2.isValid) {
                        continue
                    }

                    // Calculate distance and nearest point from point to line segment
                    var result = distanceAndPointToLineSegment(vehicleCoord, coord1, coord2)
                    var distance = result.distance
                    var nearestPoint = result.point
                    if (!isNaN(distance) && distance < minDistance) {
                        minDistance = distance
                        nearestPointOnEdge = nearestPoint
                        foundPolygon = true
                        nearestPolygonIndex = i
                    }
                }
            }
        }

        _nearestPoint = nearestPointOnEdge

        // Update zone type/name information
        if (insidePolygon !== null && insidePolygon >= 0) {
            _insidePolygonIndex = insidePolygon
            var insideZoneType = _kmlParser.getPolygonZoneType(insidePolygon)
            var insideName = _kmlParser.getPolygonName(insidePolygon)
            _insideZoneType = insideZoneType || ""
            _insideZoneName = insideName
        }

        if (foundPolygon && nearestPolygonIndex >= 0) {
            _nearestPolygonIndex = nearestPolygonIndex
            var nearestZoneType = _kmlParser.getPolygonZoneType(nearestPolygonIndex)
            var nearestName = _kmlParser.getPolygonName(nearestPolygonIndex)
            _nearestZoneType = nearestZoneType || ""
            _nearestZoneName = nearestName
        }

        return foundPolygon ? minDistance : NaN
    }

    // Calculate distance from a point to a line segment (great circle)
    // Uses an approximation by checking multiple points along the segment
    function distanceToLineSegment(point, lineStart, lineEnd) {
        var result = distanceAndPointToLineSegment(point, lineStart, lineEnd)
        return result.distance
    }

    // Calculate distance and nearest point from a point to a line segment (great circle)
    // Returns an object with {distance, point}
    function distanceAndPointToLineSegment(point, lineStart, lineEnd) {
        if (!point.isValid || !lineStart.isValid || !lineEnd.isValid) {
            return {distance: NaN, point: null}
        }

        var segmentLength = lineStart.distanceTo(lineEnd)

        // If segment is very short, just return distance to start
        if (segmentLength < 1.0) {
            return {distance: point.distanceTo(lineStart), point: lineStart}
        }

        // Check distance to start and end points
        var distToStart = point.distanceTo(lineStart)
        var distToEnd = point.distanceTo(lineEnd)
        var minDist = Math.min(distToStart, distToEnd)
        var nearestPoint = distToStart < distToEnd ? lineStart : lineEnd

        // Sample points along the segment to find minimum distance
        // For longer segments, sample more points
        var numSamples = Math.min(Math.max(3, Math.ceil(segmentLength / 100)), 20)
        var bearing = lineStart.azimuthTo(lineEnd)

        for (var i = 1; i < numSamples; i++) {
            var fraction = i / numSamples
            var sampleDist = segmentLength * fraction
            var samplePoint = lineStart.atDistanceAndAzimuth(sampleDist, bearing)
            if (samplePoint.isValid) {
                var dist = point.distanceTo(samplePoint)
                if (dist < minDist) {
                    minDist = dist
                    nearestPoint = samplePoint
                }
            }
        }

        return {distance: minDist, point: nearestPoint}
    }

    // Update distance periodically
    property real _distanceToPolygon: calculateDistanceToNearestPolygon()
    property bool _isInsideZone: {
        if (!_activeVehicle || !_kmlParser) {
            return false
        }
        var vehicleCoord = _activeVehicle.coordinate
        if (!vehicleCoord || !vehicleCoord.isValid) {
            return false
        }
        var polygonCount = _kmlParser.polygonCount
        if (polygonCount === 0) {
            return false
        }
        for (var i = 0; i < polygonCount; i++) {
            var polygonCoords = _kmlParser.getPolygonCoordinates(i)
            if (polygonCoords.length >= 3 && isPointInPolygon(vehicleCoord, polygonCoords)) {
                return true
            }
        }
        return false
    }
    property string _distanceText: {
        if (isNaN(_distanceToPolygon)) {
            // Provide more specific feedback about why no zones are shown
            if (!_activeVehicle) {
                return qsTr("No vehicle")
            } else if (!_kmlParser) {
                return qsTr("No KML parser")
            } else {
                var polygonCount = _kmlParser ? _kmlParser.polygonCount : 0
                if (polygonCount === 0) {
                    return qsTr("No zones")
                } else {
                    var vehicleCoord = _activeVehicle ? _activeVehicle.coordinate : null
                    if (!vehicleCoord || !vehicleCoord.isValid) {
                        return qsTr("No GPS")
                    } else {
                        return qsTr("No zones")
                    }
                }
            }
        } else {
            var distanceM = _distanceToPolygon
            var distanceString = ""
            if (distanceM >= 1000) {
                distanceString = (distanceM / 1000).toFixed(2) + " km"
            } else {
                distanceString = Math.round(distanceM) + " m"
            }

            if (_isInsideZone) {
                // Inside a zone: escalate based on zone type
                if (_insideZoneType === "red") {
                    var insideRedLabel = _insideZoneName && _insideZoneName.length > 0
                            ? qsTr("WARNING: Inside RED zone (%1)").arg(_insideZoneName)
                            : qsTr("WARNING: Inside RED zone")
                    return insideRedLabel + qsTr(" - %1 to boundary").arg(distanceString)
                } else if (_insideZoneType === "yellow") {
                    var insideYellowLabel = _insideZoneName && _insideZoneName.length > 0
                            ? qsTr("Caution: Inside YELLOW zone (%1)").arg(_insideZoneName)
                            : qsTr("Caution: Inside YELLOW zone")
                    return insideYellowLabel + qsTr(" - %1 to boundary").arg(distanceString)
                } else {
                    // Fallback if color is not recognized
                    return qsTr("In zone: %1").arg(distanceString)
                }
            } else {
                // Outside all zones: show nearest zone with appropriate severity
                if (_nearestZoneType === "red") {
                    var toRedLabel = _nearestZoneName && _nearestZoneName.length > 0
                            ? qsTr("WARNING: To RED zone (%1)").arg(_nearestZoneName)
                            : qsTr("WARNING: To RED zone")
                    return toRedLabel + qsTr(" - %1").arg(distanceString)
                } else if (_nearestZoneType === "yellow") {
                    var toYellowLabel = _nearestZoneName && _nearestZoneName.length > 0
                            ? qsTr("Caution: To YELLOW zone (%1)").arg(_nearestZoneName)
                            : qsTr("Caution: To YELLOW zone")
                    return toYellowLabel + qsTr(" - %1").arg(distanceString)
                } else {
                    // Fallback for zones without recognized color
                    return qsTr("To zone: %1").arg(distanceString)
                }
            }
        }
    }

    Timer {
        id: updateTimer
        interval: 500 // Update every 500ms
        running: statusMessage.visible && _activeVehicle !== null
        repeat: true
        onTriggered: {
            _distanceToPolygon = calculateDistanceToNearestPolygon()
        }
    }

    // Update when vehicle coordinate changes
    Connections {
        target: _activeVehicle
        function onCoordinateChanged() {
            _distanceToPolygon = calculateDistanceToNearestPolygon()
        }
    }

    // Update when KML polygons change
    Connections {
        target: _kmlParser
        function onPolygonCountChanged() {
            _distanceToPolygon = calculateDistanceToNearestPolygon()
        }
    }

    // MapPolyline to draw line from drone to nearest zone
    // This will be added to the map by FlyView
    property var _distanceLinePath: {
        if (!_activeVehicle || !_nearestPoint) {
            return []
        }
        var vehicleCoord = _activeVehicle.coordinate
        if (!vehicleCoord || !vehicleCoord.isValid || !_nearestPoint.isValid) {
            return []
        }
        return [vehicleCoord, _nearestPoint]
    }

    width:          statusText.contentWidth + ScreenTools.defaultFontPixelWidth * 2
    height:         statusText.contentHeight + ScreenTools.defaultFontPixelHeight
    radius:         ScreenTools.defaultFontPixelWidth * 0.5
    color:          qgcPal.window
    border.color:   qgcPal.text
    border.width:   1
    opacity:        0.9

    QGCLabel {
        id:                 statusText
        anchors.centerIn:   parent
        text:               _distanceText
        color:              qgcPal.text
    }
}

