import Foundation
import RealityKit
import Combine
import os

@MainActor
final class CaptureCoordinator: ObservableObject {
    enum Phase: Equatable {
        case idle
        case preparing
        case capturing
        case reconstructing(progress: Double)
        case completed(meshURL: URL)
        case failed(message: String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var userFacingHint: String = "Point at your object"
    @Published private(set) var canFinish: Bool = false

    let scanID = UUID()
    private(set) var session: ObjectCaptureSession?

    private var workingDirectory: URL { ScanStorage.workingDirectory(for: scanID) }
    private var imagesDirectory: URL { workingDirectory.appendingPathComponent("images", isDirectory: true) }
    private var snapshotsDirectory: URL { workingDirectory.appendingPathComponent("snapshots", isDirectory: true) }
    private var outputURL: URL { workingDirectory.appendingPathComponent("\(scanID.uuidString).usdz") }

    private var stateObservation: Task<Void, Never>?
    private var reconstructionTask: Task<Void, Never>?
    private let log = Logger(subsystem: "com.yourname.ScanToCAD", category: "CaptureCoordinator")

    func start() async {
        guard phase == .idle else { return }
        phase = .preparing

        do {
            try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: snapshotsDirectory, withIntermediateDirectories: true)
        } catch {
            fail("Could not create working directory: \(error.localizedDescription)")
            return
        }

        let session = ObjectCaptureSession()
        self.session = session

        var configuration = ObjectCaptureSession.Configuration()
        configuration.checkpointDirectory = workingDirectory.appendingPathComponent("checkpoints", isDirectory: true)
        try? FileManager.default.createDirectory(at: configuration.checkpointDirectory!, withIntermediateDirectories: true)

        session.start(imagesDirectory: imagesDirectory, configuration: configuration)
        phase = .capturing
        observeSession(session)
    }

    func finishCapture() {
        guard let session else { return }
        session.finish()
    }

    func cancel() {
        stateObservation?.cancel()
        reconstructionTask?.cancel()
        session?.cancel()
        session = nil
        phase = .idle
    }

    private func observeSession(_ session: ObjectCaptureSession) {
        stateObservation = Task { [weak self] in
            for await state in session.stateUpdates {
                await self?.handle(state: state, session: session)
            }
        }
    }

    private func handle(state: ObjectCaptureSession.CaptureState, session: ObjectCaptureSession) async {
        switch state {
        case .initializing:
            userFacingHint = "Initializing…"
        case .ready:
            userFacingHint = "Point at the object, then tap Continue on the overlay."
            canFinish = false
        case .detecting:
            userFacingHint = "Adjust the bounding box around the object."
            canFinish = false
        case .capturing:
            let count = session.numberOfShotsTaken
            let needed = session.feedback
            userFacingHint = "Captured \(count) images. \(hintString(for: needed))"
            canFinish = count >= 20
        case .finishing:
            userFacingHint = "Finishing…"
            canFinish = false
        case .completed:
            canFinish = false
            await startReconstruction()
        case .failed(let error):
            fail("Capture failed: \(error.localizedDescription)")
        @unknown default:
            break
        }
    }

    private func hintString(for feedback: Set<ObjectCaptureSession.Feedback>) -> String {
        if feedback.contains(.objectTooClose) { return "Move further from the object." }
        if feedback.contains(.objectTooFar) { return "Move closer." }
        if feedback.contains(.movingTooFast) { return "Slow down." }
        if feedback.contains(.environmentLowLight) { return "Need more light." }
        if feedback.contains(.environmentTooDark) { return "Too dark — add light." }
        return "Walk around the object slowly."
    }

    private func startReconstruction() async {
        phase = .reconstructing(progress: 0)
        reconstructionTask = Task.detached(priority: .userInitiated) { [imagesDirectory, outputURL, weak self] in
            do {
                var configuration = PhotogrammetrySession.Configuration()
                configuration.featureSensitivity = .normal
                configuration.sampleOrdering = .sequential

                let session = try PhotogrammetrySession(input: imagesDirectory, configuration: configuration)
                let request = PhotogrammetrySession.Request.modelFile(url: outputURL, detail: .reduced)
                try session.process(requests: [request])

                for try await output in session.outputs {
                    switch output {
                    case .requestProgress(_, let fraction):
                        await MainActor.run { self?.phase = .reconstructing(progress: fraction) }
                    case .requestComplete(_, let result):
                        if case .modelFile(let url) = result {
                            await MainActor.run { self?.phase = .completed(meshURL: url) }
                        }
                    case .requestError(_, let error):
                        await MainActor.run { self?.fail("Reconstruction error: \(error.localizedDescription)") }
                    case .processingComplete:
                        break
                    case .processingCancelled:
                        await MainActor.run { self?.fail("Reconstruction cancelled.") }
                    case .invalidSample(_, let reason):
                        await MainActor.run { self?.log.warning("Invalid sample: \(reason)") }
                    default:
                        break
                    }
                }
            } catch {
                await MainActor.run { self?.fail("Could not start reconstruction: \(error.localizedDescription)") }
            }
        }
    }

    private func fail(_ message: String) {
        log.error("\(message)")
        phase = .failed(message: message)
    }
}
