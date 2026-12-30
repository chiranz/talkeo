import AVFoundation
import TinyFlowCore

/// Captures the default input as 16 kHz mono. One instance per dictation, used only on `queue`.
final class Microphone {
    static let queue = DispatchQueue(label: "tinyflow.audio", qos: .userInteractive)

    private let engine = AVAudioEngine()
    private var observer: NSObjectProtocol?

    /// `onFailure` is called on `queue` if the input is lost later on.
    func start(onSamples: @escaping ([Float]) -> Void, onFailure: @escaping (Error) -> Void) throws {
        // macOS stops the engine when the input changes, for example when AirPods connect. Carry on with the new one.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            Self.queue.async {
                guard let self, self.observer != nil, !self.engine.isRunning else { return }
                self.engine.inputNode.removeTap(onBus: 0)
                do { try self.listen(onSamples) } catch { onFailure(error) }
            }
        }
        try listen(onSamples)
    }

    func stop() {
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    private func listen(_ onSamples: @escaping ([Float]) -> Void) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              let mono = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1),
              let target = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
              let converter = AVAudioConverter(from: mono, to: target)
        else { throw EngineError(message: "No microphone found") }

        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            guard let channel = buffer.floatChannelData?[0],
                  let source = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: buffer.frameLength),
                  let output = AVAudioPCMBuffer(
                      pcmFormat: target,
                      frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * 16_000 / format.sampleRate) + 64)
            else { return }
            source.frameLength = buffer.frameLength
            source.floatChannelData![0].update(from: channel, count: Int(buffer.frameLength))
            var isSupplied = false
            converter.convert(to: output, error: nil) { _, status in
                status.pointee = isSupplied ? .noDataNow : .haveData
                defer { isSupplied = true }
                return isSupplied ? nil : source
            }
            onSamples(Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength))))
        }
        engine.prepare()
        try engine.start()
    }
}
