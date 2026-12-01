import Metal
import MetalKit
import simd

private struct FrameUniforms {
    var viewProjection: simd_float4x4
    var cameraPosition: SIMD4<Float>
    var lightDirection: SIMD4<Float>
    var lightColor: SIMD4<Float>
    var ambientColor: SIMD4<Float>
    var fogColor: SIMD4<Float>
}

private struct DrawUniforms {
    var model: simd_float4x4
    var normalMatrix: simd_float4x4
    var color: SIMD4<Float>
    var params: SIMD4<Float>
}

public enum RendererError: Error {
    case noMetalDevice
    case setupFailed(String)
}

/// Draws every visible ``Renderable`` in a ``State`` with Metal.
///
/// Opaque surfaces are drawn first with depth writes; translucent ones follow,
/// sorted back to front, with premultiplied alpha blending.
@MainActor
public final class Renderer {
    public static let colorFormat = MTLPixelFormat.bgra8Unorm
    public static let depthFormat = MTLPixelFormat.depth32Float
    public static let sampleCount = 4

    public let device: MTLDevice
    private let queue: MTLCommandQueue
    private let opaquePipeline: MTLRenderPipelineState
    private let translucentPipeline: MTLRenderPipelineState
    private let depthWrite: MTLDepthStencilState
    private let depthReadOnly: MTLDepthStencilState
    private let sampler: MTLSamplerState

    private struct GPUMesh { weak var mesh: Mesh?; let vertices: MTLBuffer; let indices: MTLBuffer; let count: Int }
    private struct GPUTexture { weak var texture: Texture?; let handle: MTLTexture }
    private var meshes: [ObjectIdentifier: GPUMesh] = [:]
    private var textures: [ObjectIdentifier: GPUTexture] = [:]

    public init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) throws {
        guard let device, let queue = device.makeCommandQueue() else { throw RendererError.noMetalDevice }
        self.device = device
        self.queue = queue

        let library = try device.makeLibrary(source: shaderSource, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "sand_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "sand_fragment")
        descriptor.colorAttachments[0].pixelFormat = Self.colorFormat
        descriptor.depthAttachmentPixelFormat = Self.depthFormat
        descriptor.rasterSampleCount = Self.sampleCount
        opaquePipeline = try device.makeRenderPipelineState(descriptor: descriptor)

        let blend = descriptor.colorAttachments[0]!
        blend.isBlendingEnabled = true
        blend.sourceRGBBlendFactor = .one
        blend.sourceAlphaBlendFactor = .one
        blend.destinationRGBBlendFactor = .oneMinusSourceAlpha
        blend.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        translucentPipeline = try device.makeRenderPipelineState(descriptor: descriptor)

        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .greaterEqual // reversed-Z
        depth.isDepthWriteEnabled = true
        guard let write = device.makeDepthStencilState(descriptor: depth) else {
            throw RendererError.setupFailed("depth state")
        }
        depth.isDepthWriteEnabled = false
        guard let readOnly = device.makeDepthStencilState(descriptor: depth) else {
            throw RendererError.setupFailed("depth state")
        }
        depthWrite = write
        depthReadOnly = readOnly

        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.mipFilter = .linear
        samplerDescriptor.sAddressMode = .repeat
        samplerDescriptor.tAddressMode = .repeat
        samplerDescriptor.maxAnisotropy = 8
        guard let sampler = device.makeSamplerState(descriptor: samplerDescriptor) else {
            throw RendererError.setupFailed("sampler")
        }
        self.sampler = sampler
    }

    /// Prepares an `MTKView` to match the renderer's formats.
    public func configure(_ view: MTKView) {
        view.device = device
        view.colorPixelFormat = Self.colorFormat
        view.depthStencilPixelFormat = Self.depthFormat
        view.sampleCount = Self.sampleCount
        view.clearDepth = 0 // reversed-Z: far is 0
    }

    private struct Item {
        let renderable: Renderable
        let model: simd_float4x4
        let depth: Float
    }

    public func draw(_ state: State, camera: Camera, settings: RenderSettings, in view: MTKView) {
        let size = view.drawableSize
        guard size.width > 0, size.height > 0,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let commands = queue.makeCommandBuffer(),
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let c = settings.clearColor
        view.clearColor = MTLClearColor(red: Double(c.r), green: Double(c.g), blue: Double(c.b), alpha: Double(c.a))

        let aspect = Float(size.width / size.height)
        var frame = FrameUniforms(
            viewProjection: camera.viewProjection(aspect: aspect),
            cameraPosition: SIMD4(camera.position.simd, 1),
            lightDirection: SIMD4(settings.lightDirection.normalized.simd, 0),
            lightColor: SIMD4(settings.lightColor.r, settings.lightColor.g, settings.lightColor.b, settings.shininess),
            ambientColor: settings.ambientColor.simd,
            fogColor: SIMD4(settings.fogColor.r, settings.fogColor.g, settings.fogColor.b, settings.fogDensity))

        var opaque: [Item] = [], translucent: [Item] = []
        let forward = camera.forward
        for entity in state.allEntities {
            guard let r = entity.renderable, r.isVisible, r.material.color.a > 0 else { continue }
            let model = entity.worldMatrix
            let position = Vector3(model.columns.3.x, model.columns.3.y, model.columns.3.z)
            let item = Item(renderable: r, model: model, depth: (position - camera.position).dot(forward))
            if r.material.isTranslucent { translucent.append(item) } else { opaque.append(item) }
        }
        translucent.sort { $0.depth > $1.depth }

        encoder.setCullMode(.none)
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentSamplerState(sampler, index: 0)

        encoder.setRenderPipelineState(opaquePipeline)
        encoder.setDepthStencilState(depthWrite)
        for item in opaque { encode(item, with: encoder) }

        encoder.setRenderPipelineState(translucentPipeline)
        encoder.setDepthStencilState(depthReadOnly)
        for item in translucent { encode(item, with: encoder) }

        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }

    private func encode(_ item: Item, with encoder: MTLRenderCommandEncoder) {
        guard let mesh = gpuMesh(for: item.renderable.mesh) else { return }
        let material = item.renderable.material
        var draw = DrawUniforms(model: item.model, normalMatrix: item.model.normalMatrix,
                                color: material.color.simd,
                                params: SIMD4(material.isLit ? 1 : 0, material.specular, 0, 0))
        encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
        encoder.setVertexBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
        encoder.setFragmentBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
        encoder.setFragmentTexture(gpuTexture(for: material.texture ?? .white), index: 0)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.count, indexType: .uint32,
                                      indexBuffer: mesh.indices, indexBufferOffset: 0)
    }

    private func gpuMesh(for mesh: Mesh) -> GPUMesh? {
        let key = ObjectIdentifier(mesh)
        if let cached = meshes[key], cached.mesh === mesh { return cached }
        guard !mesh.indices.isEmpty,
              let vb = mesh.vertices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count) }),
              let ib = mesh.indices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count) })
        else { return nil }
        let entry = GPUMesh(mesh: mesh, vertices: vb, indices: ib, count: mesh.indices.count)
        meshes[key] = entry
        if meshes.count % 256 == 0 { meshes = meshes.filter { $0.value.mesh != nil } }
        return entry
    }

    private func gpuTexture(for texture: Texture) -> MTLTexture? {
        let key = ObjectIdentifier(texture)
        if let cached = textures[key], cached.texture === texture { return cached.handle }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: texture.width, height: texture.height, mipmapped: true)
        guard let handle = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.pixels.withUnsafeBytes {
            handle.replace(region: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0,
                           withBytes: $0.baseAddress!, bytesPerRow: texture.width * 4)
        }
        if handle.mipmapLevelCount > 1, let commands = queue.makeCommandBuffer(),
           let blit = commands.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: handle)
            blit.endEncoding()
            commands.commit()
        }
        textures[key] = GPUTexture(texture: texture, handle: handle)
        if textures.count % 256 == 0 { textures = textures.filter { $0.value.texture != nil } }
        return handle
    }
}
