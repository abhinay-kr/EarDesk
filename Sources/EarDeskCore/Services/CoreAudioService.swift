import Foundation
import CoreAudio
import AudioToolbox

/// Reads and controls macOS CoreAudio output devices (volume, balance, mute, sample rate, routing).
public final class CoreAudioService {
    public var onAudioDevicesChanged: (() -> Void)?
    private var isListening = false
    private var listenerBlock: AudioObjectPropertyListenerBlock?
    private var devicesListenerAddress: AudioObjectPropertyAddress?
    private var defaultOutputListenerAddress: AudioObjectPropertyAddress?

    /// True while CoreAudio property listener blocks are actively registered with HAL.
    public var isListeningForChanges: Bool { isListening }

    public init() {}

    deinit {
        stopListening()
    }

    public func startListening() {
        guard !isListening else { return }

        var devicesAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var defaultOutAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.onAudioDevicesChanged?()
            }
        }

        let devicesStatus = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddress,
            DispatchQueue.main,
            block
        )
        let defaultOutStatus = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultOutAddress,
            DispatchQueue.main,
            block
        )

        guard devicesStatus == noErr || defaultOutStatus == noErr else { return }

        listenerBlock = block
        devicesListenerAddress = devicesStatus == noErr ? devicesAddress : nil
        defaultOutputListenerAddress = defaultOutStatus == noErr ? defaultOutAddress : nil
        isListening = true
    }

    public func stopListening() {
        guard isListening else { return }
        if let block = listenerBlock {
            if var addr = devicesListenerAddress {
                AudioObjectRemovePropertyListenerBlock(
                    AudioObjectID(kAudioObjectSystemObject),
                    &addr,
                    DispatchQueue.main,
                    block
                )
            }
            if var addr = defaultOutputListenerAddress {
                AudioObjectRemovePropertyListenerBlock(
                    AudioObjectID(kAudioObjectSystemObject),
                    &addr,
                    DispatchQueue.main,
                    block
                )
            }
        }
        listenerBlock = nil
        devicesListenerAddress = nil
        defaultOutputListenerAddress = nil
        isListening = false
    }

    public func defaultOutputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        return status == noErr ? deviceID : 0
    }

    public func setDefaultOutputDevice(_ deviceID: AudioDeviceID) -> Bool {
        var id = deviceID
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &id) == noErr
    }

    public func listOutputDevices() -> [CoreAudioTelemetry] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return []
        }

        let defaultOut = defaultOutputDeviceID()

        return deviceIDs.compactMap { id in
            let outChannels = channelCount(for: id, scope: kAudioDevicePropertyScopeOutput)
            guard outChannels > 0 else { return nil }
            let inChannels = channelCount(for: id, scope: kAudioDevicePropertyScopeInput)
            let name = deviceName(for: id) ?? "Audio Device"
            let sampleRate = nominalSampleRate(for: id)
            let volume = getVolume(for: id)
            let balance = getBalance(for: id)
            let muted = getMute(for: id)
            let transport = transportDescription(for: id)

            return CoreAudioTelemetry(
                audioDeviceID: id,
                name: name,
                sampleRateHz: sampleRate,
                outputChannels: outChannels,
                inputChannels: inChannels,
                volume: volume,
                balance: balance,
                isMuted: muted,
                isDefaultOutput: id == defaultOut,
                transportType: transport
            )
        }
    }

    /// Finds the matching CoreAudio output telemetry for a given Bluetooth device name.
    public func telemetryMatching(deviceName: String) -> CoreAudioTelemetry? {
        let lower = deviceName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let devices = listOutputDevices()
        if let exact = devices.first(where: { $0.name.lowercased() == lower }) {
            return exact
        }
        return devices.first(where: {
            let candidate = $0.name.lowercased()
            return candidate.contains(lower) || lower.contains(candidate)
        })
    }

    // MARK: - Volume, Balance & Mute Controls

    public func getVolume(for deviceID: AudioDeviceID) -> Float {
        var volume: Float32 = 0.5
        var size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        if AudioObjectHasProperty(deviceID, &address),
           AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume) == noErr {
            return volume
        }

        // Fallback to channel 1 scalar volume
        var ch1 = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 1
        )
        if AudioObjectHasProperty(deviceID, &ch1),
           AudioObjectGetPropertyData(deviceID, &ch1, 0, nil, &size, &volume) == noErr {
            return volume
        }

        return 0.65
    }

    @discardableResult
    public func setVolume(_ newVolume: Float, for deviceID: AudioDeviceID) -> Bool {
        var clamped = Float32(max(0, min(1, newVolume)))
        let size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        if AudioObjectHasProperty(deviceID, &address) {
            let status = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &clamped)
            if status == noErr { return true }
        }

        var success = false
        for channel: UInt32 in 1...2 {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: channel
            )
            if AudioObjectHasProperty(deviceID, &chAddr),
               AudioObjectSetPropertyData(deviceID, &chAddr, 0, nil, size, &clamped) == noErr {
                success = true
            }
        }
        return success
    }

    public func getMute(for deviceID: AudioDeviceID) -> Bool {
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &address),
           AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted) == noErr {
            return muted != 0
        }
        return false
    }

    @discardableResult
    public func setMute(_ muted: Bool, for deviceID: AudioDeviceID) -> Bool {
        var value: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &address) {
            return AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &value) == noErr
        }
        return false
    }

    public func getBalance(for deviceID: AudioDeviceID) -> Float {
        var left: Float32 = 0.5
        var right: Float32 = 0.5
        var size = UInt32(MemoryLayout<Float32>.size)
        var leftAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 1
        )
        var rightAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 2
        )
        guard AudioObjectHasProperty(deviceID, &leftAddr),
              AudioObjectHasProperty(deviceID, &rightAddr),
              AudioObjectGetPropertyData(deviceID, &leftAddr, 0, nil, &size, &left) == noErr,
              AudioObjectGetPropertyData(deviceID, &rightAddr, 0, nil, &size, &right) == noErr else {
            return 0.0
        }
        let maxVal = max(left, right)
        guard maxVal > 0.001 else { return 0.0 }
        return Float((right - left) / maxVal)
    }

    @discardableResult
    public func setBalance(_ balance: Float, baseVolume: Float, for deviceID: AudioDeviceID) -> Bool {
        let clampedBalance = max(-1.0, min(1.0, balance))
        let clampedBase = max(0.0, min(1.0, baseVolume))
        var left = Float32(clampedBalance > 0 ? clampedBase * (1.0 - clampedBalance) : clampedBase)
        var right = Float32(clampedBalance < 0 ? clampedBase * (1.0 + clampedBalance) : clampedBase)
        let size = UInt32(MemoryLayout<Float32>.size)

        var leftAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 1
        )
        var rightAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 2
        )
        var ok = false
        if AudioObjectHasProperty(deviceID, &leftAddr) {
            ok = AudioObjectSetPropertyData(deviceID, &leftAddr, 0, nil, size, &left) == noErr
        }
        if AudioObjectHasProperty(deviceID, &rightAddr) {
            ok = (AudioObjectSetPropertyData(deviceID, &rightAddr, 0, nil, size, &right) == noErr) || ok
        }
        return ok
    }

    // MARK: - Private CoreAudio Helpers

    private func deviceName(for deviceID: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfName: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &cfName) == noErr,
              let name = cfName?.takeUnretainedValue() as String? else {
            return nil
        }
        return name
    }

    private func nominalSampleRate(for deviceID: AudioDeviceID) -> Double {
        var sampleRate: Float64 = 48_000
        var size = UInt32(MemoryLayout<Float64>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &sampleRate)
        return status == noErr ? sampleRate : 48_000
    }

    private func channelCount(for deviceID: AudioDeviceID, scope: AudioObjectPropertyScope) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr,
              size > 0 else {
            return 0
        }
        let rawBuffer = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { rawBuffer.deallocate() }
        let bufferList = rawBuffer.bindMemory(to: AudioBufferList.self, capacity: 1)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, bufferList) == noErr else {
            return 0
        }
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private func transportDescription(for deviceID: AudioDeviceID) -> String {
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &transport) == noErr else {
            return "Audio"
        }
        switch transport {
        case kAudioDeviceTransportTypeBluetooth: return "Bluetooth Classic"
        case kAudioDeviceTransportTypeBluetoothLE: return "Bluetooth LE Audio"
        case kAudioDeviceTransportTypeUSB: return "USB Audio"
        case kAudioDeviceTransportTypeBuiltIn: return "Built-In"
        case kAudioDeviceTransportTypeAirPlay: return "AirPlay"
        default: return "External Audio"
        }
    }
}
