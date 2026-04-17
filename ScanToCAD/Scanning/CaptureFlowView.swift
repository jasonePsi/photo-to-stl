import SwiftUI
import RealityKit

struct CaptureFlowView: View {
    @EnvironmentObject var library: ScanLibrary
    @Environment(\.dismiss) private var dismiss
    @StateObject private var coordinator = CaptureCoordinator()
    @State private var scanName: String = "Scan \(Self.dateFormatter.string(from: Date()))"

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(titleForPhase)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            coordinator.cancel()
                            dismiss()
                        }
                    }
                }
        }
        .task {
            await coordinator.start()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch coordinator.phase {
        case .idle, .preparing:
            ProgressView("Preparing capture session…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .capturing:
            if let session = coordinator.session {
                ZStack(alignment: .bottom) {
                    ObjectCaptureView(session: session)
                        .ignoresSafeArea()
                    CaptureHUD(coordinator: coordinator)
                        .padding()
                }
            } else {
                ProgressView()
            }
        case .reconstructing(let progress):
            VStack(spacing: 16) {
                ProgressView(value: progress) {
                    Text("Reconstructing mesh")
                } currentValueLabel: {
                    Text("\(Int(progress * 100))%")
                }
                .progressViewStyle(.linear)
                .padding()
                Text("Running photogrammetry on-device. This may take a few minutes.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .completed(let meshURL):
            VStack(spacing: 20) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.green)
                Text("Scan complete")
                    .font(.title2).bold()
                TextField("Scan name", text: $scanName)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)
                Button("Save to library") {
                    saveScan(meshURL: meshURL)
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(.orange)
                Text("Capture failed")
                    .font(.title3).bold()
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                Button("Close") { dismiss() }
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var titleForPhase: String {
        switch coordinator.phase {
        case .idle, .preparing: return "Preparing"
        case .capturing: return "Capture"
        case .reconstructing: return "Reconstructing"
        case .completed: return "Done"
        case .failed: return "Error"
        }
    }

    private func saveScan(meshURL: URL) {
        let filename = "\(coordinator.scanID.uuidString).usdz"
        let finalURL = ScanStorage.workingDirectory(for: coordinator.scanID).appendingPathComponent(filename)
        if meshURL != finalURL {
            try? FileManager.default.removeItem(at: finalURL)
            try? FileManager.default.moveItem(at: meshURL, to: finalURL)
        }
        let scan = Scan(id: coordinator.scanID,
                        name: scanName.isEmpty ? "Untitled Scan" : scanName,
                        meshFileName: "\(coordinator.scanID.uuidString)/\(filename)",
                        thumbnailFileName: nil)
        library.add(scan)
        dismiss()
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, HH:mm"
        return f
    }()
}

private struct CaptureHUD: View {
    @ObservedObject var coordinator: CaptureCoordinator

    var body: some View {
        HStack(spacing: 12) {
            stateLabel
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(.ultraThinMaterial, in: Capsule())
            Spacer()
            if coordinator.canFinish {
                Button("Finish") { coordinator.finishCapture() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var stateLabel: some View {
        Text(coordinator.userFacingHint)
            .font(.callout.weight(.medium))
    }
}
