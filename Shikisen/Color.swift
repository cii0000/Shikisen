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

struct Color {
    var lcha: LCHA {
        didSet {
            if lcha != oldValue {
                updateRGBA()
            }
        }
    }
    private(set) var rgba: RGBA
    var colorSpace: ColorSpace {
        didSet {
            if colorSpace != oldValue {
                updateRGBA()
            }
        }
    }
    private mutating func updateRGBA() {
        rgba = lcha.safetyRGBAAndChroma(with: colorSpace).rgba
    }
    var bloom = Bloom()
    var isDrawableBloom: Bool {
        bloom.isDrawable && lightness > 0
    }
    func isChangedDrawableBloom(_ other: Color) -> Bool {
        (isDrawableBloom || other.isDrawableBloom) && self != other
    }
    
    init() {
        lcha = LCHA()
        rgba = RGBA()
        colorSpace = .default
    }
    init?(lightness: Double, chroma: Double, hue: Double,
          opacity: Double = 1,
          _ colorSpace: ColorSpace = .default, bloom: Bloom = .init()) {
        
        let lcha = LCHA(lightness, chroma, hue, opacity)
        guard let rgba = RGBA(lcha, colorSpace).clipped(from: colorSpace) else {
            return nil
        }
        self.lcha = lcha
        self.rgba = rgba
        self.colorSpace = colorSpace
        self.bloom = bloom
    }
    init(lightness: Double, a: Double, b: Double, opacity: Double = 1,
         _ colorSpace: ColorSpace = .default, bloom: Bloom = .init()) {
        
        let tint = Point(a, b).polar
        let lcha = LCHA(lightness, tint.r, tint.theta, opacity)
        self.lcha = lcha
        self.rgba = lcha.safetyRGBAAndChroma(with: colorSpace).rgba
        self.colorSpace = colorSpace
        self.bloom = bloom
    }
    init(lightness: Double, nearestChroma: Double, hue: Double,
         opacity: Double = 1,
         _ colorSpace: ColorSpace = .default, bloom: Bloom = .init()) {
        
        let lcha = LCHA(lightness, nearestChroma, hue, opacity)
        self.lcha = lcha
        self.rgba = lcha.safetyRGBAAndChroma(with: colorSpace).rgba
        self.colorSpace = colorSpace
        self.bloom = bloom
    }
    init(lightness: Double, unclipChroma: Double, hue: Double,
         opacity: Double = 1,
         _ colorSpace: ColorSpace = .default, bloom: Bloom = .init()) {
        
        var lcha = LCHA(lightness, unclipChroma, hue, opacity)
        let (rgba, chroma) = lcha.safetyRGBAAndChroma(with: colorSpace)
        lcha.c = chroma
        self.lcha = lcha
        self.rgba = rgba
        self.colorSpace = colorSpace
        self.bloom = bloom
    }
    init(lightness: Double, opacity: Double = 1,
         _ colorSpace: ColorSpace = .default, bloom: Bloom = .init()) {
        
        self.init(lightness: lightness, unclipChroma: 0, hue: 0,
                  opacity: opacity, colorSpace, bloom: bloom)
    }
    init(white: Double, opacity: Double = 1,
         _ colorSpace: ColorSpace = .default, bloom: Bloom = .init()) {
        
        let lightness = Double.linear(Color.minLightness, Color.whiteLightness,
                                      t: white)
        self.init(lightness: lightness,
                  unclipChroma: 0, hue: 0,
                  opacity: opacity, colorSpace, bloom: bloom)
    }
    init(red r: Double, green g: Double, blue b: Double, opacity: Double = 1,
         _ colorSpace: ColorSpace = .default, bloom: Bloom = .init()) {
        self.init(red: Float(r), green: Float(g), blue: Float(b),
                  opacity: opacity, colorSpace, bloom: bloom)
    }
    init(red r: Float, green g: Float, blue b: Float, opacity: Double = 1,
         _ colorSpace: ColorSpace = .default, bloom: Bloom = .init()) {
        
        self.init(RGBA(r, g, b, Float(opacity)), colorSpace, bloom: bloom)
    }
    init(_ rgba: RGBA, _ colorSpace: ColorSpace = .default, bloom: Bloom = .init()) {
        self.lcha = LCHA(rgba, colorSpace)
        self.rgba = rgba
        self.colorSpace = colorSpace
        self.bloom = bloom
    }
}
extension Color: Protobuf {
    init(_ pb: PBColor) throws {
        lcha = try .init(pb.lcha)
        rgba = try .init(pb.rgba)
        colorSpace = try .init(pb.colorSpace)
        bloom = pb.hasBloom ? (try? .init(pb.bloom)) ?? .init() : .init()
    }
    var pb: PBColor {
        .with {
            $0.lcha = lcha.pb
            $0.rgba = rgba.pb
            $0.colorSpace = colorSpace.pb
            if bloom != .init() {
                $0.bloom = bloom.pb
            }
        }
    }
}
extension Color {
    static let minLightness = 0.0
    static let whiteLightness = 100.0
    static let minChroma = 0.0
    static let maxChroma = 200.0
}
extension Color {
    static let background = Color(white: 1)
    static let darkBackground = Color(white: 0.1529)
    static let disabled = Color(white: 0.97)
    static let transparentDisabled = disabled.with(opacity: 0.9)
    static let border = Color(white: 0.92)
    static let subBorder = Color(white: 0.8)
    static let draft = Color(red: 0.1, green: 0.4, blue: 1)
    static let previous = Color(red: 1, green: 0.5, blue: 0.5, opacity: 0.125)
    static let next = Color(red: 0.2, green: 0.9, blue: 0.35, opacity: 0.125)
    static let disabledText = Color(white: 0.5)
    static let draftLine = Color(red: 0.1, green: 0.4, blue: 1, opacity: 0.15)
    static let empty = Color(white: 1, opacity: 0)
    
    static let selectedWhite = 0.5
    static let subSelectedWhite = 0.8
    static let subSelectedOpacity = 0.25
    nonisolated(unsafe) static var selected = Color(white: selectedWhite)
    nonisolated(unsafe) static var subSelected = Color(white: subSelectedWhite, opacity: subSelectedOpacity)
    static let diselected = Color(white: 0.5)
    static let subDiselected = Color(white: 0.85, opacity: subSelectedOpacity)

    static let removing = Color(white: 0.7)
    static let subRemoving = Color(white: 1, opacity: 0.6)
    static let musicBacground = Color(white: 1, opacity: 0.8)
    static let loading = Color(white: 1, opacity: 0.35)
    static let undoOutline = Color(white: 1, opacity: 0.5)
    static let mainFrame = Color(white: 0, opacity: 0.95)
    static let content = Color(lightness: 10)
    
    static let interpolated = Color(white: 0.5)
    static let subInterpolated = Color(white: 0.75, opacity: 0.25)
    static let warning = Color(red: 1, green: 0.5, blue: 0)
    static let backgroundWarning = Color(red: 1, green: 1, blue: 0.75, opacity: 0.9)
    static let borderWarning = Color(red: 0.8, green: 0.8, blue: 0)
    static let loudnessWarning = Color(red: 1.0, green: 0, blue: 0)
    static let keyframeWarning = Color(red: 0.5, green: 0.25, blue: 0)
    static let justFit = Color(red: 0.5, green: 0.5, blue: 0)
    static let captionOutline = Color(lightness: 15)
    
    static let octave = Color(white: 0.75, opacity: 0.75)
    
    static let octaveChord = Color(red: 0.65, green: 0.65, blue: 0.65)
    static let powerChord = Color(red: 0.8, green: 0.8, blue: 0.68)
    static let majorChord = Color(red: 0.875, green: 0.75, blue: 0)
    static let major3Chord = Color(red: 0.875, green: 0.75, blue: 0)
        .with(lightness: 93).with(chroma: 30)
    static let suspendedChord = Color(red: 0.25, green: 0.9, blue: 0)
    static let minorChord = Color(red: 0.0, green: 0.8, blue: 0.95)
    static let minor3Chord = Color(red: 0.0, green: 0.8, blue: 0.95)
        .with(lightness: 91).with(chroma: 30)
    static let augmentedChord = Color(red: 0.75, green: 0.5, blue: 1.0)
    static let flatfiveChord = Color(red: 1.0, green: 0.6, blue: 1.0)
    static let wholeToneChord = Color(red: 0.25, green: 0.9, blue: 0)
        .with(lightness: 93).with(chroma: 30)
    static let semitoneChord = Color(red: 1.0, green: 0.65, blue: 0.2)
    static let diminishChord = Color(red: 1.0, green: 0.5, blue: 0.5)
    static let tritoneChord = Color(red: 1.0, green: 0.5, blue: 0.5).with(lightness: 75)
}

extension Color {
    var lightness: Double {
        get { lcha.l }
        set { lcha.l = newValue }
    }
    var chroma: Double {
        get { lcha.c }
        set { lcha.c = newValue }
    }
    var hue: Double {
        get { lcha.h }
        set { lcha.h = newValue }
    }
    var opacity: Double {
        get { lcha.a }
        set { lcha.a = newValue }
    }
    var white: Double {
        get { lcha.l.clipped(min: Color.minLightness,
                             max: Color.whiteLightness,
                             newMin: 0, newMax: 1) }
        set { lcha.l = Double.linear(Color.minLightness, Color.whiteLightness,
                                     t: newValue) }
    }
    var tint: PolarPoint {
        PolarPoint(chroma, hue)
    }
    var a: Double {
        tint.rectangular.x
    }
    var b: Double {
        tint.rectangular.y
    }
    
    static func randomLightness(_ range: ClosedRange<Double>,
                                interval: Double = 0.0,
                                opacity: Double = 1.0,
                                _ colorSpace: ColorSpace = .default,
                                bloom: Bloom = .init()) -> Color {
        let l = interval == 0 ?
            Double.random(in: range) :
            Double(Int.random(in: 0 ... Int(1 / interval))) * interval
        return Color(lightness: l, unclipChroma: 0, hue: 0,
                     opacity: opacity, colorSpace, bloom: bloom)
    }
    static func randomLightnessAndHue(_ range: ClosedRange<Double>,
                                      unclipChroma: Double = Color.maxChroma,
                                      interval: Double = 0.0,
                                      opacity: Double = 1.0,
                                      _ colorSpace: ColorSpace = .default,
                                      bloom: Bloom = .init()) -> Color {
        let l = interval == 0 ?
            Double.random(in: range) :
            Double(Int.random(in: 0 ... Int(1 / interval))) * interval
        let hue = Double.random(in: -.pi ..< .pi)
        return Color(lightness: l, unclipChroma: unclipChroma, hue: hue,
                     opacity: opacity, colorSpace, bloom: bloom)
    }
    func randomLightness(length: Double = 5) -> Color {
        let minL = max(Color.minLightness, lightness - length)
        let maxL = min(Color.whiteLightness, lightness + length)
        let l = Double.random(in: minL ... maxL)
        return Color(lightness: l, unclipChroma: chroma, hue: hue,
                     opacity: opacity, colorSpace, bloom: bloom)
    }
    
    func with(lightness: Double) -> Self {
        var color = self
        color.lightness = lightness
        return color
    }
    func with(addLightness: Double) -> Self {
        var color = self
        color.lightness = (color.lightness + addLightness)
            .clipped(min: 0, max: Color.whiteLightness)
        return color
    }
    func with(chroma: Double) -> Self {
        var color = self
        color.chroma = chroma
        return color
    }
    func with(opacity: Double) -> Self {
        var color = self
        color.opacity = opacity
        return color
    }
    func with(multiplyOpacity: Double) -> Self {
        var color = self
        color.opacity *= multiplyOpacity
        return color
    }
    func with(_ nColorSpace: ColorSpace) -> Self {
        if self.colorSpace != nColorSpace {
            var n = self
            n.colorSpace = nColorSpace
            return n
        } else {
            return self
        }
    }
    
    func alphaBlend(_ other: Self) -> Self {
        let dst = rgba, src = other.rgba, out: RGBA
        if dst.a == 1 {
            let outRGB = src.rgb * src.a + dst.rgb * (1 - src.a)
            out = RGBA(outRGB.x, outRGB.y, outRGB.z, 1)
        } else {
            let outA = src.a + dst.a * (1 - src.a)
            let outRGB = outA == 0 ?
                Float3() :
                (src.rgb * src.a + dst.rgb * dst.a * (1 - src.a)) / outA
            out = RGBA(outRGB.x, outRGB.y, outRGB.z, outA)
        }
        return Color(out, colorSpace, bloom: bloom)
    }
    func minLightnessBlend(_ other: Self) -> Self {
        var n = self + other
        n.lightness = min(lightness, other.lightness)
        return n
    }
    func rgbaBlend(_ other: Self) -> Self {
        .init(.linear(rgba, other.rgba, t: 0.5), colorSpace, bloom: bloom)
    }
}
extension Color {
    static func + (lhs: Color, rhs: Color) -> Color {
        let ll = lhs.lightness, rl = rhs.lightness
        let la = lhs.a, lb = lhs.b, ra = rhs.a, rb = rhs.b
        let nLightness = (ll + rl) / 2
        let na = (la + ra) / 2
        let nb = (lb + rb) / 2
        let tint = Point(na, nb).polar
        let nChroma = tint.r, nHue = tint.theta
        let opacity = (lhs.opacity + rhs.opacity) / 2
        let bloom = lhs.bloom.mid(rhs.bloom)
        return Color(lightness: nLightness, unclipChroma: nChroma, hue: nHue,
                     opacity: opacity, lhs.colorSpace, bloom: bloom)
    }
}
extension Color: Equatable {
    static func == (lhs: Color, rhs: Color) -> Bool {
        lhs.lcha == rhs.lcha
        && lhs.colorSpace == rhs.colorSpace
        && lhs.bloom == rhs.bloom
    }
}
extension Color: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(lcha)
        hasher.combine(colorSpace)
        hasher.combine(bloom)
    }
}
extension Color: Interpolatable {
    static func rgbLinear(_ f0: Color, _ f1: Color, t: Double) -> Color {
        .init(RGBA.linear(f0.rgba, f1.rgba, t: t), f0.colorSpace,
              bloom: Bloom.linear(f0.bloom, f1.bloom, t: t))
    }
    static func rgbFirstSpline(_ f1: Color, _ f2: Color, _ f3: Color, t: Double) -> Color {
        .init(RGBA.firstSpline(f1.rgba, f2.rgba, f3.rgba, t: t), f1.colorSpace,
              bloom: Bloom.firstSpline(f1.bloom, f2.bloom, f3.bloom, t: t))
    }
    static func rgbSpline(_ f0: Color, _ f1: Color, _ f2: Color, _ f3: Color, t: Double) -> Color {
        .init(RGBA.spline(f0.rgba, f1.rgba, f2.rgba, f3.rgba, t: t), f1.colorSpace,
              bloom: Bloom.spline(f0.bloom, f1.bloom, f2.bloom, f3.bloom, t: t))
    }
    static func rgbLastSpline(_ f0: Color, _ f1: Color, _ f2: Color, t: Double) -> Color {
        .init(RGBA.lastSpline(f0.rgba, f1.rgba, f2.rgba, t: t), f1.colorSpace,
              bloom: Bloom.lastSpline(f0.bloom, f1.bloom, f2.bloom, t: t))
    }
    
    static func linear(_ f0: Color, _ f1: Color, t: Double) -> Color {
        let lightness = Double.linear(f0.lightness, f1.lightness, t: t)
        let a = Double.linear(f0.a, f1.a, t: t)
        let b = Double.linear(f0.b, f1.b, t: t)
        let opacity = Double.linear(f0.opacity, f1.opacity, t: t)
        let bloom = Bloom.linear(f0.bloom, f1.bloom, t: t)
        return Color(lightness: lightness, a: a, b: b, opacity: opacity,
                     f0.colorSpace, bloom: bloom)
    }
    static func firstSpline(_ f1: Color, _ f2: Color, _ f3: Color,
                            t: Double) -> Color {
        let lightness = Double.firstSpline(f1.lightness,
                                           f2.lightness, f3.lightness, t: t)
        let a = Double.firstSpline(f1.a, f2.a, f3.a, t: t)
        let b = Double.firstSpline(f1.b, f2.b, f3.b, t: t)
        let opacity = Double.firstSpline(f1.opacity,
                                         f2.opacity, f3.opacity, t: t)
        let bloom = Bloom.firstSpline(f1.bloom, f2.bloom, f3.bloom, t: t)
        return Color(lightness: lightness, a: a, b: b, opacity: opacity,
                     f1.colorSpace, bloom: bloom)
    }
    static func spline(_ f0: Color, _ f1: Color, _ f2: Color, _ f3: Color,
                       t: Double) -> Color {
        let lightness = Double.spline(f0.lightness, f1.lightness,
                                      f2.lightness, f3.lightness, t: t)
        let a = Double.spline(f0.a, f1.a, f2.a, f3.a, t: t)
        let b = Double.spline(f0.b, f1.b, f2.b, f3.b, t: t)
        let opacity = Double.spline(f0.opacity, f1.opacity,
                                    f2.opacity, f3.opacity, t: t)
        let bloom = Bloom.spline(f0.bloom, f1.bloom, f2.bloom, f3.bloom, t: t)
        return Color(lightness: lightness, a: a, b: b, opacity: opacity,
                     f1.colorSpace, bloom: bloom)
    }
    static func lastSpline(_ f0: Color, _ f1: Color, _ f2: Color,
                           t: Double) -> Color {
        let lightness = Double.lastSpline(f0.lightness, f1.lightness,
                                          f2.lightness, t: t)
        let a = Double.lastSpline(f0.a, f1.a, f2.a, t: t)
        let b = Double.lastSpline(f0.b, f1.b, f2.b, t: t)
        let opacity = Double.lastSpline(f0.opacity, f1.opacity,
                                        f2.opacity, t: t)
        let bloom = Bloom.lastSpline(f0.bloom, f1.bloom, f2.bloom, t: t)
        return Color(lightness: lightness, a: a, b: b, opacity: opacity,
                     f1.colorSpace, bloom: bloom)
    }
}
extension Color: MonoInterpolatable {
    static func firstMonospline(_ f1: Color, _ f2: Color, _ f3: Color,
                                with ms: Monospline) -> Color {
        let lightness = Double.firstMonospline(f1.lightness,
                                               f2.lightness, f3.lightness, with: ms)
        let a = Double.firstMonospline(f1.a, f2.a, f3.a, with: ms)
        let b = Double.firstMonospline(f1.b, f2.b, f3.b, with: ms)
        let opacity = Double.firstMonospline(f1.opacity,
                                         f2.opacity, f3.opacity, with: ms)
        let bloom = Bloom.firstMonospline(f1.bloom, f2.bloom, f3.bloom, with: ms)
        return Color(lightness: lightness, a: a, b: b, opacity: opacity,
                     f1.colorSpace, bloom: bloom)
    }
    static func monospline(_ f0: Color, _ f1: Color, _ f2: Color, _ f3: Color,
                           with ms: Monospline) -> Color {
        let lightness = Double.monospline(f0.lightness, f1.lightness,
                                          f2.lightness, f3.lightness, with: ms)
        let a = Double.monospline(f0.a, f1.a, f2.a, f3.a, with: ms)
        let b = Double.monospline(f0.b, f1.b, f2.b, f3.b, with: ms)
        let opacity = Double.monospline(f0.opacity, f1.opacity,
                                    f2.opacity, f3.opacity, with: ms)
        let bloom = Bloom.monospline(f0.bloom, f1.bloom, f2.bloom, f3.bloom, with: ms)
        return Color(lightness: lightness, a: a, b: b, opacity: opacity,
                     f1.colorSpace, bloom: bloom)
    }
    static func lastMonospline(_ f0: Color, _ f1: Color, _ f2: Color,
                           with ms: Monospline) -> Color {
        let lightness = Double.lastMonospline(f0.lightness, f1.lightness,
                                          f2.lightness, with: ms)
        let a = Double.lastMonospline(f0.a, f1.a, f2.a, with: ms)
        let b = Double.lastMonospline(f0.b, f1.b, f2.b, with: ms)
        let opacity = Double.lastMonospline(f0.opacity, f1.opacity,
                                        f2.opacity, with: ms)
        let bloom = Bloom.lastMonospline(f0.bloom, f1.bloom, f2.bloom, with: ms)
        return Color(lightness: lightness, a: a, b: b, opacity: opacity,
                     f1.colorSpace, bloom: bloom)
    }
}

struct Bloom: Hashable {
    static let maxRadius = 152.0
    
    var radius = 0.0
    var interference = 1.0
}
extension Bloom {
    var isDrawable: Bool {
        radius > 0
    }
    func kernelWidth(renderScale: Double) -> Int {
        Int((radius * renderScale).rounded(.up)) * 2 + 1
    }
}
extension Bloom: Protobuf {
    init(_ pb: PBBloom) throws {
        radius = (try? pb.radius.notNaN())?.clipped(min: 0, max: Self.maxRadius) ?? 0
        interference = (try? pb.interference.notNaN())?.clipped(min: 0, max: 1) ?? 1
    }
    var pb: PBBloom {
        .with {
            $0.radius = radius
            $0.interference = interference
        }
    }
}
extension Bloom: Interpolatable {
    static func linear(_ f0: Self, _ f1: Self, t: Double) -> Self {
        .init(radius: .linear(f0.radius, f1.radius, t: t))
    }
    static func firstSpline(_ f1: Self, _ f2: Self, _ f3: Self, t: Double) -> Self {
        .init(radius: .firstSpline(f1.radius, f2.radius, f3.radius, t: t))
    }
    static func spline(_ f0: Self, _ f1: Self, _ f2: Self, _ f3: Self, t: Double) -> Self {
        .init(radius: .spline(f0.radius, f1.radius, f2.radius, f3.radius, t: t))
    }
    static func lastSpline(_ f0: Self, _ f1: Self, _ f2: Self, t: Double) -> Self {
        .init(radius: .lastSpline(f0.radius, f1.radius, f2.radius, t: t))
    }
}
extension Bloom: MonoInterpolatable {
    static func firstMonospline(_ f1: Self,
                                _ f2: Self, _ f3: Self, with ms: Monospline) -> Self {
        .init(radius: .firstMonospline(f1.radius, f2.radius, f3.radius, with: ms))
    }
    static func monospline(_ f0: Self, _ f1: Self,
                           _ f2: Self, _ f3: Self, with ms: Monospline) -> Self {
        .init(radius: .monospline(f0.radius, f1.radius, f2.radius, f3.radius, with: ms))
    }
    static func lastMonospline(_ f0: Self, _ f1: Self,
                               _ f2: Self, with ms: Monospline) -> Self {
        .init(radius: .lastMonospline(f0.radius, f1.radius, f2.radius, with: ms))
    }
}

/// LCH (lightness, chroma, hue) is based on the CIELAB color space.
struct LCHA: Hashable {
    var l, c, h, a: Double
    
    init() {
        l = 0
        c = 0
        h = 0
        a = 1
    }
    init(_ l: Double, _ c: Double, _ h: Double, _ a: Double = 1) {
        self.l = l
        self.c = c
        self.h = h
        self.a = a
    }
}
extension LCHA: Protobuf {
    init(_ pb: PBLCHA) throws {
        l = try pb.l.notNaN()
            .clipped(min: Color.minLightness, max: 1000)
        c = try pb.c.notNaN()
            .clipped(min: Color.minChroma, max: Color.maxChroma)
        h = try pb.h.notInfiniteAndNAN()
            .loopedRotation
        a = try pb.a.notNaN()
            .clipped(min: 0, max: 1)
    }
    var pb: PBLCHA {
        .with {
            $0.l = l
            $0.c = c
            $0.h = h
            $0.a = a
        }
    }
}
extension LCHA {
    init(_ rgba: RGBA, _ colorSpace: ColorSpace = .default) {
        let rgb = Double3(Double(rgba.r), Double(rgba.g), Double(rgba.b))
        let lab = colorSpace.rgbToLAB(rgb)
        
        let tint = Point(lab.a, lab.b).polar
        self.l = lab.l
        self.c = rgba.isGrayscale ? 0 : tint.r
        self.h = tint.theta
        self.a = Double(rgba.a)
    }
    
    func safetyRGBAAndChroma(with cs: ColorSpace)
    -> (rgba: RGBA, chroma: Double) {
        if l >= cs.maxLightness {
            return (RGBA(white: cs.maxValue, opacity: Float(a)), 0)
        } else if l <= Color.minLightness {
            return (RGBA(white: 0, opacity: Float(a)), 0)
        } else if let rgba = RGBA(self, cs).clipped(from: cs) {
            return (rgba, c)
        } else {
            var newRGBA = RGBA(white: 0, opacity: Float(a))
            var newChroma = Color.minChroma
            func bisection(minChroma: Double, maxChroma: Double) {
                let midChroma = (minChroma + maxChroma) / 2
                if let rgba = RGBA(LCHA(l, midChroma, h, a), cs.toLinear)
                    .clipped(from: cs.toLinear) {
                    
                    newRGBA = cs.isLinear ? rgba : RGBA(LCHA(l, midChroma, h, a), cs)
                    newChroma = midChroma
                    if maxChroma - minChroma <= 0.1 {
                        return
                    } else {
                        bisection(minChroma: midChroma, maxChroma: maxChroma)
                    }
                } else {
                    if maxChroma - minChroma <= 0.001 {
                        return
                    }
                    bisection(minChroma: minChroma, maxChroma: midChroma)
                }
            }
            bisection(minChroma: 0, maxChroma: min(Color.maxChroma, c))
            return (newRGBA, newChroma)
        }
    }
}

struct RGBA: Hashable {
    var r, g, b, a: Float
    
    init() {
        r = 0
        g = 0
        b = 0
        a = 1
    }
    init(_ r: Float, _ g: Float, _ b: Float, _ a: Float = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }
    init(white: Float, opacity: Float = 1) {
        r = white
        g = white
        b = white
        a = opacity
    }
}
extension RGBA: Protobuf {
    init(_ pb: PBRGBA) throws {
        r = try pb.r.notInfiniteAndNAN()
        g = try pb.g.notInfiniteAndNAN()
        b = try pb.b.notInfiniteAndNAN()
        a = try pb.a.notNaN().clipped(min: 0, max: 1)
    }
    var pb: PBRGBA {
        .with {
            $0.r = Float(r)
            $0.g = Float(g)
            $0.b = Float(b)
            $0.a = Float(a)
        }
    }
}
extension RGBA {
    init(_ lcha: LCHA, _ colorSpace: ColorSpace) {
        let rgb = colorSpace.labToRGB(LAB(lcha))
        if lcha.c == 0 {
            r = Float(rgb[0])
            g = Float(rgb[0])
            b = Float(rgb[0])
        } else {
            r = Float(rgb[0])
            g = Float(rgb[1])
            b = Float(rgb[2])
        }
        a = Float(lcha.a)
    }
    
    var premultipliedAlpha: Self {
        a == 1 ? self : .init(r * a, g * a, b * a, a)
    }
    var isGrayscale: Bool {
        r == g && r == b
    }
    var rgb: Float3 {
        .init(r, g, b)
    }
    
    func clipped(from cs: ColorSpace) -> RGBA? {
        let range: ClosedRange<Float> = 0.0 ... cs.maxValue
        if range.contains(r) && range.contains(g) && range.contains(b) {
            return self
        } else {
            return nil
        }
    }
}
extension RGBA: Interpolatable {
    static func linear(_ f0: RGBA, _ f1: RGBA, t: Double) -> RGBA {
        let r = Float.linear(f0.r, f1.r, t: t)
        let g = Float.linear(f0.g, f1.g, t: t)
        let b = Float.linear(f0.b, f1.b, t: t)
        let a = Float.linear(f0.a, f1.a, t: t)
        return RGBA(r, g, b, a)
    }
    static func firstSpline(_ f1: RGBA, _ f2: RGBA,
                            _ f3: RGBA, t: Double) -> RGBA {
        let r = Float.firstSpline(f1.r, f2.r, f3.r, t: t)
        let g = Float.firstSpline(f1.g, f2.g, f3.g, t: t)
        let b = Float.firstSpline(f1.b, f2.b, f3.b, t: t)
        let a = Float.firstSpline(f1.a, f2.a, f3.a, t: t)
        return RGBA(r, g, b, a)
    }
    static func spline(_ f0: RGBA, _ f1: RGBA,
                       _ f2: RGBA, _ f3: RGBA,
                       t: Double) -> RGBA {
        let r = Float.spline(f0.r, f1.r, f2.r, f3.r, t: t)
        let g = Float.spline(f0.g, f1.g, f2.g, f3.g, t: t)
        let b = Float.spline(f0.b, f1.b, f2.b, f3.b, t: t)
        let a = Float.spline(f0.a, f1.a, f2.a, f3.a, t: t)
        return RGBA(r, g, b, a)
    }
    static func lastSpline(_ f0: RGBA, _ f1: RGBA,
                           _ f2: RGBA, t: Double) -> RGBA {
        let r = Float.lastSpline(f0.r, f1.r, f2.r, t: t)
        let g = Float.lastSpline(f0.g, f1.g, f2.g, t: t)
        let b = Float.lastSpline(f0.b, f1.b, f2.b, t: t)
        let a = Float.lastSpline(f0.a, f1.a, f2.a, t: t)
        return RGBA(r, g, b, a)
    }
}
extension RGBA {
    static let rainbowInterpolation
    = LinearInterpolation(keys: [.init(RGBA(0.10, 0.00, 0.30, 1), t: 0.00),
                                 .init(RGBA(0.00, 0.00, 0.90, 1), t: 0.20),
                                 .init(RGBA(0.00, 0.60, 0.85, 1), t: 0.35),
                                 .init(RGBA(0.30, 0.90, 0.20, 1), t: 0.50),
                                 .init(RGBA(1.00, 0.90, 0.00, 1), t: 0.60),
                                 .init(RGBA(0.95, 0.20, 0.00, 1), t: 0.70),
                                 .init(RGBA(0.40, 0.00, 0.00, 1), t: 0.95)])
    init(rainbowT: Double) {
        self = Self.rainbowInterpolation.value(atT: rainbowT, isLoop: true)
    }
}

enum ColorSpace: Int8, Hashable {
    // Referenced definition:
    // International Color Consortium.
    // "How to interpret the sRGB color space
    // (specified in IEC 61966-2-1) for ICC profiles".
    // http://color.org/chardata/rgb/sRGB.pdf, 2015-4 (accessed 2021-01-24)
    /// CIE Illuminant D65
    case sRGB, sRGBLinear
    case sRGBHDR, sRGBHDRLinear
    
    case p3, p3Linear
    case p3HDR, p3HDRLinear
}
extension ColorSpace {
    static let `default` = sRGBLinear
    static let export = sRGB
    
    var isHDR: Bool {
        switch self {
        case .sRGB, .sRGBLinear, .p3, .p3Linear: false
        case .sRGBHDR, .sRGBHDRLinear, .p3HDR, .p3HDRLinear: true
        }
    }
    var isLinear: Bool {
        switch self {
        case .sRGBLinear, .p3Linear, .sRGBHDRLinear, .p3HDRLinear: true
        default: false
        }
    }
    var noHDR: ColorSpace {
        switch self {
        case .sRGBHDR: .sRGB
        case .sRGBHDRLinear: .sRGBLinear
        case .p3HDR: .p3
        case .p3HDRLinear: .p3Linear
        default: self
        }
    }
    var toLinear: Self {
        switch self {
        case .sRGB, .sRGBLinear: .sRGBLinear
        case .sRGBHDR, .sRGBHDRLinear: .sRGBHDRLinear
        case .p3, .p3Linear: .p3Linear
        case .p3HDR, .p3HDRLinear: .p3HDRLinear
        }
    }
    var maxLightness: Double {
        switch self {
        case .sRGB, .sRGBLinear, .p3, .p3Linear: 100
        case .sRGBHDR, .sRGBHDRLinear, .p3HDR, .p3HDRLinear: 181.7449862456554
        }
    }
    var maxValue: Float {
        switch self {
        case .sRGB, .sRGBLinear, .p3, .p3Linear: 1
        case .sRGBHDR, .sRGBHDRLinear, .p3HDR, .p3HDRLinear: 2
        }
    }
    func gamma(_ x: Double) -> Double {
        switch self {
        case .sRGBLinear, .sRGBHDRLinear, .p3Linear, .p3HDRLinear: x
        case .sRGB, .sRGBHDR, .p3, .p3HDR:
            x <= 0.04045 ?
                x / 12.92 :
                ((x + 0.055) / 1.055) ** 2.4
        }
    }
    func rgamma(_ x: Double) -> Double {
        switch self {
        case .sRGBLinear, .sRGBHDRLinear, .p3Linear, .p3HDRLinear: x
        case .sRGB, .sRGBHDR, .p3, .p3HDR:
            x <= 0.0031308 ?
                12.92 * x :
                1.055 * (x ** (1 / 2.4)) - 0.055
        }
    }
    func rgbToLinearRGB(_ rgb: Double3) -> Double3 {
        Double3(gamma(rgb[0]),
                gamma(rgb[1]),
                gamma(rgb[2]))
    }
    func linearRGBToRGB(_ linearRGB: Double3) -> Double3 {
        Double3(rgamma(linearRGB[0]),
                rgamma(linearRGB[1]),
                rgamma(linearRGB[2]))
    }
    
    static let xyzICCD50WhitePoint = Double3(0.9642, 1.0, 0.8249)
    
    static let linearSRGBToXYZICCD50Matrix
        = Double3x3(0.436030342570117, 0.385101860087134, 0.143067806654203,
                    0.222438466210245, 0.716942745571917, 0.060618777416563,
                    0.013897440074263, 0.097076381494207, 0.713926257896652)
    static let xyzICCD50ToLinearSRGBMatrix
        = Double3x3(3.1339236463378164, -1.6169229392738516, -0.490733723087733,
                    -0.9784210516720576, 1.915842665313229, 0.0333991269959624,
                    0.07203553396859233, -0.22903203517027076, 1.4057161576769963)
    
    static let linearDisplayP3ToXYZICCD50Matrix
        = Double3x3(0.4443225172, 0.2964704272, 0.2096770557,
                    0.2079256828, 0.7025942999, 0.08948001737,
                    -0.0008627621691, 0.04264300663, 1.0470497555)
    static let xyzICCD50ToLinearDisplayP3Matrix
        = Double3x3(2.7869873243278, -1.1480933233627, -0.45999331301252,
                    -0.82937502974202, 1.7723766018822, 0.014620723709062,
                    0.036074266693467, -0.07312928375056, 0.95408996402123)
    
    var linearRGBToXYZICCD50Matrix: Double3x3 {
        switch self {
        case .sRGB, .sRGBLinear, .sRGBHDR, .sRGBHDRLinear: ColorSpace.linearSRGBToXYZICCD50Matrix
        case .p3, .p3Linear, .p3HDR, .p3HDRLinear: ColorSpace.linearDisplayP3ToXYZICCD50Matrix
        }
    }
    func linearRGBToXYZICCD50(_ linearRGB: Double3) -> Double3 {
        linearRGBToXYZICCD50Matrix * linearRGB
    }
    var xyzICCD50ToLinearRGBMatrix: Double3x3 {
        switch self {
        case .sRGB, .sRGBLinear, .sRGBHDR, .sRGBHDRLinear: ColorSpace.xyzICCD50ToLinearSRGBMatrix
        case .p3, .p3Linear, .p3HDR, .p3HDRLinear: ColorSpace.xyzICCD50ToLinearDisplayP3Matrix
        }
    }
    func xyzICCD50ToLinearRGB(_ xyzICCD50: Double3) -> Double3 {
        xyzICCD50ToLinearRGBMatrix * xyzICCD50
    }
    
    func labToRGB(_ lab: LAB) -> Double3 {
        let xyzICCD50 = lab.xyz(withWhitePoint: ColorSpace.xyzICCD50WhitePoint)
        let linearRGB = xyzICCD50ToLinearRGB(xyzICCD50)
        return linearRGBToRGB(linearRGB)
    }
    func rgbToLAB(_ rgb: Double3) -> LAB {
        let linearRGB = rgbToLinearRGB(rgb)
        let xyzICCD50 = linearRGBToXYZICCD50(linearRGB)
        return LAB(xyzICCD50, whitePoint: ColorSpace.xyzICCD50WhitePoint)
    }
}
extension ColorSpace: Protobuf {
    init(_ pb: PBColorSpace) throws {
        switch pb {
        case .sRgb: self = .sRGB
        case .sRgblinear: self = .sRGBLinear
        case .sRgbhdr: self = .sRGBHDR
        case .sRgbhdrlinear: self = .sRGBHDRLinear
        case .p3: self = .p3
        case .p3Linear: self = .p3Linear
        case .p3Hdr: self = .p3HDR
        case .p3Hdrlinear: self = .p3HDRLinear
        case .UNRECOGNIZED: self = .sRGB
        }
    }
    var pb: PBColorSpace {
        switch self {
        case .sRGB: .sRgb
        case .sRGBLinear: .sRgblinear
        case .sRGBHDR: .sRgbhdr
        case .sRGBHDRLinear: .sRgbhdrlinear
        case .p3: .p3
        case .p3Linear: .p3Linear
        case .p3HDR: .p3Hdr
        case .p3HDRLinear: .p3Hdrlinear
        }
    }
}
extension ColorSpace: CustomStringConvertible {
    var description: String {
        switch self {
        case .sRGB: "sRGB"
        case .sRGBLinear: "sRGBLinear"
        case .sRGBHDR: "sRGBHDR"
        case .sRGBHDRLinear: "sRGBHDRLinear"
        case .p3: "P3"
        case .p3Linear: "P3Linear"
        case .p3HDR: "P3HDR"
        case .p3HDRLinear: "P3HDRLinear"
        }
    }
}

struct LAB {
    var l, a, b: Double
}
extension LAB {
    init(_ lcha: LCHA) {
        let abPoint = PolarPoint(lcha.c, lcha.h).rectangular
        l = lcha.l
        a = abPoint.x
        b = abPoint.y
    }
    
    // Referenced definition:
    // JIS Z 8781-4:2013. 測色－第４部：ＣＩＥ １９７６ Ｌ＊ａ＊ｂ＊色空間.
    init(_ xyz: Double3, whitePoint: Double3) {
        func f(_ t: Double) -> Double {
            t > 216 / 24389.0 ?
                t ** (1 / 3.0) :
                (841 / 108.0) * t + 4 / 29.0
        }
        let n = xyz / whitePoint
        let fy = f(n.y)
        l = 116 * fy - 16
        a = 500 * (f(n.x) - fy)
        b = 200 * (fy - f(n.z))
    }
    func xyz(withWhitePoint whitePoint: Double3) -> Double3 {
        func f(_ t: Double) -> Double {
            t > 6 / 29.0 ?
                t * t * t :
            (108 / 841.0) * (t - 4 / 29.0)
        }
        let fl = (l + 16) / 116
        return whitePoint * Double3(f(fl + a / 500),
                                    f(fl),
                                    f(fl - b / 200))
    }
}
