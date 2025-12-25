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

/// Monitors if the drone is in a red zone and prevents arming, force disarms if armed
Item {
    id: _root

    property var activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    
    // KML parser instance
    KMLMapLayerParser {
        id: _kmlParser
    }

    property bool _kmlLoaded: false

    // Load the KML file used by KMLMapLayerPlugin
    function _loadKMLFile() {
        if (_kmlLoaded) {
            return
        }

        // Try to load from ShapeFileTest folder first (red/yellow folders)
        var folderName = "ShapeFileTest"
        var foundFolder = _kmlParser.findSHPFolder(folderName)
        
        if (foundFolder !== "" && _kmlParser.parseSHPFolder(foundFolder)) {
            _kmlLoaded = true
            kmlLoadTimer.stop()
            return
        }
        
        // Fallback to single shapefile
        var shpFile = "TestMap.shp"
        var foundFile = _kmlParser.findSHPFile(shpFile)

        if (foundFile !== "" && _kmlParser.parseSHPFile(foundFile)) {
            _kmlLoaded = true
            kmlLoadTimer.stop()
        }
    }

    Component.onCompleted: {
        _loadKMLFile()
    }

    // Check if drone is in a red zone
    function isInRedZone() {
        if (!activeVehicle || !activeVehicle.coordinate || !activeVehicle.coordinate.isValid) {
            return false
        }

        if (!_kmlLoaded || _kmlParser.polygonCount === 0) {
            return false
        }

        var coord = activeVehicle.coordinate
        var polygonCount = _kmlParser.polygonCount

        // Check ALL red zones first
        for (var idx = 0; idx < polygonCount; idx++) {
            var zoneType = _kmlParser.getPolygonZoneType(idx)
            if (zoneType !== "red") {
                continue
            }

            var coords = _kmlParser.getPolygonCoordinates(idx)
            if (!coords || coords.length < 3) {
                continue
            }

            if (isPointInPolygon(coord, coords)) {
                return true
            }
        }

        return false
    }

    // Standard ray-casting point in polygon test
    function isPointInPolygon(point, polygonCoords) {
        if (!point || !polygonCoords || polygonCoords.length < 3) {
            return false
        }

        var x = point.longitude
        var y = point.latitude
        var inside = false

        for (var i = 0, j = polygonCoords.length - 1; i < polygonCoords.length; j = i++) {
            var pi = polygonCoords[i]
            var pj = polygonCoords[j]
            if (!pi || !pj) {
                continue
            }
            var xi = pi.longitude
            var yi = pi.latitude
            var xj = pj.longitude
            var yj = pj.latitude

            var intersect = ((yi > y) !== (yj > y)) &&
                    (x < (xj - xi) * (y - yi) / ((yj - yi) || 1e-9) + xi)
            if (intersect) {
                inside = !inside
            }
        }

        return inside
    }

    // Property to expose whether arming is allowed (for GuidedActionsController to check)
    readonly property bool armingAllowed: !isInRedZone()

    // Monitor and force disarm if in red zone and armed
    Timer {
        id: monitorTimer
        interval: 500 // Check every 500ms
        running: activeVehicle !== null && _kmlLoaded
        repeat: true
        onTriggered: {
            if (activeVehicle && activeVehicle.armed && isInRedZone()) {
                // Force disarm if in red zone and armed
                activeVehicle.armed = false
                qgcApp.showAppMessage(qsTr("Vehicle force disarmed: Inside RED zone"), qsTr("Red Zone Safety"))
            }
        }
    }

    Connections {
        target: activeVehicle
        ignoreUnknownSignals: true
        function onCoordinateChanged() {
            // Check immediately when coordinate changes
            if (activeVehicle && activeVehicle.armed && isInRedZone()) {
                activeVehicle.armed = false
                qgcApp.showAppMessage(qsTr("Vehicle force disarmed: Inside RED zone"), qsTr("Red Zone Safety"))
            }
        }
        function onArmedChanged() {
            // Check when armed state changes
            if (activeVehicle && activeVehicle.armed && isInRedZone()) {
                Qt.callLater(function() {
                    if (activeVehicle && activeVehicle.armed && isInRedZone()) {
                        activeVehicle.armed = false
                        qgcApp.showAppMessage(qsTr("Vehicle force disarmed: Inside RED zone"), qsTr("Red Zone Safety"))
                    }
                })
            }
        }
    }

    // Periodically try to load KML until successful
    Timer {
        id: kmlLoadTimer
        interval: 1000
        running: !_kmlLoaded
        repeat: true
        onTriggered: {
            if (!_kmlLoaded) {
                _loadKMLFile()
            }
        }
    }

    Connections {
        target: _kmlParser
        function onPolygonCountChanged() {
            if (_kmlParser.polygonCount > 0) {
                _kmlLoaded = true
                kmlLoadTimer.stop()
            }
        }
    }
}

