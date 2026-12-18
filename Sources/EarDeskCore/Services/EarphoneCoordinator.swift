import Foundation
import Observation

/// Central @Observable state coordinator uniting paired/connected Bluetooth earphones,
/// live vendor protocol control, CoreAudio volume/routing, Find My Earphones, and Catalog previews.
@Observable
@MainActor
public final class EarphoneCoordinator {

    // MARK: - Observable State

    public var bluetoothStatus: BluetoothRadioStatus = .unknown
    public var devices: [DiscoveredEarphone] = []
    public var selectedDeviceID: String?
    public var customProfiles: [EarphoneProfile] = []
    public var packetLogsByDevice: [String: [ProtocolPacketLogEntry]] = [:]
    public var activeFindMyChannel: FindMyEarphonePlayer.Channel?
    public var isRefreshing: Bool = false
    public var statusBannerMessage: String?
    public private(set) var pendingSlotsByDevice: [String: Set<CommandSlot>] = [:]

    private var previewDevices: [DiscoveredEarphone] = []
    /// Tracks recent user-initiated mode changes to prevent stale RX packets from bouncing the UI back.
    private var lastUserModeChangeAt: [String: Date] = [:]
    private let commandTracker = HardwareCommandTracker()
    private var commandTimeoutTasks: [String: [CommandSlot: Task<Void, Never>]] = [:]
    public let commandTimeoutSeconds: TimeInterval

    private let bluetoothManager: BluetoothManager
    private let coreAudioService: CoreAudioService
    private let findMyPlayer: FindMyEarphonePlayer
    private let profileStore: CustomProfileStore
    private var telemetryTimer: Timer?
    private var modeSyncTimer: Timer?

    // MARK: - Computed Helpers

    public var selectedDevice: DiscoveredEarphone? {
        guard let id = selectedDeviceID else { return devices.first }
        return devices.first(where: { $0.id == id }) ?? devices.first
    }

    public var connectedDevices: [DiscoveredEarphone] {
        devices.filter { $0.connectionState.isConnected && !$0.isPreviewDevice }
    }

    public var pairedDisconnectedDevices: [DiscoveredEarphone] {
        devices.filter { !$0.connectionState.isConnected && !$0.isPreviewDevice }
    }

    public var activePreviewDevices: [DiscoveredEarphone] {
        devices.filter { $0.isPreviewDevice }
    }

    public var primaryActiveDevice: DiscoveredEarphone? {
        connectedDevices.first ?? selectedDevice ?? devices.first
    }

    // MARK: - Lifecycle

    public init(
        bluetoothManager: BluetoothManager = BluetoothManager(),
        coreAudioService: CoreAudioService = CoreAudioService(),
        findMyPlayer: FindMyEarphonePlayer = FindMyEarphonePlayer(),
        profileStore: CustomProfileStore = CustomProfileStore(),
        commandTimeoutSeconds: TimeInterval = 3.5
    ) {
        self.bluetoothManager = bluetoothManager
        self.coreAudioService = coreAudioService
        self.findMyPlayer = findMyPlayer
        self.profileStore = profileStore
        self.commandTimeoutSeconds = commandTimeoutSeconds
        self.customProfiles = profileStore.loadProfiles()

        wireCallbacks()
    }

    public func isCommandPending(_ slot: CommandSlot, for deviceID: String) -> Bool {
        commandTracker.isPending(slot: slot, address: deviceID)
    }

    public func commandStatus(_ slot: CommandSlot, for deviceID: String) -> HardwareCommandStatus {
        commandTracker.status(for: slot, address: deviceID)
    }

    public func start() {
        coreAudioService.startListening()
        bluetoothManager.start()
        startTelemetryTimer()
    }

    public func stop() {
        telemetryTimer?.invalidate()
        telemetryTimer = nil
        modeSyncTimer?.invalidate()
        modeSyncTimer = nil
        for tasks in commandTimeoutTasks.values {
            tasks.values.forEach { $0.cancel() }
        }
        commandTimeoutTasks.removeAll()
        pendingSlotsByDevice.removeAll()
        findMyPlayer.stop()
        bluetoothManager.stop()
        coreAudioService.stopListening()
    }

    private func wireCallbacks() {
        bluetoothManager.onRadioStatusChanged = { [weak self] status in
            Task { @MainActor in
                self?.bluetoothStatus = status
            }
        }

        bluetoothManager.onPairedDevicesUpdated = { [weak self] rawDevices in
            Task { @MainActor in
                self?.reconcilePairedDevices(rawDevices)
            }
        }

        bluetoothManager.onProtocolChannelChanged = { [weak self] address, isOpen, transportDesc in
            Task { @MainActor in
                guard let self, let idx = self.devices.firstIndex(where: { $0.id == address }) else { return }
                if isOpen {
                    self.devices[idx].connectionState = .connectedProtocolActive
                    self.devices[idx].activeDriverName = "\(self.devices[idx].profile.protocolFamily.rawValue) (\(transportDesc))"
                    self.devices[idx].lastSyncedAt = Date()
                } else if self.devices[idx].connectionState == .connectedProtocolActive {
                    self.devices[idx].connectionState = .connectedAudioOnly
                    self.clearPendingCommands(for: address)
                }
            }
        }

        bluetoothManager.onProtocolEvents = { [weak self] address, events in
            Task { @MainActor in
                self?.applyProtocolEvents(events, to: address)
            }
        }

        bluetoothManager.onServicesDiscovered = { [weak self] address, newServices in
            Task { @MainActor in
                guard let self, let idx = self.devices.firstIndex(where: { $0.id == address }) else { return }
                var merged = self.devices[idx].discoveredServices
                for svc in newServices where !merged.contains(where: { $0.id == svc.id }) {
                    merged.append(svc)
                }
                self.devices[idx].discoveredServices = merged
            }
        }

        bluetoothManager.onPacketLogged = { [weak self] address, entry in
            Task { @MainActor in
                guard let self else { return }
                var logs = self.packetLogsByDevice[address] ?? []
                logs.append(entry)
                if logs.count > 200 {
                    logs.removeFirst(logs.count - 200)
                }
                self.packetLogsByDevice[address] = logs
            }
        }

        coreAudioService.onAudioDevicesChanged = { [weak self] in
            Task { @MainActor in
                self?.refreshCoreAudioTelemetry()
            }
        }

        findMyPlayer.onPlaybackChanged = { [weak self] channel in
            Task { @MainActor in
                self?.activeFindMyChannel = channel
            }
        }
    }

    private func startTelemetryTimer() {
        telemetryTimer?.invalidate()
        telemetryTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollLiveTelemetry()
            }
        }

        // Fast dual-device sync (3s): picks up ANC / Transparency changes made from your phone or earbud stem!
        modeSyncTimer?.invalidate()
        modeSyncTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollListeningModesFast()
            }
        }
    }

    private func pollListeningModesFast() {
        for dev in devices where !dev.isPreviewDevice && dev.connectionState == .connectedProtocolActive {
            // Skip if user just clicked a mode within the last 1.5 seconds
            if let lastChange = lastUserModeChangeAt[dev.id], Date().timeIntervalSince(lastChange) < 1.5 {
                continue
            }
            let driver = EarphoneDriverRegistry.driver(for: dev.profile.protocolFamily)
            let packets = driver.pollListeningModePackets()
            if !packets.isEmpty {
                bluetoothManager.sendPackets(packets, to: dev.id, slot: .generic, supersedePending: false)
            }
        }
    }

    // MARK: - Device Discovery & Reconciliation

    public func refreshAll() {
        isRefreshing = true
        bluetoothManager.refreshPairedDevices()
        bluetoothManager.scanBLEBriefly()
        refreshCoreAudioTelemetry()

        // Retry protocol attachment on explicit manual refresh for connected audio-only devices
        for dev in devices where !dev.isPreviewDevice && dev.connectionState == .connectedAudioOnly {
            let driver = EarphoneDriverRegistry.driver(for: dev.profile.protocolFamily)
            bluetoothManager.attachProtocol(for: dev.id, driver: driver, forceRetry: true)
        }

        pollLiveTelemetry()
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            self.isRefreshing = false
        }
    }

    private func reconcilePairedDevices(_ rawDevices: [RawPairedBluetoothDevice]) {
        // Read IOKit battery dictionary off the main thread? It's tiny, keep snapshot fast and non-recursive.
        let systemBatteries = SystemBatteryReader.readAllBluetoothBatteries()
        // Safe deduplicating dictionary init (never traps if duplicate MAC entries arrive)
        let existingByID = Dictionary(devices.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var updatedList: [DiscoveredEarphone] = []
        var seenAddresses = Set<String>()

        for raw in rawDevices {
            guard seenAddresses.insert(raw.address).inserted else { continue }
            let serviceUUIDs = raw.services.map(\.uuid)
            let matchedProfile = EarphoneCatalog.matchProfile(
                deviceName: raw.name,
                serviceUUIDs: serviceUUIDs,
                customProfiles: customProfiles
            )

            let audioTelemetry = raw.isConnected ? coreAudioService.telemetryMatching(deviceName: raw.name) : nil
            let sysBattery = systemBatteries[raw.address]

            if var existing = existingByID[raw.address] {
                let wasDisconnected = !existing.connectionState.isConnected
                existing.deviceName = raw.name
                // Preserve live hardware-reported capabilities on uncatalogued devices unless superseded by a verified/custom profile
                if existing.profile.capabilityConfidence == .reported
                    && (matchedProfile.capabilityConfidence == .inferred || matchedProfile.capabilityConfidence == .unknown)
                    && existing.profile.protocolFamily == matchedProfile.protocolFamily {
                    // Keep live-reported profile
                } else {
                    existing.profile = matchedProfile
                }
                existing.rssi = raw.rssi
                existing.audioTelemetry = audioTelemetry

                let existingBLE = existing.discoveredServices.filter { $0.transport == "BLE GATT" }
                existing.discoveredServices = raw.services + existingBLE

                if let sysBattery, !existing.battery.hasAnyReading || existing.battery.source.contains("macOS") {
                    existing.battery = sysBattery
                }

                if raw.isConnected {
                    if bluetoothManager.isProtocolChannelOpen(for: raw.address) {
                        existing.connectionState = .connectedProtocolActive
                    } else {
                        existing.connectionState = .connectedAudioOnly
                        // Only attempt attach when transitioning to connected (debounced inside BluetoothManager)
                        if wasDisconnected {
                            let driver = EarphoneDriverRegistry.driver(for: matchedProfile.protocolFamily)
                            bluetoothManager.attachProtocol(for: raw.address, driver: driver)
                        }
                    }
                } else {
                    existing.connectionState = .disconnected
                    existing.audioTelemetry = nil
                    clearPendingCommands(for: raw.address)
                }

                updatedList.append(existing)
            } else {
                let connState: ConnectionChannelState = raw.isConnected
                    ? (bluetoothManager.isProtocolChannelOpen(for: raw.address) ? .connectedProtocolActive : .connectedAudioOnly)
                    : .disconnected
                let newDevice = DiscoveredEarphone(
                    id: raw.address,
                    bluetoothAddress: raw.address,
                    deviceName: raw.name,
                    profile: matchedProfile,
                    connectionState: connState,
                    isPairedInMacOS: true,
                    isPreviewDevice: false,
                    battery: sysBattery ?? EarphoneBatteryState(),
                    audioTelemetry: audioTelemetry,
                    rssi: raw.rssi,
                    discoveredServices: raw.services
                )
                updatedList.append(newDevice)

                if raw.isConnected {
                    let driver = EarphoneDriverRegistry.driver(for: matchedProfile.protocolFamily)
                    bluetoothManager.attachProtocol(for: raw.address, driver: driver)
                }
            }
        }

        updatedList.append(contentsOf: previewDevices)

        updatedList.sort { lhs, rhs in
            if lhs.isPreviewDevice != rhs.isPreviewDevice {
                return !lhs.isPreviewDevice
            }
            if lhs.connectionState.isConnected != rhs.connectionState.isConnected {
                return lhs.connectionState.isConnected
            }
            return lhs.deviceName.localizedCaseInsensitiveCompare(rhs.deviceName) == .orderedAscending
        }

        devices = updatedList

        if selectedDeviceID == nil || !devices.contains(where: { $0.id == selectedDeviceID }) {
            selectedDeviceID = devices.first?.id
        }
    }

    public func refreshCoreAudioTelemetry() {
        for idx in devices.indices where devices[idx].connectionState.isConnected && !devices[idx].isPreviewDevice {
            devices[idx].audioTelemetry = coreAudioService.telemetryMatching(deviceName: devices[idx].deviceName)
        }
    }

    private func pollLiveTelemetry() {
        let systemBatteries = SystemBatteryReader.readAllBluetoothBatteries()
        for idx in devices.indices {
            let dev = devices[idx]
            guard !dev.isPreviewDevice, dev.connectionState.isConnected else { continue }

            if let sysBat = systemBatteries[dev.id], !dev.battery.source.contains("Protocol") {
                devices[idx].battery = sysBat
            }
            if dev.connectionState == .connectedProtocolActive {
                let driver = EarphoneDriverRegistry.driver(for: dev.profile.protocolFamily)
                bluetoothManager.sendPackets(driver.pollStatePackets(), to: dev.id, slot: .generic, supersedePending: false)
            }
        }
    }

    internal func applyProtocolEvents(_ events: [EarphoneProtocolEvent], to address: String) {
        guard let idx = devices.firstIndex(where: { $0.id == address }) else { return }
        devices[idx].lastSyncedAt = Date()

        for event in events {
            switch event {
            case .batteryUpdated(let bat):
                devices[idx].battery = bat
            case .listeningModeUpdated(let mode):
                if devices[idx].profile.capabilityConfidence == .inferred
                    || devices[idx].profile.capabilityConfidence == .unknown
                    || !devices[idx].profile.supportedListeningModes.contains(mode) {
                    devices[idx].profile = devices[idx].profile.promotingReportedCapability(listeningMode: mode)
                }
                if let lastChange = lastUserModeChangeAt[address] {
                    if mode == devices[idx].activeListeningMode {
                        // Hardware confirmed our requested mode — clear guard & pending slot!
                        lastUserModeChangeAt.removeValue(forKey: address)
                        confirmPendingCommand(slot: .listeningMode, for: address)
                    } else if Date().timeIntervalSince(lastChange) < 0.9 {
                        // Ignore stale in-flight echo of the previous mode right after a user click
                        continue
                    } else {
                        lastUserModeChangeAt.removeValue(forKey: address)
                        confirmPendingCommand(slot: .listeningMode, for: address)
                    }
                } else {
                    confirmPendingCommand(slot: .listeningMode, for: address)
                }
                devices[idx].activeListeningMode = mode
            case .ancStrengthUpdated(let strength):
                if !devices[idx].profile.supportsANCStrength {
                    devices[idx].profile = devices[idx].profile.promotingReportedCapability(ancStrength: true)
                }
                let matchesExpectedStrength = (strength == devices[idx].activeANCStrength)
                devices[idx].activeANCStrength = strength
                // Only confirm the shared `.listeningMode` slot if we are in ANC mode and the strength matches (prevents stale mode-switch packets from falsely confirming a mode change!)
                if devices[idx].activeListeningMode == .noiseCancellation && matchesExpectedStrength {
                    confirmPendingCommand(slot: .listeningMode, for: address)
                }
            case .eqPresetUpdated(let code):
                if devices[idx].profile.eqPresets.isEmpty {
                    let defaults = EarphoneCatalog.defaultEQPresets(for: devices[idx].profile.protocolFamily)
                    if !defaults.isEmpty {
                        devices[idx].profile = devices[idx].profile.promotingReportedCapability(eqPresets: defaults)
                    }
                }
                if let match = devices[idx].profile.eqPresets.first(where: { $0.protocolCode == code }) {
                    devices[idx].activeEQPresetID = match.id
                }
                confirmPendingCommand(slot: .eqPreset, for: address)
            case .spatialAudioUpdated(let enabled):
                if !devices[idx].profile.supportsSpatialAudio {
                    devices[idx].profile = devices[idx].profile.promotingReportedCapability(spatialAudio: true)
                }
                devices[idx].isSpatialAudioEnabled = enabled
                confirmPendingCommand(slot: .spatialAudio, for: address)
            case .lowLatencyUpdated(let enabled):
                if !devices[idx].profile.supportsLowLatencyMode {
                    devices[idx].profile = devices[idx].profile.promotingReportedCapability(lowLatency: true)
                }
                devices[idx].isLowLatencyEnabled = enabled
                confirmPendingCommand(slot: .lowLatency, for: address)
            case .inEarDetectionUpdated(let enabled):
                if !devices[idx].profile.supportsInEarDetection {
                    devices[idx].profile = devices[idx].profile.promotingReportedCapability(inEarDetection: true)
                }
                devices[idx].isInEarDetectionEnabled = enabled
                confirmPendingCommand(slot: .inEarDetection, for: address)
            case .wearStatusUpdated(let left, let right):
                devices[idx].leftBudInEar = left
                devices[idx].rightBudInEar = right
            case .firmwareUpdated(let fw):
                devices[idx].firmwareVersion = fw
            case .commandAcknowledged(let slot, let succeeded, let statusCode):
                if succeeded {
                    confirmPendingCommand(slot: slot, for: address)
                } else {
                    cancelTimeoutTask(slot: slot, for: address)
                    let rolledBack = commandTracker.reject(slot: slot, statusCode: statusCode, for: address)
                    syncPendingSlots(for: address)
                    if rolledBack {
                        let statusHex = String(format: "0x%02X", statusCode)
                        appendLocalLog(
                            deviceID: address,
                            direction: .error,
                            summary: "\(slot.rawValue) rejected by \(devices[idx].deviceName) (status \(statusHex)); reverted state"
                        )
                        showBanner("\(devices[idx].deviceName) rejected \(slot.rawValue) (\(statusHex))")
                    }
                }
            case .handshakeCompleted, .info:
                break
            }
        }
    }

    // MARK: - User Actions (Zero-Hitch Hardware & Audio Controls)

    public func connect(deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }),
              !devices[idx].isPreviewDevice else { return }

        devices[idx].connectionState = .connecting
        bluetoothManager.connectClassicDevice(address: deviceID) { [weak self] ok in
            Task { @MainActor in
                guard let self, let idx = self.devices.firstIndex(where: { $0.id == deviceID }) else { return }
                if ok {
                    self.devices[idx].connectionState = .connectedAudioOnly
                    let driver = EarphoneDriverRegistry.driver(for: self.devices[idx].profile.protocolFamily)
                    self.bluetoothManager.attachProtocol(for: deviceID, driver: driver, forceRetry: true)
                    self.refreshCoreAudioTelemetry()
                    self.showBanner("Connected to \(self.devices[idx].deviceName)")
                } else {
                    self.devices[idx].connectionState = .disconnected
                    self.showBanner("Couldn't connect to \(self.devices[idx].deviceName). Wake your earphones and try again.")
                }
            }
        }
    }

    public func disconnect(deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        if devices[idx].isPreviewDevice {
            removePreviewDevice(id: deviceID)
            return
        }
        bluetoothManager.disconnectClassicDevice(address: deviceID)
        clearPendingCommands(for: deviceID)
        devices[idx].connectionState = .disconnected
        devices[idx].audioTelemetry = nil
    }

    // MARK: - Tracked Command Dispatch (Desired vs. Confirmed Hardware State)

    private func confirmPendingCommand(slot: CommandSlot, for address: String) {
        cancelTimeoutTask(slot: slot, for: address)
        commandTracker.confirm(slot: slot, for: address)
        syncPendingSlots(for: address)
    }

    private func cancelTimeoutTask(slot: CommandSlot, for address: String) {
        commandTimeoutTasks[address]?.removeValue(forKey: slot)?.cancel()
    }

    private func clearPendingCommands(for address: String) {
        commandTimeoutTasks.removeValue(forKey: address)?.values.forEach { $0.cancel() }
        commandTracker.clear(for: address)
        pendingSlotsByDevice.removeValue(forKey: address)
    }

    private func syncPendingSlots(for address: String) {
        let slots = commandTracker.pendingSlots(for: address)
        if slots.isEmpty {
            pendingSlotsByDevice.removeValue(forKey: address)
        } else {
            pendingSlotsByDevice[address] = slots
        }
    }

    /// Dispatches encoded packets with full ACK/timeout rollback tracking.
    /// Returns true if transmitted or queued on a connecting transport, false if immediately rejected/rolled back.
    @discardableResult
    private func dispatchTrackedHardwareCommand(
        _ packets: [OutgoingProtocolPacket],
        slot: CommandSlot,
        driver: any EarphoneProtocolDriver,
        for deviceID: String,
        actionDescription: String,
        applyOptimistic: () -> Void,
        rollback: @escaping () -> Void
    ) -> Bool {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return false }

        // Never mutate state if the protocol driver cannot encode this command
        guard !packets.isEmpty else {
            appendLocalLog(
                deviceID: deviceID,
                direction: .info,
                summary: "\(actionDescription) isn't controllable via \(driver.displayName) protocol"
            )
            showBanner("\(actionDescription) isn't controllable over Bluetooth for \(devices[idx].deviceName)")
            return false
        }

        // Never pretend a hardware command succeeded while disconnected
        guard devices[idx].connectionState.isConnected else {
            appendLocalLog(
                deviceID: deviceID,
                direction: .info,
                summary: "Connect \(devices[idx].deviceName) to apply \(actionDescription)",
                hex: packets.first?.data.hexString ?? ""
            )
            showBanner("Connect \(devices[idx].deviceName) to change \(actionDescription)")
            return false
        }

        if devices[idx].connectionState != .connectedProtocolActive {
            bluetoothManager.attachProtocol(for: deviceID, driver: driver, forceRetry: false)
        }

        let disposition = bluetoothManager.sendPackets(packets, to: deviceID, slot: slot, supersedePending: true)

        switch disposition {
        case .noTransportAvailable:
            appendLocalLog(
                deviceID: deviceID,
                direction: .error,
                summary: "Could not send \(actionDescription) — no RFCOMM or BLE control channel available",
                hex: packets.first?.data.hexString ?? ""
            )
            showBanner("Control channel unavailable for \(devices[idx].deviceName). Try refreshing or reconnecting.")
            return false

        case .sentImmediately, .queuedForTransport:
            applyOptimistic()
            let token = commandTracker.begin(slot: slot, for: deviceID, rollback: rollback)
            syncPendingSlots(for: deviceID)

            let timeoutDuration: TimeInterval = (disposition == .queuedForTransport)
                ? max(commandTimeoutSeconds, 6.0)
                : commandTimeoutSeconds

            cancelTimeoutTask(slot: slot, for: deviceID)
            let deviceName = devices[idx].deviceName
            let timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeoutDuration))
                guard !Task.isCancelled, let self else { return }
                let didTimeout = self.commandTracker.handleTimeout(slot: slot, token: token, for: deviceID)
                self.syncPendingSlots(for: deviceID)
                if didTimeout {
                    self.appendLocalLog(
                        deviceID: deviceID,
                        direction: .error,
                        summary: "No hardware confirmation for \(actionDescription) within \(String(format: "%.1fs", timeoutDuration)); reverted state"
                    )
                    self.showBanner("No response from \(deviceName) for \(actionDescription)")
                }
            }
            var devTasks = commandTimeoutTasks[deviceID] ?? [:]
            devTasks[slot] = timeoutTask
            commandTimeoutTasks[deviceID] = devTasks
            return true
        }
    }

    public func setListeningMode(_ mode: ListeningMode, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        guard devices[idx].profile.supportedListeningModes.contains(mode) else { return }
        guard devices[idx].activeListeningMode != mode else { return }

        let previousMode = devices[idx].activeListeningMode
        let strength = devices[idx].activeANCStrength
        let profile = devices[idx].profile

        if devices[idx].isPreviewDevice {
            devices[idx].activeListeningMode = mode
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] Set Noise Control -> \(mode.displayName)")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: profile.protocolFamily)
        let packets = driver.encodeListeningMode(mode, strength: strength)
        dispatchTrackedHardwareCommand(
            packets,
            slot: .listeningMode,
            driver: driver,
            for: deviceID,
            actionDescription: mode.displayName,
            applyOptimistic: {
                if let i = self.devices.firstIndex(where: { $0.id == deviceID }) {
                    self.devices[i].activeListeningMode = mode
                    self.lastUserModeChangeAt[deviceID] = Date()
                }
            },
            rollback: { [weak self] in
                guard let self, let i = self.devices.firstIndex(where: { $0.id == deviceID }) else { return }
                self.devices[i].activeListeningMode = previousMode
                self.lastUserModeChangeAt.removeValue(forKey: deviceID)
            }
        )
    }

    public func setANCStrength(_ strength: ANCStrength, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        guard devices[idx].activeANCStrength != strength else { return }

        let previousStrength = devices[idx].activeANCStrength

        if devices[idx].activeListeningMode != .noiseCancellation {
            devices[idx].activeANCStrength = strength
            return
        }

        if devices[idx].isPreviewDevice {
            devices[idx].activeANCStrength = strength
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] Set ANC Depth -> \(strength.displayName)")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
        let packets = driver.encodeListeningMode(.noiseCancellation, strength: strength)
        dispatchTrackedHardwareCommand(
            packets,
            slot: .listeningMode,
            driver: driver,
            for: deviceID,
            actionDescription: "ANC Depth \(strength.displayName)",
            applyOptimistic: {
                if let i = self.devices.firstIndex(where: { $0.id == deviceID }) {
                    self.devices[i].activeANCStrength = strength
                    self.lastUserModeChangeAt[deviceID] = Date()
                }
            },
            rollback: { [weak self] in
                guard let self, let i = self.devices.firstIndex(where: { $0.id == deviceID }) else { return }
                self.devices[i].activeANCStrength = previousStrength
                self.lastUserModeChangeAt.removeValue(forKey: deviceID)
            }
        )
    }

    public func setEQPreset(_ preset: EQPreset, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        guard devices[idx].activeEQPresetID != preset.id else { return }

        let previousPresetID = devices[idx].activeEQPresetID

        if devices[idx].isPreviewDevice {
            devices[idx].activeEQPresetID = preset.id
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] Set EQ Preset -> \(preset.name)")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
        let packets = driver.encodeEQPreset(preset)
        dispatchTrackedHardwareCommand(
            packets,
            slot: .eqPreset,
            driver: driver,
            for: deviceID,
            actionDescription: "EQ \(preset.name)",
            applyOptimistic: {
                if let i = self.devices.firstIndex(where: { $0.id == deviceID }) {
                    self.devices[i].activeEQPresetID = preset.id
                }
            },
            rollback: { [weak self] in
                guard let self, let i = self.devices.firstIndex(where: { $0.id == deviceID }) else { return }
                self.devices[i].activeEQPresetID = previousPresetID
            }
        )
    }

    public func setLowLatency(_ enabled: Bool, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        guard devices[idx].isLowLatencyEnabled != enabled else { return }

        let previous = devices[idx].isLowLatencyEnabled
        let label = devices[idx].profile.lowLatencyLabel

        if devices[idx].isPreviewDevice {
            devices[idx].isLowLatencyEnabled = enabled
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] \(label) -> \(enabled ? "ON" : "OFF")")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
        let packets = driver.encodeLowLatency(enabled)
        dispatchTrackedHardwareCommand(
            packets,
            slot: .lowLatency,
            driver: driver,
            for: deviceID,
            actionDescription: label,
            applyOptimistic: {
                if let i = self.devices.firstIndex(where: { $0.id == deviceID }) {
                    self.devices[i].isLowLatencyEnabled = enabled
                }
            },
            rollback: { [weak self] in
                guard let self, let i = self.devices.firstIndex(where: { $0.id == deviceID }) else { return }
                self.devices[i].isLowLatencyEnabled = previous
            }
        )
    }

    public func setSpatialAudio(_ enabled: Bool, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        guard devices[idx].isSpatialAudioEnabled != enabled else { return }

        let previous = devices[idx].isSpatialAudioEnabled
        let label = devices[idx].profile.spatialAudioName ?? "Spatial Audio"

        if devices[idx].isPreviewDevice {
            devices[idx].isSpatialAudioEnabled = enabled
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] \(label) -> \(enabled ? "ON" : "OFF")")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
        let packets = driver.encodeSpatialAudio(enabled)
        dispatchTrackedHardwareCommand(
            packets,
            slot: .spatialAudio,
            driver: driver,
            for: deviceID,
            actionDescription: label,
            applyOptimistic: {
                if let i = self.devices.firstIndex(where: { $0.id == deviceID }) {
                    self.devices[i].isSpatialAudioEnabled = enabled
                }
            },
            rollback: { [weak self] in
                guard let self, let i = self.devices.firstIndex(where: { $0.id == deviceID }) else { return }
                self.devices[i].isSpatialAudioEnabled = previous
            }
        )
    }

    public func setInEarDetection(_ enabled: Bool, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        guard devices[idx].isInEarDetectionEnabled != enabled else { return }

        let previous = devices[idx].isInEarDetectionEnabled

        if devices[idx].isPreviewDevice {
            devices[idx].isInEarDetectionEnabled = enabled
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] In-Ear Detection -> \(enabled ? "ON" : "OFF")")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
        let packets = driver.encodeInEarDetection(enabled)
        dispatchTrackedHardwareCommand(
            packets,
            slot: .inEarDetection,
            driver: driver,
            for: deviceID,
            actionDescription: "In-Ear Detection",
            applyOptimistic: {
                if let i = self.devices.firstIndex(where: { $0.id == deviceID }) {
                    self.devices[i].isInEarDetectionEnabled = enabled
                }
            },
            rollback: { [weak self] in
                guard let self, let i = self.devices.firstIndex(where: { $0.id == deviceID }) else { return }
                self.devices[i].isInEarDetectionEnabled = previous
            }
        )
    }

    public func setWindNoiseReduction(_ enabled: Bool, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        if devices[idx].isPreviewDevice {
            devices[idx].isWindNoiseReductionEnabled = enabled
            return
        }
        showBanner("Wind Noise Reduction isn't controllable over Bluetooth for \(devices[idx].deviceName)")
    }

    // MARK: - CoreAudio Volume / Balance / Output Routing (Verified Against CoreAudio Return Status)

    public func setVolume(_ volume: Float, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }),
              var audio = devices[idx].audioTelemetry else { return }
        let clamped = max(0, min(1, volume))

        if devices[idx].isPreviewDevice || audio.audioDeviceID == 0 {
            audio.volume = clamped
            devices[idx].audioTelemetry = audio
            return
        }

        if coreAudioService.setVolume(clamped, for: audio.audioDeviceID) {
            audio.volume = clamped
            devices[idx].audioTelemetry = audio
        } else {
            audio.volume = coreAudioService.getVolume(for: audio.audioDeviceID)
            devices[idx].audioTelemetry = audio
            showBanner("Unable to change volume for \(devices[idx].deviceName)")
        }
    }

    public func setBalance(_ balance: Float, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }),
              var audio = devices[idx].audioTelemetry else { return }
        let clamped = max(-1, min(1, balance))

        if devices[idx].isPreviewDevice || audio.audioDeviceID == 0 {
            audio.balance = clamped
            devices[idx].audioTelemetry = audio
            return
        }

        if coreAudioService.setBalance(clamped, baseVolume: audio.volume, for: audio.audioDeviceID) {
            audio.balance = clamped
            devices[idx].audioTelemetry = audio
        } else {
            audio.balance = coreAudioService.getBalance(for: audio.audioDeviceID)
            devices[idx].audioTelemetry = audio
            showBanner("Unable to adjust stereo balance for \(devices[idx].deviceName)")
        }
    }

    public func toggleMute(for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }),
              var audio = devices[idx].audioTelemetry else { return }
        let targetMute = !audio.isMuted

        if devices[idx].isPreviewDevice || audio.audioDeviceID == 0 {
            audio.isMuted = targetMute
            devices[idx].audioTelemetry = audio
            return
        }

        if coreAudioService.setMute(targetMute, for: audio.audioDeviceID) {
            audio.isMuted = targetMute
            devices[idx].audioTelemetry = audio
        } else {
            audio.isMuted = coreAudioService.getMute(for: audio.audioDeviceID)
            devices[idx].audioTelemetry = audio
            showBanner("Unable to change mute state for \(devices[idx].deviceName)")
        }
    }

    public func setAsDefaultAudioOutput(deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }),
              let audio = devices[idx].audioTelemetry, audio.audioDeviceID != 0 else { return }
        if coreAudioService.setDefaultOutputDevice(audio.audioDeviceID) {
            refreshCoreAudioTelemetry()
            showBanner("\(devices[idx].deviceName) is now your Mac's audio output")
        } else {
            showBanner("Unable to switch Mac audio output to \(devices[idx].deviceName)")
        }
    }

    // MARK: - Find My Earphones

    public func toggleFindMySound(channel: FindMyEarphonePlayer.Channel) {
        findMyPlayer.toggle(channel: channel)
    }

    public func stopFindMySound() {
        findMyPlayer.stop()
    }

    // MARK: - Catalog Preview & Custom Profiles

    public func launchPreview(for profile: EarphoneProfile) {
        let previewID = "preview-\(profile.id)"
        if devices.contains(where: { $0.id == previewID }) {
            selectedDeviceID = previewID
            return
        }

        let simulatedBattery: EarphoneBatteryState = profile.formFactor.hasSeparateBudsAndCase
            ? EarphoneBatteryState(
                left: BatteryLevel(percentage: 86, isCharging: false),
                right: BatteryLevel(percentage: 84, isCharging: false),
                chargingCase: BatteryLevel(percentage: 95, isCharging: true),
                source: "Interactive Preview"
            )
            : EarphoneBatteryState(
                combined: BatteryLevel(percentage: 88, isCharging: false),
                source: "Interactive Preview"
            )

        let simulatedServices: [DiscoveredBluetoothService] = [
            DiscoveredBluetoothService(uuid: "0000110b-0000-1000-8000-00805f9b34fb", name: "A2DP Audio Sink", transport: "Classic SDP"),
            DiscoveredBluetoothService(uuid: "0000111e-0000-1000-8000-00805f9b34fb", name: "Hands-Free Profile (HFP)", transport: "Classic SDP"),
            DiscoveredBluetoothService(
                uuid: EarphoneDriverRegistry.driver(for: profile.protocolFamily).rfcommServiceUUIDs.first ?? "0000180f-0000-1000-8000-00805f9b34fb",
                name: profile.protocolFamily.rawValue,
                transport: profile.protocolFamily == .opoHeyMelody ? "BLE GATT" : "Classic SDP",
                rfcommChannelID: profile.protocolFamily == .opoHeyMelody ? nil : 13,
                isVendorControl: profile.protocolFamily != .genericBluetooth
            )
        ]

        let preview = DiscoveredEarphone(
            id: previewID,
            bluetoothAddress: "PREVIEW • \(profile.brand.rawValue.uppercased())",
            deviceName: profile.modelName,
            profile: profile,
            connectionState: .previewMode,
            isPairedInMacOS: false,
            isPreviewDevice: true,
            activeListeningMode: profile.supportsANC ? .noiseCancellation : .off,
            activeANCStrength: .deep,
            activeEQPresetID: profile.eqPresets.first?.id,
            isLowLatencyEnabled: false,
            isSpatialAudioEnabled: profile.supportsSpatialAudio,
            isInEarDetectionEnabled: profile.supportsInEarDetection,
            leftBudInEar: profile.supportsInEarDetection ? true : nil,
            rightBudInEar: profile.supportsInEarDetection ? true : nil,
            battery: simulatedBattery,
            audioTelemetry: CoreAudioTelemetry(
                audioDeviceID: 0,
                name: profile.modelName,
                sampleRateHz: 48_000,
                outputChannels: 2,
                inputChannels: 1,
                volume: 0.72,
                balance: 0.0,
                isMuted: false,
                isDefaultOutput: true,
                transportType: profile.bluetoothVersion
            ),
            rssi: -46,
            firmwareVersion: "v2.4.18",
            discoveredServices: simulatedServices,
            activeDriverName: "\(profile.protocolFamily.rawValue) (Preview)",
            lastSyncedAt: Date()
        )

        previewDevices.append(preview)
        devices.append(preview)
        selectedDeviceID = previewID
    }

    public func removePreviewDevice(id: String) {
        previewDevices.removeAll { $0.id == id }
        devices.removeAll { $0.id == id }
        if selectedDeviceID == id {
            selectedDeviceID = devices.first?.id
        }
    }

    public func saveCustomProfile(_ profile: EarphoneProfile) {
        do {
            customProfiles = try profileStore.upsert(profile)
            for idx in devices.indices where !devices[idx].isPreviewDevice {
                let matched = EarphoneCatalog.matchProfile(
                    deviceName: devices[idx].deviceName,
                    serviceUUIDs: devices[idx].discoveredServices.map(\.uuid),
                    customProfiles: customProfiles
                )
                devices[idx].profile = matched
            }
            showBanner("Saved custom profile for \(profile.modelName)")
        } catch {
            showBanner("Failed to save profile: \(error.localizedDescription)")
        }
    }

    public func deleteCustomProfile(id: String) {
        do {
            customProfiles = try profileStore.delete(id: id)
            bluetoothManager.refreshPairedDevices()
        } catch {
            showBanner("Failed to delete profile: \(error.localizedDescription)")
        }
    }

    public func packetLogs(for deviceID: String) -> [ProtocolPacketLogEntry] {
        packetLogsByDevice[deviceID] ?? []
    }

    public func clearPacketLogs(for deviceID: String) {
        packetLogsByDevice[deviceID] = []
    }

    /// Generates a structured, privacy-respecting diagnostic report for bug reports and protocol debugging.
    public func buildDiagnosticReport(for deviceID: String) -> String {
        let iso = ISO8601DateFormatter()
        let timestamp = iso.string(from: Date())
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

        guard let dev = devices.first(where: { $0.id == deviceID }) else {
            return "EarDesk Diagnostic Report (\(timestamp))\nDevice \(deviceID) not found.\n"
        }

        let transportState = bluetoothManager.protocolConnectionState(for: deviceID)
        let logs = packetLogs(for: deviceID)

        var lines: [String] = [
            "=== EarDesk Hardware Diagnostic Report ===",
            "Generated: \(timestamp)",
            "App Version: \(appVersion)",
            "macOS: \(osVersion)",
            "Bluetooth Radio: \(bluetoothStatus.rawValue)",
            "",
            "--- Device ---",
            "Name: \(dev.deviceName)",
            "Address: \(dev.bluetoothAddress)",
            "Profile ID: \(dev.profile.id)",
            "Brand: \(dev.profile.brand.rawValue)",
            "Capability Confidence: \(dev.profile.capabilityConfidence.rawValue)",
            "Protocol Family: \(dev.profile.protocolFamily.rawValue)",
            "Connection State: \(dev.connectionState.rawValue)",
            "Transport State: \(String(describing: transportState))",
            "Active Driver: \(dev.activeDriverName)",
            "Firmware: \(dev.firmwareVersion ?? "Not Reported")",
            "RSSI: \(dev.signalQualityLabel)",
            "",
            "--- Live State ---",
            "Listening Mode: \(dev.activeListeningMode.displayName) (ANC Depth: \(dev.activeANCStrength.displayName))",
            "Battery: L=\(dev.battery.left.map { "\($0.percentage)%" } ?? "—") R=\(dev.battery.right.map { "\($0.percentage)%" } ?? "—") Case=\(dev.battery.chargingCase.map { "\($0.percentage)%" } ?? "—") Combined=\(dev.battery.combined.map { "\($0.percentage)%" } ?? "—") (Source: \(dev.battery.source))",
            "CoreAudio: \(dev.audioTelemetry.map { "\($0.name) | \($0.formattedSampleRate) | Vol \(Int(round($0.volume * 100)))% | Muted \($0.isMuted) | Default \($0.isDefaultOutput)" } ?? "Inactive")",
            "",
            "--- Discovered Services (\(dev.discoveredServices.count)) ---"
        ]

        if dev.discoveredServices.isEmpty {
            lines.append("(none)")
        } else {
            for svc in dev.discoveredServices {
                let ch = svc.rfcommChannelID.map { " RFCOMM #\($0)" } ?? ""
                let vendor = svc.isVendorControl ? " [VendorControl]" : ""
                lines.append("• [\(svc.transport)] \(svc.name) | \(svc.uuid)\(ch)\(vendor)")
            }
        }

        lines.append("")
        lines.append("--- Protocol Packet Log (\(logs.count)) ---")
        if logs.isEmpty {
            lines.append("(empty)")
        } else {
            for entry in logs {
                let ts = iso.string(from: entry.timestamp)
                let hexPart = entry.hexPayload.isEmpty ? "" : " | \(entry.hexPayload)"
                lines.append("[\(ts)] [\(entry.direction.rawValue)] \(entry.summary)\(hexPart)")
            }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private func appendLocalLog(deviceID: String, direction: ProtocolPacketLogEntry.Direction, summary: String, hex: String = "") {
        var logs = packetLogsByDevice[deviceID] ?? []
        logs.append(ProtocolPacketLogEntry(direction: direction, summary: summary, hexPayload: hex))
        if logs.count > 200 {
            logs.removeFirst(logs.count - 200)
        }
        packetLogsByDevice[deviceID] = logs
    }

    private func showBanner(_ message: String) {
        statusBannerMessage = message
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            if self.statusBannerMessage == message {
                self.statusBannerMessage = nil
            }
        }
    }
}
