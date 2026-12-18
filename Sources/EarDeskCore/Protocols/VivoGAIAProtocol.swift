import Foundation

/// Protocol driver for vivo & iQOO TWS earbuds (including iQOO TWS 1e, TWS 1, TWS 2, vivo TWS 3e/3/4).
///
/// Verified dual-transport framing (`TWS-Pods-PC` & `vivopods-mac`):
/// - Classic Bluetooth RFCOMM (`00000837-d102-11e1-9b23-00025b00a5a5`, SDP "GAIA"):
///   `[0xFF] [VER] [FLAGS] [LEN] [VENDOR_HI] [VENDOR_LO] [CMD_HI] [CMD_LO] [PAYLOAD...]`
/// - BLE GATT (`00001100-d102-11e1-9b23-00025b00a5a5`, Write `00001101`, Notify `00001102`):
///   Bare content frame without `FF VER FLAGS LEN`: `[VENDOR_HI] [VENDOR_LO] [CMD_HI] [CMD_LO] [PAYLOAD...]`
///
/// Verified vivo Vendor (`0x001B`) Command Map:
/// - `0x0300` (v4, vendor `0x000A`): Handshake
/// - `0x0202`–`0x0206` (v4, empty payload): Notification registration chain
/// - `0x0207` / `0x8207` (v4): Battery telemetry (Left, Right, Case, charging flags)
/// - `0x0130` / `0x0230` / `0x8130` / `0x8230` (v3): Noise Control (00 ANC, 01 Off, 02 Transparency + reduceModel suffix)
/// - `0x0118` / `0x0218` / `0x8118` / `0x8218` (v3): DeepX Sound Effects / EQ (00 Standard, 01 Clear Voice, 02 Mega Bass, 03 Clear High, 05 Audiobook)
/// - `0x0139` / `0x0239` / `0x8139` / `0x8239` (v3): 3D Panoramic / Spatial Audio (00 Off, 01 On; report `[00, state, ...]`)
/// - `0x0103` / `0x0203` / `0x8103` / `0x8203` (v3): In-Ear Wearing Detection master toggle (00 Off, 01 On)
/// - `0x020D` / `0x820D` (v3): Live Wear Sensor status (`bit2`=Left in ear, `bit3`=Right in ear)
/// - `0x021C` / `0x821C` (v3): Firmware version string
public struct VivoGAIAProtocolDriver: EarphoneProtocolDriver {
    public static let rfcommUUID = "00000837-d102-11e1-9b23-00025b00a5a5"
    public static let bleGAIAUUID = "00001100-d102-11e1-9b23-00025b00a5a5"
    public static let bleGAIACommandCharUUID = "00001101-d102-11e1-9b23-00025b00a5a5"
    public static let bleGAIAResponseCharUUID = "00001102-d102-11e1-9b23-00025b00a5a5"
    public static let preamble: UInt8 = 0xFF
    public static let qualcommVendor: UInt16 = 0x000A
    public static let vivoVendor: UInt16 = 0x001B

    public let family: ProtocolFamily = .vivoGAIA
    public let displayName: String = "vivo / iQOO GAIA Driver"
    public let rfcommServiceUUIDs: [String] = [VivoGAIAProtocolDriver.rfcommUUID]
    public let bleServiceUUIDs: [String] = [
        VivoGAIAProtocolDriver.bleGAIAUUID,
        VivoGAIAProtocolDriver.rfcommUUID,
        "0000180F-0000-1000-8000-00805F9B34FB"
    ]

    public init() {}

    /// Constructs a Classic RFCOMM GAIA v3 or v4 binary packet (`FF VER FLAGS LEN VENDOR CMD PAYLOAD`).
    public static func buildFrame(
        version: UInt8 = 0x03,
        flags: UInt8 = 0x00,
        vendor: UInt16 = vivoVendor,
        command: UInt16,
        payload: [UInt8] = []
    ) -> Data {
        var bytes: [UInt8] = [
            preamble,
            version,
            flags,
            UInt8(payload.count & 0xFF),
            UInt8((vendor >> 8) & 0xFF),
            UInt8(vendor & 0xFF),
            UInt8((command >> 8) & 0xFF),
            UInt8(command & 0xFF)
        ]
        bytes.append(contentsOf: payload)
        return Data(bytes)
    }

    /// Constructs a bare BLE GATT GAIA frame (`VENDOR CMD PAYLOAD`) without Classic RFCOMM framing.
    public static func buildBLEFrame(
        vendor: UInt16 = vivoVendor,
        command: UInt16,
        payload: [UInt8] = []
    ) -> Data {
        var bytes: [UInt8] = [
            UInt8((vendor >> 8) & 0xFF),
            UInt8(vendor & 0xFF),
            UInt8((command >> 8) & 0xFF),
            UInt8(command & 0xFF)
        ]
        bytes.append(contentsOf: payload)
        return Data(bytes)
    }

    private static func makePacket(
        version: UInt8 = 0x03,
        vendor: UInt16 = vivoVendor,
        command: UInt16,
        payload: [UInt8] = [],
        description: String,
        delayAfterSeconds: TimeInterval = 0.06
    ) -> OutgoingProtocolPacket {
        OutgoingProtocolPacket(
            data: buildFrame(version: version, vendor: vendor, command: command, payload: payload),
            bleData: buildBLEFrame(vendor: vendor, command: command, payload: payload),
            description: description,
            delayAfterSeconds: delayAfterSeconds
        )
    }

    public func handshakePackets() -> [OutgoingProtocolPacket] {
        [
            // Handshake uses v4 + Qualcomm vendor 0x000A per vivo protocol specification
            Self.makePacket(
                version: 0x04,
                vendor: Self.qualcommVendor,
                command: 0x0300,
                description: "GAIA v4 Handshake (0x0300)",
                delayAfterSeconds: 0.10
            ),
            // Exact vivo v4 notification registration chain (0x0202..0x0206, EMPTY payload) to enable live push updates
            Self.makePacket(version: 0x04, command: 0x0202, description: "Register Notifications 0x0202", delayAfterSeconds: 0.05),
            Self.makePacket(version: 0x04, command: 0x0203, description: "Register Notifications 0x0203", delayAfterSeconds: 0.05),
            Self.makePacket(version: 0x04, command: 0x0204, description: "Register Notifications 0x0204", delayAfterSeconds: 0.05),
            Self.makePacket(version: 0x04, command: 0x0205, description: "Register Notifications 0x0205", delayAfterSeconds: 0.05),
            Self.makePacket(version: 0x04, command: 0x0206, description: "Register Notifications 0x0206", delayAfterSeconds: 0.05),
            // Initial state sync: Battery (v4), ANC (v3), DeepX EQ (v3), 3D Spatial Audio (v3), Wear Detection & Sensor (v3), Firmware (v3)
            Self.makePacket(version: 0x04, command: 0x0207, description: "Query L/R/Case Battery (0x0207 v4)", delayAfterSeconds: 0.06),
            Self.makePacket(version: 0x03, command: 0x0230, description: "Query Noise Control State (0x0230)", delayAfterSeconds: 0.06),
            Self.makePacket(version: 0x03, command: 0x0218, description: "Query DeepX Sound Effect (0x0218)", delayAfterSeconds: 0.06),
            Self.makePacket(version: 0x03, command: 0x0239, description: "Query 3D Panoramic Audio (0x0239)", delayAfterSeconds: 0.06),
            Self.makePacket(version: 0x03, command: 0x0203, description: "Query In-Ear Detection (0x0203)", delayAfterSeconds: 0.06),
            Self.makePacket(version: 0x03, command: 0x020D, description: "Query Live Wear State (0x020D)", delayAfterSeconds: 0.06),
            Self.makePacket(version: 0x03, command: 0x021C, description: "Query Firmware Version (0x021C)", delayAfterSeconds: 0.06)
        ]
    }

    public func pollStatePackets() -> [OutgoingProtocolPacket] {
        [
            Self.makePacket(version: 0x04, command: 0x0207, description: "Poll Battery Telemetry (0x0207)"),
            Self.makePacket(version: 0x03, command: 0x0230, description: "Poll Noise Control Mode (0x0230)"),
            Self.makePacket(version: 0x03, command: 0x0218, description: "Poll DeepX EQ (0x0218)"),
            Self.makePacket(version: 0x03, command: 0x0239, description: "Poll 3D Spatial Audio (0x0239)"),
            Self.makePacket(version: 0x03, command: 0x0203, description: "Poll In-Ear Detection (0x0203)")
        ]
    }

    public func pollListeningModePackets() -> [OutgoingProtocolPacket] {
        [
            Self.makePacket(version: 0x03, command: 0x0230, description: "Sync Noise Control State (0x0230)", delayAfterSeconds: 0.04)
        ]
    }

    /// Sends a single atomic 0x0130 command `[mode, reduceModel]` verified for vivo TWS 3e / iQOO TWS 1e.
    public func encodeListeningMode(_ mode: ListeningMode, strength: ANCStrength) -> [OutgoingProtocolPacket] {
        let modeByte: UInt8
        switch mode {
        case .noiseCancellation: modeByte = 0x00
        case .off: modeByte = 0x01
        case .transparency: modeByte = 0x02
        case .adaptive: modeByte = 0x00
        }

        let reduceModelByte: UInt8
        if mode == .adaptive {
            reduceModelByte = 0x04
        } else {
            switch strength {
            case .mild: reduceModelByte = 0x01
            case .balanced: reduceModelByte = 0x02
            case .deep: reduceModelByte = 0x03
            case .adaptive: reduceModelByte = 0x04
            }
        }

        return [
            Self.makePacket(
                version: 0x03,
                command: 0x0130,
                payload: [modeByte, reduceModelByte],
                description: "Set Noise Control -> \(mode.displayName) (0x0130 [\(String(format: "%02X %02X", modeByte, reduceModelByte))])",
                delayAfterSeconds: 0.04
            )
        ]
    }

    /// Verified vivo DeepX Sound Effects command: SET `0x0118` with `[eqCode]`
    /// (0x00 Standard, 0x01 Clear Voice, 0x02 Mega Bass, 0x03 Clear High Pitch, 0x05 Audiobook/Mellow).
    public func encodeEQPreset(_ preset: EQPreset) -> [OutgoingProtocolPacket] {
        [
            Self.makePacket(
                version: 0x03,
                command: 0x0118,
                payload: [preset.protocolCode],
                description: "Set DeepX Sound Effect -> \(preset.name) (0x0118 [\(String(format: "%02X", preset.protocolCode))])",
                delayAfterSeconds: 0.04
            )
        ]
    }

    /// Verified vivo 3D Panoramic / Spatial Audio command from APK (`set_spatial_audio`): SET `0x0139` with `[0x01/0x00]`.
    public func encodeSpatialAudio(_ enabled: Bool) -> [OutgoingProtocolPacket] {
        let flag: UInt8 = enabled ? 0x01 : 0x00
        return [
            Self.makePacket(
                version: 0x03,
                command: 0x0139,
                payload: [flag],
                description: "Set 3D Panoramic Audio -> \(enabled ? "ON" : "OFF") (0x0139 [\(String(format: "%02X", flag))])",
                delayAfterSeconds: 0.04
            )
        ]
    }

    /// Verified vivo In-Ear Wearing Detection toggle command: SET `0x0103` with `[0x01/0x00]`.
    public func encodeInEarDetection(_ enabled: Bool) -> [OutgoingProtocolPacket] {
        let flag: UInt8 = enabled ? 0x01 : 0x00
        return [
            Self.makePacket(
                version: 0x03,
                command: 0x0103,
                payload: [flag],
                description: "Set In-Ear Detection -> \(enabled ? "ON" : "OFF") (0x0103 [\(String(format: "%02X", flag))])",
                delayAfterSeconds: 0.04
            )
        ]
    }

    /// vivo/iQOO TWS does not expose a manual desktop GAIA toggle for Low Latency Game Mode (managed by phone codec/OS).
    public func encodeLowLatency(_ enabled: Bool) -> [OutgoingProtocolPacket] { [] }

    public func makeStreamDecoder() -> (any ProtocolFrameDecoder)? {
        GAIAFrameDecoder()
    }

    // MARK: - Incoming Parser (Classic RFCOMM Framed + BLE GATT Bare)

    public func parseIncomingData(_ data: Data) -> [EarphoneProtocolEvent] {
        let bytes = Array(data)
        guard !bytes.isEmpty else { return [] }

        // Case 1: Classic RFCOMM framed packet(s) starting with 0xFF (supports flags 0x01 checksum & 0x02 ext-len)
        if bytes[0] == Self.preamble {
            var events: [EarphoneProtocolEvent] = []
            var offset = 0
            while offset + 4 <= bytes.count {
                guard bytes[offset] == Self.preamble else {
                    offset += 1
                    continue
                }
                let flags = bytes[offset + 2]
                let hasChecksum = (flags & 0x01) != 0
                let hasExtLen = (flags & 0x02) != 0
                let headerPrefixLen = hasExtLen ? 5 : 4
                let minHeader = headerPrefixLen + 4
                guard offset + minHeader <= bytes.count else { break }

                let payloadLen: Int = hasExtLen
                    ? ((Int(bytes[offset + 3]) << 8) | Int(bytes[offset + 4]))
                    : Int(bytes[offset + 3])
                let frameEnd = offset + minHeader + payloadLen + (hasChecksum ? 1 : 0)
                guard frameEnd <= bytes.count else { break }

                if hasChecksum {
                    let expectedXOR = bytes[offset..<(frameEnd - 1)].reduce(UInt8(0), ^)
                    guard expectedXOR == bytes[frameEnd - 1] else {
                        offset += 1
                        continue
                    }
                }

                let vendorOffset = offset + headerPrefixLen
                let vendor = (UInt16(bytes[vendorOffset]) << 8) | UInt16(bytes[vendorOffset + 1])
                let command = (UInt16(bytes[vendorOffset + 2]) << 8) | UInt16(bytes[vendorOffset + 3])
                let payloadEnd = hasChecksum ? (frameEnd - 1) : frameEnd
                let payload = Array(bytes[(offset + minHeader)..<payloadEnd])
                events.append(contentsOf: decodeCommand(vendor: vendor, command: command, payload: payload))
                offset = frameEnd
            }
            return events
        }

        // Case 2: BLE GATT bare frame `[VENDOR_HI, VENDOR_LO, CMD_HI, CMD_LO, PAYLOAD...]`
        if bytes.count >= 4 {
            let vendor = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
            if vendor == Self.vivoVendor || vendor == Self.qualcommVendor {
                let command = (UInt16(bytes[2]) << 8) | UInt16(bytes[3])
                let payload = Array(bytes.dropFirst(4))
                return decodeCommand(vendor: vendor, command: command, payload: payload)
            }
        }

        return []
    }

    private func decodeCommand(vendor: UInt16, command: UInt16, payload: [UInt8]) -> [EarphoneProtocolEvent] {
        if vendor == Self.qualcommVendor && (command == 0x8300 || command == 0x0300) {
            return [.handshakeCompleted]
        }
        guard vendor == Self.vivoVendor else { return [] }

        switch command {
        case 0x8207, 0x0207:
            if let parsedBattery = parseBatteryPayload(payload) {
                return [.batteryUpdated(parsedBattery)]
            }

        case 0x8130, 0x8230, 0x0230:
            return parseListeningModePayload(command: command, payload: payload)

        case 0x8118, 0x8218, 0x0218:
            // Response format: `[status, eqCode]` (or 1-byte ACK `[status]` on 0x8118)
            if command == 0x8118, let status = payload.first {
                var result: [EarphoneProtocolEvent] = [
                    .commandAcknowledged(slot: .eqPreset, succeeded: status == 0x00, statusCode: status)
                ]
                if status == 0x00 && payload.count >= 2 {
                    result.append(.eqPresetUpdated(payload[1]))
                }
                return result
            } else if payload.count >= 2 && payload[0] == 0x00 {
                return [.eqPresetUpdated(payload[1])]
            } else if payload.count == 1 && command != 0x8118 {
                return [.eqPresetUpdated(payload[0])]
            }

        case 0x8139, 0x8239, 0x0239, 0x813E, 0x823E:
            // Response format: `[status, state, ...]` (e.g. `[0x00, 0x01, 0x01]` = ON)
            if (command == 0x8139 || command == 0x813E), let status = payload.first {
                var result: [EarphoneProtocolEvent] = [
                    .commandAcknowledged(slot: .spatialAudio, succeeded: status == 0x00, statusCode: status)
                ]
                if status == 0x00 && payload.count >= 2 {
                    result.append(.spatialAudioUpdated(payload[1] != 0))
                }
                return result
            } else if payload.count >= 2 && payload[0] == 0x00 {
                return [.spatialAudioUpdated(payload[1] != 0)]
            } else if payload.count == 1 && command != 0x8139 && command != 0x813E {
                return [.spatialAudioUpdated(payload[0] != 0)]
            }

        case 0x8103, 0x8203:
            // Note: 0x8203 is multiplexed with notification registration ACK (empty/1-byte [0x00]) vs wear toggle `[0x00, state]`
            if command == 0x8103, let status = payload.first {
                var result: [EarphoneProtocolEvent] = [
                    .commandAcknowledged(slot: .inEarDetection, succeeded: status == 0x00, statusCode: status)
                ]
                if status == 0x00 && payload.count >= 2 {
                    result.append(.inEarDetectionUpdated(payload[1] != 0))
                }
                return result
            } else if payload.count >= 2 && payload[0] == 0x00 {
                return [.inEarDetectionUpdated(payload[1] != 0)]
            } else if payload.count == 1 {
                return [.info("Wear Detection / Reg ACK (0x\(String(format: "%02X", payload[0])))")]
            }

        case 0x820D:
            // Real-time wear state `[status=0x00, flags]`: bit2 (0x04) = Left worn, bit3 (0x08) = Right worn
            if payload.count >= 2 && payload[0] == 0x00 {
                let flags = payload[1]
                return [.wearStatusUpdated(leftInEar: (flags & 0x04) != 0, rightInEar: (flags & 0x08) != 0)]
            }

        case 0x821C:
            // Firmware version ASCII string (often prefixed with status 0x00)
            let rawStrBytes = (payload.first == 0x00) ? Array(payload.dropFirst()) : payload
            if let fw = String(bytes: rawStrBytes, encoding: .utf8)?
                .trimmingCharacters(in: .controlCharacters.union(.whitespaces)),
               !fw.isEmpty {
                return [.firmwareUpdated(fw)]
            }

        default:
            return [.info("vivo GAIA RX cmd 0x\(String(format: "%04X", command))")]
        }

        return []
    }

    private func parseListeningModePayload(command: UInt16, payload: [UInt8]) -> [EarphoneProtocolEvent] {
        guard !payload.isEmpty else { return [] }

        // 1-byte `0x8130` is purely a GAIA Status ACK (`0x00 = OK`), NOT a listening mode!
        if payload.count == 1 {
            if command == 0x8130 {
                return [.commandAcknowledged(slot: .listeningMode, succeeded: payload[0] == 0x00, statusCode: payload[0])]
            }
            if let mode = Self.decodeModeByte(payload[0]) {
                return [.listeningModeUpdated(mode)]
            }
            return []
        }

        // For 0x8130 with non-zero status byte, emit failed ACK instead of misinterpreting error byte as mode
        if command == 0x8130 && payload[0] != 0x00 {
            return [.commandAcknowledged(slot: .listeningMode, succeeded: false, statusCode: payload[0])]
        }

        var modeByte: UInt8?
        var strengthByte: UInt8?

        if payload.count >= 3 {
            if payload[0] == 0x00 && payload[1] <= 0x03 {
                modeByte = payload[1]
                strengthByte = payload[2]
            } else if payload[0] <= 0x02 && payload[1] >= 0x03 {
                modeByte = payload[0]
                strengthByte = payload[1]
            } else if payload[0] <= 0x02 {
                modeByte = payload[0]
            }
        } else if payload.count == 2 {
            if payload[0] == 0x00 && payload[1] <= 0x02 {
                modeByte = payload[1]
            } else if payload[0] <= 0x02 && payload[1] >= 0x03 {
                modeByte = payload[0]
                strengthByte = payload[1]
            } else if payload[0] == 0x00 && payload[1] == 0x03 {
                modeByte = 0x00
                strengthByte = 0x03
            } else if payload[0] <= 0x02 {
                modeByte = payload[0]
            }
        }

        var result: [EarphoneProtocolEvent] = []
        if let m = modeByte, let mode = Self.decodeModeByte(m) {
            result.append(.listeningModeUpdated(mode))
        }
        if let s = strengthByte, let strength = Self.decodeStrengthByte(s) {
            result.append(.ancStrengthUpdated(strength))
        }
        return result
    }

    private static func decodeModeByte(_ byte: UInt8) -> ListeningMode? {
        switch byte {
        case 0x00: return .noiseCancellation
        case 0x01: return .off
        case 0x02: return .transparency
        case 0x03: return .adaptive
        default: return nil
        }
    }

    private static func decodeStrengthByte(_ byte: UInt8) -> ANCStrength? {
        switch byte {
        case 0x01: return .mild
        case 0x02: return .balanced
        case 0x03: return .deep
        case 0x04: return .adaptive
        default: return nil
        }
    }

    private func parseBatteryPayload(_ payload: [UInt8]) -> EarphoneBatteryState? {
        guard payload.count >= 3 else { return nil }

        let values: [UInt8]
        if payload.count >= 4 && payload[0] == 0x00 && payload[1] <= 100 && payload[2] <= 100 {
            values = Array(payload.dropFirst())
        } else {
            values = payload
        }

        guard values.count >= 3 else { return nil }
        let leftRaw = values[0]
        let rightRaw = values[1]
        let caseRaw = values[2]
        let chargeFlags = values.count >= 4 ? values[3] : 0

        let leftLevel = (leftRaw <= 100) ? BatteryLevel(percentage: Int(leftRaw), isCharging: (chargeFlags & 0x01) != 0) : nil
        let rightLevel = (rightRaw <= 100) ? BatteryLevel(percentage: Int(rightRaw), isCharging: (chargeFlags & 0x02) != 0) : nil
        let caseLevel = (caseRaw <= 100) ? BatteryLevel(percentage: Int(caseRaw), isCharging: (chargeFlags & 0x04) != 0) : nil

        guard leftLevel != nil || rightLevel != nil || caseLevel != nil else { return nil }
        return EarphoneBatteryState(
            left: leftLevel,
            right: rightLevel,
            chargingCase: caseLevel,
            source: "vivo GAIA Protocol"
        )
    }
}
