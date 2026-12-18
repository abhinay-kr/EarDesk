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

    private var previewDevices: [DiscoveredEarphone] = []
    /// Tracks recent user-initiated mode changes to prevent stale RX packets from bouncing the UI back.
    private var lastUserModeChangeAt: [String: Date] = [:]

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
        profileStore: CustomProfileStore = CustomProfileStore()
    ) {
        self.bluetoothManager = bluetoothManager
        self.coreAudioService = coreAudioService
        self.findMyPlayer = findMyPlayer
        self.profileStore = profileStore
        self.customProfiles = profileStore.loadProfiles()

        wireCallbacks()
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
                bluetoothManager.sendPackets(packets, to: dev.id, supersedePending: false)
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
                existing.profile = matchedProfile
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
                bluetoothManager.sendPackets(driver.pollStatePackets(), to: dev.id, supersedePending: false)
            }
        }
    }

    private func applyProtocolEvents(_ events: [EarphoneProtocolEvent], to address: String) {
        guard let idx = devices.firstIndex(where: { $0.id == address }) else { return }
        devices[idx].lastSyncedAt = Date()

        for event in events {
            switch event {
            case .batteryUpdated(let bat):
                devices[idx].battery = bat
            case .listeningModeUpdated(let mode):
                if let lastChange = lastUserModeChangeAt[address] {
                    if mode == devices[idx].activeListeningMode {
                        // Hardware confirmed our requested mode — clear guard so future phone/stem switches apply immediately!
                        lastUserModeChangeAt.removeValue(forKey: address)
                    } else if Date().timeIntervalSince(lastChange) < 0.9 {
                        // Ignore stale in-flight echo of the previous mode right after a user click
                        continue
                    } else {
                        lastUserModeChangeAt.removeValue(forKey: address)
                    }
                }
                devices[idx].activeListeningMode = mode
            case .ancStrengthUpdated(let strength):
                devices[idx].activeANCStrength = strength
            case .eqPresetUpdated(let code):
                if let match = devices[idx].profile.eqPresets.first(where: { $0.protocolCode == code }) {
                    devices[idx].activeEQPresetID = match.id
                }
            case .spatialAudioUpdated(let enabled):
                devices[idx].isSpatialAudioEnabled = enabled
            case .lowLatencyUpdated(let enabled):
                devices[idx].isLowLatencyEnabled = enabled
            case .inEarDetectionUpdated(let enabled):
                devices[idx].isInEarDetectionEnabled = enabled
            case .wearStatusUpdated(let left, let right):
                devices[idx].leftBudInEar = left
                devices[idx].rightBudInEar = right
            case .firmwareUpdated(let fw):
                devices[idx].firmwareVersion = fw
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
        devices[idx].connectionState = .disconnected
        devices[idx].audioTelemetry = nil
    }

    private func dispatchHardwareCommand(
        _ packets: [OutgoingProtocolPacket],
        driver: any EarphoneProtocolDriver,
        for deviceID: String,
        actionDescription: String
    ) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }), !packets.isEmpty else { return }

        if devices[idx].connectionState == .connectedProtocolActive {
            bluetoothManager.sendPackets(packets, to: deviceID, supersedePending: true)
        } else if devices[idx].connectionState.isConnected {
            bluetoothManager.attachProtocol(for: deviceID, driver: driver, forceRetry: false)
            bluetoothManager.sendPackets(packets, to: deviceID, supersedePending: true)
        } else {
            appendLocalLog(
                deviceID: deviceID,
                direction: .info,
                summary: "Connect \(devices[idx].deviceName) to apply \(actionDescription)",
                hex: packets.first?.data.hexString ?? ""
            )
        }
    }

    public func setListeningMode(_ mode: ListeningMode, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        guard devices[idx].profile.supportedListeningModes.contains(mode) else { return }
        guard devices[idx].activeListeningMode != mode else { return }

        devices[idx].activeListeningMode = mode
        lastUserModeChangeAt[deviceID] = Date()

        let strength = devices[idx].activeANCStrength
        let profile = devices[idx].profile

        if devices[idx].isPreviewDevice {
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] Set Noise Control -> \(mode.displayName)")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: profile.protocolFamily)
        let packets = driver.encodeListeningMode(mode, strength: strength)
        dispatchHardwareCommand(packets, driver: driver, for: deviceID, actionDescription: mode.displayName)
    }

    public func setANCStrength(_ strength: ANCStrength, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        guard devices[idx].activeANCStrength != strength else { return }
        devices[idx].activeANCStrength = strength

        if devices[idx].activeListeningMode == .noiseCancellation {
            lastUserModeChangeAt[deviceID] = Date()
            if devices[idx].isPreviewDevice {
                appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] Set ANC Depth -> \(strength.displayName)")
                return
            }
            let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
            let packets = driver.encodeListeningMode(.noiseCancellation, strength: strength)
            dispatchHardwareCommand(packets, driver: driver, for: deviceID, actionDescription: "ANC Depth \(strength.displayName)")
        }
    }

    public func setEQPreset(_ preset: EQPreset, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        guard devices[idx].activeEQPresetID != preset.id else { return }
        devices[idx].activeEQPresetID = preset.id

        if devices[idx].isPreviewDevice {
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] Set EQ Preset -> \(preset.name)")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
        let packets = driver.encodeEQPreset(preset)
        dispatchHardwareCommand(packets, driver: driver, for: deviceID, actionDescription: "EQ \(preset.name)")
    }

    public func setLowLatency(_ enabled: Bool, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        devices[idx].isLowLatencyEnabled = enabled

        if devices[idx].isPreviewDevice {
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] \(devices[idx].profile.lowLatencyLabel) -> \(enabled ? "ON" : "OFF")")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
        let packets = driver.encodeLowLatency(enabled)
        dispatchHardwareCommand(packets, driver: driver, for: deviceID, actionDescription: devices[idx].profile.lowLatencyLabel)
    }

    public func setSpatialAudio(_ enabled: Bool, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        devices[idx].isSpatialAudioEnabled = enabled

        let label = devices[idx].profile.spatialAudioName ?? "Spatial Audio"
        if devices[idx].isPreviewDevice {
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] \(label) -> \(enabled ? "ON" : "OFF")")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
        let packets = driver.encodeSpatialAudio(enabled)
        if packets.isEmpty {
            appendLocalLog(deviceID: deviceID, direction: .info, summary: "\(label) -> \(enabled ? "ON" : "OFF") (no direct vendor command)")
        } else {
            dispatchHardwareCommand(packets, driver: driver, for: deviceID, actionDescription: label)
        }
    }

    public func setInEarDetection(_ enabled: Bool, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        devices[idx].isInEarDetectionEnabled = enabled

        if devices[idx].isPreviewDevice {
            appendLocalLog(deviceID: deviceID, direction: .tx, summary: "[Preview] In-Ear Detection -> \(enabled ? "ON" : "OFF")")
            return
        }

        let driver = EarphoneDriverRegistry.driver(for: devices[idx].profile.protocolFamily)
        let packets = driver.encodeInEarDetection(enabled)
        dispatchHardwareCommand(packets, driver: driver, for: deviceID, actionDescription: "In-Ear Detection")
    }

    public func setWindNoiseReduction(_ enabled: Bool, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        devices[idx].isWindNoiseReductionEnabled = enabled
    }

    // MARK: - CoreAudio Volume / Balance / Output Routing

    public func setVolume(_ volume: Float, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        if var audio = devices[idx].audioTelemetry {
            audio.volume = volume
            devices[idx].audioTelemetry = audio
            if !devices[idx].isPreviewDevice && audio.audioDeviceID != 0 {
                coreAudioService.setVolume(volume, for: audio.audioDeviceID)
            }
        }
    }

    public func setBalance(_ balance: Float, for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        if var audio = devices[idx].audioTelemetry {
            audio.balance = balance
            devices[idx].audioTelemetry = audio
            if !devices[idx].isPreviewDevice && audio.audioDeviceID != 0 {
                coreAudioService.setBalance(balance, baseVolume: audio.volume, for: audio.audioDeviceID)
            }
        }
    }

    public func toggleMute(for deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }),
              var audio = devices[idx].audioTelemetry else { return }
        audio.isMuted.toggle()
        devices[idx].audioTelemetry = audio
        if !devices[idx].isPreviewDevice && audio.audioDeviceID != 0 {
            coreAudioService.setMute(audio.isMuted, for: audio.audioDeviceID)
        }
    }

    public func setAsDefaultAudioOutput(deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }),
              let audio = devices[idx].audioTelemetry, audio.audioDeviceID != 0 else { return }
        if coreAudioService.setDefaultOutputDevice(audio.audioDeviceID) {
            refreshCoreAudioTelemetry()
            showBanner("\(devices[idx].deviceName) is now your Mac's audio output")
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

    private func appendLocalLog(deviceID: String, direction: ProtocolPacketLogEntry.Direction, summary: String, hex: String = "") {
        var logs = packetLogsByDevice[deviceID] ?? []
        logs.append(ProtocolPacketLogEntry(direction: direction, summary: summary, hexPayload: hex))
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
