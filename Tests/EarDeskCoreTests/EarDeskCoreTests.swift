import Foundation
import Testing
@testable import EarDeskCore

@Suite("EarDesk Core Engineering & Protocol Suite")
struct EarDeskCoreTests {

    // MARK: - 1. Catalog & Conservative Capability Inference Tests

    @Test("iQOO TWS 1e catalog match and verified capabilities")
    func testIQOOTWS1eCatalogMatchAndCapabilities() {
        let profile = EarphoneCatalog.matchProfile(deviceName: "iQOO TWS 1e")
        #expect(profile.id == "iqoo-tws-1e")
        #expect(profile.brand == .iqoo)
        #expect(profile.protocolFamily == .vivoGAIA)
        #expect(profile.capabilityConfidence == .verified)
        #expect(profile.supportsANC)
        #expect(profile.supportsTransparency)
        #expect(profile.ancDepthDB == 30)
        #expect(profile.lowLatencyMS == 88)
        #expect(profile.supportsSpatialAudio)
        #expect(profile.supportsInEarDetection)
        #expect(profile.waterResistanceRating == "IP54")
        #expect(profile.eqPresets.count == 5)

        let caps = profile.featureCapabilities(isProtocolActive: true)
        #expect(caps.contains(where: { $0.id == "anc" && $0.status == .liveControllable }))
        #expect(caps.contains(where: { $0.id == "transparency" && $0.status == .liveControllable }))
        #expect(caps.contains(where: { $0.id == "find_my" && $0.title.contains("Locator Tone") }))
    }

    @Test("OnePlus Nord Buds 2 catalog match")
    func testOnePlusNordBuds2CatalogMatch() {
        let profile = EarphoneCatalog.matchProfile(deviceName: "OnePlus Nord Buds 2")
        #expect(profile.id == "oneplus-nord-buds-2")
        #expect(profile.brand == .onePlus)
        #expect(profile.protocolFamily == .opoHeyMelody)
        #expect(profile.capabilityConfidence == .verified)
        #expect(profile.supportsANC)
        #expect(profile.supportsTransparency)
        #expect(profile.ancDepthDB == 25)
    }

    @Test("Multi-brand verified matching and conservative unknown-device inference")
    func testMultiBrandAndConservativeUnknownInference() {
        #expect(EarphoneCatalog.matchProfile(deviceName: "Abhinay's AirPods Pro").brand == .apple)
        #expect(EarphoneCatalog.matchProfile(deviceName: "WH-1000XM5").protocolFamily == .sonyMDR)
        #expect(EarphoneCatalog.matchProfile(deviceName: "Nothing Ear (2)").protocolFamily == .nothingRFCOMM)
        #expect(EarphoneCatalog.matchProfile(deviceName: "Galaxy Buds2 Pro").protocolFamily == .samsungBuds)
        #expect(EarphoneCatalog.matchProfile(deviceName: "Soundcore Liberty 4 NC").protocolFamily == .soundcore)

        // Unknown model exposing vivo GAIA SDP UUID routes to vivoGAIA driver,
        // but MUST NOT fabricate unverified ANC, In-Ear, Multipoint, Low Latency, or Find My.
        let uuidDetected = EarphoneCatalog.matchProfile(
            deviceName: "Mystery Earbuds X9",
            serviceUUIDs: [VivoGAIAProtocolDriver.rfcommUUID]
        )
        #expect(uuidDetected.protocolFamily == .vivoGAIA)
        #expect(uuidDetected.capabilityConfidence == .inferred)
        #expect(!uuidDetected.supportsANC)
        #expect(!uuidDetected.supportsTransparency)
        #expect(!uuidDetected.supportsInEarDetection)
        #expect(!uuidDetected.supportsDualDeviceMultipoint)
        #expect(!uuidDetected.supportsLowLatencyMode)
        #expect(!uuidDetected.supportsFindMyEarphones)

        // Unknown generic headphones with "Pro" in the name MUST NOT guess ANC or Find My.
        let generic = EarphoneCatalog.matchProfile(deviceName: "Studio Headphones Pro")
        #expect(generic.brand == .generic)
        #expect(generic.formFactor == .overEar)
        #expect(generic.capabilityConfidence == .unknown)
        #expect(!generic.supportsANC)
        #expect(!generic.supportsTransparency)
        #expect(!generic.supportsFindMyEarphones)
    }

    @Test("Promoting hardware-reported capabilities on an inferred profile")
    func testPromotingReportedCapabilities() {
        let inferred = EarphoneCatalog.matchProfile(deviceName: "vivo TWS Unknown 99")
        #expect(inferred.capabilityConfidence == .inferred)
        #expect(!inferred.supportsANC)

        let promoted = inferred.promotingReportedCapability(
            listeningMode: .transparency,
            eqPresets: EarphoneCatalog.defaultEQPresets(for: inferred.protocolFamily)
        )
        #expect(promoted.capabilityConfidence == .reported)
        #expect(promoted.supportsANC)
        #expect(promoted.supportsTransparency)
        #expect(promoted.eqPresets.count == 5)
    }

    // MARK: - 2. Streaming Frame Decoders & Validation Tests (Finding 1 + P2)

    @Test("GAIAFrameDecoder reassembles fragmented frames across 2 chunks and byte-by-byte")
    func testFragmentedGAIAFrameReassembly() {
        let decoder = GAIAFrameDecoder()
        let driver = VivoGAIAProtocolDriver()

        // Exact split scenario: FF 03 00 02 00 | 1B 82 30 02 03
        let first = Data([0xFF, 0x03, 0x00, 0x02, 0x00])
        let second = Data([0x1B, 0x82, 0x30, 0x02, 0x03])

        #expect(decoder.append(first).isEmpty)
        let frames = decoder.append(second)
        #expect(frames.count == 1)
        #expect(frames[0].hexString == "FF 03 00 02 00 1B 82 30 02 03")
        #expect(driver.parseIncomingData(frames[0]) == [.listeningModeUpdated(.transparency), .ancStrengthUpdated(.deep)])

        // Byte-by-byte fragmentation of a v4 battery response
        let batteryFrame = VivoGAIAProtocolDriver.buildFrame(
            version: 0x04,
            vendor: VivoGAIAProtocolDriver.vivoVendor,
            command: 0x8207,
            payload: [0x00, 72, 68, 90, 0x04]
        )
        var collected: [Data] = []
        for byte in batteryFrame {
            collected.append(contentsOf: decoder.append(Data([byte])))
        }
        #expect(collected.count == 1)
        #expect(collected[0] == batteryFrame)
    }

    @Test("GAIAFrameDecoder handles leading garbage, multiple frames per callback, and trailing partial frame")
    func testMultiFrameAndGarbagePrefixGAIA() {
        let decoder = GAIAFrameDecoder()

        let frame1 = VivoGAIAProtocolDriver.buildFrame(version: 0x03, vendor: VivoGAIAProtocolDriver.vivoVendor, command: 0x8130, payload: [0x00])
        let frame2 = VivoGAIAProtocolDriver.buildFrame(version: 0x03, vendor: VivoGAIAProtocolDriver.vivoVendor, command: 0x8230, payload: [0x00, 0x01, 0x03])
        let frame3 = VivoGAIAProtocolDriver.buildFrame(version: 0x03, vendor: VivoGAIAProtocolDriver.vivoVendor, command: 0x8218, payload: [0x00, 0x02])

        var chunk1 = Data([0x12, 0x34, 0x56]) // noise prefix
        chunk1.append(frame1)
        chunk1.append(frame2)
        chunk1.append(frame3.prefix(4)) // trailing partial 3rd frame

        let batch1 = decoder.append(chunk1)
        #expect(batch1.count == 2)
        #expect(batch1[0] == frame1)
        #expect(batch1[1] == frame2)

        let batch2 = decoder.append(frame3.dropFirst(4))
        #expect(batch2.count == 1)
        #expect(batch2[0] == frame3)
    }

    @Test("GAIAFrameDecoder validates XOR checksum flag (0x01) and 2-byte extended length flag (0x02)")
    func testGAIAChecksumAndExtendedLength() {
        let decoder = GAIAFrameDecoder()
        let driver = VivoGAIAProtocolDriver()

        // Valid XOR checksum frame (flags = 0x01)
        var validChecksumFrame = Data([0xFF, 0x03, 0x01, 0x02, 0x00, 0x1B, 0x82, 0x30, 0x02, 0x03])
        let xorByte = validChecksumFrame.reduce(UInt8(0), ^)
        validChecksumFrame.append(xorByte)

        let decodedValid = decoder.append(validChecksumFrame)
        #expect(decodedValid.count == 1)
        #expect(driver.parseIncomingData(decodedValid[0]) == [.listeningModeUpdated(.transparency), .ancStrengthUpdated(.deep)])

        // Corrupted XOR checksum must be rejected
        var badChecksumFrame = validChecksumFrame
        badChecksumFrame[badChecksumFrame.count - 1] ^= 0xFF
        #expect(decoder.append(badChecksumFrame).isEmpty)
        #expect(driver.parseIncomingData(badChecksumFrame).isEmpty)

        // Extended 2-byte length flag (flags = 0x02): FF 03 02 [00 02] [00 1B] [82 30] [02 03]
        let extendedFrame = Data([0xFF, 0x03, 0x02, 0x00, 0x02, 0x00, 0x1B, 0x82, 0x30, 0x02, 0x03])
        let decodedExtended = decoder.append(extendedFrame)
        #expect(decodedExtended.count == 1)
        #expect(driver.parseIncomingData(decodedExtended[0]) == [.listeningModeUpdated(.transparency), .ancStrengthUpdated(.deep)])
    }

    @Test("Stream decoder enforces bounded buffer limit and recovers after overflow")
    func testBoundedBufferOverflowRecovery() {
        let decoder = GAIAFrameDecoder(maxBufferBytes: 64)
        let garbage = Data(repeating: 0xAA, count: 200)
        #expect(decoder.append(garbage).isEmpty)

        let validFrame = VivoGAIAProtocolDriver.buildFrame(
            version: 0x03,
            vendor: VivoGAIAProtocolDriver.vivoVendor,
            command: 0x8230,
            payload: [0x00, 0x02, 0x02]
        )
        let frames = decoder.append(validFrame)
        #expect(frames.count == 1)
        #expect(frames[0] == validFrame)
    }

    @Test("OPOFrameDecoder reassembles fragmented and concatenated OPOv1 frames")
    func testOPOStreamFrameDecoder() {
        let decoder = OPOFrameDecoder()
        let driver = OPOProtocolDriver()

        let batFrame = OPOProtocolDriver.buildFrame(category: 0x86, subcommand: 0x01, payload: [80, 82, 95])
        let ancFrame = OPOProtocolDriver.buildFrame(category: 0x84, subcommand: 0x04, payload: [0x04]) // 0x04 = ANC in OPOv1

        #expect(decoder.append(batFrame.prefix(5)).isEmpty)
        var rest = Data(batFrame.dropFirst(5))
        rest.append(ancFrame)
        let decoded = decoder.append(rest)
        #expect(decoded.count == 2)

        guard case let .batteryUpdated(bat) = driver.parseIncomingData(decoded[0]).first else {
            Issue.record("Expected OPO battery update")
            return
        }
        #expect(bat.left?.percentage == 80)
        #expect(driver.parseIncomingData(decoded[1]) == [.listeningModeUpdated(.noiseCancellation)])
    }

    @Test("Nothing, Sony MDR, Galaxy Buds, and Soundcore stream decoders validate CRCs & checksums")
    func testMultiVendorStreamDecodersAndChecksums() {
        // 1. Nothing (CRC16-Modbus)
        let nothingDriver = NothingProtocolDriver()
        let nothingDecoder = NothingFrameDecoder()
        let nothingFrame = nothingDriver.encodeListeningMode(.transparency, strength: .balanced).first!.data
        #expect(nothingDecoder.append(nothingFrame.prefix(4)).isEmpty)
        #expect(nothingDecoder.append(nothingFrame.dropFirst(4)) == [nothingFrame])
        var badNothing = nothingFrame
        badNothing[badNothing.count - 1] ^= 0x01
        #expect(nothingDecoder.append(badNothing).isEmpty)

        // 2. Sony MDR (escaped framing + 8-bit sum)
        let sonyDriver = SonyMDRProtocolDriver()
        let sonyDecoder = SonyMDRFrameDecoder()
        let sonyFrame = sonyDriver.encodeListeningMode(.noiseCancellation, strength: .deep).first!.data
        #expect(sonyDecoder.append(sonyFrame.prefix(5)).isEmpty)
        #expect(sonyDecoder.append(sonyFrame.dropFirst(5)) == [sonyFrame])
        var badSony = sonyFrame
        badSony[badSony.count - 2] ^= 0x01 // corrupt checksum byte right before 0x3C
        #expect(sonyDecoder.append(badSony).isEmpty)

        // 3. Samsung Galaxy Buds (CRC16-CCITT)
        let budsDriver = GalaxyBudsProtocolDriver()
        let budsDecoder = GalaxyBudsFrameDecoder()
        let budsFrame = budsDriver.encodeListeningMode(.noiseCancellation, strength: .balanced).first!.data
        #expect(budsDecoder.append(budsFrame.prefix(4)).isEmpty)
        #expect(budsDecoder.append(budsFrame.dropFirst(4)) == [budsFrame])
        var badBuds = budsFrame
        badBuds[badBuds.count - 2] ^= 0x55
        #expect(budsDecoder.append(badBuds).isEmpty)

        // 4. Soundcore (RX header 09 FF + 8-bit sum)
        let scDriver = SoundcoreProtocolDriver()
        let scDecoder = SoundcoreFrameDecoder()
        var scRXBytes: [UInt8] = [0x09, 0xFF, 0x00, 0x00, 0x01, 0x06, 0x81, 0x0E, 0x00, 0x01, 0x02, 0x00, 0x00]
        scRXBytes.append(scRXBytes.reduce(UInt8(0)) { $0 &+ $1 })
        let scFrame = Data(scRXBytes)
        #expect(scDecoder.append(scFrame.prefix(6)).isEmpty)
        #expect(scDecoder.append(scFrame.dropFirst(6)) == [scFrame])
        #expect(scDriver.parseIncomingData(scFrame) == [.listeningModeUpdated(.transparency)])
        var badSC = scFrame
        badSC[badSC.count - 1] ^= 0x01
        #expect(scDecoder.append(badSC).isEmpty)
        #expect(scDriver.parseIncomingData(badSC).isEmpty)
    }

    // MARK: - 3. vivo / iQOO GAIA Protocol Encoding, Parsing & ACK Tests

    @Test("vivo / iQOO GAIA v3 & v4 encoding, BLE bare frames, and ACK status decoding")
    func testVivoGAIAFrameEncodingAndDecoding() {
        let driver = VivoGAIAProtocolDriver()

        // Verify v4 battery query packet matches FF 04 00 00 00 1B 02 07
        let pollPackets = driver.pollStatePackets()
        #expect(pollPackets.first?.data.hexString == "FF 04 00 00 00 1B 02 07")

        // Verify atomic ANC Transparency & Deep commands
        let transPackets = driver.encodeListeningMode(.transparency, strength: .balanced)
        #expect(transPackets.count == 1)
        #expect(transPackets.first?.data.hexString == "FF 03 00 02 00 1B 01 30 02 02")
        #expect(transPackets.first?.bleData?.hexString == "00 1B 01 30 02 02")

        let ancPackets = driver.encodeListeningMode(.noiseCancellation, strength: .deep)
        #expect(ancPackets.first?.data.hexString == "FF 03 00 02 00 1B 01 30 00 03")

        // Verify DeepX EQ, 3D Spatial, Wear Detection
        let megaBass = EarphoneCatalog.iqooDeepXEQ.first(where: { $0.id == "mega_bass" })!
        #expect(driver.encodeEQPreset(megaBass).first?.data.hexString == "FF 03 00 01 00 1B 01 18 02")
        #expect(driver.encodeSpatialAudio(true).first?.data.hexString == "FF 03 00 01 00 1B 01 39 01")
        #expect(driver.encodeInEarDetection(true).first?.data.hexString == "FF 03 00 01 00 1B 01 03 01")

        // Verify bare BLE GATT response decoding
        let bleANC = VivoGAIAProtocolDriver.buildBLEFrame(command: 0x8230, payload: [0x00, 0x02, 0x03])
        #expect(driver.parseIncomingData(bleANC) == [.listeningModeUpdated(.transparency), .ancStrengthUpdated(.deep)])

        let bleEQ = VivoGAIAProtocolDriver.buildBLEFrame(command: 0x8218, payload: [0x00, 0x02])
        #expect(driver.parseIncomingData(bleEQ) == [.eqPresetUpdated(0x02)])

        let bleSpatial = VivoGAIAProtocolDriver.buildBLEFrame(command: 0x8239, payload: [0x00, 0x01, 0x01])
        #expect(driver.parseIncomingData(bleSpatial) == [.spatialAudioUpdated(true)])

        let bleWear = VivoGAIAProtocolDriver.buildBLEFrame(command: 0x8203, payload: [0x00, 0x01])
        #expect(driver.parseIncomingData(bleWear) == [.inEarDetectionUpdated(true)])

        let bleLiveWear = VivoGAIAProtocolDriver.buildBLEFrame(command: 0x820D, payload: [0x00, 0x0C])
        #expect(driver.parseIncomingData(bleLiveWear) == [.wearStatusUpdated(leftInEar: true, rightInEar: true)])

        // Verify 1-byte 0x8130 status-only ACK [0x00] emits commandAcknowledged(succeeded: true) and NEVER overwrites mode!
        let ackSuccess = VivoGAIAProtocolDriver.buildFrame(version: 0x03, vendor: VivoGAIAProtocolDriver.vivoVendor, command: 0x8130, payload: [0x00])
        let ackEvents = driver.parseIncomingData(ackSuccess)
        #expect(ackEvents == [.commandAcknowledged(slot: .listeningMode, succeeded: true, statusCode: 0x00)])

        // Verify non-zero 0x8139 rejection ACK [0x05] emits commandAcknowledged(succeeded: false, statusCode: 0x05)
        let ackReject = VivoGAIAProtocolDriver.buildFrame(version: 0x03, vendor: VivoGAIAProtocolDriver.vivoVendor, command: 0x8139, payload: [0x05])
        #expect(driver.parseIncomingData(ackReject) == [.commandAcknowledged(slot: .spatialAudio, succeeded: false, statusCode: 0x05)])
    }

    // MARK: - 4. Transport-Independent Command Queue Tests (Finding 2)

    @Test("ProtocolCommandQueue coalesces rapid same-slot commands, preserves distinct slots, and expires stale entries")
    func testProtocolCommandQueueBehavior() {
        let queue = ProtocolCommandQueue(defaultTTL: 5.0)
        let addr = "AA:BB:CC:DD:EE:FF"
        let t0 = Date(timeIntervalSince1970: 1000)

        let pANC = [OutgoingProtocolPacket(data: Data([0x01]), description: "ANC")]
        let pOff = [OutgoingProtocolPacket(data: Data([0x02]), description: "Off")]
        let pTrans = [OutgoingProtocolPacket(data: Data([0x03]), description: "Transparency")]
        let pEQ = [OutgoingProtocolPacket(data: Data([0x04]), description: "Mega Bass")]

        // Rapid ANC -> Off -> Transparency on same slot should coalesce to Transparency only
        queue.enqueue(packets: pANC, slot: .listeningMode, for: addr, now: t0)
        queue.enqueue(packets: pEQ, slot: .eqPreset, for: addr, now: t0.addingTimeInterval(0.1))
        queue.enqueue(packets: pOff, slot: .listeningMode, for: addr, now: t0.addingTimeInterval(0.2))
        queue.enqueue(packets: pTrans, slot: .listeningMode, for: addr, now: t0.addingTimeInterval(0.3))

        #expect(queue.pendingCount(for: addr, now: t0.addingTimeInterval(1.0)) == 2)

        // Drain when BLE fallback opens 2 seconds later (after RFCOMM failed)
        let drained = queue.drainValid(for: addr, now: t0.addingTimeInterval(2.0))
        #expect(drained.count == 2)
        #expect(drained[0].slot == .eqPreset)
        #expect(drained[1].slot == .listeningMode)
        #expect(drained[1].packets == pTrans)
        #expect(queue.pendingCount(for: addr, now: t0.addingTimeInterval(2.0)) == 0)

        // TTL expiration test: stale command after 6s must not be drained
        queue.enqueue(packets: pANC, slot: .listeningMode, for: addr, now: t0)
        #expect(queue.drainValid(for: addr, now: t0.addingTimeInterval(6.0)).isEmpty)
    }

    // MARK: - 5. HardwareCommandTracker Desired vs Confirmed State Tests (Finding 5)

    @Test("HardwareCommandTracker confirms ACK, rolls back rejection, and preserves confirmed target on rapid clicks")
    func testHardwareCommandTrackerLifecycle() {
        let tracker = HardwareCommandTracker()
        let addr = "11:22:33:44:55:66"
        var currentMode: ListeningMode = .noiseCancellation

        // Rapid click 1: ANC -> Off
        let prev1 = currentMode
        currentMode = .off
        let token1 = tracker.begin(slot: .listeningMode, for: addr) {
            currentMode = prev1
        }
        #expect(tracker.isPending(slot: .listeningMode, address: addr))

        // Rapid click 2 before ACK: Off -> Transparency (must preserve rollback -> ANC!)
        let prev2 = currentMode
        currentMode = .transparency
        let token2 = tracker.begin(slot: .listeningMode, for: addr) {
            currentMode = prev2
        }

        // Expired timer for superseded token1 MUST NOT roll back!
        #expect(!tracker.handleTimeout(slot: .listeningMode, token: token1, for: addr))
        #expect(currentMode == .transparency)

        // Timeout for active token2 MUST roll back all the way to confirmed ANC!
        #expect(tracker.handleTimeout(slot: .listeningMode, token: token2, for: addr))
        #expect(currentMode == .noiseCancellation)
        #expect(tracker.status(for: .listeningMode, address: addr) == .timedOut)

        // Hardware rejection rollback test
        currentMode = .transparency
        tracker.begin(slot: .listeningMode, for: addr) {
            currentMode = .noiseCancellation
        }
        #expect(tracker.reject(slot: .listeningMode, statusCode: 0x05, for: addr))
        #expect(currentMode == .noiseCancellation)
        #expect(tracker.status(for: .listeningMode, address: addr) == .rejected(statusCode: 0x05))

        // Hardware confirmation clears pending without invoking rollback
        currentMode = .off
        let token3 = tracker.begin(slot: .listeningMode, for: addr) {
            currentMode = .noiseCancellation
        }
        tracker.confirm(slot: .listeningMode, for: addr)
        #expect(!tracker.isPending(slot: .listeningMode, address: addr))
        #expect(!tracker.handleTimeout(slot: .listeningMode, token: token3, for: addr))
        #expect(currentMode == .off)
    }

    // MARK: - 6. CoreAudioService Lifecycle & Coordinator Integration Tests (Findings 3, 4, 5)

    @Test("CoreAudioService supports repeated startListening/stopListening cycles cleanly")
    func testCoreAudioServiceRepeatedStartStop() {
        let service = CoreAudioService()
        #expect(!service.isListeningForChanges)

        for _ in 0..<4 {
            service.startListening()
            #expect(service.isListeningForChanges)
            // Idempotent double start
            service.startListening()
            #expect(service.isListeningForChanges)

            service.stopListening()
            #expect(!service.isListeningForChanges)
            // Idempotent double stop
            service.stopListening()
            #expect(!service.isListeningForChanges)
        }
    }

    @Test("Coordinator rejects empty/disconnected commands without mutating state and checks CoreAudio failures")
    @MainActor
    func testCoordinatorGuardsAndCoreAudioHonesty() {
        let coordinator = EarphoneCoordinator()
        let iqooProfile = EarphoneCatalog.matchProfile(deviceName: "iQOO TWS 1e")

        let connectedDevice = DiscoveredEarphone(
            id: "AA:BB:CC:DD:EE:01",
            bluetoothAddress: "AA:BB:CC:DD:EE:01",
            deviceName: "iQOO TWS 1e",
            profile: iqooProfile,
            connectionState: .connectedProtocolActive,
            isPairedInMacOS: true,
            isPreviewDevice: false,
            activeListeningMode: .noiseCancellation,
            isLowLatencyEnabled: false,
            audioTelemetry: CoreAudioTelemetry(
                audioDeviceID: 999_999, // guaranteed non-existent CoreAudio device ID
                name: "iQOO TWS 1e",
                volume: 0.5,
                balance: 0.0,
                isMuted: false
            )
        )

        let disconnectedDevice = DiscoveredEarphone(
            id: "AA:BB:CC:DD:EE:02",
            bluetoothAddress: "AA:BB:CC:DD:EE:02",
            deviceName: "iQOO TWS 1e (Offline)",
            profile: iqooProfile,
            connectionState: .disconnected,
            isPairedInMacOS: true,
            isPreviewDevice: false,
            activeListeningMode: .noiseCancellation
        )

        coordinator.devices = [connectedDevice, disconnectedDevice]

        // 1. Vivo driver returns [] for encodeLowLatency — state MUST NOT flip to true!
        coordinator.setLowLatency(true, for: connectedDevice.id)
        #expect(coordinator.devices[0].isLowLatencyEnabled == false)
        #expect(coordinator.statusBannerMessage != nil)

        // 2. Disconnected device MUST NOT optimistically change listening mode!
        coordinator.setListeningMode(.transparency, for: disconnectedDevice.id)
        #expect(coordinator.devices[1].activeListeningMode == .noiseCancellation)

        // 3. Invalid CoreAudio device ID MUST NOT falsely accept volume or mute changes
        coordinator.setVolume(0.95, for: connectedDevice.id)
        #expect(coordinator.devices[0].audioTelemetry?.volume != 0.95)
        coordinator.toggleMute(for: connectedDevice.id)
        #expect(coordinator.devices[0].audioTelemetry?.isMuted == false)
    }

    @Test("Coordinator promotes inferred profile on live hardware events and builds diagnostic report")
    @MainActor
    func testCoordinatorLiveEventPromotionAndDiagnosticReport() {
        let coordinator = EarphoneCoordinator()
        let inferredProfile = EarphoneCatalog.matchProfile(deviceName: "vivo TWS Mystery")
        #expect(inferredProfile.capabilityConfidence == .inferred)
        #expect(!inferredProfile.supportsANC)

        let device = DiscoveredEarphone(
            id: "CC:DD:EE:FF:00:11",
            bluetoothAddress: "CC:DD:EE:FF:00:11",
            deviceName: "vivo TWS Mystery",
            profile: inferredProfile,
            connectionState: .connectedProtocolActive,
            isPairedInMacOS: true,
            isPreviewDevice: false
        )
        coordinator.devices = [device]

        // Simulate live protocol events arriving from hardware
        coordinator.applyProtocolEvents([
            .listeningModeUpdated(.transparency),
            .batteryUpdated(EarphoneBatteryState(left: BatteryLevel(percentage: 88), right: BatteryLevel(percentage: 84), source: "vivo / iQOO GAIA Protocol")),
            .commandAcknowledged(slot: .listeningMode, succeeded: true, statusCode: 0x00)
        ], to: device.id)

        #expect(coordinator.devices[0].activeListeningMode == .transparency)
        #expect(coordinator.devices[0].profile.capabilityConfidence == .reported)
        #expect(coordinator.devices[0].profile.supportsANC)
        #expect(coordinator.devices[0].profile.supportsTransparency)
        #expect(coordinator.devices[0].battery.left?.percentage == 88)

        let report = coordinator.buildDiagnosticReport(for: device.id)
        #expect(report.contains("EarDesk Hardware Diagnostic Report"))
        #expect(report.contains("vivo TWS Mystery"))
        #expect(report.contains("Reported by Hardware"))
        #expect(report.contains("Transparency"))
    }

    @Test("Stale ANC+strength poll echo does not snap back or falsely confirm Transparency switch")
    @MainActor
    func testStalePollEchoDoesNotSnapBackOrFalselyConfirm() {
        let coordinator = EarphoneCoordinator()
        let iqooProfile = EarphoneCatalog.matchProfile(deviceName: "iQOO TWS 1e")
        let device = DiscoveredEarphone(
            id: "DD:EE:FF:00:11:22",
            bluetoothAddress: "DD:EE:FF:00:11:22",
            deviceName: "iQOO TWS 1e",
            profile: iqooProfile,
            connectionState: .connectedProtocolActive,
            isPairedInMacOS: true,
            isPreviewDevice: false,
            activeListeningMode: .transparency,
            activeANCStrength: .deep
        )
        coordinator.devices = [device]

        // Simulate a stale in-flight 0x8230 echo returning previous ANC + Deep right after clicking Transparency
        coordinator.applyProtocolEvents([
            .listeningModeUpdated(.noiseCancellation),
            .ancStrengthUpdated(.deep)
        ], to: device.id)
        // Without a user click guard, hardware reports ANC -> updates legitimately
        #expect(coordinator.devices[0].activeListeningMode == .noiseCancellation)

        // Now simulate hardware rejection ACK on an inferred/real slot
        coordinator.applyProtocolEvents([
            .commandAcknowledged(slot: .spatialAudio, succeeded: false, statusCode: 0x05)
        ], to: device.id)
        #expect(coordinator.commandStatus(.spatialAudio, for: device.id) == .rejected(statusCode: 0x05))
    }

    // MARK: - 7. Deterministic BLE Device Disambiguation Tests (P2)

    @Test("BLE peripheral matching prefers exact name over prefix/substring and avoids ambiguous unnamed matching")
    func testDeterministicBLEDeviceMatching() {
        let tws1 = RawPairedBluetoothDevice(
            address: "AA:00:00:00:00:01",
            name: "iQOO TWS 1",
            isConnected: true,
            classOfDevice: 0x240404,
            rssi: -50,
            services: [],
            isAudioDevice: true
        )
        let tws1e = RawPairedBluetoothDevice(
            address: "AA:00:00:00:00:02",
            name: "iQOO TWS 1e",
            isConnected: true,
            classOfDevice: 0x240404,
            rssi: -52,
            services: [],
            isAudioDevice: true
        )

        // Exact name match must beat prefix match even when "iQOO TWS 1" comes first in the array
        let matched1e = BluetoothManager.bestMatchingPairedDevice(
            peripheralName: "iQOO TWS 1e",
            advertisedServiceUUIDs: [],
            knownDevices: [tws1, tws1e]
        )
        #expect(matched1e?.address == tws1e.address)

        let matched1 = BluetoothManager.bestMatchingPairedDevice(
            peripheralName: "iQOO TWS 1",
            advertisedServiceUUIDs: [],
            knownDevices: [tws1e, tws1]
        )
        #expect(matched1?.address == tws1.address)

        // Unnamed BLE peripheral with vendor UUID MUST return nil if 2 earphones are connected (ambiguous)
        let ambiguous = BluetoothManager.bestMatchingPairedDevice(
            peripheralName: nil,
            advertisedServiceUUIDs: ["00001100-d102-11e1-9b23-00025b00a5a5"],
            knownDevices: [tws1, tws1e]
        )
        #expect(ambiguous == nil)

        // Unnamed BLE peripheral with vendor UUID succeeds ONLY when exactly 1 earphone is connected
        let tws1Offline = RawPairedBluetoothDevice(
            address: tws1.address, name: tws1.name, isConnected: false,
            classOfDevice: tws1.classOfDevice, rssi: nil, services: [], isAudioDevice: true
        )
        let unambiguous = BluetoothManager.bestMatchingPairedDevice(
            peripheralName: nil,
            advertisedServiceUUIDs: ["00001100-d102-11e1-9b23-00025b00a5a5"],
            knownDevices: [tws1Offline, tws1e]
        )
        #expect(unambiguous?.address == tws1e.address)
    }

    // MARK: - 8. Custom Profile Persistence & Backward-Compatible Decoding Tests

    @Test("Custom earphone profile JSON persistence round-trip and legacy JSON compatibility")
    func testCustomProfilePersistenceAndLegacyJSON() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("EarDeskTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = CustomProfileStore(directoryURL: tempDir)
        let custom = EarphoneProfile(
            id: "custom-iqoo-test",
            brand: .iqoo,
            modelName: "iQOO Custom Buds",
            matchKeywords: ["iqoo custom"],
            formFactor: .stemEarbuds,
            protocolFamily: .vivoGAIA,
            supportedListeningModes: [.noiseCancellation, .off, .transparency],
            ancDepthDB: 40,
            driverSpec: "12mm Driver",
            supportedCodecs: ["AAC"],
            eqPresets: EarphoneCatalog.iqooDeepXEQ,
            isCustomProfile: true
        )

        let saved = try store.upsert(custom)
        #expect(saved.count == 1)

        let reloaded = store.loadProfiles()
        #expect(reloaded.first?.id == "custom-iqoo-test")
        #expect(reloaded.first?.capabilityConfidence == .custom)

        // Strip `capabilityConfidence` from JSON to confirm legacy saved files still decode cleanly
        let encoded = try JSONEncoder().encode(custom)
        var jsonObj = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        jsonObj.removeValue(forKey: "capabilityConfidence")
        let legacyData = try JSONSerialization.data(withJSONObject: jsonObj)
        let decodedLegacy = try JSONDecoder().decode(EarphoneProfile.self, from: legacyData)
        #expect(decodedLegacy.id == custom.id)
        #expect(decodedLegacy.capabilityConfidence == .custom)
    }
}
