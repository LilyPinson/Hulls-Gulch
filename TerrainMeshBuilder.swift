import Foundation
import SceneKit

/// Loads the compact triangle mesh prepared from hullsGulchFullRenderMesh.ply.
/// Its vertices are already rotated from Blender's Z-up axes into the app's
/// +X east, +Y up, -Z north scene frame and registered against PointCloud.bin.
enum TerrainMeshBuilder {
    private static let resourceName = "TerrainMesh"
    private static let headerSize = 16
    private static let vertexStride = 28
    private static let faceStride = 12

    static func makeNode() -> SCNNode? {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "bin"),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            print("[TerrainMesh] \(resourceName).bin not found in bundle.")
            return nil
        }

        guard data.count >= headerSize,
              let layout = data.withUnsafeBytes({ raw -> (vertexCount: Int, faceCount: Int)? in
                  guard raw.count >= headerSize else { return nil }
                  let magic = String(bytes: raw[0..<8], encoding: .ascii)
                  guard magic == "HGMSH001" else { return nil }
                  let vertexCount = Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: 8, as: UInt32.self)))
                  let faceCount = Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: 12, as: UInt32.self)))
                  guard vertexCount > 0, faceCount > 0 else { return nil }
                  let expectedSize = headerSize + vertexCount * vertexStride + faceCount * faceStride
                  guard raw.count == expectedSize else { return nil }
                  return (vertexCount, faceCount)
              }) else {
            print("[TerrainMesh] \(resourceName).bin has an invalid header or size.")
            return nil
        }

        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var colors: [SIMD4<Float>] = []
        positions.reserveCapacity(layout.vertexCount)
        normals.reserveCapacity(layout.vertexCount)
        colors.reserveCapacity(layout.vertexCount)

        let facesOffset = headerSize + layout.vertexCount * vertexStride
        let faceData = data.subdata(in: facesOffset..<data.count)

        data.withUnsafeBytes { raw in
            for index in 0..<layout.vertexCount {
                let offset = headerSize + index * vertexStride
                let x = raw.loadUnaligned(fromByteOffset: offset, as: Float.self)
                let y = raw.loadUnaligned(fromByteOffset: offset + 4, as: Float.self)
                let z = raw.loadUnaligned(fromByteOffset: offset + 8, as: Float.self)
                let nx = raw.loadUnaligned(fromByteOffset: offset + 12, as: Float.self)
                let ny = raw.loadUnaligned(fromByteOffset: offset + 16, as: Float.self)
                let nz = raw.loadUnaligned(fromByteOffset: offset + 20, as: Float.self)
                let red = Float(raw[offset + 24]) / 255
                let green = Float(raw[offset + 25]) / 255
                let blue = Float(raw[offset + 26]) / 255
                let alpha = Float(raw[offset + 27]) / 255

                positions.append(SCNVector3(x, y, z))
                normals.append(SCNVector3(nx, ny, nz))
                colors.append(SIMD4<Float>(red, green, blue, alpha))
            }
        }

        let positionData = positions.withUnsafeBufferPointer { Data(buffer: $0) }
        let normalData = normals.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorData = colors.withUnsafeBufferPointer { Data(buffer: $0) }

        let positionSource = SCNGeometrySource(
            data: positionData,
            semantic: .vertex,
            vectorCount: positions.count,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SCNVector3>.stride
        )
        let normalSource = SCNGeometrySource(
            data: normalData,
            semantic: .normal,
            vectorCount: normals.count,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SCNVector3>.stride
        )
        let colorSource = SCNGeometrySource(
            data: colorData,
            semantic: .color,
            vectorCount: colors.count,
            usesFloatComponents: true,
            componentsPerVector: 4,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SIMD4<Float>>.stride
        )

        let element = SCNGeometryElement(
            data: faceData,
            primitiveType: .triangles,
            primitiveCount: layout.faceCount,
            bytesPerIndex: MemoryLayout<UInt32>.size
        )

        let geometry = SCNGeometry(sources: [positionSource, normalSource, colorSource], elements: [element])
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.isDoubleSided = true
        geometry.materials = [material]

        let node = SCNNode(geometry: geometry)
        node.name = "TerrainMesh"
        return node
    }
}
