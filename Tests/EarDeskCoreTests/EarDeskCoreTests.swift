import Foundation
import Testing
@testable import EarDeskCore

@Suite("EarDesk Core Protocol & Catalog Tests")
struct EarDeskCoreTests {

    // MARK: - Catalog & Matcher Tests

    @Test("iQOO TWS 1e catalog match and full capabilities")
    func testIQOOTWS1eCatalogMatchAndCapabilities() {
        let profile = EarphoneCatalog.matchProfile(deviceName: "iQOO TWS 1e")
        #expect(profile.id == "iqoo-tws-1e")
        #expect(profile.brand == .iqoo)
        #expect(profile.protocolFamily == .vivoGAIA)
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
    }

    @Test("OnePlus Nord Buds 2 catalog match")
    func testOnePlusNordBuds2CatalogMatch() {
        let profile = EarphoneCatalog.matchProfile(deviceName: "OnePlus Nord Buds 2")
        #expect(profile.id == "oneplus-nord-buds-2")
        #expect(profile.brand == .onePlus)
        #expect(profile.protocolFamily == .opoHeyMelody)
        #expect(profile.supportsANC)
        #expect(profile.supportsTransparency)
        #expect(profile.ancDepthDB == 25)
    }

    @Test("Multi-brand, UUID-based, and generic earphone matching")
    func testMultiBrandAndGenericMatching() {
        #expect(EarphoneCatalog.matchProfile(deviceName: "Abhinay's AirPods Pro").brand == .apple)
        #expect(EarphoneCatalog.matchProfile(deviceName: "WH-1000XM5").protocolFamily == .sonyMDR)
        #expect(EarphoneCatalog.matchProfile(deviceName: "Nothing Ear (2)").protocolFamily == .nothingRFCOMM)
        #expect(EarphoneCatalog.matchProfile(deviceName: "Galaxy Buds2 Pro").protocolFamily == .samsungBuds)
        #expect(EarphoneCatalog.matchProfile(deviceName: "Soundcore Liberty 4 NC").protocolFamily == .soundcore)

        // Unknown model exposing vivo GAIA SDP UUID should auto-route to vivo GAIA driver
        let uuidDetected = EarphoneCatalog.matchProfile(
            deviceName: "Mystery Earbuds X9",
            serviceUUIDs: [VivoGAIAProtocolDriver.rfcommUUID]
        )
        #expect(uuidDetected.protocolFamily == .vivoGAIA)

        // Totally unknown generic headphones
        let generic = EarphoneCatalog.matchProfile(deviceName: "Studio Headphones Pro")
        #expect(generic.brand == .generic)
        #expect(generic.formFactor == .overEar)
        #expect(generic.supportsANC)
    }

    // MARK: - vivo / iQOO GAIA Protocol Tests

    @Test("vivo / iQOO GAIA v3 & v4 binary framing and parsing")
    func testVivoGAIAFrameEncodingAndDecoding() {
        let driver = VivoGAIAProtocolDriver()

        // Verify v4 battery query packet matches FF 04 00 00 00 1B 02 07
        let pollPackets = driver.pollStatePackets()
        #expect(pollPackets.first?.data.hexString == "FF 04 00 00 00 1B 02 07")

        // Verify atomic ANC Transparency command (0x0130, payload [mode=0x02, reduceModel=0x02])
        let transPackets = driver.encodeListeningMode(.transparency, strength: .balanced)
        #expect(transPackets.count == 1)
        #expect(transPackets.first?.data.hexString == "FF 03 00 02 00 1B 01 30 02 02")
        #expect(transPackets.first?.bleData?.hexString == "00 1B 01 30 02 02")

        // Verify atomic ANC Deep command (0x0130, payload [mode=0x00, reduceModel=0x03])
        let ancPackets = driver.encodeListeningMode(.noiseCancellation, strength: .deep)
        #expect(ancPackets.count == 1)
        #expect(ancPackets.first?.data.hexString == "FF 03 00 02 00 1B 01 30 00 03")
        #expect(ancPackets.first?.bleData?.hexString == "00 1B 01 30 00 03")

        // Verify DeepX Sound Effect / EQ (0x0118): Mega Bass = 0x02
        let megaBass = EarphoneCatalog.iqooDeepXEQ.first(where: { $0.id == "mega_bass" })!
        let eqPackets = driver.encodeEQPreset(megaBass)
        #expect(eqPackets.first?.data.hexString == "FF 03 00 01 00 1B 01 18 02")
        #expect(eqPackets.first?.bleData?.hexString == "00 1B 01 18 02")

        // Verify 3D Panoramic / Spatial Audio (0x0139)
        let spatialPackets = driver.encodeSpatialAudio(true)
        #expect(spatialPackets.first?.data.hexString == "FF 03 00 01 00 1B 01 39 01")
        #expect(spatialPackets.first?.bleData?.hexString == "00 1B 01 39 01")

        // Verify In-Ear Wearing Detection (0x0103)
        let wearPackets = driver.encodeInEarDetection(true)
        #expect(wearPackets.first?.data.hexString == "FF 03 00 01 00 1B 01 03 01")
        #expect(wearPackets.first?.bleData?.hexString == "00 1B 01 03 01")

        // Verify bare BLE GATT response decoding for ANC (0x8230), EQ (0x8218), Spatial (0x8239), Wear (0x8203), Live Wear (0x820D)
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

        // Verify parsing battery response 0x8207 with status 0x00, L=85%, R=90%, Case=60%, Case charging (0x04)
        let batteryResp = VivoGAIAProtocolDriver.buildFrame(
            version: 0x04,
            vendor: VivoGAIAProtocolDriver.vivoVendor,
            command: 0x8207,
            payload: [0x00, 85, 90, 60, 0x04]
        )
        let events = driver.parseIncomingData(batteryResp)
        guard case let .batteryUpdated(bat) = events.first else {
            Issue.record("Expected batteryUpdated event")
            return
        }
        #expect(bat.left?.percentage == 85)
        #expect(bat.right?.percentage == 90)
        #expect(bat.chargingCase?.percentage == 60)
        #expect(bat.chargingCase?.isCharging == true)

        // Verify parsing ANC mode notification 0x8230 with status byte: [0x00, 0x02, 0x03] -> Transparency + Deep!
        let ancRespWithStatus = VivoGAIAProtocolDriver.buildFrame(
            version: 0x03,
            vendor: VivoGAIAProtocolDriver.vivoVendor,
            command: 0x8230,
            payload: [0x00, 0x02, 0x03]
        )
        #expect(driver.parseIncomingData(ancRespWithStatus) == [.listeningModeUpdated(.transparency), .ancStrengthUpdated(.deep)])

        // Verify parsing 0x8230 Off response [0x00, 0x01, 0x03] -> Off (NOT ANC!)
        let offRespWithStatus = VivoGAIAProtocolDriver.buildFrame(
            version: 0x03,
            vendor: VivoGAIAProtocolDriver.vivoVendor,
            command: 0x8230,
            payload: [0x00, 0x01, 0x03]
        )
        #expect(driver.parseIncomingData(offRespWithStatus) == [.listeningModeUpdated(.off), .ancStrengthUpdated(.deep)])

        // Verify 1-byte 0x8130 status-only ACK [0x00] NEVER overwrites UI back to ANC!
        let ackOnly = VivoGAIAProtocolDriver.buildFrame(
            version: 0x03,
            vendor: VivoGAIAProtocolDriver.vivoVendor,
            command: 0x8130,
            payload: [0x00]
        )
        let ackEvents = driver.parseIncomingData(ackOnly)
        #expect(!ackEvents.contains(where: { if case .listeningModeUpdated = $0 { return true }; return false }))

        // Verify 2-byte statusless 0x8230 [0x02, 0x03] -> Transparency + Deep
        let twoByteStatusless = VivoGAIAProtocolDriver.buildFrame(
            version: 0x03,
            vendor: VivoGAIAProtocolDriver.vivoVendor,
            command: 0x8230,
            payload: [0x02, 0x03]
        )
        #expect(driver.parseIncomingData(twoByteStatusless) == [.listeningModeUpdated(.transparency), .ancStrengthUpdated(.deep)])

        // Verify 1-byte raw 0x8230 [0x02] -> Transparency
        let ancRespRaw = VivoGAIAProtocolDriver.buildFrame(
            version: 0x03,
            vendor: VivoGAIAProtocolDriver.vivoVendor,
            command: 0x8230,
            payload: [0x02]
        )
        #expect(driver.parseIncomingData(ancRespRaw) == [.listeningModeUpdated(.transparency)])
    }

    // MARK: - OnePlus / OPPO OPOv1 Protocol Tests

    @Test("OnePlus / OPPO OPOv1 BLE GATT handshake, ANC, and battery decoding")
    func testOPOProtocolEncodingAndDecoding() {
        let driver = OPOProtocolDriver()

        let handshake = driver.handshakePackets()
        #expect(handshake.count == 4)
        #expect(handshake[0].data.hexString == "AA 07 00 00 00 01 23 00 00 12")
        #expect(handshake[0].requiresBLEWriteWithoutResponse)

        let ancPackets = driver.encodeListeningMode(.noiseCancellation, strength: .deep)
        #expect(ancPackets.first?.data[0] == 0xAA)
        #expect(ancPackets.first?.data[4] == 0x04)
        #expect(ancPackets.first?.data[5] == 0x04)

        // Parse battery response category 0x86 (0x06 | 0x80)
        let batFrame = OPOProtocolDriver.buildFrame(category: 0x86, subcommand: 0x01, payload: [75, 80, 95])
        let events = driver.parseIncomingData(batFrame)
        guard case let .batteryUpdated(bat) = events.first else {
            Issue.record("Expected OPO batteryUpdated")
            return
        }
        #expect(bat.left?.percentage == 75)
        #expect(bat.right?.percentage == 80)
        #expect(bat.chargingCase?.percentage == 95)
    }

    // MARK: - Nothing, Sony, Samsung, Soundcore Framing Tests

    @Test("Nothing, Sony MDR, Samsung Galaxy Buds, and Soundcore packet framing")
    func testOtherVendorProtocols() {
        let nothing = NothingProtocolDriver()
        let nothingANC = nothing.encodeListeningMode(.transparency, strength: .balanced)
        #expect(nothingANC.first?.data[0] == 0x55)
        #expect(nothingANC.first?.data[1] == 0x60)

        let sony = SonyMDRProtocolDriver()
        let sonyNC = sony.encodeListeningMode(.noiseCancellation, strength: .deep)
        #expect(sonyNC.first?.data.first == 0x3E)
        #expect(sonyNC.first?.data.last == 0x3C)

        let buds = GalaxyBudsProtocolDriver()
        let budsANC = buds.encodeListeningMode(.noiseCancellation, strength: .balanced)
        #expect(budsANC.first?.data.first == 0xFD)
        #expect(budsANC.first?.data.last == 0xDD)

        let sc = SoundcoreProtocolDriver()
        let scANC = sc.encodeListeningMode(.transparency, strength: .balanced)
        #expect(scANC.first?.data[0] == 0x08)
        #expect(scANC.first?.data[1] == 0xEE)
    }

    // MARK: - Custom Profile Store Tests

    @Test("Custom earphone profile JSON persistence round-trip")
    func testCustomProfilePersistence() throws {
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

        let matched = EarphoneCatalog.matchProfile(deviceName: "iQOO Custom Buds", customProfiles: reloaded)
        #expect(matched.id == "custom-iqoo-test")
    }
}
