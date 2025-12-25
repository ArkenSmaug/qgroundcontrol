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

import QGroundControl
import QGroundControl.Controls

Rectangle {
    id: _root

    property var waypointMonitor

    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: ScreenTools.defaultFontPixelWidth
    anchors.bottomMargin: ScreenTools.defaultFontPixelHeight * 2
    z: QGroundControl.zOrderTopMost
    visible: waypointMonitor && (waypointMonitor.zoneViolations.length > 0 || waypointMonitor.altitudeViolations.length > 0)

    width: Math.max(warningColumn.width + ScreenTools.defaultFontPixelWidth * 2, ScreenTools.defaultFontPixelWidth * 15)
    height: warningColumn.height + ScreenTools.defaultFontPixelHeight
    radius: ScreenTools.defaultFontPixelWidth * 0.5
    color: qgcPal.window
    border.color: qgcPal.text
    border.width: 1
    opacity: 0.9

    Column {
        id: warningColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: ScreenTools.defaultFontPixelWidth * 0.5
        spacing: ScreenTools.defaultFontPixelHeight * 0.5

        QGCLabel {
            text: qsTr("Waypoint Violations")
            font.bold: true
            color: qgcPal.text
        }

        // Zone violations
        Repeater {
            model: waypointMonitor ? waypointMonitor.zoneViolations : []
            delegate: QGCLabel {
                text: {
                    if (!modelData || modelData.seqNum === undefined) {
                        return ""
                    }
                    var zoneType = modelData.zoneType || ""
                    var colorText = zoneType === "red" ? qsTr("Red") : qsTr("Yellow")
                    return qsTr("WP %1: %2 zone (%3)").arg(modelData.seqNum).arg(colorText).arg(modelData.zoneName || "")
                }
                color: modelData && modelData.zoneType === "red" ? "red" : "#FFD700"
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }

        // Altitude violations
        Repeater {
            model: waypointMonitor ? waypointMonitor.altitudeViolations : []
            delegate: QGCLabel {
                text: {
                    if (!modelData || modelData.seqNum === undefined || modelData.excess === undefined) {
                        return ""
                    }
                    return qsTr("WP %1: Altitude violation (+%2m)").arg(modelData.seqNum).arg(modelData.excess.toFixed(1))
                }
                color: "red"
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }
    }
}

