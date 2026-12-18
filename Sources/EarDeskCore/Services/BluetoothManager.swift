import Foundation
import IOBluetooth
import CoreBluetooth

public enum BluetoothRadioStatus: String, Sendable {
    case ready = "Bluetooth Ready"
    case poweredOff = "Bluetooth is Off"
    case unauthorized = "Bluetooth Permission Needed"
    case unsupported = "Bluetooth Unavailable"
    case unknown = "Checking Bluetooth…"
}

public struct RawPairedBluetoothDevice: Sendable {
    public let address: String
    public let name: String
    public let isConnected: Bool
    public let classOfDevice: UInt32
    public let rssi: Int?
    public let services: [DiscoveredBluetoothService]
    public let isAudioDevice: Bool

    public init(
        address: String,
        name: String,
        isConnected: Bool,
        classOfDevice: UInt32,
        rssi: Int?,
        services: [DiscoveredBluetoothService],
        isAudioDevice: Bool
    ) {
        self.address = address
        self.name = name
        self.isConnected = isConnected
        self.classOfDevice = classOfDevice
        self.rssi = rssi
        self.services = services
        self.isAudioDevice = isAudioDevice
    }
}

/// Manages Bluetooth Classic (IOBluetooth paired devices, SDP inspection, RFCOMM channels)
/// and Bluetooth Low Energy (CoreBluetooth GATT scanning, battery service, OPOv1/GAIA characteristics).
///
/// Designed for zero main-thread hitching:
/// - Paired device enumeration & SDP queries never trigger recursive refresh loops.
/// - Rapid mode switches cancel stale queued packets so only the latest command is sent.
/// - Protocol attach attempts are debounced per device address.
public final class BluetoothManager: NSObject {

    // Callbacks delivered on main queue
    public var onRadioStatusChanged: ((BluetoothRadioStatus) -> Void)?
    public var onPairedDevicesUpdated: (([RawPairedBluetoothDevice]) -> Void)?
    public var onProtocolChannelChanged: ((String, Bool, String) -> Void)? // (address, isOpen, transportDesc)
    public var onProtocolEvents: ((String, [EarphoneProtocolEvent]) -> Void)?
    public var onServicesDiscovered: ((String, [DiscoveredBluetoothService]) -> Void)?
    public var onPacketLogged: ((String, ProtocolPacketLogEntry) -> Void)?

    private var centralManager: CBCentralManager?
    private var connectNotification: IOBluetoothUserNotification?

    // Active RFCOMM sessions keyed by normalized MAC address
    private var rfcommChannels: [String: IOBluetoothRFCOMMChannel] = [:]
    private var rfcommDevices: [String: IOBluetoothDevice] = [:] // strong retain while channel is opening/open
    private var openingRFCOMM: Set<String> = []
    private var lastAttachAttempt: [String: Date] = [:]
    private var activeDrivers: [String: any EarphoneProtocolDriver] = [:]

    // Pending packet cancellation & coalescing per device
    private var scheduledWorkItems: [String: [DispatchWorkItem]] = [:]
    private var queuedUntilOpen: [String: [OutgoingProtocolPacket]] = [:]

    // Active BLE GATT sessions keyed by normalized MAC address
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var peripheralToAddress: [UUID: String] = [:]
    private var bleWriteCharacteristics: [String: (peripheral: CBPeripheral, characteristic: CBCharacteristic)] = [:]
    private var knownDevicesByAddress: [String: RawPairedBluetoothDevice] = [:]

    private let btBackgroundQueue = DispatchQueue(label: "com.eardesk.bluetooth.io", qos: .userInitiated)

    public private(set) var radioStatus: BluetoothRadioStatus = .unknown

    private let bleKnownServiceCBUUIDs: [CBUUID] = [
        CBUUID(string: "0000079A-D102-11E1-9B23-00025B00A5A5"), // OnePlus / OPPO OPOv1
        CBUUID(string: "00000837-D102-11E1-9B23-00025B00A5A5"), // vivo / iQOO BLE
        CBUUID(string: "00001100-D102-11E1-9B23-00025B00A5A5"), // Qualcomm GAIA BLE
        CBUUID(string: "FE2C"),                                  // Google Fast Pair
        CBUUID(string: "180F"),                                  // Battery Service
        CBUUID(string: "180A")                                   // Device Info Service
    ]

    public override init() {
        super.init()
    }

    deinit {
        stop()
    }

    public func start() {
        if centralManager == nil {
            centralManager = CBCentralManager(
                delegate: self,
                queue: .main,
                options: [CBCentralManagerOptionShowPowerAlertKey: false]
            )
        }

        if connectNotification == nil {
            connectNotification = IOBluetoothDevice.register(
                forConnectNotifications: self,
                selector: #selector(handleClassicDeviceConnected(_:device:))
            )
        }

        refreshPairedDevices()
    }

    public func stop() {
        connectNotification?.unregister()
        connectNotification = nil
        centralManager?.stopScan()
        for items in scheduledWorkItems.values {
            items.forEach { $0.cancel() }
        }
        scheduledWorkItems.removeAll()
        queuedUntilOpen.removeAll()
        for (_, channel) in rfcommChannels {
            channel.setDelegate(nil)
            channel.close()
        }
        rfcommChannels.removeAll()
        rfcommDevices.removeAll()
        openingRFCOMM.removeAll()
        bleWriteCharacteristics.removeAll()
    }

    // MARK: - Paired Device Discovery (Off Main Thread)

    public func refreshPairedDevices() {
        btBackgroundQueue.async { [weak self] in
            guard let self else { return }
            let rawPaired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
            var audioDevicesByAddress: [String: RawPairedBluetoothDevice] = [:]
            var connectedObjRefs: [IOBluetoothDevice] = []

            for btDevice in rawPaired {
                guard let addrString = btDevice.addressString else { continue }
                let normalizedAddress = SystemBatteryReader.normalizeMAC(addrString)
                let name = btDevice.nameOrAddress ?? normalizedAddress
                let isConnected = btDevice.isConnected()
                let cod = btDevice.classOfDevice
                let services = self.extractSDPServices(from: btDevice)
                let isAudio = Self.classifyAsAudioDevice(name: name, classOfDevice: cod, services: services)

                guard isAudio else { continue }

                var rssiVal: Int? = nil
                if isConnected {
                    let raw = btDevice.rawRSSI()
                    if raw != 127 && raw != 0 {
                        rssiVal = Int(raw)
                    }
                    connectedObjRefs.append(btDevice)
                }

                // macOS IOBluetooth can return duplicate paired entries for the same MAC (e.g., Classic + BLE cache).
                // Deduplicate safely by normalized MAC, preferring connected status and merging SDP services.
                if let existing = audioDevicesByAddress[normalizedAddress] {
                    var mergedServices = existing.services
                    for svc in services where !mergedServices.contains(where: { $0.id == svc.id }) {
                        mergedServices.append(svc)
                    }
                    audioDevicesByAddress[normalizedAddress] = RawPairedBluetoothDevice(
                        address: normalizedAddress,
                        name: (isConnected || existing.name == normalizedAddress) ? name : existing.name,
                        isConnected: existing.isConnected || isConnected,
                        classOfDevice: cod != 0 ? cod : existing.classOfDevice,
                        rssi: rssiVal ?? existing.rssi,
                        services: mergedServices,
                        isAudioDevice: true
                    )
                } else {
                    audioDevicesByAddress[normalizedAddress] = RawPairedBluetoothDevice(
                        address: normalizedAddress,
                        name: name,
                        isConnected: isConnected,
                        classOfDevice: cod,
                        rssi: rssiVal,
                        services: services,
                        isAudioDevice: true
                    )
                }
            }
            let audioDevices = Array(audioDevicesByAddress.values)

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                for dev in audioDevices {
                    self.knownDevicesByAddress[dev.address] = dev
                }
                for btDev in connectedObjRefs {
                    btDev.register(forDisconnectNotification: self, selector: #selector(self.handleClassicDeviceDisconnected(_:device:)))
                }
                self.onPairedDevicesUpdated?(audioDevices)

                if self.centralManager?.state == .poweredOn {
                    self.queryConnectedBLEPeripherals()
                }
            }
        }
    }

    /// Triggers a short BLE scan (5 seconds) to locate GATT control services on nearby connected earbuds.
    public func scanBLEBriefly() {
        guard let central = centralManager, central.state == .poweredOn else { return }
        guard !central.isScanning else { return }
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.centralManager?.stopScan()
        }
    }

    // MARK: - Classic Connect / Disconnect

    public func connectClassicDevice(address: String, completion: @escaping (Bool) -> Void) {
        log(address: address, direction: .info, summary: "Opening Bluetooth Classic connection…")
        btBackgroundQueue.async { [weak self] in
            guard let self, let btDevice = self.findIOBluetoothDevice(address: address) else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let status = btDevice.openConnection()
            DispatchQueue.main.async {
                if status == kIOReturnSuccess {
                    self.lastAttachAttempt.removeValue(forKey: address)
                    self.log(address: address, direction: .info, summary: "Bluetooth Classic baseband connected")
                    self.refreshPairedDevices()
                    completion(true)
                } else {
                    self.log(address: address, direction: .error, summary: "Connection returned status \(status) (ensure earbuds are awake)")
                    completion(false)
                }
            }
        }
    }

    public func disconnectClassicDevice(address: String) {
        closeProtocolChannel(for: address)
        btBackgroundQueue.async { [weak self] in
            guard let self, let btDevice = self.findIOBluetoothDevice(address: address) else { return }
            _ = btDevice.closeConnection()
            DispatchQueue.main.async {
                self.log(address: address, direction: .info, summary: "Disconnected Bluetooth Classic link")
                self.refreshPairedDevices()
            }
        }
    }

    // MARK: - Protocol Session Management (Debounced, Non-Blocking)

    public func attachProtocol(for address: String, driver: any EarphoneProtocolDriver, forceRetry: Bool = false) {
        activeDrivers[address] = driver

        // Already open?
        if rfcommChannels[address]?.isOpen() == true {
            onProtocolChannelChanged?(address, true, "Bluetooth Classic RFCOMM")
            return
        }
        if bleWriteCharacteristics[address] != nil {
            onProtocolChannelChanged?(address, true, "Bluetooth Low Energy GATT")
            return
        }
        // Already connecting or recently tried? Avoid hammering SDP/RFCOMM!
        if openingRFCOMM.contains(address) {
            return
        }
        if !forceRetry, let last = lastAttachAttempt[address], Date().timeIntervalSince(last) < 20.0 {
            return
        }
        lastAttachAttempt[address] = Date()

        // Try Classic RFCOMM channel if driver uses RFCOMM UUIDs
        if !driver.rfcommServiceUUIDs.isEmpty {
            openRFCOMMIfAvailable(address: address, driver: driver)
        }

        // Also check BLE GATT control services (OnePlus OPOv1, vivo BLE GAIA, Battery Service)
        if centralManager?.state == .poweredOn {
            queryConnectedBLEPeripherals()
            if !driver.bleServiceUUIDs.isEmpty {
                scanBLEBriefly()
            }
        }
    }

    public func closeProtocolChannel(for address: String) {
        cancelScheduledPackets(for: address)
        queuedUntilOpen.removeValue(forKey: address)
        openingRFCOMM.remove(address)
        lastAttachAttempt.removeValue(forKey: address)

        if let channel = rfcommChannels.removeValue(forKey: address) {
            channel.setDelegate(nil)
            channel.close()
        }
        rfcommDevices.removeValue(forKey: address)

        if let ble = bleWriteCharacteristics.removeValue(forKey: address) {
            centralManager?.cancelPeripheralConnection(ble.peripheral)
        }
        onProtocolChannelChanged?(address, false, "Audio Only")
    }

    public func isProtocolChannelOpen(for address: String) -> Bool {
        rfcommChannels[address]?.isOpen() == true || bleWriteCharacteristics[address] != nil
    }

    /// Sends packets to the device. Setting `supersedePending: true` cancels any previously queued
    /// commands for that device so rapid mode switching never sends stale commands out of order.
    public func sendPackets(_ packets: [OutgoingProtocolPacket], to address: String, supersedePending: Bool = true) {
        guard !packets.isEmpty else { return }

        if supersedePending {
            cancelScheduledPackets(for: address)
        }

        // If channel is currently opening, coalesce and send the latest command once open completes
        if openingRFCOMM.contains(address) && !isProtocolChannelOpen(for: address) {
            queuedUntilOpen[address] = packets
            return
        }

        // Fast path for single immediate packet (zero timer overhead!)
        if packets.count == 1 {
            transmitSinglePacket(packets[0], to: address)
            return
        }

        var cumulativeDelay: TimeInterval = 0
        var items: [DispatchWorkItem] = []

        for packet in packets {
            let delay = cumulativeDelay
            cumulativeDelay += packet.delayAfterSeconds

            if delay == 0 {
                transmitSinglePacket(packet, to: address)
            } else {
                let item = DispatchWorkItem { [weak self] in
                    self?.transmitSinglePacket(packet, to: address)
                }
                items.append(item)
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
            }
        }
        scheduledWorkItems[address] = items
    }

    private func cancelScheduledPackets(for address: String) {
        scheduledWorkItems[address]?.forEach { $0.cancel() }
        scheduledWorkItems[address] = []
    }

    private func transmitSinglePacket(_ packet: OutgoingProtocolPacket, to address: String) {
        // 1. Prefer open RFCOMM channel
        if let channel = rfcommChannels[address], channel.isOpen() {
            var bytes = Array(packet.data)
            let result = channel.writeAsync(&bytes, length: UInt16(bytes.count), refcon: nil)
            if result == kIOReturnSuccess {
                log(address: address, direction: .tx, summary: "[RFCOMM] \(packet.description)", hex: packet.data.hexString)
            } else {
                log(address: address, direction: .error, summary: "RFCOMM write error (\(result)): \(packet.description)", hex: packet.data.hexString)
            }
            return
        }

        // 2. Otherwise use BLE GATT write characteristic if connected
        if let ble = bleWriteCharacteristics[address] {
            let payloadToWrite = packet.bleData ?? packet.data
            let writeType: CBCharacteristicWriteType =
                (packet.requiresBLEWriteWithoutResponse || (!ble.characteristic.properties.contains(.write) && ble.characteristic.properties.contains(.writeWithoutResponse)))
                ? .withoutResponse
                : .withResponse
            ble.peripheral.writeValue(payloadToWrite, for: ble.characteristic, type: writeType)
            log(address: address, direction: .tx, summary: "[BLE GATT] \(packet.description)", hex: payloadToWrite.hexString)
            return
        }

        log(address: address, direction: .info, summary: "No active vendor control channel: \(packet.description)", hex: packet.data.hexString)
    }

    // MARK: - Private IOBluetooth Helpers

    private func openRFCOMMIfAvailable(address: String, driver: any EarphoneProtocolDriver) {
        openingRFCOMM.insert(address)

        btBackgroundQueue.async { [weak self] in
            guard let self, let btDevice = self.findIOBluetoothDevice(address: address), btDevice.isConnected() else {
                DispatchQueue.main.async { [weak self] in self?.openingRFCOMM.remove(address) }
                return
            }

            // Look up cached SDP channel ID first (instant, zero blocking!)
            var foundChannelID = self.findMatchingRFCOMMChannelID(device: btDevice, uuids: driver.rfcommServiceUUIDs)

            // Only query SDP if the device has zero cached services
            if foundChannelID == nil && ((btDevice.services as? [IOBluetoothSDPServiceRecord])?.isEmpty ?? true) {
                self.log(address: address, direction: .info, summary: "Querying SDP service records for \(driver.displayName)…")
                _ = btDevice.performSDPQuery(nil)
                let updatedServices = self.extractSDPServices(from: btDevice)
                DispatchQueue.main.async { [weak self] in
                    self?.onServicesDiscovered?(address, updatedServices)
                }
                foundChannelID = self.findMatchingRFCOMMChannelID(device: btDevice, uuids: driver.rfcommServiceUUIDs)
            }

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard let channelID = foundChannelID else {
                    self.openingRFCOMM.remove(address)
                    self.log(address: address, direction: .info, summary: "No matching RFCOMM control channel advertised; using BLE GATT / CoreAudio")
                    return
                }

                self.rfcommDevices[address] = btDevice
                var channel: IOBluetoothRFCOMMChannel?
                self.log(address: address, direction: .info, summary: "Opening RFCOMM channel #\(channelID)…")
                let status = btDevice.openRFCOMMChannelAsync(&channel, withChannelID: channelID, delegate: self)
                if status == kIOReturnSuccess, let ch = channel {
                    self.rfcommChannels[address] = ch
                    // Safety timeout: if remote earbud doesn't answer openComplete in 5s (e.g. another phone holds RFCOMM), clear opening flag cleanly
                    DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
                        guard let self else { return }
                        if self.openingRFCOMM.contains(address) && self.rfcommChannels[address]?.isOpen() != true {
                            self.openingRFCOMM.remove(address)
                            self.queuedUntilOpen.removeValue(forKey: address)
                            self.rfcommChannels.removeValue(forKey: address)?.close()
                            self.log(address: address, direction: .info, summary: "RFCOMM #\(channelID) timed out (may be held by another paired device like a phone); using BLE / Audio mode")
                        }
                    }
                } else {
                    self.openingRFCOMM.remove(address)
                    self.log(address: address, direction: .error, summary: "RFCOMM open failed on #\(channelID) (status \(status))")
                }
            }
        }
    }

    private func findMatchingRFCOMMChannelID(device: IOBluetoothDevice, uuids: [String]) -> BluetoothRFCOMMChannelID? {
        let wanted = Set(uuids.map { $0.lowercased() })
        let services = extractSDPServices(from: device)
        for svc in services {
            if wanted.contains(svc.uuid.lowercased()), let ch = svc.rfcommChannelID {
                return BluetoothRFCOMMChannelID(ch)
            }
        }
        // Fallback by canonical SDP name for GAIA / vendor RFCOMM services
        if wanted.contains(VivoGAIAProtocolDriver.rfcommUUID) {
            if let gaiaSvc = services.first(where: { $0.name.uppercased().contains("GAIA") && $0.rfcommChannelID != nil }),
               let ch = gaiaSvc.rfcommChannelID {
                return BluetoothRFCOMMChannelID(ch)
            }
        }
        for uuidStr in uuids {
            if let sdpUUID = makeSDPUUID(from: uuidStr),
               let record = device.getServiceRecord(for: sdpUUID) {
                var chID: BluetoothRFCOMMChannelID = 0
                if record.getRFCOMMChannelID(&chID) == kIOReturnSuccess {
                    return chID
                }
            }
        }
        return nil
    }

    private func makeSDPUUID(from uuidString: String) -> IOBluetoothSDPUUID? {
        let hex = uuidString.replacingOccurrences(of: "-", with: "")
        guard let data = Data(hexString: hex), data.count == 16 || data.count == 2 else { return nil }
        return IOBluetoothSDPUUID(data: data)
    }

    private func findIOBluetoothDevice(address: String) -> IOBluetoothDevice? {
        let normalized = SystemBatteryReader.normalizeMAC(address)
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.first {
            guard let addr = $0.addressString else { return false }
            return SystemBatteryReader.normalizeMAC(addr) == normalized
        }
    }

    /// Parses Classic SDP records cleanly — handling BOTH single-UUID and array-of-UUID ServiceClassIDList attributes!
    private func extractSDPServices(from device: IOBluetoothDevice) -> [DiscoveredBluetoothService] {
        guard let records = device.services as? [IOBluetoothSDPServiceRecord] else { return [] }
        var discovered: [DiscoveredBluetoothService] = []
        var seen = Set<String>()

        for record in records {
            var rfcommID: UInt8? = nil
            var ch: BluetoothRFCOMMChannelID = 0
            if record.getRFCOMMChannelID(&ch) == kIOReturnSuccess {
                rfcommID = ch
            }

            let rawServiceName = record.getServiceName()?.trimmingCharacters(in: .whitespacesAndNewlines)
            let uuids = extractUUIDs(from: record)

            if uuids.isEmpty {
                guard let name = rawServiceName, !name.isEmpty else { continue }
                let fallbackUUID = "sdp-\(name.lowercased())-\(rfcommID ?? 0)"
                if !seen.contains(fallbackUUID) {
                    seen.insert(fallbackUUID)
                    discovered.append(DiscoveredBluetoothService(
                        uuid: fallbackUUID,
                        name: name,
                        transport: "Classic SDP",
                        rfcommChannelID: rfcommID,
                        isVendorControl: name.uppercased().contains("GAIA")
                    ))
                }
                continue
            }

            for uuid in uuids {
                let canonical = uuid.lowercased()
                let dedupeKey = "\(canonical)-\(rfcommID ?? 0)"
                guard !seen.contains(dedupeKey) else { continue }
                seen.insert(dedupeKey)

                let friendlyName = EarphoneDriverRegistry.knownVendorServiceNames[canonical]
                    ?? (rawServiceName?.isEmpty == false ? rawServiceName! : "Bluetooth Service")
                let isVendor = EarphoneDriverRegistry.knownVendorServiceNames[canonical]?.contains("Control") == true
                    || friendlyName.uppercased().contains("GAIA")
                    || (rfcommID != nil && !canonical.hasPrefix("000011"))

                discovered.append(DiscoveredBluetoothService(
                    uuid: canonical,
                    name: friendlyName,
                    transport: "Classic SDP",
                    rfcommChannelID: rfcommID,
                    isVendorControl: isVendor
                ))
            }
        }

        return discovered
    }

    private func extractUUIDs(from record: IOBluetoothSDPServiceRecord) -> [String] {
        var uuids: [String] = []
        let attrID = BluetoothSDPServiceAttributeID(kBluetoothSDPAttributeIdentifierServiceClassIDList.rawValue)
        guard let classListElement = record.getAttributeDataElement(attrID) else {
            return uuids
        }

        // Case 1: Single UUID stored directly (e.g., iQOO TWS 1e GAIA & RFCOMM COM on macOS!)
        if let directUUID = classListElement.getUUIDValue(), let formatted = formatSDPUUID(directUUID) {
            uuids.append(formatted)
        }

        // Case 2: Sequence array of UUID data elements
        if let elements = classListElement.getArrayValue() as? [IOBluetoothSDPDataElement] {
            for elem in elements {
                if let sdpUUID = elem.getUUIDValue(), let formatted = formatSDPUUID(sdpUUID) {
                    uuids.append(formatted)
                }
            }
        }

        return uuids
    }

    private func formatSDPUUID(_ sdpUUID: IOBluetoothSDPUUID) -> String? {
        let length = Int(sdpUUID.length)
        guard length > 0 else { return nil }
        let rawBytes = Array(UnsafeBufferPointer(start: sdpUUID.bytes.assumingMemoryBound(to: UInt8.self), count: length))

        if rawBytes.count == 2 {
            let hex16 = String(format: "%02x%02x", rawBytes[0], rawBytes[1])
            return "0000\(hex16)-0000-1000-8000-00805f9b34fb"
        } else if rawBytes.count == 4 {
            let hex32 = rawBytes.map { String(format: "%02x", $0) }.joined()
            return "\(hex32)-0000-1000-8000-00805f9b34fb"
        } else if rawBytes.count == 16 {
            let h = rawBytes.map { String(format: "%02x", $0) }.joined()
            return "\(h.prefix(8))-\(h.dropFirst(8).prefix(4))-\(h.dropFirst(12).prefix(4))-\(h.dropFirst(16).prefix(4))-\(h.dropFirst(20))"
        }
        return nil
    }

    private static func classifyAsAudioDevice(name: String, classOfDevice: UInt32, services: [DiscoveredBluetoothService]) -> Bool {
        let lower = name.lowercased()

        let excludedKeywords = ["macbook", "imac", "mac mini", "mac studio", "iphone", "ipad", "magic mouse", "magic keyboard", "trackpad", "apple watch"]
        if excludedKeywords.contains(where: { lower.contains($0) }) {
            return false
        }

        let majorClass = (classOfDevice >> 8) & 0x1F
        if majorClass == 0x04 {
            return true
        }

        let audioUUIDPrefixes = ["0000110b", "0000111e", "00001108", "0000110d", "00000837", "0000079a", "aeac4a03", "96cc203e", "2e73a4ad"]
        if services.contains(where: { svc in audioUUIDPrefixes.contains(where: { svc.uuid.lowercased().hasPrefix($0) }) }) {
            return true
        }

        let audioKeywords = [
            "tws", "buds", "pods", "airpods", "earphone", "earbud", "headphone", "headset",
            "iqoo", "vivo", "oneplus", "nord", "oppo", "enco", "realme", "beats", "nothing",
            "cmf", "wh-1000", "wf-1000", "linkbuds", "soundcore", "liberty", "quietcomfort",
            "bose", "momentum", "sennheiser", "jbl", "freebuds", "redmi", "neckband", "bullets"
        ]
        return audioKeywords.contains(where: { lower.contains($0) })
    }

    private func log(address: String, direction: ProtocolPacketLogEntry.Direction, summary: String, hex: String = "") {
        let entry = ProtocolPacketLogEntry(direction: direction, summary: summary, hexPayload: hex)
        DispatchQueue.main.async { [weak self] in
            self?.onPacketLogged?(address, entry)
        }
    }

    // MARK: - IOBluetooth Notifications

    @objc private func handleClassicDeviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        if let addr = device.addressString {
            let norm = SystemBatteryReader.normalizeMAC(addr)
            lastAttachAttempt.removeValue(forKey: norm)
            log(address: norm, direction: .info, summary: "Bluetooth Classic connected: \(device.nameOrAddress ?? addr)")
        }
        refreshPairedDevices()
    }

    @objc private func handleClassicDeviceDisconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        if let addr = device.addressString {
            let norm = SystemBatteryReader.normalizeMAC(addr)
            closeProtocolChannel(for: norm)
            log(address: norm, direction: .info, summary: "Bluetooth Classic disconnected")
        }
        refreshPairedDevices()
    }

    private func queryConnectedBLEPeripherals() {
        guard let central = centralManager, central.state == .poweredOn else { return }
        let connected = central.retrieveConnectedPeripherals(withServices: bleKnownServiceCBUUIDs)
        for peripheral in connected {
            handleMatchedBLEPeripheral(peripheral)
        }
    }

    private func handleMatchedBLEPeripheral(_ peripheral: CBPeripheral, advertisedName: String? = nil) {
        let candidateName = (peripheral.name?.isEmpty == false ? peripheral.name : advertisedName)?
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let matched: RawPairedBluetoothDevice?
        if let pName = candidateName, !pName.isEmpty {
            matched = knownDevicesByAddress.values.first(where: {
                let known = $0.name.lowercased()
                return known == pName || known.contains(pName) || pName.contains(known)
            })
        } else {
            // Fallback: if retrieveConnectedPeripherals found a vendor BLE peripheral with nil name, match a single connected paired earphone
            let connectedPaired = knownDevicesByAddress.values.filter(\.isConnected)
            matched = (connectedPaired.count == 1) ? connectedPaired.first : nil
        }

        guard let matched else { return }

        // Avoid re-connecting if already active
        if let existing = discoveredPeripherals[peripheral.identifier], existing.state == .connected || existing.state == .connecting {
            return
        }

        discoveredPeripherals[peripheral.identifier] = peripheral
        peripheralToAddress[peripheral.identifier] = matched.address
        peripheral.delegate = self

        if peripheral.state == .connected {
            peripheral.discoverServices(nil)
        } else if peripheral.state == .disconnected {
            log(address: matched.address, direction: .info, summary: "Connecting BLE GATT peripheral '\(peripheral.name ?? "")'…")
            centralManager?.connect(peripheral, options: nil)
        }
    }
}

// MARK: - IOBluetoothRFCOMMChannelDelegate

extension BluetoothManager: IOBluetoothRFCOMMChannelDelegate {
    public func rfcommChannelOpenComplete(_ rfcommChannel: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        guard let addrRaw = rfcommChannel.getDevice()?.addressString else { return }
        let address = SystemBatteryReader.normalizeMAC(addrRaw)
        openingRFCOMM.remove(address)

        if error == kIOReturnSuccess {
            let channelID = rfcommChannel.getID()
            log(address: address, direction: .info, summary: "RFCOMM control channel #\(channelID) opened")
            onProtocolChannelChanged?(address, true, "RFCOMM #\(channelID)")
            if let driver = activeDrivers[address] {
                sendPackets(driver.handshakePackets(), to: address, supersedePending: false)
            }
            if let pending = queuedUntilOpen.removeValue(forKey: address) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                    self?.sendPackets(pending, to: address, supersedePending: false)
                }
            }
        } else {
            log(address: address, direction: .error, summary: "RFCOMM channel open failed (IOReturn \(error))")
            rfcommChannels.removeValue(forKey: address)
            queuedUntilOpen.removeValue(forKey: address)
            onProtocolChannelChanged?(address, false, "Audio Only")
        }
    }

    public func rfcommChannelData(_ rfcommChannel: IOBluetoothRFCOMMChannel!, data dataPointer: UnsafeMutableRawPointer!, length dataLength: Int) {
        guard let addrRaw = rfcommChannel.getDevice()?.addressString,
              let ptr = dataPointer, dataLength > 0 else { return }
        let address = SystemBatteryReader.normalizeMAC(addrRaw)
        let incoming = Data(bytes: ptr, count: dataLength)

        log(address: address, direction: .rx, summary: "[RFCOMM] Received \(dataLength) bytes", hex: incoming.hexString)

        if let driver = activeDrivers[address] {
            let events = driver.parseIncomingData(incoming)
            if !events.isEmpty {
                DispatchQueue.main.async { [weak self] in
                    self?.onProtocolEvents?(address, events)
                }
            }
        }
    }

    public func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        guard let addrRaw = rfcommChannel.getDevice()?.addressString else { return }
        let address = SystemBatteryReader.normalizeMAC(addrRaw)
        openingRFCOMM.remove(address)
        rfcommChannels.removeValue(forKey: address)
        log(address: address, direction: .info, summary: "RFCOMM control channel closed")
        DispatchQueue.main.async { [weak self] in
            self?.onProtocolChannelChanged?(address, false, "Audio Only")
        }
    }
}

// MARK: - CBCentralManagerDelegate & CBPeripheralDelegate

extension BluetoothManager: CBCentralManagerDelegate, CBPeripheralDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let newStatus: BluetoothRadioStatus
        switch central.state {
        case .poweredOn: newStatus = .ready
        case .poweredOff: newStatus = .poweredOff
        case .unauthorized: newStatus = .unauthorized
        case .unsupported: newStatus = .unsupported
        default: newStatus = .unknown
        }
        radioStatus = newStatus
        onRadioStatusChanged?(newStatus)

        if central.state == .poweredOn {
            refreshPairedDevices()
            queryConnectedBLEPeripherals()
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        handleMatchedBLEPeripheral(peripheral, advertisedName: localName)
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard let address = peripheralToAddress[peripheral.identifier] else { return }
        log(address: address, direction: .info, summary: "BLE GATT connected to '\(peripheral.name ?? address)' — discovering services")
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let address = peripheralToAddress[peripheral.identifier],
              let services = peripheral.services else { return }

        var bleList: [DiscoveredBluetoothService] = []
        for service in services {
            let uuidLower = service.uuid.uuidString.lowercased()
            let fullUUID = uuidLower.count == 4 ? "0000\(uuidLower)-0000-1000-8000-00805f9b34fb" : uuidLower
            let friendly = EarphoneDriverRegistry.knownVendorServiceNames[fullUUID] ?? "BLE Service (\(service.uuid.uuidString))"
            let isVendor = fullUUID == OPOProtocolDriver.opoServiceUUID
                || fullUUID == VivoGAIAProtocolDriver.rfcommUUID
                || fullUUID == VivoGAIAProtocolDriver.bleGAIAUUID

            bleList.append(DiscoveredBluetoothService(
                uuid: fullUUID,
                name: friendly,
                transport: "BLE GATT",
                isVendorControl: isVendor
            ))

            peripheral.discoverCharacteristics(nil, for: service)
        }

        onServicesDiscovered?(address, bleList)
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let address = peripheralToAddress[peripheral.identifier],
              let chars = service.characteristics else { return }

        let serviceUUID = service.uuid.uuidString.lowercased()
        let isVendorService = serviceUUID.contains("079a") || serviceUUID.contains("0837") || serviceUUID.contains("1100-d102") || serviceUUID == "fe2c"
        var selectedWriteChar: CBCharacteristic?

        for char in chars {
            let charUUID = char.uuid.uuidString.lowercased()
            if char.uuid == CBUUID(string: "2A19") {
                peripheral.readValue(for: char)
                if char.properties.contains(.notify) {
                    peripheral.setNotifyValue(true, for: char)
                }
            }
            if char.uuid == CBUUID(string: "2A26") {
                peripheral.readValue(for: char)
            }
            if isVendorService {
                if charUUID == VivoGAIAProtocolDriver.bleGAIAResponseCharUUID ||
                    char.properties.contains(.notify) || char.properties.contains(.indicate) {
                    peripheral.setNotifyValue(true, for: char)
                }
                if charUUID == VivoGAIAProtocolDriver.bleGAIACommandCharUUID {
                    selectedWriteChar = char
                } else if selectedWriteChar == nil &&
                    (char.properties.contains(.writeWithoutResponse) || char.properties.contains(.write)) &&
                    (serviceUUID.contains("079a") || serviceUUID.contains("0837") || serviceUUID.contains("1100-d102")) {
                    selectedWriteChar = char
                }
            }
        }

        if let writeChar = selectedWriteChar {
            bleWriteCharacteristics[address] = (peripheral, writeChar)
            log(address: address, direction: .info, summary: "BLE GATT control channel ready (\(service.uuid.uuidString) / \(writeChar.uuid.uuidString))")
            onProtocolChannelChanged?(address, true, "BLE GATT")

            if let driver = activeDrivers[address] {
                sendPackets(driver.handshakePackets(), to: address, supersedePending: false)
            }
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let address = peripheralToAddress[peripheral.identifier],
              let data = characteristic.value, !data.isEmpty else { return }

        if characteristic.uuid == CBUUID(string: "2A19"), let pct = data.first, pct <= 100 {
            let bat = EarphoneBatteryState(combined: BatteryLevel(percentage: Int(pct)), source: "BLE Battery Service")
            onProtocolEvents?(address, [.batteryUpdated(bat)])
            log(address: address, direction: .rx, summary: "[BLE BAS] Battery \(pct)%", hex: data.hexString)
            return
        }

        if characteristic.uuid == CBUUID(string: "2A26"),
           let fw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters), !fw.isEmpty {
            onProtocolEvents?(address, [.firmwareUpdated(fw)])
            log(address: address, direction: .rx, summary: "[BLE DIS] Firmware \(fw)")
            return
        }

        log(address: address, direction: .rx, summary: "[BLE GATT] Received \(data.count) bytes", hex: data.hexString)
        if let driver = activeDrivers[address] {
            let events = driver.parseIncomingData(data)
            if !events.isEmpty {
                onProtocolEvents?(address, events)
            }
        }
    }
}
