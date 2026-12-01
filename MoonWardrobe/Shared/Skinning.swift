import SceneKit
import simd

/// 蒙皮网格的真实形状：用骨骼当前姿态在 CPU 上算顶点位置（从 Moon Studio SceneQuery 移植）。
/// FBX / glTF 的蒙皮网格显示位置由骨骼决定，原始几何的包围盒可能差 100 倍（cm vs m）。
enum Skinning {
    /// 蒙皮后的顶点（在 bones 的「世界」坐标里，即最顶层祖先节点的坐标系）。
    static func points(_ node: SCNNode, maxSamples: Int = 4000) -> [SIMD3<Float>]? {
        guard let skinner = node.skinner,
              let geometry = skinner.baseGeometry ?? node.geometry,
              let source = geometry.sources(for: .vertex).first,
              let flat = readScalars(source), source.componentsPerVector >= 3,
              let ibms = skinner.boneInverseBindTransforms,
              ibms.count == skinner.bones.count,
              let weights = readScalars(skinner.boneWeights),
              let joints = readScalars(skinner.boneIndices) else { return nil }
        let pc = source.componentsPerVector
        let count = flat.count / pc
        let comps = skinner.boneWeights.componentsPerVector
        guard comps > 0, skinner.boneIndices.componentsPerVector == comps,
              weights.count >= count * comps, joints.count >= count * comps else { return nil }
        let matrices = zip(skinner.bones, ibms).map { bone, ibm in
            bone.simdWorldTransform * simd_float4x4(ibm.scnMatrix4Value)
        }
        let step = max(1, count / maxSamples)
        var out: [SIMD3<Float>] = []
        var v = 0
        while v < count {
            let p = SIMD4<Float>(flat[v * pc], flat[v * pc + 1], flat[v * pc + 2], 1)
            var acc = SIMD4<Float>(repeating: 0)
            var total: Float = 0
            for k in 0..<comps {
                let w = weights[v * comps + k]
                let j = Int(joints[v * comps + k])
                guard w > 0, j >= 0, j < matrices.count else { continue }
                acc += w * (matrices[j] * p)
                total += w
            }
            if total > 1e-6 { out.append(SIMD3<Float>(acc.x, acc.y, acc.z) / total) }
            v += step
        }
        return out
    }

    static func readScalars(_ s: SCNGeometrySource) -> [Float]? {
        let comps = s.componentsPerVector, bpc = s.bytesPerComponent
        let stride = s.dataStride == 0 ? comps * bpc : s.dataStride
        let count = s.vectorCount
        guard count > 0, s.data.count >= s.dataOffset + (count - 1) * stride + comps * bpc else { return nil }
        return s.data.withUnsafeBytes { raw -> [Float]? in
            var out = [Float]()
            out.reserveCapacity(count * comps)
            for i in 0..<count {
                for c in 0..<comps {
                    let o = s.dataOffset + i * stride + c * bpc
                    if s.usesFloatComponents {
                        guard bpc == 4 else { return nil }
                        out.append(raw.loadUnaligned(fromByteOffset: o, as: Float.self))
                    } else {
                        switch bpc {
                        case 1: out.append(Float(raw.load(fromByteOffset: o, as: UInt8.self)))
                        case 2: out.append(Float(raw.loadUnaligned(fromByteOffset: o, as: UInt16.self)))
                        case 4: out.append(Float(raw.loadUnaligned(fromByteOffset: o, as: UInt32.self)))
                        default: return nil
                        }
                    }
                }
            }
            return out
        }
    }
}
