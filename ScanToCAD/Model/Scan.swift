import Foundation
import UIKit

struct Scan: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var createdAt: Date
    var meshFileName: String
    var thumbnailFileName: String?

    init(id: UUID = UUID(), name: String, createdAt: Date = Date(), meshFileName: String, thumbnailFileName: String? = nil) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.meshFileName = meshFileName
        self.thumbnailFileName = thumbnailFileName
    }

    var meshURL: URL { ScanStorage.scansDirectory.appendingPathComponent(meshFileName) }
    var thumbnailURL: URL? { thumbnailFileName.map { ScanStorage.scansDirectory.appendingPathComponent($0) } }
}

enum ScanStorage {
    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var scansDirectory: URL {
        let dir = documentsDirectory.appendingPathComponent("Scans", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static var indexURL: URL {
        scansDirectory.appendingPathComponent("index.json")
    }

    static func workingDirectory(for scanID: UUID) -> URL {
        let dir = scansDirectory.appendingPathComponent(scanID.uuidString, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }
}

@MainActor
final class ScanLibrary: ObservableObject {
    @Published private(set) var scans: [Scan] = []

    init() { load() }

    func load() {
        guard let data = try? Data(contentsOf: ScanStorage.indexURL),
              let decoded = try? JSONDecoder().decode([Scan].self, from: data) else {
            scans = []
            return
        }
        scans = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    func add(_ scan: Scan) {
        scans.insert(scan, at: 0)
        save()
    }

    func remove(_ scan: Scan) {
        scans.removeAll { $0.id == scan.id }
        try? FileManager.default.removeItem(at: ScanStorage.workingDirectory(for: scan.id))
        try? FileManager.default.removeItem(at: scan.meshURL)
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(scans) else { return }
        try? data.write(to: ScanStorage.indexURL, options: .atomic)
    }
}
