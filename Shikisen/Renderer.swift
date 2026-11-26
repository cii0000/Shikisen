// Copyright 2026 Cii
//
// This file is part of Shikisen.
//
// Shikisen is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Shikisen is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with Shikisen.  If not, see <http://www.gnu.org/licenses/>.

import protocol Foundation.LocalizedError

//#if anyAppleOS
@preconcurrency import MetalKit
import MetalPerformanceShadersGraph
import UniformTypeIdentifiers
//#elseif os(linux) && os(windows)
//#endif

struct RendererError: LocalizedError {}

final class Renderer {
    let device: any MTLDevice
    let library: any MTLLibrary
    let commandQueue: any MTLCommandQueue
    var defaultColorBuffers: [RGBA: Buffer]
    
    static let colorSpace = ColorSpace.sRGBLinear
    static let pixelFormat = MTLPixelFormat.rgba16Float
    static let hdrColorSpace = ColorSpace.sRGBHDRLinear
    static let hdrPixelFormat = MTLPixelFormat.rgba16Float
    static var currentColorSpace: ColorSpace {
        ColorSpace.default.isHDR ? hdrColorSpace : colorSpace
    }
    
    nonisolated(unsafe) static let shared = try! Renderer()
    
    init() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw RendererError()
        }
        self.device = device
        guard let library = device.makeDefaultLibrary() else {
            throw RendererError()
        }
        self.library = library
        guard let commandQueue = device.makeCommandQueue() else {
            throw RendererError()
        }
        self.commandQueue = commandQueue
        
        var n = [RGBA: Buffer]()
        func append(_ color: Color) {
            let rgba = color.with(Self.currentColorSpace).rgba.premultipliedAlpha
            n[rgba] = device.makeBuffer(rgba)
        }
        append(.background)
        append(.disabled)
        append(.border)
        append(.subBorder)
        append(.draft)
        append(.selected)
        append(.subSelected)
        append(.diselected)
        append(.subDiselected)
        append(.removing)
        append(.subRemoving)
        append(.content)
        append(.interpolated)
        append(.warning)
        defaultColorBuffers = n
    }
    func appendColorBuffer(with color: Color) {
        let rgba = color.with(Self.currentColorSpace).rgba.premultipliedAlpha
        if defaultColorBuffers[rgba] == nil {
            defaultColorBuffers[rgba] = device.makeBuffer(rgba)
        }
    }
    func colorBuffer(with color: Color) -> Buffer? {
        let rgba = color.with(Self.currentColorSpace).rgba.premultipliedAlpha
        if let buffer = defaultColorBuffers[rgba] {
            return buffer
        }
        return device.makeBuffer(rgba)
    }
}

final class Renderstate {
    let sampleCount: Int
    
    let opaqueColorRenderPipelineState: any MTLRenderPipelineState
    let alphaColorRenderPipelineState: any MTLRenderPipelineState
    let addColorRenderPipelineState: any MTLRenderPipelineState
    let minColorRenderPipelineState: any MTLRenderPipelineState
    
    let opaqueColorsRenderPipelineState: any MTLRenderPipelineState
    let alphaColorsRenderPipelineState: any MTLRenderPipelineState
    let addColorsRenderPipelineState: any MTLRenderPipelineState
    let minColorsRenderPipelineState: any MTLRenderPipelineState
    
    let opaqueTextureRenderPipelineState: any MTLRenderPipelineState
    let alphaTextureRenderPipelineState: any MTLRenderPipelineState
    let addTextureRenderPipelineState: any MTLRenderPipelineState
    let minTextureRenderPipelineState: any MTLRenderPipelineState
    
    let stencilRenderPipelineState: any MTLRenderPipelineState
    let stencilBezierRenderPipelineState: any MTLRenderPipelineState
    
    let invertDepthStencilState: any MTLDepthStencilState
    let zeroDepthStencilState: any MTLDepthStencilState
    let replaceDepthStencilState: any MTLDepthStencilState
    let normalDepthStencilState: any MTLDepthStencilState
    let clippingDepthStencilState: any MTLDepthStencilState
    let reversedClippingDepthStencilState: any MTLDepthStencilState
    
    let cacheSamplerState: any MTLSamplerState
    
    nonisolated(unsafe) static let sampleCount1 = try? Renderstate(sampleCount: 1)
    nonisolated(unsafe) static let sampleCount4 = try? Renderstate(sampleCount: 4)
    nonisolated(unsafe) static let sampleCount8 = try? Renderstate(sampleCount: 8)
    
    init(sampleCount: Int) throws {
        let device = Renderer.shared.device
        let library = Renderer.shared.library
        let pixelFormat = Renderer.pixelFormat
        
        self.sampleCount = sampleCount
        
        func setAlpha(_ v: MTLRenderPipelineColorAttachmentDescriptor) {
            v.isBlendingEnabled = true
            v.rgbBlendOperation = .add
            v.alphaBlendOperation = .add
            v.sourceRGBBlendFactor = .one
            v.sourceAlphaBlendFactor = .one
            v.destinationRGBBlendFactor = .oneMinusSourceAlpha
            v.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        func setAdd(_ v: MTLRenderPipelineColorAttachmentDescriptor) {
            v.isBlendingEnabled = true
            v.rgbBlendOperation = .add
            v.alphaBlendOperation = .add
            v.sourceRGBBlendFactor = .one
            v.sourceAlphaBlendFactor = .one
            v.destinationRGBBlendFactor = .one
            v.destinationAlphaBlendFactor = .one
        }
        func setMin(_ v: MTLRenderPipelineColorAttachmentDescriptor) {
            v.isBlendingEnabled = true
            v.rgbBlendOperation = .min
            v.alphaBlendOperation = .min
            v.sourceRGBBlendFactor = .one
            v.sourceAlphaBlendFactor = .one
            v.destinationRGBBlendFactor = .one
            v.destinationAlphaBlendFactor = .one
        }
        
        let opaqueColorD = MTLRenderPipelineDescriptor()
        opaqueColorD.vertexFunction = library.makeFunction(name: "basicVertex")
        opaqueColorD.vertexBuffers[0].mutability = .immutable
        opaqueColorD.vertexBuffers[1].mutability = .immutable
        opaqueColorD.vertexBuffers[2].mutability = .immutable
        opaqueColorD.fragmentFunction = library.makeFunction(name: "basicFragment")
        opaqueColorD.colorAttachments[0].pixelFormat = pixelFormat
        opaqueColorD.stencilAttachmentPixelFormat = .stencil8
        opaqueColorD.rasterSampleCount = sampleCount
        opaqueColorRenderPipelineState = try device.makeRenderPipelineState(descriptor: opaqueColorD)
        
        let alphaColorD = MTLRenderPipelineDescriptor()
        alphaColorD.vertexFunction = library.makeFunction(name: "basicVertex")
        alphaColorD.vertexBuffers[0].mutability = .immutable
        alphaColorD.vertexBuffers[1].mutability = .immutable
        alphaColorD.vertexBuffers[2].mutability = .immutable
        alphaColorD.fragmentFunction = library.makeFunction(name: "basicFragment")
        setAlpha(alphaColorD.colorAttachments[0])
        alphaColorD.colorAttachments[0].pixelFormat = pixelFormat
        alphaColorD.stencilAttachmentPixelFormat = .stencil8
        alphaColorD.rasterSampleCount = sampleCount
        alphaColorRenderPipelineState = try device.makeRenderPipelineState(descriptor: alphaColorD)
        
        let addColorD = MTLRenderPipelineDescriptor()
        addColorD.vertexFunction = library.makeFunction(name: "basicVertex")
        addColorD.vertexBuffers[0].mutability = .immutable
        addColorD.vertexBuffers[1].mutability = .immutable
        addColorD.vertexBuffers[2].mutability = .immutable
        addColorD.fragmentFunction = library.makeFunction(name: "basicFragment")
        setAdd(addColorD.colorAttachments[0])
        addColorD.colorAttachments[0].pixelFormat = pixelFormat
        addColorD.stencilAttachmentPixelFormat = .stencil8
        addColorD.rasterSampleCount = sampleCount
        addColorRenderPipelineState = try device.makeRenderPipelineState(descriptor: addColorD)
        
        let minColorD = MTLRenderPipelineDescriptor()
        minColorD.vertexFunction = library.makeFunction(name: "basicVertex")
        minColorD.vertexBuffers[0].mutability = .immutable
        minColorD.vertexBuffers[1].mutability = .immutable
        minColorD.vertexBuffers[2].mutability = .immutable
        minColorD.fragmentFunction = library.makeFunction(name: "basicFragment")
        setMin(minColorD.colorAttachments[0])
        minColorD.colorAttachments[0].pixelFormat = pixelFormat
        minColorD.stencilAttachmentPixelFormat = .stencil8
        minColorD.rasterSampleCount = sampleCount
        minColorRenderPipelineState = try device.makeRenderPipelineState(descriptor: minColorD)
        
        let opaqueColorsD = MTLRenderPipelineDescriptor()
        opaqueColorsD.vertexFunction = library.makeFunction(name: "colorsVertex")
        opaqueColorsD.vertexBuffers[0].mutability = .immutable
        opaqueColorsD.vertexBuffers[1].mutability = .immutable
        opaqueColorsD.vertexBuffers[2].mutability = .immutable
        opaqueColorsD.fragmentFunction = library.makeFunction(name: "basicFragment")
        opaqueColorsD.colorAttachments[0].pixelFormat = pixelFormat
        opaqueColorsD.stencilAttachmentPixelFormat = .stencil8
        opaqueColorsD.rasterSampleCount = sampleCount
        opaqueColorsRenderPipelineState = try device.makeRenderPipelineState(descriptor: opaqueColorsD)
        
        let alphaColorsD = MTLRenderPipelineDescriptor()
        alphaColorsD.vertexFunction = library.makeFunction(name: "colorsVertex")
        alphaColorsD.vertexBuffers[0].mutability = .immutable
        alphaColorsD.vertexBuffers[1].mutability = .immutable
        alphaColorsD.vertexBuffers[2].mutability = .immutable
        alphaColorsD.fragmentFunction = library.makeFunction(name: "basicFragment")
        setAlpha(alphaColorsD.colorAttachments[0])
        alphaColorsD.colorAttachments[0].pixelFormat = pixelFormat
        alphaColorsD.stencilAttachmentPixelFormat = .stencil8
        alphaColorsD.rasterSampleCount = sampleCount
        alphaColorsRenderPipelineState = try device.makeRenderPipelineState(descriptor: alphaColorsD)
        
        let addColorsD = MTLRenderPipelineDescriptor()
        addColorsD.vertexFunction = library.makeFunction(name: "colorsVertex")
        addColorsD.vertexBuffers[0].mutability = .immutable
        addColorsD.vertexBuffers[1].mutability = .immutable
        addColorsD.vertexBuffers[2].mutability = .immutable
        addColorsD.fragmentFunction = library.makeFunction(name: "basicFragment")
        setAdd(addColorsD.colorAttachments[0])
        addColorsD.colorAttachments[0].pixelFormat = pixelFormat
        addColorsD.stencilAttachmentPixelFormat = .stencil8
        addColorsD.rasterSampleCount = sampleCount
        addColorsRenderPipelineState = try device.makeRenderPipelineState(descriptor: addColorsD)
        
        let minColorsD = MTLRenderPipelineDescriptor()
        minColorsD.vertexFunction = library.makeFunction(name: "colorsVertex")
        minColorsD.vertexBuffers[0].mutability = .immutable
        minColorsD.vertexBuffers[1].mutability = .immutable
        minColorsD.vertexBuffers[2].mutability = .immutable
        minColorsD.fragmentFunction = library.makeFunction(name: "basicFragment")
        setMin(minColorsD.colorAttachments[0])
        minColorsD.colorAttachments[0].pixelFormat = pixelFormat
        minColorsD.stencilAttachmentPixelFormat = .stencil8
        minColorsD.rasterSampleCount = sampleCount
        minColorsRenderPipelineState = try device.makeRenderPipelineState(descriptor: minColorsD)
        
        let opaqueTextureD = MTLRenderPipelineDescriptor()
        opaqueTextureD.vertexFunction = library.makeFunction(name: "textureVertex")
        opaqueTextureD.vertexBuffers[0].mutability = .immutable
        opaqueTextureD.vertexBuffers[1].mutability = .immutable
        opaqueTextureD.vertexBuffers[2].mutability = .immutable
        opaqueTextureD.fragmentFunction = library.makeFunction(name: "textureFragment")
        opaqueTextureD.colorAttachments[0].pixelFormat = pixelFormat
        opaqueTextureD.stencilAttachmentPixelFormat = .stencil8
        opaqueTextureD.rasterSampleCount = sampleCount
        opaqueTextureRenderPipelineState = try device.makeRenderPipelineState(descriptor: opaqueTextureD)
        
        let alphaTextureD = MTLRenderPipelineDescriptor()
        alphaTextureD.vertexFunction = library.makeFunction(name: "textureVertex")
        alphaTextureD.vertexFunction = library.makeFunction(name: "textureVertex")
        alphaTextureD.vertexBuffers[0].mutability = .immutable
        alphaTextureD.vertexBuffers[1].mutability = .immutable
        alphaTextureD.vertexBuffers[2].mutability = .immutable
        alphaTextureD.fragmentFunction = library.makeFunction(name: "textureFragment")
        setAlpha(alphaTextureD.colorAttachments[0])
        alphaTextureD.colorAttachments[0].pixelFormat = pixelFormat
        alphaTextureD.stencilAttachmentPixelFormat = .stencil8
        alphaTextureD.rasterSampleCount = sampleCount
        alphaTextureRenderPipelineState = try device.makeRenderPipelineState(descriptor: alphaTextureD)
        
        let addTextureD = MTLRenderPipelineDescriptor()
        addTextureD.vertexFunction = library.makeFunction(name: "textureVertex")
        addTextureD.vertexFunction = library.makeFunction(name: "textureVertex")
        addTextureD.vertexBuffers[0].mutability = .immutable
        addTextureD.vertexBuffers[1].mutability = .immutable
        addTextureD.vertexBuffers[2].mutability = .immutable
        addTextureD.fragmentFunction = library.makeFunction(name: "textureFragment")
        setAdd(addTextureD.colorAttachments[0])
        addTextureD.colorAttachments[0].pixelFormat = pixelFormat
        addTextureD.stencilAttachmentPixelFormat = .stencil8
        addTextureD.rasterSampleCount = sampleCount
        addTextureRenderPipelineState = try device.makeRenderPipelineState(descriptor: addTextureD)
        
        let minTextureD = MTLRenderPipelineDescriptor()
        minTextureD.vertexFunction = library.makeFunction(name: "textureVertex")
        minTextureD.vertexFunction = library.makeFunction(name: "textureVertex")
        minTextureD.vertexBuffers[0].mutability = .immutable
        minTextureD.vertexBuffers[1].mutability = .immutable
        minTextureD.vertexBuffers[2].mutability = .immutable
        minTextureD.fragmentFunction = library.makeFunction(name: "textureFragment")
        setMin(minTextureD.colorAttachments[0])
        minTextureD.colorAttachments[0].pixelFormat = pixelFormat
        minTextureD.stencilAttachmentPixelFormat = .stencil8
        minTextureD.rasterSampleCount = sampleCount
        minTextureRenderPipelineState = try device.makeRenderPipelineState(descriptor: minTextureD)
        
        let stencilD = MTLRenderPipelineDescriptor()
        stencilD.isAlphaToCoverageEnabled = true
        stencilD.vertexFunction = library.makeFunction(name: "stencilVertex")
        stencilD.vertexBuffers[0].mutability = .immutable
        stencilD.vertexBuffers[1].mutability = .immutable
        stencilD.fragmentFunction = nil
        stencilD.colorAttachments[0].pixelFormat = pixelFormat
        stencilD.colorAttachments[0].writeMask = []
        stencilD.stencilAttachmentPixelFormat = .stencil8
        stencilD.rasterSampleCount = sampleCount
        stencilRenderPipelineState = try device.makeRenderPipelineState(descriptor: stencilD)
        
        let stencilBezierD = MTLRenderPipelineDescriptor()
        stencilBezierD.isAlphaToCoverageEnabled = true
        stencilBezierD.vertexFunction = library.makeFunction(name: "stencilBVertex")
        stencilBezierD.vertexBuffers[0].mutability = .immutable
        stencilBezierD.vertexBuffers[1].mutability = .immutable
        stencilBezierD.fragmentFunction = library.makeFunction(name: "stencilBFragment")
        stencilBezierD.colorAttachments[0].pixelFormat = pixelFormat
        stencilBezierD.colorAttachments[0].writeMask = []
        stencilBezierD.stencilAttachmentPixelFormat = .stencil8
        stencilBezierD.rasterSampleCount = sampleCount
        stencilBezierRenderPipelineState = try device.makeRenderPipelineState(descriptor: stencilBezierD)
        
        let invertStencilD = MTLStencilDescriptor()
        invertStencilD.stencilFailureOperation = .invert
        invertStencilD.depthStencilPassOperation = .invert
        let invertDepthStencilD = MTLDepthStencilDescriptor()
        invertDepthStencilD.backFaceStencil = invertStencilD
        invertDepthStencilD.frontFaceStencil = invertStencilD
        guard let ss = device.makeDepthStencilState(descriptor: invertDepthStencilD) else {
            throw RendererError()
        }
        invertDepthStencilState = ss
        
        let zeroStencilD = MTLStencilDescriptor()
        zeroStencilD.stencilFailureOperation = .zero
        zeroStencilD.depthStencilPassOperation = .zero
        let zeroDepthStencilD = MTLDepthStencilDescriptor()
        zeroDepthStencilD.backFaceStencil = zeroStencilD
        zeroDepthStencilD.frontFaceStencil = zeroStencilD
        guard let zs = device.makeDepthStencilState(descriptor: zeroDepthStencilD) else {
            throw RendererError()
        }
        zeroDepthStencilState = zs
        
        let replaceStencilD = MTLStencilDescriptor()
        replaceStencilD.stencilFailureOperation = .replace
        replaceStencilD.depthStencilPassOperation = .replace
        let replaceDepthStencilD = MTLDepthStencilDescriptor()
        replaceDepthStencilD.backFaceStencil = replaceStencilD
        replaceDepthStencilD.frontFaceStencil = replaceStencilD
        guard let rs = device.makeDepthStencilState(descriptor: replaceDepthStencilD) else {
            throw RendererError()
        }
        replaceDepthStencilState = rs
        
        let clippingStencilD = MTLStencilDescriptor()
        clippingStencilD.stencilCompareFunction = .notEqual
        clippingStencilD.stencilFailureOperation = .keep
        clippingStencilD.depthStencilPassOperation = .zero
        let clippingDepthStecilD = MTLDepthStencilDescriptor()
        clippingDepthStecilD.backFaceStencil = clippingStencilD
        clippingDepthStecilD.frontFaceStencil = clippingStencilD
        guard let cs = device.makeDepthStencilState(descriptor: clippingDepthStecilD) else {
            throw RendererError()
        }
        clippingDepthStencilState = cs
        
        let reversedClippingStencilD = MTLStencilDescriptor()
        reversedClippingStencilD.stencilCompareFunction = .equal
        reversedClippingStencilD.stencilFailureOperation = .keep
        reversedClippingStencilD.depthStencilPassOperation = .zero
        let reversedClippingDepthStecilD = MTLDepthStencilDescriptor()
        reversedClippingDepthStecilD.backFaceStencil = reversedClippingStencilD
        reversedClippingDepthStecilD.frontFaceStencil = reversedClippingStencilD
        guard let rcs = device.makeDepthStencilState(descriptor: reversedClippingDepthStecilD) else {
            throw RendererError()
        }
        reversedClippingDepthStencilState = rcs
        
        let normalDepthStencilD = MTLDepthStencilDescriptor()
        guard let ncs = device.makeDepthStencilState(descriptor: normalDepthStencilD) else {
            throw RendererError()
        }
        normalDepthStencilState = ncs
        
        let cacheSamplerD = MTLSamplerDescriptor()
        cacheSamplerD.minFilter = .nearest
        cacheSamplerD.magFilter = .linear
        guard let ncss = device.makeSamplerState(descriptor: cacheSamplerD) else {
            throw RendererError()
        }
        cacheSamplerState = ncss
    }
}

extension MTLDevice {
    func makeBuffer(_ values: [Float]) -> Buffer? {
        let size = values.count * MemoryLayout<Float>.stride
        if let mtlBuffer = makeBuffer(bytes: values,
                                      length: size,
                                      options: .storageModeShared) {
            return Buffer(mtl: mtlBuffer)
        } else {
            return nil
        }
    }
    func makeBuffer(_ values: [RGBA]) -> Buffer? {
        let size = values.count * MemoryLayout<RGBA>.stride
        if let mtlBuffer = makeBuffer(bytes: values,
                                      length: size,
                                      options: .storageModeShared) {
            return Buffer(mtl: mtlBuffer)
        } else {
            return nil
        }
    }
    func makeBuffer(_ value: RGBA) -> Buffer? {
        var value = value
        let size = MemoryLayout<RGBA>.stride
        if let mtlBuffer = makeBuffer(bytes: &value,
                                      length: size,
                                      options: .storageModeShared) {
            return Buffer(mtl: mtlBuffer)
        } else {
            return nil
        }
    }
}

final class Context {
    var encoder: any MTLRenderCommandEncoder
    fileprivate let rs: Renderstate
    
    init(_ encoder: any MTLRenderCommandEncoder, _ rs: Renderstate) {
        self.encoder = encoder
        self.rs = rs
    }
    
    func setVertex(_ buffer: Buffer, offset: Int = 0, at index: Int) {
        encoder.setVertexBuffer(buffer.mtl, offset: offset, index: index)
    }
    func setVertex(bytes: UnsafeRawPointer, length: Int, at index: Int) {
        encoder.setVertexBytes(bytes, length: length, index: index)
    }
    func setVertexCacheSampler(at index: Int) {
        encoder.setVertexSamplerState(rs.cacheSamplerState, index: index)
    }
    
    func setFragment(_ texture: Texture?, at index: Int) {
        encoder.setFragmentTexture(texture?.mtl, index: index)
    }
    
    @discardableResult
    func drawTriangle(start i: Int = 0, with counts: [Int]) -> Int {
        counts.reduce(into: i) {
            encoder.drawPrimitives(type: .triangle,
                                   vertexStart: $0, vertexCount: $1)
            $0 += $1
        }
    }
    @discardableResult
    func drawTriangleStrip(start i: Int = 0, with counts: [Int]) -> Int {
        counts.reduce(into: i) {
            encoder.drawPrimitives(type: .triangleStrip,
                                   vertexStart: $0, vertexCount: $1)
            $0 += $1
        }
    }
    
    func clip(_ rect: Rect) {
        encoder.setScissorRect(MTLScissorRect(x: Int(rect.minX),
                                              y: Int(rect.minY),
                                              width: max(1, Int(rect.width)),
                                              height: max(1, Int(rect.height))))
    }
    
    func setOpaqueColorPipeline() {
        encoder.setRenderPipelineState(rs.opaqueColorRenderPipelineState)
    }
    func setAlphaColorPipeline() {
        encoder.setRenderPipelineState(rs.alphaColorRenderPipelineState)
    }
    func setAddColorPipeline() {
        encoder.setRenderPipelineState(rs.addColorRenderPipelineState)
    }
    func setMinColorPipeline() {
        encoder.setRenderPipelineState(rs.minColorRenderPipelineState)
    }
    
    func setOpaqueColorsPipeline() {
        encoder.setRenderPipelineState(rs.opaqueColorsRenderPipelineState)
    }
    func setAlphaColorsPipeline() {
        encoder.setRenderPipelineState(rs.alphaColorsRenderPipelineState)
    }
    func setAddColorsPipeline() {
        encoder.setRenderPipelineState(rs.addColorsRenderPipelineState)
    }
    func setMinColorsPipeline() {
        encoder.setRenderPipelineState(rs.minColorsRenderPipelineState)
    }
    
    func setOpaqueTexturePipeline() {
        encoder.setRenderPipelineState(rs.opaqueTextureRenderPipelineState)
    }
    func setAlphaTexturePipeline() {
        encoder.setRenderPipelineState(rs.alphaTextureRenderPipelineState)
    }
    func setAddTexturePipeline() {
        encoder.setRenderPipelineState(rs.addTextureRenderPipelineState)
    }
    func setMinTexturePipeline() {
        encoder.setRenderPipelineState(rs.minTextureRenderPipelineState)
    }
    
    func setStencilPipeline() {
        encoder.setRenderPipelineState(rs.stencilRenderPipelineState)
    }
    func setStencilBezierPipeline() {
        encoder.setRenderPipelineState(rs.stencilBezierRenderPipelineState)
    }
    
    func setInvertDepthStencil() {
        encoder.setDepthStencilState(rs.invertDepthStencilState)
    }
    func setZeroDepthStencil() {
        encoder.setDepthStencilState(rs.zeroDepthStencilState)
    }
    func setReplaceDepthStencil() {
        encoder.setDepthStencilState(rs.replaceDepthStencilState)
    }
    func setStencilReferenceValue(_ v: UInt32) {
        encoder.setStencilReferenceValue(v)
    }
    func setNormalDepthStencil() {
        encoder.setDepthStencilState(rs.normalDepthStencilState)
    }
    func setClippingDepthStencil() {
        encoder.setDepthStencilState(rs.clippingDepthStencilState)
    }
    func setReversedClippingDepthStencil() {
        encoder.setDepthStencilState(rs.reversedClippingDepthStencilState)
    }
}

extension SubMTKView {
    override func draw(_ dirtyRect: NSRect) {
        autoreleasepool { self.render() }
    }
    func render() {
        guard let commandBuffer
                = Renderer.shared.commandQueue.makeCommandBuffer() else { return }
        
        rootView.node.updateAllDatas()
        
        guard let renderPassDescriptor = currentRenderPassDescriptor,
              let drawable = currentDrawable else {
            commandBuffer.commit()
            return
        }
        renderPassDescriptor.colorAttachments[0].texture = multisampleColorTexture
        renderPassDescriptor.colorAttachments[0].resolveTexture = drawable.texture
        renderPassDescriptor.stencilAttachment.texture = depthStencilTexture
        
        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor) {
            let ctx = Context(encoder, renderstate)
            let wtvTransform = rootView.worldToViewportTransform
            let wtsScale = rootView.worldToScreenScale
            rootView.node.draw(with: wtvTransform, scale: wtsScale, in: ctx)
            
            if !hudView.node.children.isEmpty {
                hudView.node.draw(with: rootView.screenToViewportTransform, scale: 1, in: ctx)
            }
            
            ctx.encoder.endEncoding()
        }
        
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
extension SubMTKView: @preconcurrency NodeOwner {}

extension Node {
    func imageInBounds(backgroundColor: Color? = .background,
                       _ colorSpace: ColorSpace) -> Image? {
        guard let bounds else { return nil }
        return image(in: bounds, to: bounds.size,
                     backgroundColor: backgroundColor, colorSpace)
    }
    func imageInBounds(to size: Size,
                       backgroundColor: Color? = .background,
                       _ colorSpace: ColorSpace) -> Image? {
        guard let bounds else { return nil }
        return image(in: bounds, to: size, backgroundColor: backgroundColor, colorSpace)
    }
    func image(in bounds: Rect, to size: Size,
               backgroundColor: Color? = .background, _ colorSpace: ColorSpace) -> Image? {
        renderedTexture(in: bounds, to: size,
                        backgroundColor: backgroundColor, colorSpace)?.image
    }
    
    func renderedTexture(with size: Size, backgroundColor: Color? = .background,
                         _ colorSpace: ColorSpace,
                         sampleCount: Int = 4, mipmapped: Bool = false) -> Texture? {
        guard let bounds = bounds else { return nil }
        return renderedTexture(in: bounds, to: size,
                               backgroundColor: backgroundColor, colorSpace,
                               sampleCount: sampleCount, mipmapped: mipmapped)
    }
    func renderedTexture(in bounds: Rect, to size: Size,
                         backgroundColor: Color? = .background,
                         _ colorSpace: ColorSpace,
                         sampleCount: Int = 4, mipmapped: Bool = false) -> Texture? {
        let transform = Transform(translation: -bounds.origin)
        * Transform(invertedViewportSize: bounds.size)
        return renderedTexture(to: size, transform: transform,
                               backgroundColor: backgroundColor, colorSpace,
                               sampleCount: sampleCount, mipmapped: mipmapped)
    }
    func renderedTexture(to size: Size, transform: Transform,
                         backgroundColor: Color? = .background,
                         _ colorSpace: ColorSpace,
                         sampleCount: Int = 4, mipmapped: Bool = false) -> Texture? {
        let width = Int(size.width), height = Int(size.height)
        guard width > 0 && height > 0, let cs = colorSpace.cg else { return nil }
        
        let renderer = Renderer.shared
        let renderstate: Renderstate
        if sampleCount == 8 && renderer.device.supportsTextureSampleCount(8) {
            if let aRenderstate = Renderstate.sampleCount8 {
                renderstate = aRenderstate
            } else {
                return nil
            }
        } else if sampleCount == 4 {
            if let aRenderstate = Renderstate.sampleCount4 {
                renderstate = aRenderstate
            } else {
                return nil
            }
        } else {
            if let aRenderstate = Renderstate.sampleCount1 {
                renderstate = aRenderstate
            } else {
                return nil
            }
        }
        
        let backgroundColor = if let backgroundColor {
            backgroundColor
        } else if case .color(let backgroundColor)? = fillType {
            backgroundColor
        } else {
            Color(white: 0, opacity: 0, colorSpace)
        }
        
        let rpd: MTLRenderPassDescriptor, mtlTexture: any MTLTexture
        if sampleCount > 1 {
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.pixelFormat,
                                                              width: width,
                                                              height: height,
                                                              mipmapped: mipmapped)
            guard let aMTLTexture
                    = renderer.device.makeTexture(descriptor: td) else { return nil }
            mtlTexture = aMTLTexture
            
            let msaatd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.pixelFormat,
                                                                  width: width,
                                                                  height: height,
                                                                  mipmapped: false)
            msaatd.storageMode = .private
            msaatd.usage = .renderTarget
            msaatd.textureType = .type2DMultisample
            msaatd.sampleCount = renderstate.sampleCount
            guard let msaaTexture
                    = renderer.device.makeTexture(descriptor: msaatd) else { return nil }
            
            rpd = MTLRenderPassDescriptor()
            rpd.colorAttachments[0].loadAction = .clear
            rpd.colorAttachments[0].storeAction = .multisampleResolve
            rpd.colorAttachments[0].clearColor = backgroundColor.mtl
            rpd.colorAttachments[0].texture = msaaTexture
            rpd.colorAttachments[0].resolveTexture = mtlTexture
        } else {
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.pixelFormat,
                                                              width: width,
                                                              height: height,
                                                              mipmapped: mipmapped)
            td.usage = [.renderTarget, .shaderRead]
            guard let aMTLTexture
                    = renderer.device.makeTexture(descriptor: td) else { return nil }
            mtlTexture = aMTLTexture
            
            rpd = MTLRenderPassDescriptor()
            rpd.colorAttachments[0].loadAction = .clear
            rpd.colorAttachments[0].storeAction = .store
            rpd.colorAttachments[0].clearColor = backgroundColor.mtl
            rpd.colorAttachments[0].texture = mtlTexture
        }
        
        let stencilD = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .stencil8,
                                                                width: width,
                                                                height: height,
                                                                mipmapped: false)
        stencilD.storageMode = .private
        stencilD.usage = .renderTarget
        if sampleCount > 1 {
            stencilD.textureType = .type2DMultisample
            stencilD.sampleCount = renderstate.sampleCount
        } else {
            stencilD.textureType = .type2D
        }
        guard let stencilMTLTexture = renderer.device.makeTexture(descriptor: stencilD) else { return nil }
        rpd.stencilAttachment.texture = stencilMTLTexture
        
        guard let commandBuffer = renderer.commandQueue.makeCommandBuffer() else { return nil }
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: rpd) else { return nil }
        
        isRenderCache = false
        let ctx = Context(encoder, renderstate)
        draw(with: localTransform.inverted() * transform, in: ctx)
        ctx.encoder.endEncoding()
        isRenderCache = true
        
        let blitCommandEncoder = commandBuffer.makeBlitCommandEncoder()
        if mipmapped {
            blitCommandEncoder?.generateMipmaps(for: mtlTexture)
        }
        blitCommandEncoder?.endEncoding()
        
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        
        return Texture(mtlTexture, isOpaque: backgroundColor.opacity == 1, colorSpace: cs)
    }
}

extension CPUNode {
    func renderInBounds(backgroundColor: Color? = .background,
                        in pdf: PDF) {
        guard let bounds else { return }
        render(in: bounds, to: bounds.size,
               backgroundColor: backgroundColor, in: pdf)
    }
    func renderInBounds(to size: Size,
                       backgroundColor: Color? = .background,
                        in pdf: PDF) {
        guard let bounds else { return }
        render(in: bounds, to: size, backgroundColor: backgroundColor, in: pdf)
    }
    func render(in bounds: Rect, to size: Size,
                backgroundColor: Color? = .background,
                in pdf: PDF) {
        let ctx = pdf.ctx
        if let backgroundColor {
            ctx.setFillColor(backgroundColor.cg)
            ctx.fill(Rect(origin: Point(), size: size).cg)
        } else if case .color(let backgroundColor)? = fillType {
            ctx.setFillColor(backgroundColor.cg)
            ctx.fill(Rect(origin: Point(), size: size).cg)
        }
        let transform = Transform(translation: -bounds.origin)
            * Transform(scaleX: size.width / bounds.width,
                        y: size.height / bounds.height)
        let nt = localTransform.inverted() * transform
        let transform2 = Transform(translation: -bounds.origin)
            * Transform(scaleX: size.width * 2 / bounds.width,
                        y: size.height * 2 / bounds.height)
        let nt2 = localTransform.inverted() * transform2
        ctx.saveGState()
        ctx.concatenate(nt.cg)
        render(transform: nt2.cg, isPDF: true, in: ctx)
        ctx.restoreGState()
    }
}
extension CPUNode {
    private static func ctx(size: Size, colorSpace: CGColorSpace?) -> CGContext? {
        .init(data: nil,
              width: Int(size.width), height: Int(size.height),
              bitsPerComponent: 32, bytesPerRow: 0,
              space: colorSpace,
              bitmapInfo: .premultipliedRGBAFloat)
    }
    
    func imageInBounds(backgroundColor: Color? = nil,
                       _ colorSpace: ColorSpace) -> Image? {
        guard let bounds else { return nil }
        return image(in: bounds, to: bounds.size,
                     backgroundColor: backgroundColor, colorSpace)
    }
    func imageInBounds(to size: Size,
                       backgroundColor: Color? = nil,
                       _ colorSpace: ColorSpace) -> Image? {
        guard let bounds else { return nil }
        return image(in: bounds, to: size, backgroundColor: backgroundColor, colorSpace)
    }
    func image(in bounds: Rect, to size: Size, isLinearFloat: Bool = false,
               backgroundColor: Color? = nil, _ colorSpace: ColorSpace) -> Image? {
        guard let ctx = Self.ctx(size: size,
                                 colorSpace: colorSpace.toLinear.cg) else { return nil }
        if let backgroundColor {
            ctx.setFillColor(backgroundColor.cg)
            ctx.fill(Rect(origin: Point(), size: size).cg)
        } else if case .color(let backgroundColor)? = fillType {
            ctx.setFillColor(backgroundColor.cg)
            ctx.fill(Rect(origin: Point(), size: size).cg)
        }
        render(in: bounds, to: size, in: ctx)
        guard let cgImage = ctx.makeImage() else { return nil }
        return isLinearFloat ?
        Image(cgImage: cgImage) :
        Image(cgImage: cgImage)
            .with(colorSpace, isOpaque: backgroundColor?.opacity ?? 0 == 1, type: UInt8.self)
    }
    func renderInBounds(to size: Size, in ctx: CGContext) {
        guard let bounds else { return }
        render(in: bounds, to: size, in: ctx)
    }
    func render<T: Equatable>(in bounds: Rect, to size: Size, in bitmap: Bitmap<T>) {
        render(in: bounds, to: size, in: bitmap.ctx)
    }
    func render(in bounds: Rect, to size: Size, in ctx: CGContext) {
        let transform = Transform(translation: -bounds.origin)
            * Transform(scaleX: size.width / bounds.width,
                        y: size.height / bounds.height)
        let nt = localTransform.inverted() * transform
        let transform2 = Transform(translation: -bounds.origin)
            * Transform(scaleX: size.width * 2 / bounds.width,
                        y: size.height * 2 / bounds.height)
        let nt2 = localTransform.inverted() * transform2
        ctx.saveGState()
        ctx.concatenate(nt.cg)
        render(transform: nt2.cg, isPDF: false, in: ctx)
        ctx.restoreGState()
    }
    private func render(transform: CGAffineTransform, isPDF: Bool, in ctx: CGContext) {
        guard !isHidden else { return }
        var t = transform
        if !isIdentityFromLocal {
            ctx.saveGState()
            ctx.concatenate(localTransform.cg)
            t = localTransform.cg.concatenating(t)
        }
        
        switch blendType {
        case .normal: break
        case .add:
            ctx.saveGState()
            ctx.setBlendMode(.plusLighter)
        case .min:
            ctx.saveGState()
            ctx.setBlendMode(.darken)
        }
        
        if let typesetter = path.typesetter, let b = bounds {
            switch lineType {
            case .color(let color):
                ctx.saveGState()
                ctx.setStrokeColor(color.cg)
                ctx.setLineWidth(lineWidth)
                ctx.setLineJoin(.round)
                typesetter.append(in: ctx)
                ctx.strokePath()
                ctx.restoreGState()
            case .gradient, .none: break
            }
            switch fillType {
            case .color(let color):
                typesetter.draw(in: b, fillColor: color, in: ctx)
            default:
                typesetter.draw(in: b, fillColor: .content, in: ctx)
            }
        } else if !path.isEmpty && !isClippingChildrenLines {
            if let fillType {
                switch fillType {
                case .color(let color):
                    let cgPath = CGMutablePath()
                    for pathline in path.pathlines {
                        let polygon = pathline.polygon()
                        let points = polygon.points.map { $0.cg }
                        if !points.isEmpty {
                            cgPath.addLines(between: points)
                            cgPath.closeSubpath()
                        }
                    }
                    ctx.addPath(cgPath)
                    ctx.setFillColor(color.cg)
                    ctx.drawPath(using: .fill)
                case .gradient(let colors):
                    for ts in path.triangleStrips {
                        let rgbas = colors.map { $0.rgba.premultipliedAlpha }
                        let minCount = min(ts.points.count, rgbas.count)
                        if minCount >= 3 {
                            for i in 2 ..< minCount {
                                if i % 2 == 0 {
                                    ctx.drawTriangleInData(.init(ts.points[i - 2], ts.points[i],
                                              ts.points[i - 1]),
                                                           rgbas[i - 2], rgbas[i], rgbas[i - 1])
                                } else {
                                    ctx.drawTriangleInData(.init(ts.points[i - 2], ts.points[i - 1],
                                                                 ts.points[i]),
                                                           rgbas[i - 2], rgbas[i - 1], rgbas[i])
                                }
                            }
                        }
                    }
                case .image(let image):
                    if let b = bounds {
                        if b.size != image.size {
                            ctx.interpolationQuality = .high
                        } else {
                            ctx.interpolationQuality = .none
                        }
                        ctx.draw(image.cg, in: b.cg)
                    }
                }
            }
            if let lineType {
                switch lineType {
                case .color(let color):
                    ctx.setFillColor(color.cg)
                    let (pd, counts) = path.outlinePointsDataWith(lineWidth: lineWidth)
                    var i = 0
                    let cgPath = CGMutablePath()
                    for count in counts {
                        let points = (i ..< (i + count)).map {
                            Point(Double(pd[$0 * 4]),
                                  Double(pd[$0 * 4 + 1])).cg
                        }
                        if !points.isEmpty {
                            cgPath.addLines(between: points)
                            cgPath.closeSubpath()
                        }
                        i += count
                    }
                    ctx.addPath(cgPath)
                    ctx.fillPath()
                case .gradient(let colors):
                    let (pd, counts) = path.linePointsDataWith(lineWidth: lineWidth)
                    let rgbas = path.lineColorsDataWith(colors, lineWidth: lineWidth)
                    var i = 0
                    for count in counts {
                        let points = (i ..< (i + count)).map {
                            Point(Double(pd[$0 * 4]),
                                  Double(pd[$0 * 4 + 1]))
                        }
                        let ts = TriangleStrip(points: points)
                        let minCount = min(ts.points.count, rgbas.count)
                        if minCount >= 3 {
                            for i in 2 ..< minCount {
                                if i % 2 == 0 {
                                    ctx.drawTriangleInData(.init(ts.points[i - 2], ts.points[i],
                                              ts.points[i - 1]),
                                                           rgbas[i - 2], rgbas[i], rgbas[i - 1])
                                } else {
                                    ctx.drawTriangleInData(.init(ts.points[i - 2], ts.points[i - 1],
                                                                 ts.points[i]),
                                                           rgbas[i - 2], rgbas[i - 1], rgbas[i])
                                }
                            }
                        }
                        
                        i += count
                    }
                }
            }
        }
        
        if !isPDF && isRenderSmoothChildren {
            let size = Size(width: ctx.width, height: ctx.height)
            guard let actx = Self.ctx(size: size * 2,
                                      colorSpace: ctx.colorSpace) else { return }
            actx.concatenate(t)
            actx.setShouldAntialias(false)
            children.forEach { $0.render(transform: t, isPDF: isPDF, in: actx) }
            
            guard let cgImage = actx.makeImage() else { return }
            ctx.interpolationQuality = .medium
            ctx.saveGState()
            ctx.concatenate(t.inverted().scaledBy(x: 2, y: 2))
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
            ctx.restoreGState()
        } else if isClippingChildrenLines, let b = path.bounds?.cg,
            case .color(let color) = fillType {
            ctx.saveGState()
            ctx.beginTransparencyLayer(in: b, auxiliaryInfo: nil)
            ctx.setAlpha(color.opacity)
            let nColor = color.with(opacity: 1)
            var children = children
            for i in children.count.range {
                if children[i].lineType != nil {
                    children[i].lineType = .color(nColor)
                }
            }
            children.forEach { $0.render(transform: t, isPDF: isPDF, in: ctx) }
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        } else {
            children.forEach { $0.render(transform: t, isPDF: isPDF, in: ctx) }
        }
        
        switch blendType {
        case .normal: break
        case .add, .min:
            ctx.restoreGState()
        }
        
        if !isIdentityFromLocal {
            ctx.restoreGState()
        }
    }
}

extension CGContext {
    func drawTriangleInData(_ triangle: Triangle, _ rgba0: RGBA, _ rgba1: RGBA, _ rgba2: RGBA) {
        let bounds = triangle.bounds.integral
        let area = triangle.area
        guard area > 0, let bitmap = Bitmap<UInt8>(width: Int(bounds.width),
                                                   height: Int(bounds.height),
                                                   .sRGB) else { return }
            
        saveGState()
        
        let path = CGMutablePath()
        path.addLines(between: [triangle.p0.cg, triangle.p1.cg, triangle.p2.cg])
        path.closeSubpath()
        addPath(path)
        clip()
        
        let rArea = Float(1 / area)
        for y in bitmap.height.range {
            for x in bitmap.width.range {
                let p = Point(x, bitmap.height - y - 1) + bounds.origin
                let areas = triangle.subs(form: p).map { Float($0.area) }
                let r = (rgba0.r * areas[1] + rgba1.r * areas[2] + rgba2.r * areas[0]) * rArea
                let g = (rgba0.g * areas[1] + rgba1.g * areas[2] + rgba2.g * areas[0]) * rArea
                let b = (rgba0.b * areas[1] + rgba1.b * areas[2] + rgba2.b * areas[0]) * rArea
                let a = (rgba0.a * areas[1] + rgba1.a * areas[2] + rgba2.a * areas[0]) * rArea
                bitmap[x, y, 0] = UInt8(r.clipped(min: 0, max: 1) * Float(UInt8.max))
                bitmap[x, y, 1] = UInt8(g.clipped(min: 0, max: 1) * Float(UInt8.max))
                bitmap[x, y, 2] = UInt8(b.clipped(min: 0, max: 1) * Float(UInt8.max))
                bitmap[x, y, 3] = UInt8(a.clipped(min: 0, max: 1) * Float(UInt8.max))
            }
        }
            
        if let cgImage = bitmap.image?.cg {
            draw(cgImage, in: bounds.cg)
        }
        
        restoreGState()
    }
}

extension Color {
    var mtl: MTLClearColor {
        MTLClearColorMake(Double(rgba.r), Double(rgba.g),
                          Double(rgba.b), Double(rgba.a))
    }
}

struct Buffer {
    fileprivate let mtl: any MTLBuffer
}

struct TextureError: Error {
    var errorDescription: String?
}
struct Texture {
    static let maxWidth = 16384, maxHeight = 16384
    
    fileprivate let mtl: any MTLTexture
    let isOpaque: Bool
    let cgColorSpace: CGColorSpace
    var cgImage: CGImage? {
        try? mtl.cgImage(with: cgColorSpace)
    }
    
    fileprivate init(_ mtl: any MTLTexture, isOpaque: Bool, colorSpace: CGColorSpace) {
        self.mtl = mtl
        self.isOpaque = isOpaque
        self.cgColorSpace = colorSpace
    }
    
    struct TextureError: Error {
        var errorDescription: String?
    }
    
    struct Block {
        struct Item {
            let providerData: Data, width: Int, height: Int,
                mipmapLevel: Int, bytesPerRow: Int
        }
        var colorSpace: ColorSpace, isBGR: Bool, isFloat: Bool, bpc: Int, isOpaque: Bool
        var items: [Item]
        var isMipmapped: Bool { items.count > 1 }
    }
    init(image: Image, isMipmapped: Bool = false) throws {
        try self.init(cgImage: image.cg, isMipmapped: isMipmapped)
    }
    init(cgImage: CGImage, isMipmapped: Bool = false) throws {
        try self.init(block: try Self.block(from: cgImage, isMipmapped: isMipmapped))
//        print(cgImage.bitmapInfo)
//        guard let cgColorSpace = cgImage.colorSpace else { throw TextureError() }
//        let loader = MTKTextureLoader(device: Renderer.shared.device)
//        do {
//            mtl = try loader.newTexture(cgImage: cgImage, options: [.SRGB: false])
//        } catch {
//            print(error)
//            throw error
//        }
//        isOpaque = cgImage.bitmapInfo.isOpaque
//        self.cgColorSpace = cgColorSpace
    }
    static func block(from image: Image, isMipmapped: Bool = false) throws -> Block {
        try block(from: image.cg, isMipmapped: isMipmapped)
    }
    static func block(from cgImage: CGImage, isMipmapped: Bool = false) throws -> Block {
        var bitmapInfo = cgImage.bitmapInfo
        let isBGR = bitmapInfo == CGBitmapInfo.straightBGRA
        
        switch cgImage.bitmapInfo.alpha {
        case .first, .noneSkipFirst, .premultipliedFirst:
            if cgImage.bitmapInfo.isFloat {
                bitmapInfo.alpha = switch cgImage.bitmapInfo.alpha {
                case .first: .premultipliedLast
                case .noneSkipFirst: .noneSkipLast
                case.premultipliedFirst: .premultipliedLast
                default: fatalError()
                }
            }
            if cgImage.bitmapInfo.isBig {
                bitmapInfo.byteOrder = .order32Little
            }
        case .last, .noneSkipLast, .premultipliedLast:
            if cgImage.bitmapInfo.isLittle {
                if !cgImage.bitmapInfo.isFloat && cgImage.bitsPerComponent == 16 {
                    bitmapInfo.byteOrder = .order16Little
                }
            } else {
                if cgImage.bitmapInfo.isFloat {
                    bitmapInfo.byteOrder = .order32Little
                }
            }
        case .none, .alphaOnly:
            bitmapInfo = .premultipliedRGBA
        @unknown default: throw TextureError()
        }
        if cgImage.bitmapInfo.pixelFormat != .packed {
            bitmapInfo.pixelFormat = .packed
        }
        
        var cgImage = cgImage
        let colorSpace: ColorSpace
        if let cgColorSpace = cgImage.colorSpace,
           let nColorSpace = ColorSpace(cgColorSpace),
            nColorSpace == .sRGB || nColorSpace == .sRGBLinear {
            
            colorSpace = nColorSpace
            
            if cgImage.bitsPerComponent == 16 && !colorSpace.isLinear {
                guard let nCGImage = cgImage.with(.sRGBLinear,
                                                  isOpaque: cgImage.bitmapInfo.isOpaque,
                                                  type: UInt16.self) else { throw TextureError() }
                cgImage = nCGImage
            } else if cgImage.bitmapInfo.isPremultiplied && !colorSpace.isLinear {
                if cgImage.bitmapInfo.isFloat {
                    guard let nCGImage = cgImage.with(.sRGBLinear, isOpaque: false,
                                                      type: Float.self) else { throw TextureError() }
                    cgImage = nCGImage
                } else {
                    guard let nCGImage = cgImage.with(.sRGBLinear, isOpaque: false,
                                                      type: UInt16.self) else { throw TextureError() }
                    cgImage = nCGImage
                }
            } else if bitmapInfo != cgImage.bitmapInfo
                        && bitmapInfo.alpha != .first && bitmapInfo.alpha != .last {
                guard let nCGImage = cgImage.with(bitmapInfo) else { throw TextureError() }
                cgImage = nCGImage
            }
        } else {
            if cgImage.bitmapInfo.isFloat {
                guard let nCGImage = cgImage.with(.sRGBLinear, isOpaque: false,
                                                  type: Float.self) else { throw TextureError() }
                cgImage = nCGImage
            } else {
                guard let nCGImage = cgImage.with(.sRGBLinear, isOpaque: false,
                                                  type: UInt16.self) else { throw TextureError() }
                cgImage = nCGImage
            }
            colorSpace = .sRGBLinear
        }
        
        guard let dp = cgImage.dataProvider,
              let data = dp.data, let nCGColorSpace = cgImage.colorSpace,
              let nColorSpace = ColorSpace(nCGColorSpace)
        else { throw TextureError() }
        let iw = cgImage.width, ih = cgImage.height
        
        var items = [Block.Item(providerData: data as Data, width: iw, height: ih,
                                mipmapLevel: 0,
                                bytesPerRow: cgImage.bytesPerRow)]
        if isMipmapped {
            var image = Image(cgImage: cgImage), level = 1, mipW = iw / 2, mipH = ih / 2
            while mipW >= 1 && mipH >= 1 {
                guard let aImage = image.resize(with: Size(width: mipW, height: mipH),
                                                interpolation: .lanczos)
                else { throw TextureError() }
                
                image = aImage
                let cgImage = image.cg
                guard let ndp = cgImage.dataProvider,
                      let ndata = ndp.data else { throw TextureError() }
                items.append(.init(providerData: ndata as Data, width: mipW, height: mipH,
                                   mipmapLevel: level, bytesPerRow: cgImage.bytesPerRow))
                
                mipW /= 2
                mipH /= 2
                level += 1
            }
        }
        
        return .init(colorSpace: nColorSpace,
                     isBGR: isBGR,
                     isFloat: cgImage.bitmapInfo.isFloat,
                     bpc: cgImage.bitsPerComponent,
                     isOpaque: cgImage.bitmapInfo.isOpaque, items: items)
    }
    init(block: Block) throws {
        guard let cgColorSpace = block.colorSpace.cg,
              !block.items.isEmpty else { throw TextureError() }
        
        let format: MTLPixelFormat =
        if block.isFloat {
            block.bpc == 16 ? .rgba16Float : .rgba32Float
        } else if block.colorSpace.isHDR {
            .bgra10_xr_srgb
        } else {
            block.colorSpace.isLinear ?
            (block.isBGR ? .bgra8Unorm : (block.bpc == 16 ? .rgba16Unorm : .rgba8Unorm)) :
            (block.isBGR ? .bgra8Unorm_srgb : .rgba8Unorm_srgb)
        }
        
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format,
                                                          width: block.items[0].width,
                                                          height: block.items[0].height,
                                                          mipmapped: block.isMipmapped)
        guard let mtl = Renderer.shared.device
            .makeTexture(descriptor: td) else { throw TextureError() }
        
        for item in block.items {
            guard let bytes = CFDataGetBytePtr(item.providerData as CFData)
            else { throw TextureError() }
            let region = MTLRegionMake2D(0, 0, item.width, item.height)
            mtl.replace(region: region, mipmapLevel: item.mipmapLevel,
                        withBytes: bytes, bytesPerRow: item.bytesPerRow)
        }
        
        self.init(mtl, isOpaque: block.isOpaque, colorSpace: cgColorSpace)
    }
}
extension Texture {
    static func mipmapLevel(from size: Size) -> Int {
        Int(Double.log2(max(size.width, size.height)).rounded(.down)) + 1
    }
    var size: Size {
        Size(width: mtl.width, height: mtl.height)
    }
    var isEmpty: Bool {
        size.isEmpty
    }
}
extension Texture {
    var image: Image? {
        if let cgImage {
            Image(cgImage: cgImage)
        } else {
            nil
        }
    }
}
extension Texture: Equatable {
    static func == (lhs: Texture, rhs: Texture) -> Bool {
        lhs.mtl === rhs.mtl
    }
}
extension MTLTexture {
    func cgImage(with colorSpace: CGColorSpace, mipmapLevel: Int = 0) throws -> CGImage {
        if pixelFormat == .rgba16Float || pixelFormat == .rgba32Float
            || pixelFormat == .rgba16Unorm {
            let ctx = CIContext(mtlDevice: self.device)
            guard let ciImage = CIImage(mtlTexture: self,
                                        options: [.applyOrientationProperty: true,
                                                  .properties: [kCGImagePropertyOrientation as String: CGImagePropertyOrientation.downMirrored.rawValue]]),
                  let cgImage = ctx.createCGImage(ciImage, from: .init(x: 0, y: 0,
                                                                       width: width,
                                                                       height: height),
                                                  format: pixelFormat == .rgba16Float ? .RGBAh : (pixelFormat == .rgba16Unorm ? .RGBA16 : .RGBAf), colorSpace: colorSpace)
            else { throw TextureError() }
             return cgImage
        }
        
        switch pixelFormat {
        case .rgba8Unorm, .rgba8Unorm_srgb, .rgb16Unorm,
                .bgra8Unorm, .bgra8Unorm_srgb: break
        default:
            throw TextureError(errorDescription: String(format: "Texture Error: %@ is unsupport pixel format".localized, "\(pixelFormat)"))
        }
        
        let byte = pixelFormat == .rgba16Unorm ? 2 : 1
        let nl = 2 ** mipmapLevel
        let nw = width / nl, nh = height / nl
        let bytesPerRow = nw * 4 * byte
        
        var data = [UInt8](repeating: 0, count: bytesPerRow * height)
        data.withUnsafeMutableBytes { buffer in
            getBytes(buffer.baseAddress!,
                     bytesPerRow: bytesPerRow,
                     from: MTLRegionMake2D(0, 0, nw, nh),
                     mipmapLevel: mipmapLevel)
        }
        guard let provider = CGDataProvider(data: Data(data) as CFData) else {
            throw TextureError()
        }
        let bitmapInfo = pixelFormat == .bgra8Unorm || pixelFormat == .bgra8Unorm_srgb ?
        CGBitmapInfo.premultipliedBGRA : CGBitmapInfo.premultipliedRGBA
        guard let cgImage = CGImage(width: nw, height: nh,
                                    bitsPerComponent: 8 * byte, bitsPerPixel: 8 * 4 * byte,
                                    bytesPerRow: bytesPerRow,
                                    space: colorSpace, bitmapInfo: bitmapInfo,
                                    provider: provider,
                                    decode: nil, shouldInterpolate: false,
                                    intent: .defaultIntent) else { throw TextureError() }
        return cgImage
    }
}

struct Image {
    let cg: CGImage
    
    init(cgImage: CGImage) {
        self.cg = cgImage
    }
    init?(data: Data) {
        guard let cg = CGImage.decoded(data: data) else { return nil }
        self.cg = cg
    }
    init?(url: URL) {
        guard let cg = CGImage.decoded(url: url) else { return nil }
//        let cs = ColorSpace.sRGB.cg
//        if cg.colorSpace?.name == cs?.name
//            && (cg.bitmapInfo.alpha == .premultipliedLast
//                 || cg.bitmapInfo.alpha == .noneSkipLast) {
//            guard let nCG = cg.convertToStraightAlpha() else { return nil }
            self.cg = cg//nCG
//        } else {
//            let isNoneAlpha = cg.bitmapInfo.alpha == .noneSkipLast
//            || cg.bitmapInfo.alpha == .noneSkipFirst
//            || cg.bitmapInfo.alpha == .none
//            let bitmapInfo = CGBitmapInfo(alpha: isNoneAlpha ?
//                .noneSkipLast : .premultipliedLast)
//            guard let data = cg.dataProvider,
//                  let colorSpace = cg.colorSpace,
//                  let nCG = CGImage(width: cg.width,
//                                       height: cg.height,
//                                       bitsPerComponent: cg.bitsPerComponent,
//                                       bitsPerPixel: cg.bitsPerPixel,
//                                       bytesPerRow: cg.bytesPerRow,
//                                       space: colorSpace,
//                                       bitmapInfo: cg.bitmapInfo,
//                                       provider: data,
//                                       decode: nil,
//                                       shouldInterpolate: false,
//                                       intent: .absoluteColorimetric),
//                  let ctx = CGContext(data: nil,
//                                      width: cg.width,
//                                      height: cg.height,
//                                      bitsPerComponent: 8,
//                                      bytesPerRow: 4 * cg.width,
//                                      space: cs,
//                                      bitmapInfo: bitmapInfo) else { return nil }
//            ctx.draw(nCG, in: CGRect(x: 0, y: 0, width: nCG.width, height: nCG.height))
//            guard let nnCG = ctx.makeImage()?.convertToStraightAlpha() else { return nil }
//            self.cg = nnCG
//        }
    }
    init?<T>(size: Size, color: Color, type: T.Type) {
        let isOpaque = color.opacity == 1
        let bitmapInfo = CGBitmapInfo(isGrayscale: false, isOpaque: isOpaque, type: type)
        guard let ctx = CGContext(data: nil,
                                  width: Int(size.width), height: Int(size.height),
                                  bitsPerComponent: MemoryLayout<T>.size * 8, bytesPerRow: 0,
                                  space: color.colorSpace.cg,
                                  bitmapInfo: bitmapInfo)
                else { return nil }
        ctx.setFillColor(color.cg)
        ctx.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height))
        guard let cg = ctx.makeImage() else { return nil }
        self.cg = cg
    }
    
    var ctx: CGContext? {
        CGContext(data: nil,
                  width: cg.width, height: cg.height,
                  bitsPerComponent: cg.bitsPerComponent,
                  bytesPerRow: 0, space: cg.colorSpace,
                  bitmapInfo: cg.bitmapInfo)
    }
    
    func resize(with size: Size, interpolation: ImageInterpolation = .lanczos) -> Image? {
        guard let ctx = CGContext(data: nil,
                                  width: Int(size.width), height: Int(size.height),
                                  bitsPerComponent: cg.bitsPerComponent,
                                  bytesPerRow: cg.bytesPerRow,
                                  space: cg.colorSpace,
                                  bitmapInfo: cg.bitmapInfo) else { return nil }
        ctx.interpolationQuality = interpolation.cg
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        guard let nCGImage = ctx.makeImage() else { return nil }
        return Image(cgImage: nCGImage)
    }
    
    func with<T>(_ cs: ColorSpace?, isOpaque: Bool, type: T.Type) -> Image? {
        if let ncg = cg.with(cs, isOpaque: isOpaque, type: type) {
            Image(cgImage: ncg)
        } else {
            nil
        }
    }
    
    var size: Size {
        cg.size
    }
    func render(in ctx: CGContext) {
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    }
}
extension Image {
    enum FileType: FileTypeProtocol, CaseIterable {
        case png, jpeg, tiff, heic, gif, pngs
        var name: String {
            switch self {
            case .png: "PNG"
            case .jpeg: "JPEG"
            case .tiff: "TIFF"
            case .heic: "HEIC"
            case .gif: "GIF"
            case .pngs: "PNGs".localized
            }
        }
        var utType: UTType {
            switch self {
            case .png: UTType(.png)
            case .jpeg: UTType(.jpeg)
            case .tiff: UTType(.tiff)
            case .heic: UTType(.heic)
            case .gif: UTType(.gif)
            case .pngs: UTType(exportedAs: "\(System.id).shikisenpngs")
            }
        }
    }
    
    func data(_ type: FileType) -> Data? {
        cg.data(type)
    }
    func write(_ type: FileType, to url: URL) throws {
        try cg.write(type, to: url)
    }
    static func writeGIF(_ images: [(image: Image, time: Rational)], to url: URL) throws {
        guard !images.isEmpty,
              let d = CGImageDestinationCreateWithURL(url as CFURL, UniformTypeIdentifiers.UTType.gif.identifier as CFString, images.count, nil) else {
            throw URL.WriteError()
        }
        let properties = [(kCGImagePropertyGIFDictionary as String):
                            [(kCGImagePropertyGIFLoopCount as String): 0]]
        CGImageDestinationSetProperties(d, properties as CFDictionary)
        for (image, time) in images {
            let properties = [(kCGImagePropertyGIFDictionary as String):
                                [(kCGImagePropertyGIFDelayTime as String): Float(time)]]
            CGImageDestinationAddImage(d, image.cg, properties as CFDictionary)
        }
        if !CGImageDestinationFinalize(d) {
            throw URL.WriteError()
        }
    }
    
    static func metadata(from url: URL) -> [String: Any] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let dic = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
                  return [:]
              }
        return dic
    }
    func write(_ type: FileType, to url: URL, metadata: [String: Any]) throws {
        guard let des = CGImageDestinationCreateWithURL(url as CFURL, type.utType.uti.identifier as CFString, 1, nil) else {
            throw URL.WriteError()
        }
        CGImageDestinationAddImage(des, cg, metadata as CFDictionary)
        CGImageDestinationFinalize(des)
    }
    
    var fileType: FileType {
        switch cg.utType as? String {
        case UniformTypeIdentifiers.UTType.jpeg.identifier: .jpeg
        case UniformTypeIdentifiers.UTType.png.identifier: .png
        case UniformTypeIdentifiers.UTType.tiff.identifier: .tiff
        case UniformTypeIdentifiers.UTType.gif.identifier: .gif
        default: .jpeg
        }
    }
}
extension Image: Hashable {}
extension Image: Serializable {
    struct SerializableError: LocalizedError {}
    init(serializedData data: Data) throws {
        guard let cg = CGImage.decoded(data: data) else { throw SerializableError() }
        self.cg = cg
    }
    func serializedData() throws -> Data {
        if let data = data(fileType) {
            return data
        } else {
            throw SerializableError()
        }
    }
}
extension Image: Protobuf {
    struct DecodeError: LocalizedError {}
    init(_ pb: PBImage) throws {
        guard let aSelf = Image(data: pb.data) else {
            throw DecodeError()
        }
        self = aSelf
    }
    var pb: PBImage {
        .with {
            $0.data = data(fileType) ?? .init()
        }
    }
}
extension Image {
    init?(pixels: [Float], width: Int, height: Int, space: ColorSpace, isOpaque: Bool) {
        guard let cgSpace = space.cg,
              let cg = CGImage.with(pixels: pixels, width: width, height: height,
                                    space: cgSpace, isOpaque: isOpaque) else { return nil }
        self.cg = cg
    }
}
extension CGImage {
    static func with(pixels: [Float], width: Int, height: Int,
                     space: CGColorSpace, isOpaque: Bool) -> CGImage? {
        let count = space.numberOfComponents == 3 ? 4 : 1
        precondition(width * height * count == pixels.count)
        let data = pixels.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let bitmapInfo = CGBitmapInfo(isGrayscale: count == 1, isOpaque: isOpaque,
                                      type: Float.self)
        return .init(width: width, height: height,
                     bitsPerComponent: 32, bitsPerPixel: 32 * count,
                     bytesPerRow: width * count * MemoryLayout<Float>.size,
                     space: space,
                     bitmapInfo: bitmapInfo,
                     provider: provider,
                     decode: nil, shouldInterpolate: false,
                     intent: .defaultIntent)
    }
    func with<T>(_ cs: ColorSpace?, isOpaque: Bool, type: T.Type) -> CGImage? {
        let isGrayscale = cs == nil
        let bitmapInfo = CGBitmapInfo(isGrayscale: isGrayscale, isOpaque: isOpaque,
                                      type: type)
        if cs?.cg == colorSpace
            && bitmapInfo.isFloat == bitmapInfo.isFloat
            && bitmapInfo.isOpaque == bitmapInfo.isOpaque {
            return self
        }
        let space = cs?.cg ?? CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(data: nil,
                                  width: width, height: height,
                                  bitsPerComponent: MemoryLayout<T>.size * 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: bitmapInfo) else { return nil }
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }
    func with(_ cs: ColorSpace?) -> CGImage? {
        with(cs, bitmapInfo)
    }
    func with(_ cs: ColorSpace?, _ bitmapInfo: CGBitmapInfo) -> CGImage? {
        let space = cs?.cg ?? CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(data: nil,
                                  width: width, height: height,
                                  bitsPerComponent: bitsPerComponent,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: bitmapInfo) else { return nil }
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }
    func with(_ bitmapInfo: CGBitmapInfo) -> CGImage? {
        guard let ctx = CGContext(data: nil,
                                  width: width, height: height,
                                  bitsPerComponent: bitsPerComponent,
                                  bytesPerRow: 0, space: colorSpace,
                                  bitmapInfo: bitmapInfo) else { return nil }
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }
}
extension CGImage {
    static func decoded(url: URL) -> CGImage? {
        let dic = [kCGImageSourceShouldCacheImmediately: kCFBooleanTrue]
        guard let s = CGImageSourceCreateWithURL(url as CFURL,
                                                 dic as CFDictionary) else { return nil }
        return CGImageSourceCreateImageAtIndex(s, 0, dic as CFDictionary)
    }
    static func decoded(data: Data) -> CGImage? {
        let dic = [kCGImageSourceShouldCacheImmediately: kCFBooleanTrue]
        guard let s = CGImageSourceCreateWithData(data as CFData,
                                                  dic as CFDictionary) else { return nil }
        return CGImageSourceCreateImageAtIndex(s, 0, dic as CFDictionary)
    }
    
    var size: Size {
        Size(width: width, height: height)
    }
    
    func convertToStraightAlpha() -> CGImage? {
        guard self.bitmapInfo.alpha == .premultipliedFirst
                || self.bitmapInfo.alpha == .premultipliedLast else { return self }
        guard let colorSpace else { return nil }
        guard let ctx = CGContext(data: nil, width: width, height: height,
                                  bitsPerComponent: bitsPerComponent,
                                  bytesPerRow: bytesPerRow, space: colorSpace,
                                  bitmapInfo: bitmapInfo) else { return nil }
        ctx.draw(self, in: .init(x: 0, y: 0, width: width, height: height))
        let isFirst = bitmapInfo.alpha == .premultipliedFirst
        switch bitsPerComponent {
        case 8:
            guard let bitmap = Bitmap<UInt8>(ctx) else { return nil }
            for y in 0 ..< height {
                for x in 0 ..< width {
                    let (ai, ri, bi) = isFirst ? (0, 1, 3) : (3, 0, 2)
                    let a = Int(bitmap[x, y, ai])
                    if a > 0 {
                        for c in ri ... bi {
                            let v = Int(bitmap[x, y, c]) * 255
                            bitmap[x, y, c] = .init(min(255, (v + a / 2) / a))
                        }
                    }
                }
            }
        case 16:
            guard let bitmap = Bitmap<UInt16>(ctx) else { return nil }
            for y in 0 ..< height {
                for x in 0 ..< width {
                    let (ai, ri, bi) = isFirst ? (0, 1, 3) : (3, 0, 2)
                    let a = Int(bitmap[x, y, ai])
                    if a > 0 {
                        for c in ri ... bi {
                            let v = Int(bitmap[x, y, c]) * 65535
                            bitmap[x, y, c] = .init(min(65535, (v + a / 2) / a))
                        }
                    }
                }
            }
        default:
            guard let bitmap = Bitmap<Float>(ctx) else { return nil }
            for y in 0 ..< height {
                for x in 0 ..< width {
                    let (ai, ri, bi) = isFirst ? (0, 1, 3) : (3, 0, 2)
                    let a = bitmap[x, y, ai]
                    if a > 0 {
                        for c in ri ... bi {
                            bitmap[x, y, c] /= a
                        }
                    }
                }
            }
        }
        guard let cgImage = ctx.makeImage(),
                let provider = cgImage.dataProvider else { return nil }
        var bitmapInfo = bitmapInfo
        bitmapInfo.alpha = isFirst ? .first : .last
        return CGImage(width: width, height: height,
                       bitsPerComponent: bitsPerComponent, bitsPerPixel: bitsPerPixel,
                       bytesPerRow: bytesPerRow, space: colorSpace,
                       bitmapInfo: bitmapInfo,
                       provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
extension CGImage {
    func data(_ fileType: Image.FileType) -> Data? {
        guard let mData = CFDataCreateMutable(nil, 0) else {
            return nil
        }
        let cfFileType = fileType.utType.uti.identifier as CFString
        guard let idn = CGImageDestinationCreateWithData(mData, cfFileType, 1, nil) else {
            return nil
        }
        if fileType == .jpeg {
            CGImageDestinationAddImage(idn, self, [kCGImageDestinationLossyCompressionQuality: 0.5] as CFDictionary)
        } else {
            CGImageDestinationAddImage(idn, self, nil)
        }
        if !CGImageDestinationFinalize(idn) {
            return nil
        } else {
            return mData as Data
        }
    }
    func write(_ fileType: Image.FileType, to url: URL) throws {
        let cfURL = url as CFURL, cfFileType = fileType.utType.uti.identifier as CFString
        guard let idn = CGImageDestinationCreateWithURL(cfURL, cfFileType, 1, nil) else {
            throw URL.WriteError()
        }
        if fileType == .jpeg {
            CGImageDestinationAddImage(idn, self, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        } else {
            CGImageDestinationAddImage(idn, self, nil)
        }
        if !CGImageDestinationFinalize(idn) {
            throw URL.WriteError()
        }
    }
}

extension CGBitmapInfo {
    static let premultipliedBGRA = Self(alpha: .premultipliedFirst,
                                        component: .integer, byteOrder: .order32Little)
    static let premultipliedRGBA = Self(alpha: .premultipliedLast,
                                        component: .integer, byteOrder: .order32Big)
    static let premultipliedRGBA16 = Self(alpha: .premultipliedLast,
                                          component: .integer, byteOrder: .order16Little)
    static let premultipliedRGBAFloat = Self(alpha: .premultipliedLast,
                                             component: .float, byteOrder: .order32Little)
    static let straightBGRA = Self(alpha: .first,
                                   component: .integer, byteOrder: .order32Little)
    static let straightRGBAFloat = Self(alpha: .last,
                                        component: .float, byteOrder: .order32Little)
    static let bgrNoneA = Self(alpha: .noneSkipFirst,
                             component: .integer, byteOrder: .order32Little)
    static let rgbNoneA = Self(alpha: .noneSkipLast,
                             component: .integer, byteOrder: .order32Big)
    static let rgbNoneA16 = Self(alpha: .noneSkipLast,
                                 component: .integer, byteOrder: .order16Little)
    static let rgbNoneAFloat = Self(alpha: .noneSkipLast,
                                    component: .float, byteOrder: .order32Little)
    static let grayscale = Self(alpha: .none,
                                component: .integer, byteOrder: .orderDefault)
    static let grayscale16 = Self(alpha: .none,
                                  component: .integer, byteOrder: .order16Little)
    static let grayscaleFloat = Self(alpha: .none,
                                     component: .float, byteOrder: .order32Little)
}
extension CGBitmapInfo {
    init<T>(isGrayscale: Bool, isOpaque: Bool, type: T.Type) {
        self = switch type {
        case is Float.Type:
            isGrayscale ?
            .grayscaleFloat : (isOpaque ? .rgbNoneAFloat : .premultipliedRGBAFloat)
        case is UInt16.Type:
            isGrayscale ?
            .grayscale16 : (isOpaque ? .rgbNoneA16 : .premultipliedRGBA16)
        case is UInt8.Type:
            isGrayscale ?
            .grayscale : (isOpaque ? .rgbNoneA : .premultipliedRGBA)
        default: fatalError()
        }
    }
    var isLittle: Bool {
        switch byteOrder {
        case .orderDefault, .order32Little, .order16Little, .order16Host, .order32Host: true
        default: false
        }
    }
    var isBig: Bool {
        !isLittle
    }
    var isFloat: Bool {
        component == .float
    }
    var isOpaque: Bool {
        switch alpha {
        case .noneSkipLast, .noneSkipFirst, .none: true
        default: false
        }
    }
    var isPremultiplied: Bool {
        switch alpha {
        case .premultipliedFirst, .premultipliedLast: true
        default: false
        }
    }
}

extension Plane {
    var bloomNode: Node? {
        guard uuColor.value.bloom.isDrawable,
              let (image, b) = uuColor.value.bloom.image(path: path,
                                                         fillColor: uuColor.value,
                                                         .sRGBLinear),
              let texture = try? Texture(image: image) else { return nil }
        return .init(path: Path(b), fillType: .texture(texture), blendType: .add)
    }
    var bloomCPUNode: CPUNode? {
        guard uuColor.value.bloom.isDrawable,
              let (image, b) = uuColor.value.bloom.image(path: path,
                                                         fillColor: uuColor.value,
                                                         .sRGBLinear) else { return nil }
        return .init(path: Path(b), fillType: .image(image), blendType: .add)
    }
}
extension Line {
    var bloomNode: Node? {
        guard uuColor.value.bloom.isDrawable,
              let (image, b) = uuColor.value.bloom.image(path: .init(self),
                                                         lineWidth: size,
                                                         lineColor: uuColor.value,
                                                         .sRGBLinear),
              let texture = try? Texture(image: image) else { return nil }
        return .init(path: Path(b), fillType: .texture(texture), blendType: .add)
    }
    var bloomCPUNode: CPUNode? {
        guard uuColor.value.bloom.isDrawable,
              let (image, b) = uuColor.value.bloom.image(path: .init(self),
                                                         lineWidth: size,
                                                         lineColor: uuColor.value,
                                                         .sRGBLinear) else { return nil }
        return .init(path: Path(b), fillType: .image(image), blendType: .add)
    }
}
extension Bloom {
    func image(path: Path, fillColor: Color, isUInt16: Bool = true,
               _ colorSpace: ColorSpace) -> (image: Image, bounds: Rect)? {
        autoreleasepool {
            image(node: CPUNode(path: path, fillType: .color(Color(white: 1))),
                  color: fillColor, isUInt16: isUInt16, colorSpace)
        }
    }
    func image(path: Path, lineWidth: Double, lineColor: Color, isUInt16: Bool = true,
               _ colorSpace: ColorSpace) -> (image: Image, bounds: Rect)? {
        autoreleasepool {
            image(node: CPUNode(path: path, lineWidth: lineWidth,
                                lineType: .color(Color(white: 1))),
                  color: lineColor, isUInt16: isUInt16, colorSpace)
        }
    }
    func node(node: CPUNode, maskNode: CPUNode? = nil, color: Color,
              startRainbowWidth: Double = 3.0, rainbowWidth: Double = 9.0,
              intensity: Double = 0.005, isUInt16: Bool = true, renderScale: Double = 4,
              _ colorSpace: ColorSpace) -> CPUNode? {
        guard let (image, b) = image(node: node, maskNode: maskNode, color: color,
                                     startRainbowWidth: startRainbowWidth,
                                     rainbowWidth: rainbowWidth, intensity: intensity,
                                     renderScale: renderScale, isUInt16: isUInt16,
                                     colorSpace) else { return nil }
        return .init(path: Path(b), fillType: .image(image), blendType: .add)
    }
    func image(node: CPUNode, maskNode: CPUNode? = nil, color: Color,
               startRainbowWidth: Double = 3.0, rainbowWidth: Double = 9.0,
               intensity: Double = 0.005, renderScale: Double = 4,
               isUInt16: Bool = true,
               _ colorSpace: ColorSpace) -> (image: Image, bounds: Rect)? {
        autoreleasepool {
            _image(node: node, maskNode: maskNode, color: color,
                   startRainbowWidth: startRainbowWidth, rainbowWidth: rainbowWidth,
                   intensity: intensity, renderScale: renderScale, isUInt16: isUInt16, colorSpace)
        }
    }
    private func _image(node: CPUNode, maskNode: CPUNode?, color: Color,
                        startRainbowWidth: Double, rainbowWidth: Double,
                        intensity: Double, renderScale: Double,
                        isUInt16: Bool,
                        _ colorSpace: ColorSpace) -> (image: Image, bounds: Rect)? {
        guard isDrawable, let b = node.bounds?.integral else { return nil }
        let inputW = Int(b.width * renderScale), inputH = Int(b.height * renderScale)
        guard let input = Bitmap<Float>(width: inputW, height: inputH,
                                              .grayscale) else { return nil }
        input.set(fillColor: Color(white: 0))
        input.fill(b)
        node.render(in: b, to: b.size * renderScale, in: input)
        maskNode?.render(in: b, to: b.size * renderScale, in: input)
        
        let maxRadius = radius * renderScale
        let kernelW = Int(maxRadius.rounded(.up)) * 2 + 1
        let kernelH = kernelW
        guard let kernel = Bitmap<Float>(width: kernelW, height: kernelH,
                                         .sRGBLinear) else { return nil }
        let centerP = Point(kernelW / 2, kernelH / 2)
        let rgba = RGBA(color.with(.sRGBLinear).lcha, .sRGBLinear)
        let startRainbowWidth = startRainbowWidth * renderScale
        let rainbowWidth = rainbowWidth * renderScale
        var colors = [CGColor](), locations = [CGFloat]()
        for ir in 0 ... Int(maxRadius) {
            let fd = Float(startRainbowWidth), nfd = Float(rainbowWidth)
            let radius = max(Double(ir), 0)
            let rRGBA = RGBA(rainbowT: radius % rainbowWidth / rainbowWidth)
            let t = radius / maxRadius
            let a = Double.exp1to0(t, k: 4) * intensity
            let nr = Float(radius).clipped(min: fd, max: nfd, newMin: 1,
                                           newMax: rRGBA.r) * rgba.r
            let ng = Float(radius).clipped(min: fd, max: nfd, newMin: 1,
                                           newMax: rRGBA.g) * rgba.g
            let nb = Float(radius).clipped(min: fd, max: nfd, newMin: 1,
                                           newMax: rRGBA.b) * rgba.b
            let na = Float(a) * rgba.a
            let nRGBA = RGBA.linear(.init(rgba.r, rgba.g, rgba.b, 1),
                                    .init(nr, ng, nb, 1), t: interference)
            let nnRGBA = RGBA(nRGBA.r * na, nRGBA.g * na, nRGBA.b * na, 1)
            colors.append(.with(rgba: nnRGBA, colorSpace: .sRGBLinearColorSpace))
            locations.append(radius / maxRadius)
        }
        guard let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray,
                                        locations: locations) else { return nil }
        for i in 0 ..< 8 {
            let endP = centerP.movedWith(distance: maxRadius * (i % 2 == 0 ? 1 : 0.75),
                                         angle: Double(i) / 8 * .pi2)
            let path = CGMutablePath()
            path.move(to: centerP.cg)
            path.addLine(to: endP.cg)
            kernel.ctx.saveGState()
            kernel.ctx.addPath(path)
            kernel.set(lineWidth: 1 * renderScale)
            kernel.ctx.replacePathWithStrokedPath()
            kernel.ctx.clip()
            kernel.ctx.drawLinearGradient(gradient,
                                                start: centerP.cg, end: endP.cg,
                                                options: [])
            kernel.ctx.restoreGState()
        }
        
        var rColors = [CGColor](), rLocations = [CGFloat]()
        for ir in 0 ... Int(maxRadius) {
            let radius = max(Double(ir), 0)
            let t = radius / maxRadius
            let a = Double.exp1to0(t, k: 5) * intensity
            let na = 0.01 * Float(a) * rgba.a
            let nRGBA = RGBA(rgba.r * na, rgba.g * na, rgba.b * na, 1)
            rColors.append(.with(rgba: nRGBA, colorSpace: .sRGBLinearColorSpace))
            rLocations.append(radius / maxRadius)
        }
        guard let rGradient = CGGradient(colorsSpace: nil,
                                         colors: rColors as CFArray,
                                         locations: rLocations) else { return nil }
        kernel.ctx.setBlendMode(.plusLighter)
        kernel.ctx.drawRadialGradient(rGradient,
                                            startCenter: centerP.cg, startRadius: 0,
                                            endCenter: centerP.cg, endRadius: maxRadius,
                                            options: [])
        
        do {
            let conv = GraphFFTConvolve()
            let output = try conv.convolve(input: input, kernel4: kernel)
            guard let image = output.image else { return nil }
            if isUInt16 {
                return if let nImage = image.with(colorSpace, isOpaque: true,
                                                  type: UInt16.self) {
                    (nImage, b.outset(by: radius))
                } else {
                    nil
                }
            } else {
                return (image, b.outset(by: radius))
            }
        } catch {
            return nil
        }
    }
}

final class GraphFFTConvolve {
    struct FFTError: LocalizedError {}
    func convolve(input: Bitmap<Float>, kernel4: Bitmap<Float>,
                  isClipped: Bool = true) throws -> Bitmap<Float> {
        let graph = MPSGraph(), device = Renderer.shared.device
        let forwardFFTDesc = MPSGraphFFTDescriptor()
        forwardFFTDesc.inverse = false
        forwardFFTDesc.scalingMode = .none
        let inverseFFTDesc = MPSGraphFFTDescriptor()
        inverseFFTDesc.inverse = true
        inverseFFTDesc.scalingMode = .size
        
        let inputW = input.width, inputH = input.height
        let kernelW = kernel4.width, kernelH = kernel4.height
        let outputW = inputW + kernelW - 1, outputH = inputH + kernelH - 1
        let fftW = outputW.nextPow2(), fftH = outputH.nextPow2()
        let fftWH = fftW * fftH
        
        let paddedInput = {
            var result = [Float](repeating: 0, count: fftWH)
            for y in 0 ..< inputH {
                for x in 0 ..< inputW {
                    result[y * fftW + x] = input[x, y]
                }
            }
            return result
        } ()
        let shape1 = [1, fftH, fftW].map { NSNumber(value: $0) }
        guard let inputBuffer = device.makeBuffer(paddedInput) else { throw FFTError() }
        let inputData = MPSGraphTensorData(inputBuffer.mtl,
                                           shape: shape1, dataType: .float32)
        let inputTensor = graph.placeholder(shape: shape1, dataType: .float32, name: nil)
        let inputFFT = graph.realToHermiteanFFT(inputTensor, axes: [1, 2],
                                                descriptor: forwardFFTDesc, name: nil)
        
        let paddedKernel3 = {
            var result = [Float](repeating: 0, count: 3 * fftWH)
            for y in 0 ..< kernelH {
                for x in 0 ..< kernelW {
                    let dst = y * fftW + x
                    let src = kernel4.position(x, y)
                    result[dst] = kernel4[src]
                    result[dst + fftWH] = kernel4[src + 1]
                    result[dst + 2 * fftWH] = kernel4[src + 2]
                }
            }
            return result
        } ()
        guard let kernelBuffer = device.makeBuffer(paddedKernel3) else { throw FFTError() }
        let shape3 = [3, fftH, fftW].map { NSNumber(value: $0) }
        let kernelData = MPSGraphTensorData(kernelBuffer.mtl,
                                            shape: shape3, dataType: .float32)
        let kernelTensor = graph.placeholder(shape: shape3, dataType: .float32, name: nil)
        let kernelFFT = graph.realToHermiteanFFT(kernelTensor, axes: [1, 2],
                                                 descriptor: forwardFFTDesc, name: nil)
        
        let multipliedFFT = graph.multiplication(inputFFT, kernelFFT, name: nil)
        let outputTensor = graph.HermiteanToRealFFT(multipliedFFT, axes: [1, 2],
                                                    descriptor: inverseFFTDesc, name: nil)
        let result = graph.run(feeds: [inputTensor: inputData, kernelTensor: kernelData],
                               targetTensors: [outputTensor], targetOperations: nil)
        guard let ndarray = result[outputTensor]?.mpsndarray() else { throw FFTError() }
        var fftOutput = [Float](repeating: 0, count: fftWH * 3)
        fftOutput.withUnsafeMutableBytes { ndarray.readBytes($0.baseAddress!,
                                                             strideBytes: nil) }
        guard let output = Bitmap<Float>(width: outputW, height: outputH, .sRGBLinear,
                                         isOpaque: true) else { throw FFTError() }
        if isClipped {
            for y in 0 ..< outputH {
                for x in 0 ..< outputW {
                    let src = y * fftW + x
                    let dst = output.position(x, y)
                    output[dst] = fftOutput[src].clipped(min: 0, max: 1)
                    output[dst + 1] = fftOutput[src + fftWH].clipped(min: 0, max: 1)
                    output[dst + 2] = fftOutput[src + fftWH * 2].clipped(min: 0, max: 1)
                    output[dst + 3] = 1
                }
            }
        } else {
            for y in 0 ..< outputH {
                for x in 0 ..< outputW {
                    let src = y * fftW + x
                    let dst = output.position(x, y)
                    output[dst] = fftOutput[src]
                    output[dst + 1] = fftOutput[src + fftWH]
                    output[dst + 2] = fftOutput[src + fftWH * 2]
                    output[dst + 3] = 1
                }
            }
        }
        return output
    }
}

final class PDF {
    enum FileType: FileTypeProtocol, CaseIterable {
        case pdf
        var name: String {
            switch self {
            case .pdf: "PDF"
            }
        }
        var utType: UTType {
            switch self {
            case .pdf: UTType(.pdf)
            }
        }
    }
    
    let ctx: CGContext
    private var mData: NSMutableData?
    var data: Data? {
        mData as Data?
    }
    
    init(mediaBox: Rect) throws {
        var mb = mediaBox.cg
        let data = NSMutableData()
        self.mData = data
        guard let dc = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: dc, mediaBox: &mb, nil) else {
            
            throw URL.WriteError()
        }
        self.ctx = ctx
    }
    init(url: URL, mediaBox: Rect) throws {
        let cfURL = url as CFURL
        var mb = mediaBox.cg
        guard let ctx = CGContext(cfURL, mediaBox: &mb, nil) else {
            throw URL.WriteError()
        }
        self.ctx = ctx
    }
    func finish() {
        ctx.closePDF()
    }
    var dataSize: Int {
        mData?.length ?? 0
    }
    func newPage(handler: (PDF) -> ()) {
        ctx.beginPDFPage(nil)
        handler(self)
        ctx.endPDFPage()
    }
}

enum ImageInterpolation {
    case none, biliner, lanczos
}
extension ImageInterpolation {
    var cg: CGInterpolationQuality {
        switch self {
        case .none: .none
        case .biliner: .medium
        case .lanczos: .high
        }
    }
}

final class Bitmap<Value: Equatable> {
    enum ColorSpace {
        case grayscale
        case sRGB
        case sRGBLinear
        
        init?(_ cg: CGColorSpace) {
            if cg == CGColorSpaceCreateDeviceGray() {
                self = .grayscale
            } else if cg == .sRGBColorSpace {
                self = .sRGB
            } else if cg == .sRGBLinearColorSpace {
                self = .sRGBLinear
            } else {
                return nil
            }
        }
        var cg: CGColorSpace? {
            switch self {
            case .grayscale: CGColorSpaceCreateDeviceGray()
            case .sRGB: CGColorSpace.sRGBColorSpace
            case .sRGBLinear: CGColorSpace.sRGBLinearColorSpace
            }
        }
    }
    let ctx: CGContext
    let data: UnsafeMutablePointer<Value>
    let offsetPerRow: Int, offsetPerPixel: Int
    let width: Int, height: Int, rowCount: Int
    
    convenience init?(width: Int, height: Int,
                      _ colorSpace: ColorSpace, isOpaque: Bool = false,
                      isSnapBytesPerRow: Bool = false) {
        let isGrayscale = colorSpace == .grayscale
        let bitmapInfo = CGBitmapInfo(isGrayscale: isGrayscale, isOpaque: isOpaque,
                                      type: Value.self)
        let bytesPerRow = isSnapBytesPerRow ?
        width * MemoryLayout<Value>.size * (isGrayscale ? 1 : 4) : 0
        guard let ctx = CGContext(data: nil, width: width, height: height,
                                  bitsPerComponent: MemoryLayout<Value>.size * 8,
                                  bytesPerRow: bytesPerRow,
                                  space: colorSpace.cg,
                                  bitmapInfo: bitmapInfo) else { return nil }
        self.init(ctx)
    }
    init?(_ ctx: CGContext) {
        guard let data = ctx.data?.assumingMemoryBound(to: Value.self) else { return nil }
        self.ctx = ctx
        self.data = data
        offsetPerRow = ctx.bytesPerRow / (ctx.bitsPerComponent / 8)
        offsetPerPixel = ctx.bitsPerPixel / ctx.bitsPerComponent
        width = ctx.width
        height = ctx.height
        rowCount = (ctx.colorSpace?.numberOfComponents ?? 0)
        + (ctx.alphaInfo == .none ? 0 : 1)
    }
    
    func copy() -> Self? {
        guard let cgColorSpace = ctx.colorSpace,
              let colorSpace = ColorSpace(cgColorSpace),
              let image,
              let bitmap = Self(width: width, height: height, colorSpace) else { return nil }
        bitmap.draw(image, in: .init(width: Double(width), height: Double(height)),
                    interpolation: .none)
        return bitmap
    }
    var pixels: [Value] {
        Array(UnsafeBufferPointer(start: data,
                                  count: height * ctx.bytesPerRow / MemoryLayout<Value>.size))
    }
    
    subscript(_ x: Int) -> Value {
        get {
            data[x]
        }
        set {
            data[x] = newValue
        }
    }
    subscript(_ x: Int, _ y: Int) -> Value {
        get {
            data[offsetPerRow * y + x]
        }
        set {
            data[offsetPerRow * y + x] = newValue
        }
    }
    subscript(_ x: Int, _ y: Int, _ row: Int) -> Value {
        get {
            data[offsetPerRow * y + offsetPerPixel * x + row]
        }
        set {
            data[offsetPerRow * y + offsetPerPixel * x + row] = newValue
        }
    }
    func position(_ x: Int, _ y: Int) -> Int {
        offsetPerRow * y + offsetPerPixel * x
    }
    func draw(_ image: Image, in rect: Rect, interpolation: ImageInterpolation = .lanczos) {
        ctx.interpolationQuality = interpolation.cg
        ctx.draw(image.cg, in: rect.cg)
    }
    
    func set(isAntialias: Bool) {
        ctx.setShouldAntialias(isAntialias)
    }
    func set(_ transform: Transform) {
        ctx.concatenate(transform.cg)
    }
    func set(fillColor: Color) {
        ctx.setFillColor(fillColor.cg)
    }
    func set(lineCap: LineCap) {
        ctx.setLineCap(lineCap.cg)
    }
    func set(lineWidth: Double) {
        ctx.setLineWidth(.init(lineWidth))
    }
    func set(lineColor: Color) {
        ctx.setStrokeColor(lineColor.cg)
    }
    
    func fill(_ rect: Rect) {
        ctx.addRect(rect.cg)
        ctx.fillPath()
    }
    func fill(_ ps: [Point]) {
        ctx.addLines(between: ps.map { $0.cg })
        ctx.closePath()
        ctx.fillPath()
    }
    func stroke(_ edge: Edge) {
        ctx.move(to: edge.p0.cg)
        ctx.addLine(to: edge.p1.cg)
        ctx.strokePath()
    }
    func stroke(_ rect: Rect) {
        ctx.stroke(rect.cg)
    }
    
    var image: Image? {
        guard let cgImage = ctx.makeImage() else { return nil }
        return Image(cgImage: cgImage)
    }
}
