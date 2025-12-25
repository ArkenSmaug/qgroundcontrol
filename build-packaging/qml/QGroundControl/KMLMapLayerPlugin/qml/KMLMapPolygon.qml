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

MapPolygon {
    property var polygonPath: []
    property color polygonColor: "#387109"

    id: mapPolygon

    Component.onCompleted: {
        if (polygonPath && polygonPath.length >= 3) {
            console.log("KMLMapPolygon: Setting path with", polygonPath.length, "coordinates")
            mapPolygon.path = polygonPath
        } else {
            console.log("KMLMapPolygon: Invalid path - length:", polygonPath ? polygonPath.length : 0)
        }
    }

    onPolygonPathChanged: {
        if (polygonPath && polygonPath.length >= 3) {
            console.log("KMLMapPolygon: Path changed, updating with", polygonPath.length, "coordinates")
            mapPolygon.path = polygonPath
        }
    }

    color: polygonColor
    border.color: polygonColor
    border.width: 2
    opacity: 0.3
}

