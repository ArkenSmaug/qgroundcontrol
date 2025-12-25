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

Item {
    id: _root

    property var map
    property var waypointMonitor
    property var missionController

    // Overlay black indicators on violating waypoints
    Repeater {
        model: waypointMonitor && missionController ? missionController.visualItems : null

        delegate: Item {
            id: delegateItem
            property var missionItem: object
            property int seqNum: missionItem ? (missionItem.sequenceNumber || 0) : 0
            property bool itemHasViolation: false

            Component.onCompleted: {
                updateViolationStatus()
                if (map && violationIndicator) {
                    map.addMapItem(violationIndicator)
                }
            }

            Component.onDestruction: {
                if (map && violationIndicator) {
                    map.removeMapItem(violationIndicator)
                }
            }

            function updateViolationStatus() {
                if (!missionItem || !missionItem.specifiesCoordinate || !waypointMonitor) {
                    itemHasViolation = false
                    return
                }
                var seq = missionItem.sequenceNumber
                if (seq === undefined || isNaN(seq)) {
                    itemHasViolation = false
                    return
                }
                itemHasViolation = waypointMonitor.hasViolation(seq)
            }

            Connections {
                target: waypointMonitor
                function onViolationsChanged() {
                    delegateItem.updateViolationStatus()
                }
            }

            Connections {
                target: missionItem
                function onCoordinateChanged() {
                    if (violationIndicator && missionItem) {
                        violationIndicator.coordinate = missionItem.coordinate
                    }
                }
                function onSpecifiesCoordinateChanged() {
                    delegateItem.updateViolationStatus()
                }
            }

            MapQuickItem {
                id: violationIndicator
                coordinate: missionItem && missionItem.coordinate ? missionItem.coordinate : QtPositioning.coordinate()
                anchorPoint.x: violationCircle.width / 2
                anchorPoint.y: violationCircle.height / 2
                visible: delegateItem.itemHasViolation && coordinate.isValid
                z: QGroundControl.zOrderMapItems + 1

                sourceItem: Rectangle {
                    id: violationCircle
                    width: ScreenTools.defaultFontPixelHeight * 2
                    height: ScreenTools.defaultFontPixelHeight * 2
                    radius: width / 2
                    color: "black"
                    border.color: "white"
                    border.width: 2
                    opacity: 0.8

                    QGCLabel {
                        anchors.centerIn: parent
                        text: delegateItem.seqNum > 0 ? delegateItem.seqNum : ""
                        color: "white"
                        font.bold: true
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                }
            }
        }
    }
}

