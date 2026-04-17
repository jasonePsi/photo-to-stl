import SwiftUI
import SceneKit
import UniformTypeIdentifiers

struct ScanDetailView: View {
    let scan: Scan

    @State private var isExportingSTL = false
    @State private var isExportingPDF = false
    @State private var exportError: String?
    @State private var shareURL: URL?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                MeshPreview(url: scan.meshURL)
                    .frame(height: 320)
                    .background(Color.black.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                VStack(spacing: 12) {
                    Button {
                        exportSTL()
                    } label: {
                        Label(isExportingSTL ? "Preparing STL…" : "Export STL", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isExportingSTL || isExportingPDF)

                    Button {
                        exportPDF()
                    } label: {
                        Label(isExportingPDF ? "Preparing PDF…" : "Export Technical Drawing (PDF)", systemImage: "doc.richtext")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isExportingSTL || isExportingPDF)
                }
                .padding(.horizontal)
            }
            .padding(.vertical)
        }
        .navigationTitle(scan.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(get: {
            shareURL.map { IdentifiableURL(url: $0) }
        }, set: { newValue in
            shareURL = newValue?.url
        })) { wrapper in
            ShareSheet(items: [wrapper.url])
        }
        .alert("Export failed",
               isPresented: Binding(get: { exportError != nil },
                                    set: { if !$0 { exportError = nil } })) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
    }

    private func exportSTL() {
        isExportingSTL = true
        Task.detached(priority: .userInitiated) {
            do {
                let dest = ScanStorage.workingDirectory(for: scan.id)
                    .appendingPathComponent("\(scan.name).stl")
                try STLExporter.export(meshAt: scan.meshURL, to: dest)
                await MainActor.run {
                    shareURL = dest
                    isExportingSTL = false
                }
            } catch {
                await MainActor.run {
                    exportError = error.localizedDescription
                    isExportingSTL = false
                }
            }
        }
    }

    private func exportPDF() {
        isExportingPDF = true
        Task.detached(priority: .userInitiated) {
            do {
                let views = try OrthographicRenderer.renderAllViews(meshURL: scan.meshURL,
                                                                    viewportSize: CGSize(width: 1024, height: 1024))
                let dest = ScanStorage.workingDirectory(for: scan.id)
                    .appendingPathComponent("\(scan.name).pdf")
                try TechnicalDrawingPDF.write(scan: scan, views: views, to: dest)
                await MainActor.run {
                    shareURL = dest
                    isExportingPDF = false
                }
            } catch {
                await MainActor.run {
                    exportError = error.localizedDescription
                    isExportingPDF = false
                }
            }
        }
    }
}

struct MeshPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.autoenablesDefaultLighting = true
        view.allowsCameraControl = true
        view.backgroundColor = .clear
        if let scene = try? SCNScene(url: url, options: nil) {
            view.scene = scene
        } else {
            view.scene = SCNScene()
        }
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        if let scene = try? SCNScene(url: url, options: nil) {
            uiView.scene = scene
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct IdentifiableURL: Identifiable {
    let url: URL
    var id: URL { url }
}
