import Foundation
import IOKit

/// Reads macOS IORegistry Bluetooth battery levels (AirPods, Beats, HFP/HID headsets) without spawning shells.
public enum SystemBatteryReader {

    public static func readAllBluetoothBatteries() -> [String: EarphoneBatteryState] {
        var result: [String: EarphoneBatteryState] = [:]

        let classes = [
            "AppleDeviceManagementHIDEventService",
            "IOBluetoothDevice",
            "BNBTrackpadDevice"
        ]

        for className in classes {
            var iterator: io_iterator_t = 0
            let matching = IOServiceMatching(className)
            let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
            guard kr == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(iterator) }

            var service = IOIteratorNext(iterator)
            while service != 0 {
                defer {
                    IOObjectRelease(service)
                    service = IOIteratorNext(iterator)
                }

                var unmanagedProps: Unmanaged<CFMutableDictionary>?
                guard IORegistryEntryCreateCFProperties(service, &unmanagedProps, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                      let dict = unmanagedProps?.takeRetainedValue() as? [String: Any] else {
                    continue
                }

                let rawAddress = (dict["DeviceAddress"] as? String)
                    ?? (dict["Address"] as? String)
                    ?? (dict["BluetoothAddress"] as? String)

                guard let address = rawAddress else { continue }
                let normalizedAddr = normalizeMAC(address)

                let leftPct = intValue(dict["BatteryPercentLeft"]) ?? intValue(dict["LeftBatteryPercent"])
                let rightPct = intValue(dict["BatteryPercentRight"]) ?? intValue(dict["RightBatteryPercent"])
                let casePct = intValue(dict["BatteryPercentCase"]) ?? intValue(dict["CaseBatteryPercent"])
                let mainPct = intValue(dict["BatteryPercent"]) ?? intValue(dict["BatteryPercentSingle"])

                guard leftPct != nil || rightPct != nil || casePct != nil || mainPct != nil else { continue }

                let state = EarphoneBatteryState(
                    left: leftPct.map { BatteryLevel(percentage: $0) },
                    right: rightPct.map { BatteryLevel(percentage: $0) },
                    chargingCase: casePct.map { BatteryLevel(percentage: $0) },
                    combined: mainPct.map { BatteryLevel(percentage: $0) },
                    source: "macOS System Telemetry"
                )
                result[normalizedAddr] = state
            }
        }

        // Also inspect system Bluetooth preferences plist for Apple/HFP cached battery levels if readable
        if let btDefaults = UserDefaults(suiteName: "com.apple.Bluetooth")?.dictionary(forKey: "DeviceCache") {
            for (rawKey, rawValue) in btDefaults {
                guard let info = rawValue as? [String: Any] else { continue }
                let normalizedAddr = normalizeMAC(rawKey)
                if result[normalizedAddr]?.hasAnyReading == true { continue }

                let left = intValue(info["BatteryPercentLeft"])
                let right = intValue(info["BatteryPercentRight"])
                let caseBat = intValue(info["BatteryPercentCase"])
                let single = intValue(info["BatteryPercentSingle"]) ?? intValue(info["BatteryPercentCombined"])

                if left != nil || right != nil || caseBat != nil || single != nil {
                    result[normalizedAddr] = EarphoneBatteryState(
                        left: left.map { BatteryLevel(percentage: $0) },
                        right: right.map { BatteryLevel(percentage: $0) },
                        chargingCase: caseBat.map { BatteryLevel(percentage: $0) },
                        combined: single.map { BatteryLevel(percentage: $0) },
                        source: "macOS Bluetooth Cache"
                    )
                }
            }
        }

        return result
    }

    public static func normalizeMAC(_ address: String) -> String {
        address
            .uppercased()
            .replacingOccurrences(of: "-", with: ":")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func intValue(_ any: Any?) -> Int? {
        if let n = any as? Int, (0...100).contains(n) { return n }
        if let n = any as? NSNumber {
            let val = n.intValue
            return (0...100).contains(val) ? val : nil
        }
        return nil
    }
}
