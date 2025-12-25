/****************************************************************************
 *
 * (c) 2009-2024 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick
import QtCharts

// LineSeries that displays terrain + 120ft
LineSeries {
    id: _root

    property var missionController
    property var terrainProfile
    property real safetyHeightMeters: 36.576 // 120 feet
    property var unitsConversion

    color: "red"
    width: 2

    function updateLine() {
        if (!missionController || !terrainProfile || !unitsConversion) {
            clear()
            return
        }

        clear()

        var visualItems = missionController.visualItems
        if (!visualItems || visualItems.count === 0) {
            // No waypoints - this is expected, don't log
            return
        }

        var points = []
        var currentDistance = 0
        var minAMSLAlt = terrainProfile.minAMSLAlt
        var maxAMSLAlt = terrainProfile.maxAMSLAlt
        var altRange = maxAMSLAlt - minAMSLAlt
        var missionTotalDistance = missionController.missionTotalDistance

        // Check if we have valid data - if not, just clear and return silently
        // This happens when there are no waypoints or terrain data hasn't loaded yet
        if (isNaN(minAMSLAlt) || isNaN(maxAMSLAlt) || altRange <= 0 || isNaN(missionTotalDistance) || missionTotalDistance <= 0) {
            // Only log if we have a meaningful mission distance but invalid altitude data (actual error condition)
            // If missionTotalDistance is 0 or NaN, it means no waypoints, so don't log
            if (missionTotalDistance > 0 && !isNaN(missionTotalDistance)) {
                console.log("ElevationProfileLineSeries: Invalid altitude or distance data", minAMSLAlt, maxAMSLAlt, missionTotalDistance)
            }
            return
        }

        // Use simpleFlightPathSegments from missionController (same as TerrainProfile uses)
        var simpleSegments = missionController.simpleFlightPathSegments
        if (simpleSegments) {
            for (var segIndex = 0; segIndex < simpleSegments.count; segIndex++) {
                var segment = simpleSegments.get(segIndex)
                if (segment) {
                    _addSegmentPoints(segment, currentDistance, minAMSLAlt, altRange, missionTotalDistance, points)
                    currentDistance += segment.totalDistance
                }
            }
        }

        // Iterate through visual items to get complex item flight path segments
        for (var viIndex = 0; viIndex < visualItems.count; viIndex++) {
            var visualItem = visualItems.get(viIndex)
            if (!visualItem) {
                continue
            }

            // Get complex item flight path segments
            // Check if it's a complex item by trying to access flightPathSegments
            try {
                var flightPathSegments = visualItem.flightPathSegments
                if (flightPathSegments) {
                    for (var segIndex = 0; segIndex < flightPathSegments.count; segIndex++) {
                        var segment = flightPathSegments.get(segIndex)
                        if (segment) {
                            _addSegmentPoints(segment, currentDistance, minAMSLAlt, altRange, missionTotalDistance, points)
                            currentDistance += segment.totalDistance
                        }
                    }
                }
            } catch (e) {
                // Not a complex item, skip
            }
        }

        // Add points to the line series
        if (points.length > 0) {
            // Clear existing points first (already cleared above, but keep for safety)
            clear()
            // Append each point individually
            for (var i = 0; i < points.length; i++) {
                append(points[i].x, points[i].y)
            }
        }
    }

    function _addSegmentPoints(segment, currentDistance, minAMSLAlt, altRange, missionTotalDistance, points) {
        if (!segment) {
            return
        }

        var terrainHeights = segment.amslTerrainHeights
        if (!terrainHeights || terrainHeights.length === 0) {
            // If no terrain data, use segment endpoints (for segments without terrain following)
            var coord1Alt = segment.coord1AMSLAlt
            var coord2Alt = segment.coord2AMSLAlt
            if (!isNaN(coord1Alt) && !isNaN(coord2Alt)) {
                // For non-terrain-following segments, add safety height to both endpoints
                var x1 = unitsConversion.metersToAppSettingsHorizontalDistanceUnits(currentDistance)
                var y1 = unitsConversion.metersToAppSettingsVerticalDistanceUnits(coord1Alt + safetyHeightMeters)
                points.push(Qt.point(x1, y1))

                var x2 = unitsConversion.metersToAppSettingsHorizontalDistanceUnits(currentDistance + segment.totalDistance)
                var y2 = unitsConversion.metersToAppSettingsVerticalDistanceUnits(coord2Alt + safetyHeightMeters)
                points.push(Qt.point(x2, y2))
            }
            return
        }

        // Use terrain heights to create points
        // Match the logic from TerrainProfile::_addTerrainProfileSegment
        var terrainDistance = 0
        for (var heightIndex = 0; heightIndex < terrainHeights.length; heightIndex++) {
            // Calculate distance along segment (matching TerrainProfile logic)
            if (heightIndex === 0) {
                // First point - start at currentDistance (no distance added yet)
                terrainDistance = 0
            } else if (heightIndex === terrainHeights.length - 2) {
                // The distance between the last two heights differs with each terrain query
                terrainDistance += segment.finalDistanceBetween
            } else {
                // The distance between all terrain heights except for the last is the same
                terrainDistance += segment.distanceBetween
            }

            // Get terrain height value (handle QVariant - terrainHeights is QVariantList)
            var terrainHeightValue = terrainHeights[heightIndex]
            // QVariant values in QML are automatically converted, but handle edge cases
            var terrainHeight = Number(terrainHeightValue)
            
            if (isNaN(terrainHeight) || terrainHeight === 0) {
                // Skip invalid heights, but don't skip zero (valid altitude)
                if (isNaN(terrainHeight)) {
                    continue
                }
            }

            // Add safety height to terrain
            var terrainPlusSafety = terrainHeight + safetyHeightMeters

            // Convert to chart coordinates (using same units as chart axes)
            var x = unitsConversion.metersToAppSettingsHorizontalDistanceUnits(currentDistance + terrainDistance)
            var y = unitsConversion.metersToAppSettingsVerticalDistanceUnits(terrainPlusSafety)

            points.push(Qt.point(x, y))
        }
    }

    Component.onCompleted: {
        updateLine()
    }

    Connections {
        target: missionController
        function onRecalcTerrainProfile() {
            // Delay update to allow terrain data to load
            Qt.callLater(updateLine)
        }
        function onVisualItemsChanged() {
            Qt.callLater(updateLine)
        }
    }

    Connections {
        target: terrainProfile
        function onMinAMSLAltChanged() {
            Qt.callLater(updateLine)
        }
        function onMaxAMSLAltChanged() {
            Qt.callLater(updateLine)
        }
        function on_UpdateSignal() {
            // TerrainProfile updates, recalculate line
            Qt.callLater(updateLine)
        }
    }

    // Also update when terrain heights change in segments
    Timer {
        id: delayedUpdateTimer
        interval: 500
        repeat: false
        onTriggered: updateLine()
    }

    function scheduleUpdate() {
        delayedUpdateTimer.restart()
    }
}

