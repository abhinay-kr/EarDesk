import Foundation

// MARK: - Transport-Independent Protocol Connection State

public enum ProtocolTransportKind: String, Sendable, Equatable {
    case classicRFCOMM = "Classic RFCOMM"
    case bleGATT = "BLE GATT"
}

public enum PacketSendDisposition: Sendable, Equatable {
    case sentImmediately
    case queuedForTransport
    case noTransportAvailable
}

public enum ProtocolConnectionState: Sendable, Equatable {
    case disconnected
    case connecting
    case ready(ProtocolTransportKind, detail: String)
    case failed(String)

    public var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    public var isConnecting: Bool {
        self == .connecting
    }
}

// MARK: - Transport-Independent Pending Command Queue

public struct QueuedCommandEntry: Sendable, Equatable {
    public let slot: CommandSlot
    public let packets: [OutgoingProtocolPacket]
    public let enqueuedAt: Date
    public let expiresAt: Date

    public init(slot: CommandSlot, packets: [OutgoingProtocolPacket], enqueuedAt: Date, expiresAt: Date) {
        self.slot = slot
        self.packets = packets
        self.enqueuedAt = enqueuedAt
        self.expiresAt = expiresAt
    }

    public func isExpired(at now: Date) -> Bool {
        now >= expiresAt
    }
}

/// Transport-independent pending command queue keyed by `(deviceAddress, CommandSlot)`.
///
/// Key guarantees:
/// - Rapid clicks for the same `CommandSlot` (e.g., ANC -> Off -> Transparency) coalesce so only the latest command is transmitted.
/// - Distinct slots (e.g., `.listeningMode` + `.eqPreset`) coexist without overwriting each other.
/// - Commands survive Classic RFCOMM failure/timeout and flush automatically if BLE GATT becomes ready (or vice versa).
/// - Stale commands expire automatically after `ttlSeconds` so outdated clicks never execute later.
public final class ProtocolCommandQueue {
    private var queues: [String: [CommandSlot: QueuedCommandEntry]] = [:]
    private let defaultTTL: TimeInterval

    public init(defaultTTL: TimeInterval = 8.0) {
        self.defaultTTL = defaultTTL
    }

    public func enqueue(
        packets: [OutgoingProtocolPacket],
        slot: CommandSlot,
        for address: String,
        ttl: TimeInterval? = nil,
        now: Date = Date()
    ) {
        guard !packets.isEmpty else { return }
        let entry = QueuedCommandEntry(
            slot: slot,
            packets: packets,
            enqueuedAt: now,
            expiresAt: now.addingTimeInterval(ttl ?? defaultTTL)
        )
        var deviceQueue = queues[address] ?? [:]
        deviceQueue[slot] = entry
        queues[address] = deviceQueue
    }

    /// Drains all non-expired pending commands for `address` in FIFO enqueue order.
    public func drainValid(for address: String, now: Date = Date()) -> [QueuedCommandEntry] {
        guard let deviceQueue = queues.removeValue(forKey: address) else { return [] }
        return deviceQueue.values
            .filter { !$0.isExpired(at: now) }
            .sorted { $0.enqueuedAt < $1.enqueuedAt }
    }

    /// Removes expired commands for `address` and returns how many were pruned.
    @discardableResult
    public func pruneExpired(for address: String, now: Date = Date()) -> Int {
        guard var deviceQueue = queues[address] else { return 0 }
        let before = deviceQueue.count
        deviceQueue = deviceQueue.filter { !$0.value.isExpired(at: now) }
        if deviceQueue.isEmpty {
            queues.removeValue(forKey: address)
        } else {
            queues[address] = deviceQueue
        }
        return before - deviceQueue.count
    }

    public func pendingCount(for address: String, now: Date = Date()) -> Int {
        queues[address]?.values.filter { !$0.isExpired(at: now) }.count ?? 0
    }

    public func clear(for address: String) {
        queues.removeValue(forKey: address)
    }

    public func clearAll() {
        queues.removeAll()
    }
}

// MARK: - Desired vs. Reported Hardware Command Tracker (ACK & Timeout)

public enum HardwareCommandStatus: Sendable, Equatable {
    case idle
    case pending(since: Date)
    case confirmed(at: Date)
    case rejected(statusCode: UInt8)
    case timedOut
}

/// Tracks per-device, per-slot desired commands vs hardware confirmations so the coordinator
/// can distinguish optimistic intent from confirmed hardware state and roll back on rejection/timeout.
public final class HardwareCommandTracker {
    public struct PendingRecord {
        public let token: UUID
        public let slot: CommandSlot
        public let startedAt: Date
        public let rollback: () -> Void
    }

    private var pending: [String: [CommandSlot: PendingRecord]] = [:]
    private var statuses: [String: [CommandSlot: HardwareCommandStatus]] = [:]

    public init() {}

    /// Marks a command slot as pending and returns a unique token used to detect timeout for this exact attempt.
    /// When `preserveRollbackIfPending` is true (default), rapid back-to-back clicks keep the rollback target
    /// pointing at the last *confirmed* hardware state rather than an unconfirmed intermediate click.
    @discardableResult
    public func begin(
        slot: CommandSlot,
        for address: String,
        now: Date = Date(),
        preserveRollbackIfPending: Bool = true,
        rollback: @escaping () -> Void
    ) -> UUID {
        let token = UUID()
        var devPending = pending[address] ?? [:]
        let effectiveRollback: () -> Void
        if preserveRollbackIfPending, let existing = devPending[slot] {
            effectiveRollback = existing.rollback
        } else {
            effectiveRollback = rollback
        }
        devPending[slot] = PendingRecord(token: token, slot: slot, startedAt: now, rollback: effectiveRollback)
        pending[address] = devPending

        var devStatus = statuses[address] ?? [:]
        devStatus[slot] = .pending(since: now)
        statuses[address] = devStatus
        return token
    }

    /// Marks a slot confirmed by hardware ACK or state report.
    public func confirm(slot: CommandSlot, for address: String, now: Date = Date()) {
        pending[address]?.removeValue(forKey: slot)
        var devStatus = statuses[address] ?? [:]
        devStatus[slot] = .confirmed(at: now)
        statuses[address] = devStatus
    }

    /// Handles a hardware rejection ACK: invokes rollback closure if this slot was pending.
    @discardableResult
    public func reject(slot: CommandSlot, statusCode: UInt8, for address: String) -> Bool {
        var devStatus = statuses[address] ?? [:]
        devStatus[slot] = .rejected(statusCode: statusCode)
        statuses[address] = devStatus

        if let record = pending[address]?.removeValue(forKey: slot) {
            record.rollback()
            return true
        }
        return false
    }

    /// Fires when the timeout timer elapses for `token`. Only rolls back if `token` is still the active pending command!
    @discardableResult
    public func handleTimeout(slot: CommandSlot, token: UUID, for address: String) -> Bool {
        guard let record = pending[address]?[slot], record.token == token else {
            return false
        }
        pending[address]?.removeValue(forKey: slot)
        var devStatus = statuses[address] ?? [:]
        devStatus[slot] = .timedOut
        statuses[address] = devStatus
        record.rollback()
        return true
    }

    public func status(for slot: CommandSlot, address: String) -> HardwareCommandStatus {
        statuses[address]?[slot] ?? .idle
    }

    public func isPending(slot: CommandSlot, address: String) -> Bool {
        pending[address]?[slot] != nil
    }

    public func pendingSlots(for address: String) -> Set<CommandSlot> {
        Set(pending[address]?.keys.map { $0 } ?? [])
    }

    public func clear(for address: String) {
        pending.removeValue(forKey: address)
        statuses.removeValue(forKey: address)
    }
}
