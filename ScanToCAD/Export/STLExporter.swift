import Foundation
import ModelIO
import simd

enum STLExportError: LocalizedError {
    case cannotLoadMesh
    case noTriangles
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .cannotLoadMesh: return "Could not load the mesh for export."
        case .noTriangles: return "The mesh contains no triangles."
        case .writeFailed(let reason): return "Writing STL failed: \(reason)"
        }
    }
}

enum STLExporter {
    /// Writes a binary STL by walking MDLMesh submeshes directly.
    /// More reliable than MDLAsset.export(to:) for STL — ModelIO's STL writer
    /// has been inconsistent across iOS versions.
    static func export(meshAt url: URL, to destination: URL) throws {
        let asset = MDLAsset(url: url)

        var triangles: [Triangle] = []
        triangles.reserveCapacity(1 << 16)

        for index in 0..<asset.count {
            guard let object = asset.object(at: index) as? MDLObject else { continue }
            walk(object: object, transform: matrix_identity_float4x4, into: &triangles)
        }

        guard !triangles.isEmpty else { throw STLExportError.noTriangles }

        try write(triangles: triangles, to: destination)
    }

    private static func walk(object: MDLObject,
                             transform: matrix_float4x4,
                             into triangles: inout [Triangle]) {
        let combined: matrix_float4x4
        if let t = object.transform {
            combined = transform * t.matrix
        } else {
            combined = transform
        }

        if let mesh = object as? MDLMesh {
            extract(mesh: mesh, transform: combined, into: &triangles)
        }
        for child in object.children.objects {
            walk(object: child, transform: combined, into: &triangles)
        }
    }

    private static func extract(mesh: MDLMesh,
                                transform: matrix_float4x4,
                                into triangles: inout [Triangle]) {
        guard let positionAttribute = mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributePosition, as: .float3) else {
            return
        }
        let positionBytes = positionAttribute.dataStart
        let positionStride = positionAttribute.stride

        let positionFor: (Int) -> SIMD3<Float> = { vertexIndex in
            let ptr = positionBytes.advanced(by: vertexIndex * positionStride).assumingMemoryBound(to: Float.self)
            return SIMD3<Float>(ptr[0], ptr[1], ptr[2])
        }

        guard let submeshes = mesh.submeshes else { return }
        for case let submesh as MDLSubmesh in submeshes {
            let indexMap = submesh.indexBuffer(asIndexType: .uInt32).map()
            let indices = indexMap.bytes.assumingMemoryBound(to: UInt32.self)
            let indexCount = submesh.indexCount

            switch submesh.geometryType {
            case .triangles:
                var i = 0
                while i + 3 <= indexCount {
                    let a = positionFor(Int(indices[i]))
                    let b = positionFor(Int(indices[i + 1]))
                    let c = positionFor(Int(indices[i + 2]))
                    triangles.append(Triangle(a: transformPoint(a, transform),
                                              b: transformPoint(b, transform),
                                              c: transformPoint(c, transform)))
                    i += 3
                }
            case .triangleStrips:
                var i = 2
                while i < indexCount {
                    let a = positionFor(Int(indices[i - 2]))
                    let b = positionFor(Int(indices[i - 1]))
                    let c = positionFor(Int(indices[i]))
                    triangles.append(Triangle(a: transformPoint(a, transform),
                                              b: transformPoint(b, transform),
                                              c: transformPoint(c, transform)))
                    i += 1
                }
            default:
                continue
            }
        }
    }

    private static func transformPoint(_ p: SIMD3<Float>, _ m: matrix_float4x4) -> SIMD3<Float> {
        let v = m * SIMD4<Float>(p.x, p.y, p.z, 1)
        return SIMD3<Float>(v.x, v.y, v.z)
    }

    private static func write(triangles: [Triangle], to url: URL) throws {
        var data = Data()
        data.append(Data(count: 80))
        var count = UInt32(triangles.count)
        withUnsafeBytes(of: &count) { data.append(contentsOf: $0) }

        for t in triangles {
            let n = t.normal
            appendFloat(n.x, into: &data)
            appendFloat(n.y, into: &data)
            appendFloat(n.z, into: &data)
            appendFloat(t.a.x, into: &data); appendFloat(t.a.y, into: &data); appendFloat(t.a.z, into: &data)
            appendFloat(t.b.x, into: &data); appendFloat(t.b.y, into: &data); appendFloat(t.b.z, into: &data)
            appendFloat(t.c.x, into: &data); appendFloat(t.c.y, into: &data); appendFloat(t.c.z, into: &data)
            var attr: UInt16 = 0
            withUnsafeBytes(of: &attr) { data.append(contentsOf: $0) }
        }

        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw STLExportError.writeFailed(error.localizedDescription)
        }
    }

    private static func appendFloat(_ value: Float, into data: inout Data) {
        var v = value
        withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
    }

    private struct Triangle {
        let a, b, c: SIMD3<Float>
        var normal: SIMD3<Float> {
            let n = simd_cross(b - a, c - a)
            let len = simd_length(n)
            return len > 0 ? n / len : SIMD3<Float>(0, 0, 1)
        }
    }
}
