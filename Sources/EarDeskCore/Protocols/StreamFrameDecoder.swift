import Foundation

// MARK: - Streaming Frame Decoder Abstraction

/// Reassembles arbitrarily fragmented Bluetooth RFCOMM byte streams into complete,
/// validated protocol frames while preserving trailing partial bytes and capping memory usage.
public protocol ProtocolFrameDecoder: AnyObject {
    /// Maximum buffered bytes before stale bytes are evicted to prevent unbounded growth.
    var maxBufferBytes: Int { get }

    /// Appends raw bytes from a transport callback and returns 0..N complete, validated frames.
    func append(_ chunk: Data) -> [Data]

    /// Clears any partial buffered bytes (e.g., on disconnect or reconnect).
    func reset()
}

/// Shared bounded buffer utility used by all streaming protocol decoders.
public final class BoundedByteBuffer {
    public let maxBytes: Int
    public private(set) var bytes: [UInt8] = []

    public init(maxBytes: Int = 4096) {
        self.maxBytes = max(128, maxBytes)
    }

    public func append(_ data: Data) {
        guard !data.isEmpty else { return }
        bytes.append(contentsOf: data)
        if bytes.count > maxBytes {
            // Keep the most recent `maxBytes` so a fresh frame header can resync cleanly
            bytes.removeFirst(bytes.count - maxBytes)
        }
    }

    public func dropFirst(_ count: Int) {
        guard count > 0 else { return }
        if count >= bytes.count {
            bytes.removeAll(keepingCapacity: true)
        } else {
            bytes.removeFirst(count)
        }
    }

    public func reset() {
        bytes.removeAll(keepingCapacity: false)
    }
}

// MARK: - 1. vivo / iQOO Qualcomm GAIA Stream Decoder

/// Streaming decoder for Qualcomm GAIA Classic RFCOMM frames:
/// `FF [VER] [FLAGS] [LEN (1B or 2B if flags & 0x02)] [VENDOR(2)] [CMD(2)] [PAYLOAD...] [XOR_CHECKSUM if flags & 0x01]`
public final class GAIAFrameDecoder: ProtocolFrameDecoder {
    public let maxBufferBytes: Int
    private let buffer: BoundedByteBuffer

    public init(maxBufferBytes: Int = 4096) {
        self.maxBufferBytes = maxBufferBytes
        self.buffer = BoundedByteBuffer(maxBytes: maxBufferBytes)
    }

    public func append(_ chunk: Data) -> [Data] {
        buffer.append(chunk)
        var frames: [Data] = []

        while !buffer.bytes.isEmpty {
            // 1. Sync to preamble 0xFF
            guard let startIdx = buffer.bytes.firstIndex(of: VivoGAIAProtocolDriver.preamble) else {
                buffer.reset()
                break
            }
            if startIdx > 0 {
                buffer.dropFirst(startIdx)
            }

            // Need at least 4 bytes to read header (`FF, ver, flags, len`)
            guard buffer.bytes.count >= 4 else { break }

            let version = buffer.bytes[1]
            let flags = buffer.bytes[2]
            // Validate GAIA version (v1..v4) and known flag bits (bits 0 and 1)
            guard (1...4).contains(version), (flags & ~0x03) == 0 else {
                buffer.dropFirst(1)
                continue
            }

            let hasChecksum = (flags & 0x01) != 0
            let hasExtendedLength = (flags & 0x02) != 0
            let headerPrefixLen = hasExtendedLength ? 5 : 4
            let minFrameHeader = headerPrefixLen + 4 // + vendor(2) + cmd(2)

            guard buffer.bytes.count >= minFrameHeader else { break }

            let payloadLen: Int
            if hasExtendedLength {
                payloadLen = (Int(buffer.bytes[3]) << 8) | Int(buffer.bytes[4])
            } else {
                payloadLen = Int(buffer.bytes[3])
            }

            // Reject obviously corrupted length larger than max buffer
            let totalLen = minFrameHeader + payloadLen + (hasChecksum ? 1 : 0)
            guard totalLen <= maxBufferBytes else {
                buffer.dropFirst(1)
                continue
            }

            // Wait for remaining bytes if fragmented
            guard buffer.bytes.count >= totalLen else { break }

            let candidate = Array(buffer.bytes[0..<totalLen])
            if hasChecksum {
                let expectedXOR = candidate.dropLast().reduce(UInt8(0), ^)
                if expectedXOR != candidate.last {
                    // Corrupted frame — advance past this 0xFF and resync
                    buffer.dropFirst(1)
                    continue
                }
            }

            frames.append(Data(candidate))
            buffer.dropFirst(totalLen)
        }

        return frames
    }

    public func reset() {
        buffer.reset()
    }
}

// MARK: - 2. OnePlus / OPPO / realme OPOv1 Stream Decoder

/// Streaming decoder for OPOv1 frames: `AA [LEN] 00 00 [CAT] [SUB] [SEQ] [FLAG] [PAYLOAD...]`
public final class OPOFrameDecoder: ProtocolFrameDecoder {
    public let maxBufferBytes: Int
    private let buffer: BoundedByteBuffer

    public init(maxBufferBytes: Int = 4096) {
        self.maxBufferBytes = maxBufferBytes
        self.buffer = BoundedByteBuffer(maxBytes: maxBufferBytes)
    }

    public func append(_ chunk: Data) -> [Data] {
        buffer.append(chunk)
        var frames: [Data] = []

        while !buffer.bytes.isEmpty {
            guard let startIdx = buffer.bytes.firstIndex(of: 0xAA) else {
                buffer.reset()
                break
            }
            if startIdx > 0 {
                buffer.dropFirst(startIdx)
            }

            guard buffer.bytes.count >= 4 else { break }

            // Header bytes [2..3] are 0x00 0x00 in OPOv1
            guard buffer.bytes[2] == 0x00 && buffer.bytes[3] == 0x00 else {
                buffer.dropFirst(1)
                continue
            }

            let bodyLen = Int(buffer.bytes[1])
            let totalLen = 4 + bodyLen
            guard bodyLen >= 4, totalLen <= maxBufferBytes else {
                buffer.dropFirst(1)
                continue
            }

            guard buffer.bytes.count >= totalLen else { break }

            frames.append(Data(buffer.bytes[0..<totalLen]))
            buffer.dropFirst(totalLen)
        }

        return frames
    }

    public func reset() {
        buffer.reset()
    }
}

// MARK: - 3. Nothing / CMF Stream Decoder (with CRC16-Modbus Validation)

/// Streaming decoder for Nothing FastConnect frames:
/// `55 60 01 [CMD_LO] [CMD_HI] [LEN] 00 [SEQ] [PAYLOAD...] [CRC16_LO] [CRC16_HI]`
public final class NothingFrameDecoder: ProtocolFrameDecoder {
    public let maxBufferBytes: Int
    private let buffer: BoundedByteBuffer

    public init(maxBufferBytes: Int = 4096) {
        self.maxBufferBytes = maxBufferBytes
        self.buffer = BoundedByteBuffer(maxBytes: maxBufferBytes)
    }

    public func append(_ chunk: Data) -> [Data] {
        buffer.append(chunk)
        var frames: [Data] = []

        while buffer.bytes.count >= 2 {
            guard let startIdx = buffer.bytes.firstIndex(of: 0x55) else {
                buffer.reset()
                break
            }
            if startIdx > 0 {
                buffer.dropFirst(startIdx)
            }
            guard buffer.bytes.count >= 2 else { break }
            guard buffer.bytes[1] == 0x60 else {
                buffer.dropFirst(1)
                continue
            }
            guard buffer.bytes.count >= 8 else { break }

            let payloadLen = Int(buffer.bytes[5])
            let totalLen = 8 + payloadLen + 2 // + 2-byte CRC16-Modbus
            guard totalLen <= maxBufferBytes else {
                buffer.dropFirst(1)
                continue
            }
            guard buffer.bytes.count >= totalLen else { break }

            let candidate = Array(buffer.bytes[0..<totalLen])
            let body = Array(candidate[0..<(totalLen - 2)])
            let receivedCRC = UInt16(candidate[totalLen - 2]) | (UInt16(candidate[totalLen - 1]) << 8)
            let computedCRC = NothingProtocolDriver.crc16Modbus(body)

            guard receivedCRC == computedCRC else {
                buffer.dropFirst(1)
                continue
            }

            frames.append(Data(candidate))
            buffer.dropFirst(totalLen)
        }

        return frames
    }

    public func reset() {
        buffer.reset()
    }
}

// MARK: - 4. Sony MDR Stream Decoder (with Checksum Validation)

/// Streaming decoder for Sony MDR frames delimited by `0x3E ... 0x3C` with escape byte `0x3D` and trailing 8-bit sum.
public final class SonyMDRFrameDecoder: ProtocolFrameDecoder {
    public let maxBufferBytes: Int
    private let buffer: BoundedByteBuffer

    public init(maxBufferBytes: Int = 4096) {
        self.maxBufferBytes = maxBufferBytes
        self.buffer = BoundedByteBuffer(maxBytes: maxBufferBytes)
    }

    public func append(_ chunk: Data) -> [Data] {
        buffer.append(chunk)
        var frames: [Data] = []

        while !buffer.bytes.isEmpty {
            guard let startIdx = buffer.bytes.firstIndex(of: 0x3E) else {
                buffer.reset()
                break
            }
            if startIdx > 0 {
                buffer.dropFirst(startIdx)
            }

            // Look for closing 0x3C after start marker
            guard let endIdx = buffer.bytes.dropFirst().firstIndex(of: 0x3C) else {
                break
            }

            let candidate = Array(buffer.bytes[0...endIdx])
            if Self.isValidMDRFrame(candidate) {
                frames.append(Data(candidate))
                buffer.dropFirst(endIdx + 1)
            } else {
                buffer.dropFirst(1)
            }
        }

        return frames
    }

    public static func isValidMDRFrame(_ bytes: [UInt8]) -> Bool {
        guard bytes.count >= 9, bytes.first == 0x3E, bytes.last == 0x3C else { return false }
        var unescaped: [UInt8] = []
        var i = 1
        while i < bytes.count - 1 {
            if bytes[i] == 0x3D {
                guard i + 1 < bytes.count - 1 else { return false }
                unescaped.append(bytes[i + 1] | 0x10)
                i += 2
            } else {
                unescaped.append(bytes[i])
                i += 1
            }
        }
        guard unescaped.count >= 7 else { return false }
        let declaredLen = (Int(unescaped[2]) << 24)
            | (Int(unescaped[3]) << 16)
            | (Int(unescaped[4]) << 8)
            | Int(unescaped[5])
        guard 6 + declaredLen + 1 == unescaped.count else { return false }
        let expectedSum = unescaped.dropLast().reduce(UInt8(0)) { $0 &+ $1 }
        return expectedSum == unescaped.last
    }

    public func reset() {
        buffer.reset()
    }
}

// MARK: - 5. Samsung Galaxy Buds Stream Decoder (with CRC16-CCITT Validation)

/// Streaming decoder for Galaxy Buds frames: `FD [LEN_LO] [LEN_HI] [MSG_ID] [PAYLOAD...] [CRC16_BE] DD`
public final class GalaxyBudsFrameDecoder: ProtocolFrameDecoder {
    public let maxBufferBytes: Int
    private let buffer: BoundedByteBuffer

    public init(maxBufferBytes: Int = 4096) {
        self.maxBufferBytes = maxBufferBytes
        self.buffer = BoundedByteBuffer(maxBytes: maxBufferBytes)
    }

    public func append(_ chunk: Data) -> [Data] {
        buffer.append(chunk)
        var frames: [Data] = []

        while !buffer.bytes.isEmpty {
            guard let startIdx = buffer.bytes.firstIndex(of: 0xFD) else {
                buffer.reset()
                break
            }
            if startIdx > 0 {
                buffer.dropFirst(startIdx)
            }

            guard buffer.bytes.count >= 3 else { break }

            let bodyPlusCRCLen = Int(buffer.bytes[1]) | (Int(buffer.bytes[2]) << 8)
            let totalLen = 3 + bodyPlusCRCLen + 1 // header(3) + body+crc + end(0xDD)
            guard bodyPlusCRCLen >= 3, totalLen <= maxBufferBytes else {
                buffer.dropFirst(1)
                continue
            }

            guard buffer.bytes.count >= totalLen else { break }

            let candidate = Array(buffer.bytes[0..<totalLen])
            guard candidate.last == 0xDD else {
                buffer.dropFirst(1)
                continue
            }

            let body = Array(candidate[3..<(totalLen - 3)])
            let receivedCRC = (UInt16(candidate[totalLen - 3]) << 8) | UInt16(candidate[totalLen - 2])
            let computedCRC = GalaxyBudsProtocolDriver.crc16CCITT(body)
            guard receivedCRC == computedCRC else {
                buffer.dropFirst(1)
                continue
            }

            frames.append(Data(candidate))
            buffer.dropFirst(totalLen)
        }

        return frames
    }

    public func reset() {
        buffer.reset()
    }
}

// MARK: - 6. Anker Soundcore Stream Decoder (with Checksum Validation)

/// Streaming decoder for Soundcore RX frames: `09 FF 00 00 01 [GRP] [CMD] [LEN_LO] [LEN_HI] [PAYLOAD...] [CHECKSUM]`
public final class SoundcoreFrameDecoder: ProtocolFrameDecoder {
    public let maxBufferBytes: Int
    private let buffer: BoundedByteBuffer

    public init(maxBufferBytes: Int = 4096) {
        self.maxBufferBytes = maxBufferBytes
        self.buffer = BoundedByteBuffer(maxBytes: maxBufferBytes)
    }

    public func append(_ chunk: Data) -> [Data] {
        buffer.append(chunk)
        var frames: [Data] = []

        while buffer.bytes.count >= 2 {
            guard let startIdx = buffer.bytes.firstIndex(of: 0x09) else {
                buffer.reset()
                break
            }
            if startIdx > 0 {
                buffer.dropFirst(startIdx)
            }
            guard buffer.bytes.count >= 2 else { break }
            guard buffer.bytes[1] == 0xFF else {
                buffer.dropFirst(1)
                continue
            }
            guard buffer.bytes.count >= 9 else { break }

            let totalLen = Int(buffer.bytes[7]) | (Int(buffer.bytes[8]) << 8)
            guard totalLen >= 10, totalLen <= maxBufferBytes else {
                buffer.dropFirst(1)
                continue
            }
            guard buffer.bytes.count >= totalLen else { break }

            let candidate = Array(buffer.bytes[0..<totalLen])
            let expectedSum = candidate.dropLast().reduce(UInt8(0)) { $0 &+ $1 }
            guard expectedSum == candidate.last else {
                buffer.dropFirst(1)
                continue
            }

            frames.append(Data(candidate))
            buffer.dropFirst(totalLen)
        }

        return frames
    }

    public func reset() {
        buffer.reset()
    }
}
