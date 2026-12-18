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
/// Concurrency & Reliability Guarantees:
/// - All mutable state dictionaries are owned and mutated exclusively on the main queue.
/// - Blocking `IOBluetooth` calls run on `btBackgroundQueue` and return pure value snapshots to main.
/// - RFCOMM byte streams are reassembled through per-device `ProtocolFrameDecoder` instances (handles fragmentation & CRC/checksum validation).
/// - Pending commands are stored in a transport-independent `ProtocolCommandQueue` and flush on whichever transport (RFCOMM or BLE GATT) becomes ready first.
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

    // Main-queue owned session state keyed by normalized MAC address
    private var connectionStates: [String: ProtocolConnectionState] = [:]
    private var rfcommChannels: [String: IOBluetoothRFCOMMChannel] = [:]
    private var rfcommDevices: [String: IOBluetoothDevice] = [:]
    private var openingRFCOMM: Set<String> = []
    private var connectingBLE: Set<String> = []
    private var lastAttachAttempt: [String: Date] = [:]
    private var activeDrivers: [String: any EarphoneProtocolDriver] = [:]
    private var receiveDecoders: [String: any ProtocolFrameDecoder] = [:]

    // Transport-independent pending command queue + multi-packet dispatch work items
    private let commandQueue = ProtocolCommandQueue(defaultTTL: 8.0)
    private var scheduledWorkItems: [String: [DispatchWorkItem]] = [:]
    private var bleScanStopWorkItem: DispatchWorkItem?

    // Active BLE GATT sessions (main-queue owned)
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var peripheralToAddress: [UUID: String] = [:]
    private var bleWriteCharacteristics: [String: (peripheral: CBPeripheral, characteristic: CBCharacteristic)] = [:]
    private var knownDevicesByAddress: [String: RawPairedBluetoothDevice] = [:]

    // Background serial queue strictly for blocking IOBluetooth queries/connect calls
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

    private let vendorBLEUUIDStrings: Set<String> = [
        "0000079a-d102-11e1-9b23-00025b00a5a5",
        "00000837-d102-11e1-9b23-00025b00a5a5",
        "00001100-d102-11e1-9b23-00025b00a5a5"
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
        } else {
            centralManager?.delegate = self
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

        bleScanStopWorkItem?.cancel()
        bleScanStopWorkItem = nil
        centralManager?.stopScan()
        for peripheral in discoveredPeripherals.values {
            peripheral.delegate = nil
            if peripheral.state == .connected || peripheral.state == .connecting {
                centralManager?.cancelPeripheralConnection(peripheral)
            }
        }
        centralManager?.delegate = nil

        for items in scheduledWorkItems.values {
            items.forEach { $0.cancel() }
        }
        scheduledWorkItems.removeAll()
        commandQueue.clearAll()

        for (_, channel) in rfcommChannels {
            channel.setDelegate(nil)
            channel.close()
        }
        rfcommChannels.removeAll()
        rfcommDevices.removeAll()
        openingRFCOMM.removeAll()
        connectingBLE.removeAll()
        lastAttachAttempt.removeAll()

        for decoder in receiveDecoders.values {
            decoder.reset()
        }
        receiveDecoders.removeAll()
        activeDrivers.removeAll()

        bleWriteCharacteristics.removeAll()
        discoveredPeripherals.removeAll()
        peripheralToAddress.removeAll()
        knownDevicesByAddress.removeAll()
        connectionStates.removeAll()
    }

    public func protocolConnectionState(for address: String) -> ProtocolConnectionState {
        connectionStates[address] ?? .disconnected
    }

    // MARK: - Paired Device Discovery (Off Main Thread -> Pure Snapshot to Main)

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

                // Deduplicate safely by normalized MAC (macOS IOBluetooth may return Classic + BLE cache duplicates)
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
        bleScanStopWorkItem?.cancel()
        let stopItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.centralManager?.stopScan()
            self.bleScanStopWorkItem = nil
            // Finalize any still-connecting addresses that have neither RFCOMM nor BLE in progress
            for (address, state) in self.connectionStates where state.isConnecting {
                if !self.isProtocolChannelOpen(for: address)
                    && !self.openingRFCOMM.contains(address)
                    && !self.connectingBLE.contains(address) {
                    self.connectionStates[address] = .failed("No RFCOMM or BLE vendor control channel found")
                    self.commandQueue.pruneExpired(for: address)
                }
            }
        }
        bleScanStopWorkItem = stopItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: stopItem)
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

    // MARK: - Transport-Independent Protocol Session Management

    public func attachProtocol(for address: String, driver: any EarphoneProtocolDriver, forceRetry: Bool = false) {
        activeDrivers[address] = driver
        if receiveDecoders[address] == nil, let decoder = driver.makeStreamDecoder() {
            receiveDecoders[address] = decoder
        }

        // Already ready on RFCOMM or BLE?
        if rfcommChannels[address]?.isOpen() == true {
            let desc = "RFCOMM #\(rfcommChannels[address]!.getID())"
            connectionStates[address] = .ready(.classicRFCOMM, detail: desc)
            onProtocolChannelChanged?(address, true, desc)
            flushPendingCommands(for: address, afterHandshakeDelay: 0.0)
            return
        }
        if bleWriteCharacteristics[address] != nil {
            connectionStates[address] = .ready(.bleGATT, detail: "BLE GATT")
            onProtocolChannelChanged?(address, true, "BLE GATT")
            flushPendingCommands(for: address, afterHandshakeDelay: 0.0)
            return
        }

        // Already connecting or within retry cooldown?
        if openingRFCOMM.contains(address) || connectingBLE.contains(address) {
            return
        }
        if !forceRetry, let last = lastAttachAttempt[address], Date().timeIntervalSince(last) < 20.0 {
            return
        }
        lastAttachAttempt[address] = Date()
        connectionStates[address] = .connecting

        var initiatedAnyTransport = false

        // 1. Classic RFCOMM transport
        if !driver.rfcommServiceUUIDs.isEmpty {
            initiatedAnyTransport = true
            openRFCOMMIfAvailable(address: address, driver: driver)
        }

        // 2. BLE GATT transport (concurrently checked so RFCOMM failure seamlessly falls back to BLE)
        if centralManager?.state == .poweredOn {
            queryConnectedBLEPeripherals()
            if !driver.bleServiceUUIDs.isEmpty {
                initiatedAnyTransport = true
                scanBLEBriefly()
            }
        }

        if !initiatedAnyTransport {
            connectionStates[address] = .disconnected
        }
    }

    public func closeProtocolChannel(for address: String) {
        cancelScheduledPackets(for: address)
        commandQueue.clear(for: address)
        openingRFCOMM.remove(address)
        connectingBLE.remove(address)
        lastAttachAttempt.removeValue(forKey: address)
        connectionStates[address] = .disconnected

        receiveDecoders[address]?.reset()
        receiveDecoders.removeValue(forKey: address)

        if let channel = rfcommChannels.removeValue(forKey: address) {
            channel.setDelegate(nil)
            channel.close()
        }
        rfcommDevices.removeValue(forKey: address)

        if let ble = bleWriteCharacteristics.removeValue(forKey: address) {
            ble.peripheral.delegate = nil
            centralManager?.cancelPeripheralConnection(ble.peripheral)
            discoveredPeripherals.removeValue(forKey: ble.peripheral.identifier)
            peripheralToAddress.removeValue(forKey: ble.peripheral.identifier)
        }
        onProtocolChannelChanged?(address, false, "Audio Only")
    }

    public func isProtocolChannelOpen(for address: String) -> Bool {
        rfcommChannels[address]?.isOpen() == true || bleWriteCharacteristics[address] != nil
    }

    /// Sends or queues protocol packets in a transport-independent manner.
    /// - If RFCOMM or BLE GATT is open, transmits immediately and returns `.sentImmediately`.
    /// - If a transport is connecting (RFCOMM opening or BLE scanning/connecting), coalesces into `commandQueue` by `slot`
    ///   so whichever transport becomes ready first flushes the latest command cleanly, returning `.queuedForTransport`.
    /// - If no channel is open or connecting, logs and returns `.noTransportAvailable`.
    @discardableResult
    public func sendPackets(
        _ packets: [OutgoingProtocolPacket],
        to address: String,
        slot: CommandSlot = .generic,
        supersedePending: Bool = true
    ) -> PacketSendDisposition {
        guard !packets.isEmpty else { return .noTransportAvailable }

        if isProtocolChannelOpen(for: address) {
            if supersedePending {
                cancelScheduledPackets(for: address)
            }
            dispatchScheduledPackets(packets, to: address)
            return .sentImmediately
        }

        let isConnecting = openingRFCOMM.contains(address)
            || connectingBLE.contains(address)
            || (centralManager?.isScanning == true)
            || (connectionStates[address]?.isConnecting == true)

        if isConnecting {
            commandQueue.enqueue(packets: packets, slot: slot, for: address)
            log(address: address, direction: .info, summary: "Queued \(slot.rawValue) command while transport connects (\(packets.first?.description ?? ""))")
            return .queuedForTransport
        }

        log(address: address, direction: .info, summary: "No active vendor control channel: \(packets.first?.description ?? slot.rawValue)", hex: packets.first?.data.hexString ?? "")
        return .noTransportAvailable
    }

    private func flushPendingCommands(for address: String, afterHandshakeDelay: TimeInterval) {
        let entries = commandQueue.drainValid(for: address)
        guard !entries.isEmpty else { return }

        let allPackets = entries.flatMap(\.packets)
        if afterHandshakeDelay <= 0 {
            dispatchScheduledPackets(allPackets, to: address)
        } else {
            let work = DispatchWorkItem { [weak self] in
                self?.dispatchScheduledPackets(allPackets, to: address)
            }
            var items = scheduledWorkItems[address] ?? []
            items.append(work)
            scheduledWorkItems[address] = items
            DispatchQueue.main.asyncAfter(deadline: .now() + afterHandshakeDelay, execute: work)
        }
    }

    private func dispatchScheduledPackets(_ packets: [OutgoingProtocolPacket], to address: String) {
        guard !packets.isEmpty else { return }
        if packets.count == 1 {
            transmitSinglePacket(packets[0], to: address)
            return
        }

        var cumulativeDelay: TimeInterval = 0
        var items = scheduledWorkItems[address] ?? []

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
                DispatchQueue.main.async { [weak self] in
                    self?.handleRFCOMMUnavailable(for: address, reason: "Bluetooth device no longer connected")
                }
                return
            }

            var foundChannelID = self.findMatchingRFCOMMChannelID(device: btDevice, uuids: driver.rfcommServiceUUIDs)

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
                    self.handleRFCOMMUnavailable(
                        for: address,
                        reason: "No matching RFCOMM control channel advertised; keeping queued commands for BLE GATT"
                    )
                    return
                }

                self.rfcommDevices[address] = btDevice
                var channel: IOBluetoothRFCOMMChannel?
                self.log(address: address, direction: .info, summary: "Opening RFCOMM channel #\(channelID)…")
                let status = btDevice.openRFCOMMChannelAsync(&channel, withChannelID: channelID, delegate: self)
                if status == kIOReturnSuccess, let ch = channel {
                    self.rfcommChannels[address] = ch
                    // Safety timeout: if remote earbud doesn't answer openComplete in 5s, release RFCOMM without wiping BLE pending queue!
                    DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
                        guard let self else { return }
                        if self.openingRFCOMM.contains(address) && self.rfcommChannels[address]?.isOpen() != true {
                            self.rfcommChannels.removeValue(forKey: address)?.close()
                            self.handleRFCOMMUnavailable(
                                for: address,
                                reason: "RFCOMM #\(channelID) timed out (may be held by another host); awaiting BLE GATT fallback"
                            )
                        }
                    }
                } else {
                    self.handleRFCOMMUnavailable(
                        for: address,
                        reason: "RFCOMM open failed on #\(channelID) (status \(status)); awaiting BLE GATT fallback"
                    )
                }
            }
        }
    }

    /// Cleanly transitions away from RFCOMM while preserving `commandQueue` if BLE GATT is active or scanning.
    private func handleRFCOMMUnavailable(for address: String, reason: String) {
        openingRFCOMM.remove(address)
        log(address: address, direction: .info, summary: reason)

        if bleWriteCharacteristics[address] != nil {
            connectionStates[address] = .ready(.bleGATT, detail: "BLE GATT")
            flushPendingCommands(for: address, afterHandshakeDelay: 0.0)
        } else if !connectingBLE.contains(address) && centralManager?.isScanning != true {
            connectionStates[address] = .failed(reason)
            commandQueue.pruneExpired(for: address)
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

        if let directUUID = classListElement.getUUIDValue(), let formatted = formatSDPUUID(directUUID) {
            uuids.append(formatted)
        }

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

    /// Ranks paired Bluetooth audio devices for BLE peripheral association:
    /// exact match (score 1000) > connected bonus (+100) > longest substring match, avoiding e.g. "iQOO TWS 1" vs "iQOO TWS 1e" collisions.
    public static func bestMatchingPairedDevice(
        peripheralName: String?,
        advertisedServiceUUIDs: [String],
        knownDevices: [RawPairedBluetoothDevice]
    ) -> RawPairedBluetoothDevice? {
        let cleaned = peripheralName?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lowerServices = Set(advertisedServiceUUIDs.map { $0.lowercased() })

        if !cleaned.isEmpty {
            var best: (device: RawPairedBluetoothDevice, score: Int)?
            for candidate in knownDevices {
                let known = candidate.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                var score = 0
                if known == cleaned {
                    score = 1000
                } else if known.hasPrefix(cleaned) || cleaned.hasPrefix(known) {
                    score = 500 + min(known.count, cleaned.count) * 5 - abs(known.count - cleaned.count)
                } else if known.contains(cleaned) || cleaned.contains(known) {
                    score = 200 + min(known.count, cleaned.count) * 5 - abs(known.count - cleaned.count)
                } else {
                    continue
                }
                if candidate.isConnected { score += 100 }
                if best == nil || score > best!.score {
                    best = (candidate, score)
                }
            }
            if let best { return best.device }
        }

        // Strict fallback: only associate an unnamed BLE peripheral if it advertises a known vendor control UUID
        // AND there is exactly one connected paired earphone.
        let knownVendorUUIDs: Set<String> = [
            "0000079a-d102-11e1-9b23-00025b00a5a5",
            "00000837-d102-11e1-9b23-00025b00a5a5",
            "00001100-d102-11e1-9b23-00025b00a5a5"
        ]
        if !lowerServices.isDisjoint(with: knownVendorUUIDs) {
            let connectedPaired = knownDevices.filter(\.isConnected)
            if connectedPaired.count == 1 {
                return connectedPaired.first
            }
        }
        return nil
    }

    private func log(address: String, direction: ProtocolPacketLogEntry.Direction, summary: String, hex: String = "") {
        let entry = ProtocolPacketLogEntry(direction: direction, summary: summary, hexPayload: hex)
        DispatchQueue.main.async { [weak self] in
            self?.onPacketLogged?(address, entry)
        }
    }

    private func performOnMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    // MARK: - IOBluetooth Notifications

    @objc private func handleClassicDeviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let addr = device.addressString
        let displayName = device.nameOrAddress ?? addr ?? ""
        performOnMain { [weak self] in
            guard let self else { return }
            if let addr {
                let norm = SystemBatteryReader.normalizeMAC(addr)
                self.lastAttachAttempt.removeValue(forKey: norm)
                self.log(address: norm, direction: .info, summary: "Bluetooth Classic connected: \(displayName)")
            }
            self.refreshPairedDevices()
        }
    }

    @objc private func handleClassicDeviceDisconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let addr = device.addressString
        performOnMain { [weak self] in
            guard let self else { return }
            if let addr {
                let norm = SystemBatteryReader.normalizeMAC(addr)
                self.closeProtocolChannel(for: norm)
                self.log(address: norm, direction: .info, summary: "Bluetooth Classic disconnected")
            }
            self.refreshPairedDevices()
        }
    }

    private func queryConnectedBLEPeripherals() {
        guard let central = centralManager, central.state == .poweredOn else { return }
        let connected = central.retrieveConnectedPeripherals(withServices: bleKnownServiceCBUUIDs)
        for peripheral in connected {
            let serviceUUIDs = peripheral.services?.map { $0.uuid.uuidString } ?? []
            handleMatchedBLEPeripheral(peripheral, advertisedName: nil, advertisedServiceUUIDs: serviceUUIDs)
        }
    }

    private func handleMatchedBLEPeripheral(
        _ peripheral: CBPeripheral,
        advertisedName: String? = nil,
        advertisedServiceUUIDs: [String] = []
    ) {
        let candidateName = (peripheral.name?.isEmpty == false ? peripheral.name : advertisedName)
        guard let matched = Self.bestMatchingPairedDevice(
            peripheralName: candidateName,
            advertisedServiceUUIDs: advertisedServiceUUIDs,
            knownDevices: Array(knownDevicesByAddress.values)
        ) else {
            return
        }

        if let existing = discoveredPeripherals[peripheral.identifier], existing.state == .connected || existing.state == .connecting {
            return
        }

        discoveredPeripherals[peripheral.identifier] = peripheral
        peripheralToAddress[peripheral.identifier] = matched.address
        peripheral.delegate = self

        if peripheral.state == .connected {
            peripheral.discoverServices(nil)
        } else if peripheral.state == .disconnected {
            connectingBLE.insert(matched.address)
            log(address: matched.address, direction: .info, summary: "Connecting BLE GATT peripheral '\(candidateName ?? matched.name)'…")
            centralManager?.connect(peripheral, options: nil)
        }
    }
}

// MARK: - IOBluetoothRFCOMMChannelDelegate

extension BluetoothManager: IOBluetoothRFCOMMChannelDelegate {
    public func rfcommChannelOpenComplete(_ rfcommChannel: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        guard let addrRaw = rfcommChannel.getDevice()?.addressString else { return }
        let address = SystemBatteryReader.normalizeMAC(addrRaw)
        let channelID = rfcommChannel.getID()
        performOnMain { [weak self] in
            guard let self else { return }
            self.openingRFCOMM.remove(address)

            if error == kIOReturnSuccess {
                self.receiveDecoders[address]?.reset()
                self.connectionStates[address] = .ready(.classicRFCOMM, detail: "RFCOMM #\(channelID)")
                self.log(address: address, direction: .info, summary: "RFCOMM control channel #\(channelID) opened")
                self.onProtocolChannelChanged?(address, true, "RFCOMM #\(channelID)")

                if let driver = self.activeDrivers[address] {
                    if self.receiveDecoders[address] == nil, let dec = driver.makeStreamDecoder() {
                        self.receiveDecoders[address] = dec
                    }
                    self.dispatchScheduledPackets(driver.handshakePackets(), to: address)
                }
                self.flushPendingCommands(for: address, afterHandshakeDelay: 0.65)
            } else {
                self.rfcommChannels.removeValue(forKey: address)
                self.handleRFCOMMUnavailable(for: address, reason: "RFCOMM channel open failed (IOReturn \(error))")
            }
        }
    }

    public func rfcommChannelData(_ rfcommChannel: IOBluetoothRFCOMMChannel!, data dataPointer: UnsafeMutableRawPointer!, length dataLength: Int) {
        guard let addrRaw = rfcommChannel.getDevice()?.addressString,
              let ptr = dataPointer, dataLength > 0 else { return }
        let address = SystemBatteryReader.normalizeMAC(addrRaw)
        let incoming = Data(bytes: ptr, count: dataLength)

        performOnMain { [weak self] in
            guard let self else { return }
            self.log(address: address, direction: .rx, summary: "[RFCOMM] Received \(dataLength) bytes", hex: incoming.hexString)

            guard let driver = self.activeDrivers[address] else { return }

            // Reassemble fragmented RFCOMM byte streams via per-device streaming frame decoder
            let framesToParse: [Data]
            if let decoder = self.receiveDecoders[address] {
                framesToParse = decoder.append(incoming)
            } else {
                framesToParse = [incoming]
            }

            var allEvents: [EarphoneProtocolEvent] = []
            for frame in framesToParse {
                allEvents.append(contentsOf: driver.parseIncomingData(frame))
            }

            if !allEvents.isEmpty {
                self.onProtocolEvents?(address, allEvents)
            }
        }
    }

    public func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        guard let addrRaw = rfcommChannel.getDevice()?.addressString else { return }
        let address = SystemBatteryReader.normalizeMAC(addrRaw)
        performOnMain { [weak self] in
            guard let self else { return }
            self.openingRFCOMM.remove(address)
            self.rfcommChannels.removeValue(forKey: address)
            self.receiveDecoders[address]?.reset()

            self.log(address: address, direction: .info, summary: "RFCOMM control channel closed")
            if self.bleWriteCharacteristics[address] == nil {
                self.connectionStates[address] = .disconnected
                self.onProtocolChannelChanged?(address, false, "Audio Only")
            } else {
                self.connectionStates[address] = .ready(.bleGATT, detail: "BLE GATT")
                self.onProtocolChannelChanged?(address, true, "BLE GATT")
            }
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
        let advServiceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?.map { $0.uuidString } ?? []
        handleMatchedBLEPeripheral(peripheral, advertisedName: localName, advertisedServiceUUIDs: advServiceUUIDs)
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard let address = peripheralToAddress[peripheral.identifier] else { return }
        log(address: address, direction: .info, summary: "BLE GATT connected to '\(peripheral.name ?? address)' — discovering services")
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard let address = peripheralToAddress[peripheral.identifier] else { return }
        connectingBLE.remove(address)
        discoveredPeripherals.removeValue(forKey: peripheral.identifier)
        peripheralToAddress.removeValue(forKey: peripheral.identifier)
        log(address: address, direction: .error, summary: "BLE GATT connect failed: \(error?.localizedDescription ?? "unknown")")
        if rfcommChannels[address]?.isOpen() != true && !openingRFCOMM.contains(address) {
            connectionStates[address] = .failed("BLE connect failed")
        }
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard let address = peripheralToAddress[peripheral.identifier] else { return }
        connectingBLE.remove(address)
        if bleWriteCharacteristics[address]?.peripheral.identifier == peripheral.identifier {
            bleWriteCharacteristics.removeValue(forKey: address)
        }
        discoveredPeripherals.removeValue(forKey: peripheral.identifier)
        peripheralToAddress.removeValue(forKey: peripheral.identifier)
        if rfcommChannels[address]?.isOpen() != true {
            connectionStates[address] = .disconnected
            onProtocolChannelChanged?(address, false, "Audio Only")
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let address = peripheralToAddress[peripheral.identifier],
              let services = peripheral.services else { return }

        var bleList: [DiscoveredBluetoothService] = []
        for service in services {
            let uuidLower = service.uuid.uuidString.lowercased()
            let fullUUID = uuidLower.count == 4 ? "0000\(uuidLower)-0000-1000-8000-00805f9b34fb" : uuidLower
            let friendly = EarphoneDriverRegistry.knownVendorServiceNames[fullUUID] ?? "BLE Service (\(service.uuid.uuidString))"
            let isVendor = vendorBLEUUIDStrings.contains(fullUUID)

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
            connectingBLE.remove(address)
            bleWriteCharacteristics[address] = (peripheral, writeChar)

            if rfcommChannels[address]?.isOpen() == true {
                // Keep Classic RFCOMM as primary transport; retain BLE GATT as hot standby fallback
                log(address: address, direction: .info, summary: "BLE GATT standby ready (\(service.uuid.uuidString) / \(writeChar.uuid.uuidString))")
                return
            }

            connectionStates[address] = .ready(.bleGATT, detail: "BLE GATT")
            log(address: address, direction: .info, summary: "BLE GATT control channel ready (\(service.uuid.uuidString) / \(writeChar.uuid.uuidString))")
            onProtocolChannelChanged?(address, true, "BLE GATT")

            var flushDelay: TimeInterval = 0.0
            if let driver = activeDrivers[address] {
                let handshake = driver.handshakePackets()
                dispatchScheduledPackets(handshake, to: address)
                flushDelay = handshake.reduce(0.15) { $0 + $1.delayAfterSeconds }
            }
            // Flush any queued user commands that survived RFCOMM timeout/unavailability!
            flushPendingCommands(for: address, afterHandshakeDelay: flushDelay)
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
