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

enum InterpolatorKeyType: Int8, Hashable {
    case normal, accelerate, decelerate
}
struct Interpolator<Value: Interpolatable & Equatable> {
    struct Key {
        var value: Value
        var t = 0.0
        var type = InterpolatorKeyType.normal
        
        init(_ value: Value, t: Double, _ type: InterpolatorKeyType = .normal) {
            self.value = value
            self.t = t
            self.type = type
        }
    }
    
    var keys = [Key](), maxT = 1.0, isLoop = false
}
extension InterpolatorKeyType: Protobuf {
    init(_ pb: PBInterpolatorKeyType) throws {
        switch pb {
        case .normal: self = .normal
        case .accelerate: self = .accelerate
        case .decelerate: self = .decelerate
        case .UNRECOGNIZED: self = .normal
        }
    }
    var pb: PBInterpolatorKeyType {
        switch self {
        case .normal: .normal
        case .accelerate: .accelerate
        case .decelerate: .decelerate
        }
    }
}
extension InterpolatorKeyType {
    var displayString: String {
        switch self {
        case .normal: "Normal".localized
        case .accelerate: "Accelerate".localized
        case .decelerate: "Decelerate".localized
        }
    }
}
extension Interpolator.Key: Sendable where Value: Sendable {}
extension Interpolator.Key: Equatable where Value: Equatable {}
extension Interpolator.Key: Hashable where Value: Hashable {}
extension Interpolator: Sendable where Value: Sendable {}
extension Interpolator: Equatable where Value: Equatable {}
extension Interpolator: Hashable where Value: Hashable {}
extension Interpolator {
    var isEmpty: Bool {
        keys.isEmpty
    }
    
    mutating func insert(_ key: Key) {
        for (i, aKeyframe) in keys.enumerated() {
            if key.t < aKeyframe.t {
                keys.insert(key, at: i)
                return
            }
        }
        keys.append(key)
    }
    
    private func tResult(atT t: Double) -> (i1: Int, internalKT: Double, sectionKT: Double)? {
        var oldT = maxT
        for i in (0 ..< keys.count).reversed() {
            let ki = keys[i]
            let kt = ki.t
            if t >= kt {
                return (i, t - kt, oldT - kt)
            }
            oldT = kt
        }
        return (0, t - keys.first!.t, oldT - keys.first!.t)
    }
    func value(atT t: Double) -> Value? {
        precondition(!keys.isEmpty)
        
        if t <= 0 {
            return keys.first?.value
        } else if t >= maxT {
            return keys.last?.value
        }
        
        guard let (i1, internalKT, sectionKT) = tResult(atT: t) else { return nil }
        
        let k1 = keys[i1]
        guard keys.count > 1, sectionKT > 0,
              isLoop || i1 + 1 < keys.count else { return k1.value }
        let i2 = i1 + 1 >= keys.count ? 0 : i1 + 1
        var k2 = keys[i2]
        if i1 + 1 >= keys.count {
            k2.t += maxT
        }
        guard k1.value != k2.value else { return k1.value }
        
        let i0 = i1 - 1 < 0 ? keys.count - 1 : i1 - 1
        let i3 = i1 + 2 >= keys.count ? i1 + 2 - keys.count : i1 + 2
        var k0 = k1.type == .normal && (isLoop || i1 - 1 >= 0) && keys[i0].t != k1.t ?
        keys[i0] : nil
        if i1 - 1 < 0 {
            k0?.t -= maxT
        }
        var k3 = k2.type == .normal && (isLoop || i1 + 2 < keys.count) && keys[i3].t != k2.t ?
        keys[i3] : nil
        if i1 + 2 >= keys.count {
            k3?.t += maxT
        }
        let t = internalKT / sectionKT
        return if let k0 {
            if let k3 {
                .spline(k0.value, k1.value, k2.value, k3.value,
                        .init(t0: k0.t, t1: k1.t, t2: k2.t, t3: k3.t, t: t,
                              type1: k1.type, type2: k2.type))
            } else {
                .lastSpline(k0.value, k1.value, k2.value,
                            .init(t0: k0.t, t1: k1.t, t2: k2.t, t: t,
                                  type1: k1.type, type2: k2.type))
            }
        } else if let k3 {
            .firstSpline(k1.value, k2.value, k3.value,
                         .init(t1: k1.t, t2: k2.t, t3: k3.t, t: t,
                               type1: k1.type, type2: k2.type))
        } else {
            .lerpSpline(k1.value, k2.value, .init(t1: k1.t, t2: k2.t, t: t,
                                                  type1: k1.type, type2: k2.type))
        }
    }
}
struct Spline {
    var t0: Double? = nil, t1: Double, t2: Double, t3: Double? = nil
    var t: Double, type1 = InterpolatorKeyType.normal, type2 = InterpolatorKeyType.normal
    
    private func _interpolate(_ v0: Double?, _ v1: Double,
                              _ v2: Double, _ v3: Double?) -> Double {
        let h1 = t2 - t1
        guard h1 > 0 else { return v1 }
        
        func steffenSlope(_ hPrev: Double, _ hNext: Double,
                          _ dPrev: Double, _ dNext: Double) -> Double {
            let p = (dPrev * hNext + dNext * hPrev) / (hPrev + hNext)
            let sign = dPrev.sign == dNext.sign ? dPrev.signValue : 0.0
            return sign * min(abs(dPrev), abs(dNext), 0.5 * abs(p)) * 2
        }
        
        let d1 = (v2 - v1) / h1
        let m1, m2: Double
        if let v0, let t0, t0 < t1 {
            let h0 = t1 - t0
            let d0 = (v1 - v0) / h0
            m1 = steffenSlope(h0, h1, d0, d1)
        } else {
            m1 = type1 == .decelerate ? 0 : (type1 == .accelerate ? 2 : 1) * d1
        }
        if let v3, let t3, t2 < t3 {
            let h2 = t3 - t2
            let d2 = (v3 - v2) / h2
            m2 = steffenSlope(h1, h2, d1, d2)
        } else {
            m2 = type2 == .decelerate ? 0 : (type2 == .accelerate ? 2 : 1) * d1
        }
        return .hermite(v1, v2, m1: m1 * h1, m2: m2 * h1, t: t)
    }
    func lerp(_ f1: Double, _ f2: Double) -> Double {
        _interpolate(nil, f1, f2, nil)
    }
    func firstInterpolate(_ f1: Double, _ f2: Double, _ f3: Double) -> Double {
        _interpolate(nil, f1, f2, f3)
    }
    func interpolate(_ f0: Double, _ f1: Double, _ f2: Double, _ f3: Double) -> Double {
        _interpolate(f0, f1, f2, f3)
    }
    func lastInterpolate(_ f0: Double, _ f1: Double, _ f2: Double) -> Double {
        _interpolate(f0, f1, f2, nil)
    }
    
    private func _interpolate(_ p0: Point?, _ p1: Point,
                              _ p2: Point, _ p3: Point?) -> Point {
        let h1 = t2 - t1
        guard h1 > 0 else { return p1 }
        
        func firstSlopeScale(m1: Point, p1: Point, p2: Point,
                             t1: Double, t2: Double) -> Point {
            let d = p2 - p1, dt = t2 - t1
            let d2 = d.dot(d)
            guard d2 > 0, dt > 0 else { return m1 }
            let dot = (m1 * dt).dot(d)
            guard dot > 0 else { return m1 }
            return min(1, 3 * d2 / dot) * m1
        }
        
        var m1, m2: Point
        if let p0, let t0, t0 < t1 {
            m1 = (p2 - p0) / (t2 - t0)
        } else {
            m1 = type1 == .decelerate ?
                .zero : (type1 == .accelerate ? 2 : 1) * (p2 - p1) / h1
        }
        if let p3, let t3, t2 < t3 {
            m2 = (p3 - p1) / (t3 - t1)
            if p0 == nil, type1 == .normal {
                m1 += -m2 / 6
            }
        } else {
            if type2 == .decelerate {
                m1 = firstSlopeScale(m1: m1, p1: p1, p2: p2, t1: t1, t2: t2)
            }
            m2 = type2 == .decelerate ?
                .zero : (type2 == .accelerate ? 2 : 1) * (p2 - p1) / h1
        }
        return .hermite(p1, p2, m1: m1 * h1, m2: m2 * h1, t: t)
    }
    func lerp(_ f1: Point, _ f2: Point) -> Point {
        _interpolate(nil, f1, f2, nil)
    }
    func firstInterpolate(_ f1: Point, _ f2: Point, _ f3: Point) -> Point {
        _interpolate(nil, f1, f2, f3)
    }
    func interpolate(_ f0: Point, _ f1: Point, _ f2: Point, _ f3: Point) -> Point {
        _interpolate(f0, f1, f2, f3)
    }
    func lastInterpolate(_ f0: Point, _ f1: Point, _ f2: Point) -> Point {
        _interpolate(f0, f1, f2, nil)
    }
}

protocol Lerpable {
    static func lerp(_ f0: Self, _ f1: Self, t: Double) -> Self
    func mid(_ other: Self) -> Self
}
extension Lerpable {
    func mid(_ other: Self) -> Self {
        .lerp(self, other, t: 0.5)
    }
}

protocol Interpolatable: Lerpable {
    static func lerpSpline(_ f1: Self, _ f2: Self, _ s: Spline) -> Self
    static func firstSpline(_ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self
    static func spline(_ f0: Self, _ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self
    static func lastSpline(_ f0: Self, _ f1: Self, _ f2: Self, _ s: Spline) -> Self
}

extension Lerper.Key: Sendable where Value: Sendable {}
extension Lerper.Key: Equatable where Value: Equatable {}
extension Lerper.Key: Hashable where Value: Hashable {}
extension Lerper: Sendable where Value: Sendable {}
extension Lerper: Equatable where Value: Equatable {}
extension Lerper: Hashable where Value: Hashable {}
struct Lerper<Value: Interpolatable> {
    struct Key {
        var t: Double, value: Value
        
        init(_ value: Value, t: Double) {
            self.value = value
            self.t = t
        }
    }
    
    var keys = [Key](), maxT = 1.0, isLoop = false
    
    func value(atT t: Double) -> Value {
        precondition(!keys.isEmpty)
        if isLoop {
            if t <= keys.first!.t {
                let preKey = keys.last!, nextKey = keys.first!
                let preT = -(maxT - preKey.t), nextT = max(0, nextKey.t)
                if t >= preT && t <= nextT && nextT > preT {
                    let localT = (t - preT) / (nextT - preT)
                    return Value.lerp(preKey.value, nextKey.value, t: localT)
                }
                return keys.first!.value
            }
            if t >= keys.last!.t {
                let preKey = keys.last!, nextKey = keys.first!
                let preT = preKey.t, nextT = max(0, nextKey.t) + maxT
                if t >= preT && t <= nextT && nextT > preT {
                    let localT = (t - preT) / (nextT - preT)
                    return Value.lerp(preKey.value, nextKey.value, t: localT)
                }
                return keys.last!.value
            }
        } else {
            if t <= keys.first!.t { return keys.first!.value }
            if t >= keys.last!.t { return keys.last!.value }
        }
        for i in 0 ..< keys.count - 1 {
            let preKey = keys[i], nextKey = keys[i + 1]
            if t >= preKey.t && t <= nextKey.t && nextKey.t > preKey.t {
                let localT = (t - preKey.t) / (nextKey.t - preKey.t)
                return Value.lerp(preKey.value, nextKey.value, t: localT)
            }
        }
        return keys.last!.value
    }
}

extension Array: Lerpable where Element: Lerpable {
    static func lerp(_ f0: Self, _ f1: Self, t: Double) -> Self {
        if f0.isEmpty {
            return f0
        }
        return f0.enumerated().map { i, e0 in
            if i >= f1.count {
                return e0
            }
            let e1 = f1[i]
            return Element.lerp(e0, e1, t: t)
        }
    }
}
extension Array: Interpolatable where Element: Interpolatable {
    static func lerpSpline(_ f0: Self, _ f1: Self, _ s: Spline) -> Self {
        if f0.isEmpty {
            return f0
        }
        return f0.enumerated().map { i, e0 in
            if i >= f1.count {
                return e0
            }
            let e1 = f1[i]
            return Element.lerpSpline(e0, e1, s)
        }
    }
    static func firstSpline(_ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self {
        if f1.isEmpty {
            return f1
        }
        return f1.enumerated().map { i, e1 in
            if i >= f2.count {
                return e1
            }
            let e2 = f2[i]
            let e3 = i >= f3.count ? e2 : f3[i]
            return Element.firstSpline(e1, e2, e3, s)
        }
    }
    static func spline(_ f0: Self, _ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self {
        if f1.isEmpty {
            return f1
        }
        return f1.enumerated().map { i, e1 in
            if i >= f2.count {
                return e1
            }
            let e0 = i >= f0.count ? e1 : f0[i]
            let e2 = f2[i]
            let e3 = i >= f3.count ? e2 : f3[i]
            return Element.spline(e0, e1, e2, e3, s)
        }
    }
    static func lastSpline(_ f0: Self, _ f1: Self, _ f2: Self, _ s: Spline) -> Self {
        if f1.isEmpty {
            return f1
        }
        return f1.enumerated().map { i, e1 in
            if i >= f2.count {
                return e1
            }
            let e0 = i >= f0.count ? e1 : f0[i]
            let e2 = f2[i]
            return Element.lastSpline(e0, e1, e2, s)
        }
    }
}

extension Optional: Lerpable where Wrapped: Lerpable {
    static func lerp(_ f0: Self, _ f1: Self, t: Double) -> Self {
        if let f0, let f1 {
            Wrapped.lerp(f0, f1, t: t)
        } else {
            nil
        }
    }
}
extension Optional: Interpolatable where Wrapped: Interpolatable {
    static func lerpSpline(_ f0: Self, _ f1: Self, _ s: Spline) -> Self {
        if let f0, let f1 {
            Wrapped.lerpSpline(f0, f1, s)
        } else {
            nil
        }
    }
    static func firstSpline(_ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self {
        if let f1, let f2 {
            if let f3 {
                Wrapped.firstSpline(f1, f2, f3, s)
            } else {
                Wrapped.lerp(f1, f2, t: s.t)
            }
        } else {
            nil
        }
    }
    static func spline(_ f0: Self, _ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self {
        if let f1, let f2 {
            if let f0 {
                if let f3 {
                    Wrapped.spline(f0, f1, f2, f3, s)
                } else {
                    Wrapped.lastSpline(f0, f1, f2, s)
                }
            } else {
                if let f3 = f3 {
                    Wrapped.firstSpline(f1, f2, f3, s)
                } else {
                    Wrapped.lerp(f1, f2, t: s.t)
                }
            }
        } else {
            nil
        }
    }
    static func lastSpline(_ f0: Self, _ f1: Self, _ f2: Self, _ s: Spline) -> Self {
        if let f1, let f2 {
            if let f0 {
                Wrapped.lastSpline(f0, f1, f2, s)
            } else {
                Wrapped.lerp(f1, f2, t: s.t)
            }
        } else {
            nil
        }
    }
}
