import AVFoundation
import Foundation

/// Captures mono 16 kHz float PCM in memory for a single push-to-talk hold.
final class Recorder {
    private(set) var engine = AVAudioEngine()
    private(set) var restarts = 0
    private let lock = NSLock()
    private var pcm: [Float] = []
    private var failure: Error?
    private var meter: Float = 0
    private var hasTap = false

    func start() throws {
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0,
              let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                               sampleRate: 16_000, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else {
            throw GossipError("No usable microphone input was found.")
        }
        converter.primeMethod = .none
        let ratio = outputFormat.sampleRate / inputFormat.sampleRate
        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }
            let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * ratio) + 128)
            guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else {
                self.saveFailure(GossipError("Could not allocate an audio conversion buffer."))
                return
            }
            var supplied = false
            var error: NSError?
            let status = converter.convert(to: output, error: &error) { _, inputStatus in
                if supplied {
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                supplied = true
                inputStatus.pointee = .haveData
                return buffer
            }
            if status == .error {
                self.saveFailure(error ?? GossipError("Could not convert microphone audio."))
                return
            }
            guard let channel = output.floatChannelData?[0], output.frameLength > 0 else { return }
            let samples = UnsafeBufferPointer(start: channel, count: Int(output.frameLength))
            let peak = samples.reduce(Float.zero) { max($0, abs($1)) }
            self.lock.lock()
            self.pcm.append(contentsOf: samples)
            self.meter = min(1, peak)
            self.lock.unlock()
        }
        hasTap = true
        do {
            try engine.start()
        } catch {
            stopEngine()
            throw error
        }
    }

    /// Reopens the current microphone and keeps the audio captured so far.
    func restart() throws {
        restarts += 1
        let old = engine
        removeTap()
        // An error from the old input must not discard the whole recording.
        lock.lock()
        failure = nil
        lock.unlock()
        engine = AVAudioEngine()
        // Stop the old engine last: closing the microphone first lets Bluetooth
        // leave call mode, which would change the input again.
        defer { old.stop() }
        try start()
    }

    func level() -> Float {
        lock.lock()
        defer { lock.unlock() }
        return meter
    }

    func finish() throws -> [Float] {
        stopEngine()
        lock.lock()
        defer { lock.unlock() }
        let samples = pcm
        pcm = []
        if let failure { throw failure }
        return samples
    }

    func cancel() { stopEngine() }

    private func stopEngine() {
        engine.stop()
        removeTap()
    }

    private func removeTap() {
        guard hasTap else { return }
        engine.inputNode.removeTap(onBus: 0)
        hasTap = false
    }

    private func saveFailure(_ error: Error) {
        lock.lock()
        if failure == nil { failure = error }
        lock.unlock()
    }
}
