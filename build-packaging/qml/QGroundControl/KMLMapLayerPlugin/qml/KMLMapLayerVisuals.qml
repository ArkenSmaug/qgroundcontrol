/****************************************************************************
 *
 * (c) 2009-2024 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick
import QtLocation
import QtPositioning

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FlightMap
import QGroundControl.KMLMapLayerPlugin

Item {
    id: _root

    property var map
    property var customMapObject
    // Property to indicate this is a container component, not a MapItem itself
    readonly property bool isMapItemContainer: true

    KMLMapLayerParser {
        id: _parser
    }

    property int _polygonCount: 0
    property bool _kmlLoaded: false
    property bool _polygonsCreated: false

    // Use parent as map if map property is not set
    property var actualMap: map || parent
    
    // Store created polygons for cleanup
    property var _createdPolygons: []

    Timer {
        id: mapReadyTimer
        interval: 100
        repeat: true
        running: !_kmlLoaded && actualMap !== null && actualMap !== undefined
        onTriggered: {
            if (actualMap && !_kmlLoaded) {
                _loadKMLFile()
            }
        }
    }

    Component.onCompleted: {
        // Start the timer to wait for map to be ready
        if (actualMap) {
            mapReadyTimer.start()
        } else {
            console.log("KMLMapLayerPlugin: Map not available yet, will retry...")
        }
    }

    onMapChanged: {
        if (actualMap && !_kmlLoaded) {
            mapReadyTimer.start()
        }
    }

    on_KmlLoadedChanged: {
        if (actualMap && _kmlLoaded && !_polygonsCreated) {
            Qt.callLater(function() {
                _createPolygons()
            })
        }
    }

    function _loadKMLFile() {
        if (!actualMap || _kmlLoaded) {
            return
        }

        // Try to load from ShapeFileTest folder first (red/yellow folders)
        var folderName = "ShapeFileTest"
        var foundFolder = _parser.findSHPFolder(folderName)
        
        if (foundFolder !== "") {
            if (_parser.parseSHPFolder(foundFolder)) {
                console.log("KMLMapLayerPlugin: Loaded shapefiles from folder:", foundFolder)
                console.log("KMLMapLayerPlugin: Found", _parser.polygonCount, "polygons in", _parser.layerNames.length, "layers")
                _polygonCount = _parser.polygonCount
                _kmlLoaded = true
                return
            }
        }
        
        // Fallback to single shapefile if folder not found
        var shpFile = "TestMap.shp"
        var foundFile = _parser.findSHPFile(shpFile)
        
        if (foundFile === "") {
            console.log("KMLMapLayerPlugin: ShapeFileTest folder and TestMap.shp not found in standard locations")
            return
        }
        
        if (!_parser.parseSHPFile(foundFile)) {
            console.log("KMLMapLayerPlugin: Failed to parse shapefile:", foundFile)
            return
        }

        console.log("KMLMapLayerPlugin: Loaded shapefile from", foundFile)
        console.log("KMLMapLayerPlugin: Found", _parser.polygonCount, "polygons in", _parser.layerNames.length, "layers")
        
        _polygonCount = _parser.polygonCount
        _kmlLoaded = true
        
        // Polygon creation will be triggered by on_KmlLoadedChanged
    }

    // Create MapPolygon items as children of the map

    function _createPolygons() {
        if (!actualMap || !_kmlLoaded || _polygonsCreated) {
            if (_polygonsCreated) {
                console.log("KMLMapLayerPlugin: Polygons already created, skipping")
            } else {
                console.log("KMLMapLayerPlugin: Cannot create polygons - map:", actualMap, "kmlLoaded:", _kmlLoaded)
            }
            return
        }

        console.log("KMLMapLayerPlugin: Creating", _polygonCount, "polygons on map")

        var polygonComponent = Qt.createComponent("qrc:/qml/QGroundControl/KMLMapLayerPlugin/qml/KMLMapPolygon.qml")
        if (polygonComponent.status !== Component.Ready) {
            console.log("KMLMapLayerPlugin: Failed to create polygon component", polygonComponent.errorString())
            return
        }

        var createdCount = 0
        _createdPolygons = []
        for (var j = 0; j < _polygonCount; j++) {
            var coords = _parser.getPolygonCoordinates(j)
            if (coords.length >= 3) {
                var polygonColor = _parser.getPolygonColor(j)
                // Create MapPolygon as a direct child of the map
                var polygonObject = polygonComponent.createObject(actualMap, {
                    "polygonPath": coords,
                    "polygonColor": polygonColor
                })
                if (polygonObject) {
                    // Explicitly add the MapPolygon to the map
                    try {
                        actualMap.addMapItem(polygonObject)
                        _createdPolygons.push(polygonObject)
                        createdCount++
                    } catch (e) {
                        console.log("KMLMapLayerPlugin: Failed to add polygon", j, "to map:", e)
                        polygonObject.destroy()
                    }
                } else {
                    console.log("KMLMapLayerPlugin: Failed to create polygon object", j)
                }
            } else {
                console.log("KMLMapLayerPlugin: Polygon", j, "has insufficient coordinates:", coords.length)
            }
        }
        _polygonsCreated = true
        console.log("KMLMapLayerPlugin: Created and added", createdCount, "polygons successfully to map")
    }
}

