// Renders the 3D set's pieces (CatanBoardGenerator/Pieces/set3d_*.png) to transparent PNGs
// with a fixed orthographic camera, a key light with soft shadows, and ambient occlusion.
//
//     swift Tools/set3d_render.swift jobs.json
//
// jobs.json is a list of pieces to draw. Each names a vertex file (`mesh`): unindexed
// triangles as little-endian float32, nine per vertex (x y z in millimetres with z up, the
// normal, then r g b in 0…1), taken from the print package's 3MF plates. The app's images
// use elevation 70 at 5 px/mm (tiles 84 × 110 mm, ports 48 × 56 mm) and, for the number
// tokens, elevation 90 at 10 px/mm, 27 × 27 mm, flat. The `_hd` copies are the same jobs at
// twice the px/mm.
import AppKit
import Metal
import SceneKit

struct Job: Decodable {
    let mesh: String        // float32 file: per vertex x y z nx ny nz r g b (unindexed triangles, mm, z up)
    let out: String
    let elevation: Double   // degrees above the ground plane the camera looks from (90 = straight down)
    let pxPerMM: Double
    let widthMM: Double
    let heightMM: Double    // canvas height in screen millimetres; the look-at point is the canvas centre
    let ssao: Bool
    let flat: Bool?     // no shading: the model's own colours
}

let jobs = try JSONDecoder().decode([Job].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
guard let device = MTLCreateSystemDefaultDevice() else { fatalError("no Metal device") }
let renderer = SCNRenderer(device: device, options: nil)

func geometry(_ path: String) -> SCNGeometry {
    let data = try! Data(contentsOf: URL(fileURLWithPath: path))
    let stride = 9 * MemoryLayout<Float>.size
    let count = data.count / stride
    func source(_ semantic: SCNGeometrySource.Semantic, _ offset: Int) -> SCNGeometrySource {
        SCNGeometrySource(data: data, semantic: semantic, vectorCount: count, usesFloatComponents: true,
                          componentsPerVector: 3, bytesPerComponent: 4, dataOffset: offset * 4, dataStride: stride)
    }
    let indices = (0..<Int32(count)).map { $0 }
    let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
    let g = SCNGeometry(sources: [source(.vertex, 0), source(.normal, 3), source(.color, 6)], elements: [element])
    let m = SCNMaterial()
    m.lightingModel = .lambert
    m.diffuse.contents = NSColor.white
    m.isDoubleSided = true
    g.materials = [m]
    return g
}

for job in jobs {
    let scene = SCNScene()
    scene.background.contents = NSColor.clear

    let node = SCNNode(geometry: geometry(job.mesh))
    // mesh is z-up; SceneKit is y-up
    node.eulerAngles = SCNVector3(-CGFloat.pi / 2, 0, 0)
    scene.rootNode.addChildNode(node)

    let camera = SCNCamera()
    camera.usesOrthographicProjection = true
    camera.orthographicScale = job.heightMM / 2
    camera.zNear = 1
    camera.zFar = 2000
    if job.ssao {
        camera.screenSpaceAmbientOcclusionIntensity = 0.9
        camera.screenSpaceAmbientOcclusionRadius = 3
        camera.screenSpaceAmbientOcclusionBias = 0.05
        camera.screenSpaceAmbientOcclusionDepthThreshold = 2
        camera.screenSpaceAmbientOcclusionNormalThreshold = 0.3
    }
    let cameraNode = SCNNode()
    cameraNode.camera = camera
    let e = job.elevation * .pi / 180
    cameraNode.position = SCNVector3(0, 600 * sin(e), 600 * cos(e))
    cameraNode.eulerAngles = SCNVector3(-e, 0, 0)
    scene.rootNode.addChildNode(cameraNode)

    let flat = job.flat ?? false
    let key = SCNLight()
    key.type = .directional
    key.intensity = flat ? 0 : 1150
    key.castsShadow = !flat
    key.automaticallyAdjustsShadowProjection = true
    key.shadowMapSize = CGSize(width: 4096, height: 4096)
    key.shadowSampleCount = 32
    key.shadowRadius = 5
    key.shadowColor = NSColor(white: 0, alpha: 0.5)
    key.shadowBias = 1
    let keyNode = SCNNode()
    keyNode.light = key
    keyNode.position = SCNVector3(-300, 480, 260)
    keyNode.look(at: SCNVector3(0, 0, 0))
    scene.rootNode.addChildNode(keyNode)

    let fill = SCNLight()
    fill.type = .directional
    fill.intensity = flat ? 0 : 220
    let fillNode = SCNNode()
    fillNode.light = fill
    fillNode.position = SCNVector3(320, 260, 260)
    fillNode.look(at: SCNVector3(0, 0, 0))
    scene.rootNode.addChildNode(fillNode)

    let ambient = SCNLight()
    ambient.type = .ambient
    ambient.intensity = flat ? 1000 : 330
    let ambientNode = SCNNode()
    ambientNode.light = ambient
    scene.rootNode.addChildNode(ambientNode)

    renderer.scene = scene
    renderer.pointOfView = cameraNode
    let size = CGSize(width: (job.widthMM * job.pxPerMM).rounded(), height: (job.heightMM * job.pxPerMM).rounded())
    let image = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else { fatalError("no image for \(job.out)") }
    try png.write(to: URL(fileURLWithPath: job.out))
    print("wrote", job.out, rep.pixelsWide, "x", rep.pixelsHigh)
}
