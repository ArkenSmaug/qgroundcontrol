/****************************************************************************
 *
 * (c) 2009-2024 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick
import QtCore

import QGroundControl
import QGroundControl.MissionLogPlugin

/// Monitors vehicle armed state and logs arm/disarm cycles to CSV file
Item {
    id: _root

    property var activeVehicle: QGroundControl.multiVehicleManager.activeVehicle

    property bool _previousArmedState: false
    property string _logFilePath: ""
    property int _eventInstance: 0
    property string _armingTimestamp: ""
    property real _armingBatteryVoltage: NaN

    // C++ helper for file operations
    MissionLogFileWriter {
        id: fileWriter
    }

    Component.onCompleted: {
        _initializeLogFile()
        if (activeVehicle) {
            _previousArmedState = activeVehicle.armed
        }
    }

    function _initializeLogFile() {
        // Find project root directory using C++ helper
        var projectRoot = fileWriter.findProjectRoot()
        _logFilePath = projectRoot + "/mission_log.csv"

        // Initialize CSV file with header if it doesn't exist
        fileWriter.initializeLogFile(_logFilePath)
    }

    function _writeLogEntry(entry) {
        if (_logFilePath === "") {
            console.warn("MissionLogMonitor: Log file path not initialized")
            return
        }

        // Append entry to CSV file
        fileWriter.appendToFile(_logFilePath, entry + "\n")
    }

    function _getCurrentTimestamp() {
        var now = new Date()
        var year = now.getFullYear()
        var month = String(now.getMonth() + 1).padStart(2, '0')
        var day = String(now.getDate()).padStart(2, '0')
        var hours = String(now.getHours()).padStart(2, '0')
        var minutes = String(now.getMinutes()).padStart(2, '0')
        var seconds = String(now.getSeconds()).padStart(2, '0')
        var milliseconds = String(now.getMilliseconds()).padStart(3, '0')
        
        return year + "-" + month + "-" + day + " " + hours + ":" + minutes + ":" + seconds + "." + milliseconds
    }

    function _getBatteryVoltage() {
        if (!activeVehicle || !activeVehicle.batteries || activeVehicle.batteries.count === 0) {
            return NaN
        }

        // Get voltage from first battery (primary battery)
        var battery = activeVehicle.batteries.get(0)
        if (!battery || !battery.voltage) {
            return NaN
        }

        var voltage = battery.voltage.rawValue
        return isNaN(voltage) ? NaN : voltage
    }

    function _formatBatteryVoltage(voltage) {
        if (isNaN(voltage)) {
            return "N/A"
        }
        return voltage.toFixed(2)
    }

    Connections {
        target: activeVehicle
        ignoreUnknownSignals: true
        function onArmedChanged() {
            if (!activeVehicle) {
                return
            }

            var currentArmed = activeVehicle.armed
            if (currentArmed !== _previousArmedState) {
                if (currentArmed) {
                    // Drone is arming - store timestamp and battery voltage
                    _eventInstance++
                    _armingTimestamp = _getCurrentTimestamp()
                    _armingBatteryVoltage = _getBatteryVoltage()
                } else {
                    // Drone is disarming - write complete row with arm and disarm data
                    // Only log if we have valid arming data (i.e., we tracked the arm event)
                    if (_armingTimestamp !== "") {
                        var disarmingTimestamp = _getCurrentTimestamp()
                        var disarmingBatteryVoltage = _getBatteryVoltage()
                        
                        var entry = _eventInstance + "," +
                                    _armingTimestamp + "," +
                                    disarmingTimestamp + "," +
                                    _formatBatteryVoltage(_armingBatteryVoltage) + "," +
                                    _formatBatteryVoltage(disarmingBatteryVoltage)
                        
                        _writeLogEntry(entry)
                    }
                    
                    // Reset for next cycle
                    _armingTimestamp = ""
                    _armingBatteryVoltage = NaN
                }
                _previousArmedState = currentArmed
            }
        }
    }

    Connections {
        target: QGroundControl.multiVehicleManager
        ignoreUnknownSignals: true
        function onActiveVehicleChanged(activeVehicle) {
            if (activeVehicle) {
                _previousArmedState = activeVehicle.armed
                // Reset state when vehicle changes
                _eventInstance = 0
                _armingTimestamp = ""
                _armingBatteryVoltage = NaN
            }
        }
    }
}

