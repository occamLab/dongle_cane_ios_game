//
//  SensorStatus.swift
//  MusicalCaneGame
//
//  A single, app-wide view of the sensor connection that merges the MetaWear
//  (`SensorDriver`) and WITMotion (`WITMotion`) drivers. Screens observe this
//  instead of the individual drivers, and it posts VoiceOver announcements when
//  the connection state changes, no matter which screen is showing.
//

import UIKit
import Combine
import CoreBluetooth
import MetaWear

final class SensorStatus: ObservableObject {
    static let shared = SensorStatus()

    enum Connection: Equatable {
        case bluetoothOff
        /// The user has not allowed this app to use Bluetooth.
        case bluetoothNotAllowed
        case disconnected
        case connecting
        case connected
    }

    /// At or below this battery percentage the sensor is reported as low.
    static let lowBatteryThreshold = 20

    @Published private(set) var connection: Connection = .disconnected
    @Published private(set) var sensorName: String?
    /// Battery percentage of the connected sensor, or nil if not yet known.
    @Published private(set) var batteryLevel: Int?

    var isBatteryLow: Bool {
        guard let level = batteryLevel else { return false }
        return level <= SensorStatus.lowBatteryThreshold
    }

    private let metaWear = SensorDriver.shared
    private let witMotion = WITMotion.shared
    private var cancellables = Set<AnyCancellable>()
    private var hasAnnouncedBattery = false
    private var hasWarnedLowBattery = false

    private init() {
        // objectWillChange fires before a driver's @Published value changes, so
        // hop to the next main-queue turn and read the new values from there.
        metaWear.objectWillChange
            .merge(with: witMotion.objectWillChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        refresh(announce: false)
    }

    /// Starts monitoring. Call once at launch so announcements work on every screen.
    func start() {}

    // MARK: - Display text

    /// Main status line, e.g. "Sensor connected".
    var title: String {
        switch connection {
        case .connected: return "Sensor connected"
        case .connecting: return "Connecting to sensor…"
        case .disconnected: return "No sensor connected"
        case .bluetoothOff: return "Bluetooth is off"
        case .bluetoothNotAllowed: return "Bluetooth access is off"
        }
    }

    /// Secondary line with the sensor name and battery, or what to do next.
    var detail: String {
        switch connection {
        case .connected:
            var parts: [String] = []
            if let name = sensorName, !name.isEmpty {
                parts.append(name)
            }
            if let level = batteryLevel {
                parts.append("Battery \(level)%" + (isBatteryLow ? " (low)" : ""))
            } else {
                parts.append("Checking battery…")
            }
            return parts.joined(separator: " · ")
        case .connecting:
            return "Please wait."
        case .disconnected:
            return "Connect a sensor in Manage Sensors."
        case .bluetoothOff:
            return "Turn on Bluetooth to connect a sensor."
        case .bluetoothNotAllowed:
            return "Allow Bluetooth for this app in the Settings app."
        }
    }

    /// The full status as VoiceOver should read it.
    var accessibilityDescription: String {
        switch connection {
        case .connected:
            var text = "Sensor connected"
            if let name = sensorName, !name.isEmpty {
                text += ", \(name)"
            }
            if let level = batteryLevel {
                text += ". Battery \(level) percent" + (isBatteryLow ? ", low" : "")
            } else {
                text += ". Checking battery"
            }
            return text + "."
        default:
            return "\(title). \(detail)"
        }
    }

    // MARK: - State tracking

    private func refresh(announce: Bool = true) {
        let previous = connection
        let previousBattery = batteryLevel

        let newConnection: Connection
        let newName: String?
        let newBattery: Int?
        if let device = metaWear.connectedDevice {
            newConnection = .connected
            newName = metaWear.newDeviceName.isEmpty ? device.name : metaWear.newDeviceName
            newBattery = metaWear.batteryLevel
        } else if let device = witMotion.connectedDevice {
            newConnection = .connected
            newName = device.name
            newBattery = witMotion.batteryLevel
        } else {
            newName = nil
            newBattery = nil
            if metaWear.isConnecting || witMotion.isConnecting {
                newConnection = .connecting
            } else {
                // Check the real state rather than `isBluetoothOn`, which is also
                // false for the moment the state is still unknown at launch.
                switch MetaWearScanner.shared.central.state {
                case .poweredOff: newConnection = .bluetoothOff
                case .unauthorized: newConnection = .bluetoothNotAllowed
                default: newConnection = .disconnected
                }
            }
        }

        if newConnection != previous { connection = newConnection }
        if newName != sensorName { sensorName = newName }
        if newBattery != batteryLevel { batteryLevel = newBattery }

        guard announce else { return }

        var messages: [String] = []
        let wasConnected = previous == .connected
        let isConnected = newConnection == .connected

        if isConnected && !wasConnected {
            hasAnnouncedBattery = false
            hasWarnedLowBattery = false
            messages.append("Sensor connected.")
        } else if wasConnected && !isConnected {
            messages.append(newConnection == .bluetoothOff
                ? "Sensor disconnected. Bluetooth is off."
                : "Sensor disconnected.")
        }

        // Announce the battery the first time it becomes known for this connection,
        // and warn once if it is low.
        if isConnected, let level = newBattery, level != previousBattery {
            if !hasAnnouncedBattery {
                hasAnnouncedBattery = true
                if isBatteryLow {
                    hasWarnedLowBattery = true
                    messages.append("Sensor battery low, \(level) percent.")
                } else {
                    messages.append("Sensor battery \(level) percent.")
                }
            } else if isBatteryLow && !hasWarnedLowBattery {
                hasWarnedLowBattery = true
                messages.append("Sensor battery low, \(level) percent.")
            }
        }

        if !messages.isEmpty {
            SensorStatus.announce(messages.joined(separator: " "))
        }
    }

    private static func announce(_ message: String) {
        // Queue behind whatever VoiceOver is already saying rather than cutting it
        // off, so the announcement isn't lost when focus moves at the same moment.
        let queued = NSAttributedString(
            string: message,
            attributes: [NSAttributedStringKey(rawValue: UIAccessibilitySpeechAttributeQueueAnnouncement): true]
        )
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, queued)
    }
}
