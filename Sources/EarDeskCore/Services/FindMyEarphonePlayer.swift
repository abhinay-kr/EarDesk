import Foundation
import AVFoundation

/// Plays a gentle, high-visibility directional locator chirp to Left, Right, or Both earphones.
public final class FindMyEarphonePlayer {
    public enum Channel: String, CaseIterable, Identifiable, Sendable {
        case left = "Left Bud"
        case both = "Both"
        case right = "Right Bud"

        public var id: String { rawValue }
    }

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var stopWorkItem: DispatchWorkItem?
    public private(set) var activeChannel: Channel?

    public var onPlaybackChanged: ((Channel?) -> Void)?

    public init() {}

    deinit {
        stop()
    }

    public func toggle(channel: Channel) {
        if activeChannel == channel {
            stop()
        } else {
            play(channel: channel)
        }
    }

    public func play(channel: Channel, durationSeconds: TimeInterval = 12.0) {
        stop()

        let engine = AVAudioEngine()
        let mainMixer = engine.mainMixerNode
        let outputFormat = engine.outputNode.outputFormat(forBus: 0)
        let sampleRate = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 48_000

        guard let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            return
        }

        var phase1: Double = 0
        var phase2: Double = 0
        var elapsedSamples: UInt64 = 0

        let leftGain: Float = (channel == .right) ? 0.0 : 1.0
        let rightGain: Float = (channel == .left) ? 0.0 : 1.0

        let node = AVAudioSourceNode(format: stereoFormat) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let twoPi = 2.0 * Double.pi

            for frame in 0..<Int(frameCount) {
                let timeSec = Double(elapsedSamples) / sampleRate
                elapsedSamples += 1

                // Rhythmic double-chirp pattern (1.1s cycle), smooth ramp-in over 2 seconds
                let ramp = min(1.0, timeSec / 2.0)
                let cyclePos = timeSec.truncatingRemainder(dividingBy: 1.1)

                let env1 = Self.pulseEnvelope(position: cyclePos, start: 0.05, duration: 0.16)
                let env2 = Self.pulseEnvelope(position: cyclePos, start: 0.27, duration: 0.22)
                let envelope = max(env1, env2)

                // Pleasant harmonic chime (1760 Hz + 2637 Hz, A6 + E7)
                let freq1 = (cyclePos < 0.24) ? 1760.0 : 2349.32
                let freq2 = freq1 * 1.5
                phase1 += twoPi * freq1 / sampleRate
                phase2 += twoPi * freq2 / sampleRate
                if phase1 > twoPi { phase1 -= twoPi }
                if phase2 > twoPi { phase2 -= twoPi }

                let sample = Float((sin(phase1) * 0.72 + sin(phase2) * 0.28) * envelope * ramp * 0.35)

                if abl.count >= 2 {
                    abl[0].mData?.assumingMemoryBound(to: Float.self)[frame] = sample * leftGain
                    abl[1].mData?.assumingMemoryBound(to: Float.self)[frame] = sample * rightGain
                } else if abl.count == 1 {
                    let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self)
                    ptr?[frame * 2] = sample * leftGain
                    ptr?[frame * 2 + 1] = sample * rightGain
                }
            }
            return noErr
        }

        engine.attach(node)
        engine.connect(node, to: mainMixer, format: stereoFormat)

        do {
            try engine.start()
            self.engine = engine
            self.sourceNode = node
            self.activeChannel = channel
            DispatchQueue.main.async { [weak self] in
                self?.onPlaybackChanged?(channel)
            }

            let work = DispatchWorkItem { [weak self] in
                self?.stop()
            }
            self.stopWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + durationSeconds, execute: work)
        } catch {
            self.engine = nil
            self.sourceNode = nil
            self.activeChannel = nil
        }
    }

    public func stop() {
        stopWorkItem?.cancel()
        stopWorkItem = nil
        engine?.stop()
        engine = nil
        sourceNode = nil
        if activeChannel != nil {
            activeChannel = nil
            DispatchQueue.main.async { [weak self] in
                self?.onPlaybackChanged?(nil)
            }
        }
    }

    private static func pulseEnvelope(position: Double, start: Double, duration: Double) -> Double {
        let t = position - start
        guard t >= 0, t <= duration else { return 0.0 }
        let normalized = t / duration
        // Smooth raised-cosine bell
        return 0.5 * (1.0 - cos(2.0 * Double.pi * normalized))
    }
}
