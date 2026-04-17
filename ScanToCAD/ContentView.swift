import SwiftUI
import RealityKit

struct ContentView: View {
    @EnvironmentObject var library: ScanLibrary
    @State private var showingCapture = false
    @State private var unsupportedMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if library.scans.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(library.scans) { scan in
                            NavigationLink(value: scan) {
                                ScanRow(scan: scan)
                            }
                        }
                        .onDelete { indexSet in
                            indexSet.map { library.scans[$0] }.forEach(library.remove)
                        }
                    }
                }
            }
            .navigationTitle("ScanToCAD")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        startCapture()
                    } label: {
                        Label("New Scan", systemImage: "plus.viewfinder")
                    }
                }
            }
            .navigationDestination(for: Scan.self) { scan in
                ScanDetailView(scan: scan)
            }
            .sheet(isPresented: $showingCapture) {
                CaptureFlowView()
            }
            .alert("Device not supported",
                   isPresented: Binding(get: { unsupportedMessage != nil },
                                        set: { if !$0 { unsupportedMessage = nil } })) {
                Button("OK", role: .cancel) { unsupportedMessage = nil }
            } message: {
                Text(unsupportedMessage ?? "")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "cube.transparent")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)
            Text("No scans yet")
                .font(.title3).bold()
            Text("Tap the + button to capture your first object.\nWorks best on small items, 5–30 cm, in even lighting.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }

    private func startCapture() {
        if !ObjectCaptureSession.isSupported {
            unsupportedMessage = "This iPhone doesn't support on-device Object Capture. A LiDAR-equipped iPhone Pro running iOS 17 or later is required."
            return
        }
        showingCapture = true
    }
}

struct ScanRow: View {
    let scan: Scan

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                Text(scan.name).font(.headline)
                Text(scan.createdAt, style: .date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let url = scan.thumbnailURL, let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            ZStack {
                Color.secondary.opacity(0.15)
                Image(systemName: "cube").foregroundStyle(.secondary)
            }
        }
    }
}
