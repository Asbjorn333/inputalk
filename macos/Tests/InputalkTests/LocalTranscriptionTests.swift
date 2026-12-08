import AVFoundation
import XCTest
@testable import Inputalk

final class LocalTranscriptionTests: XCTestCase {
    @MainActor
    func testTranscribesLocalAudio() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let audioPath = environment["INPUTALK_TEST_AUDIO"] else {
            throw XCTSkip("Set INPUTALK_TEST_AUDIO to a 16 kHz mono WAV to run the real-model smoke test.")
        }
        let model = environment["INPUTALK_TEST_MODEL"] ?? ModelLifecycle.parakeetVariant
        let modelDirectory = environment["INPUTALK_TEST_MODEL_DIRECTORY"].map { URL(fileURLWithPath: $0) }
            ?? TranscriptionService.modelsDirectory
        let suite = "InputalkTests.localTranscription.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(model, forKey: "selectedModel")

        let audio = try AVAudioFile(forReading: URL(fileURLWithPath: audioPath))
        XCTAssertEqual(audio.processingFormat.sampleRate, 16_000)
        XCTAssertEqual(audio.processingFormat.channelCount, 1)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(
            pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)))
        try audio.read(into: buffer)
        let channel = try XCTUnwrap(buffer.floatChannelData?[0])
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))

        let service = TranscriptionService(modelsDirectory: modelDirectory, defaults: defaults)
        XCTAssertEqual(service.selectedModel, model)
        let transcription = try await service.transcribe(audioSamples: samples)
        XCTAssertEqual(service.modelState, .ready)
        let normalized = transcription.lowercased()
        XCTAssertTrue(normalized.contains("private transcription"), transcription)
        XCTAssertTrue(normalized.contains("macbook"), transcription)
    }
}
