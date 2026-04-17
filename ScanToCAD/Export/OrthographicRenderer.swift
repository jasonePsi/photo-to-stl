import Foundation
import SceneKit
import UIKit
import simd

enum OrthographicRendererError: LocalizedError {
    case cannotLoadScene
    case emptyBoundingBox
    var errorDescription: String? {
        switch self {
        case .cannotLoadScene: return "Could not load the mesh as a SceneKit scene."
        case .emptyBoundingBox: return "Mesh has no geometry to render."
        }
    }
}

struct OrthographicViews {
    let front: UIImage
    let top: UIImage
    let side: UIImage
    /// Object extents in meters, axis-aligned: width (X), height (Y), depth (Z).
    let extentsMeters: SIMD3<Float>
}

enum OrthographicRenderer {
    static func renderAllViews(meshURL: URL, viewportSize: CGSize) throws -> OrthographicViews {
        guard let scene = try? SCNScene(url: meshURL, options: [.convertToYUp: true]) else {
            throw OrthographicRendererError.cannotLoadScene
        }

        applyEdgeMaterial(to: scene.rootNode)

        let (minV, maxV) = boundingBox(of: scene.rootNode)
        let extents = maxV - minV
        guard extents.x > 0 && extents.y > 0 && extents.z > 0 else {
            throw OrthographicRendererError.emptyBoundingBox
        }
        let center = (minV + maxV) / 2

        let front = renderOrthographic(scene: scene,
                                       size: viewportSize,
                                       cameraOffset: SIMD3<Float>(0, 0, largest(extents) * 2),
                                       up: SIMD3<Float>(0, 1, 0),
                                       look: center,
                                       frameWidth: extents.x,
                                       frameHeight: extents.y)

        let top = renderOrthographic(scene: scene,
                                     size: viewportSize,
                                     cameraOffset: SIMD3<Float>(0, largest(extents) * 2, 0),
                                     up: SIMD3<Float>(0, 0, -1),
                                     look: center,
                                     frameWidth: extents.x,
                                     frameHeight: extents.z)

        let side = renderOrthographic(scene: scene,
                                      size: viewportSize,
                                      cameraOffset: SIMD3<Float>(largest(extents) * 2, 0, 0),
                                      up: SIMD3<Float>(0, 1, 0),
                                      look: center,
                                      frameWidth: extents.z,
                                      frameHeight: extents.y)

        return OrthographicViews(front: front, top: top, side: side, extentsMeters: extents)
    }

    private static func largest(_ v: SIMD3<Float>) -> Float {
        return max(max(v.x, v.y), v.z)
    }

    private static func renderOrthographic(scene: SCNScene,
                                           size: CGSize,
                                           cameraOffset: SIMD3<Float>,
                                           up: SIMD3<Float>,
                                           look: SIMD3<Float>,
                                           frameWidth: Float,
                                           frameHeight: Float) -> UIImage {
        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        let aspect = Float(size.width / size.height)
        let frameAspect = frameWidth / frameHeight
        let margin: Float = 1.1
        if frameAspect > aspect {
            camera.orthographicScale = Double(frameWidth / 2 / aspect * margin)
        } else {
            camera.orthographicScale = Double(frameHeight / 2 * margin)
        }
        camera.zNear = 0.01
        camera.zFar = Double(largest(SIMD3<Float>(abs(cameraOffset.x), abs(cameraOffset.y), abs(cameraOffset.z))) * 4)
        cameraNode.camera = camera

        let position = look + cameraOffset
        cameraNode.simdPosition = position
        cameraNode.simdLook(at: look, up: up, localFront: SIMD3<Float>(0, 0, -1))
        scene.rootNode.addChildNode(cameraNode)

        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = scene
        renderer.pointOfView = cameraNode

        let image = renderer.snapshot(atTime: 0,
                                      with: size,
                                      antialiasingMode: .multisampling4X)

        cameraNode.removeFromParentNode()
        return image
    }

    private static func applyEdgeMaterial(to root: SCNNode) {
        root.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry else { return }
            let filled = SCNMaterial()
            filled.diffuse.contents = UIColor.white
            filled.lightingModel = .constant
            filled.isDoubleSided = true

            let edges = SCNMaterial()
            edges.diffuse.contents = UIColor.black
            edges.fillMode = .lines
            edges.lightingModel = .constant
            edges.isDoubleSided = true
            edges.readsFromDepthBuffer = true
            edges.writesToDepthBuffer = false

            geometry.materials = [filled, edges]
        }
    }

    private static func boundingBox(of node: SCNNode) -> (SIMD3<Float>, SIMD3<Float>) {
        var minV = SIMD3<Float>(.greatestFiniteMagnitude, .greatestFiniteMagnitude, .greatestFiniteMagnitude)
        var maxV = SIMD3<Float>(-.greatestFiniteMagnitude, -.greatestFiniteMagnitude, -.greatestFiniteMagnitude)

        node.enumerateHierarchy { child, _ in
            guard child.geometry != nil else { return }
            let box = child.boundingBox
            for corner in corners(of: box.min, and: box.max) {
                let world = child.convertPosition(SCNVector3(corner.x, corner.y, corner.z), to: nil)
                let w = SIMD3<Float>(Float(world.x), Float(world.y), Float(world.z))
                minV = simd_min(minV, w)
                maxV = simd_max(maxV, w)
            }
        }
        return (minV, maxV)
    }

    private static func corners(of a: SCNVector3, and b: SCNVector3) -> [SIMD3<Float>] {
        let ax = Float(a.x), ay = Float(a.y), az = Float(a.z)
        let bx = Float(b.x), by = Float(b.y), bz = Float(b.z)
        return [
            SIMD3<Float>(ax, ay, az), SIMD3<Float>(bx, ay, az),
            SIMD3<Float>(ax, by, az), SIMD3<Float>(bx, by, az),
            SIMD3<Float>(ax, ay, bz), SIMD3<Float>(bx, ay, bz),
            SIMD3<Float>(ax, by, bz), SIMD3<Float>(bx, by, bz),
        ]
    }
}
