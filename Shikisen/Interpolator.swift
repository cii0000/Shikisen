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

enum InterpolationKeyType: Int8, Hashable {
    case normal, split, stop
}
struct Interpolator<Value: Interpolatable & Equatable> {
    struct Key {
        var value: Value
        var t = 0.0
        var type = InterpolationKeyType.normal
        
        init(_ value: Value, t: Double, _ type: InterpolationKeyType = .normal) {
            self.value = value
            self.t = t
            self.type = type
        }
    }
    
    var keys = [Key]()
    var maxT = 1.0
    var isLoop = false
    var isMonotone = false
}
extension InterpolationKeyType: Protobuf {
    init(_ pb: PBInterpolationKeyType) throws {
        switch pb {
        case .normal: self = .normal
        case .split: self = .split
        case .stop: self = .stop
        case .UNRECOGNIZED: self = .normal
        }
    }
    var pb: PBInterpolationKeyType {
        switch self {
        case .normal: .normal
        case .split: .split
        case .stop: .stop
        }
    }
}
extension InterpolationKeyType {
    var displayString: String {
        switch self {
        case .normal: "Normal".localized
        case .split: "Split".localized
        case .stop: "Stop".localized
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
    
    private struct TResult {
        var i: Int, internalKT: Double, sectionKT: Double
    }
    private func tResult(atT t: Double) -> TResult? {
        guard !keys.isEmpty && t <= maxT else { return nil }
        var oldT = maxT
        for i in (0 ..< keys.count).reversed() {
            let ki = keys[i]
            let kt = ki.t
            if t >= kt {
                return .init(i: i, internalKT: t - kt, sectionKT: oldT - kt)
            }
            oldT = kt
        }
        return .init(i: 0, internalKT: t - keys.first!.t, sectionKT: oldT - keys.first!.t)
    }
    func value(atT t: Double) -> Value? {
        precondition(!keys.isEmpty)
        
        if t <= 0 {
            return keys.first?.value
        } else if t >= maxT {
            return keys.last?.value
        }
        
        guard let tResult = tResult(atT: t) else { return nil }
        
        let i1 = tResult.i
        let k1 = keys[i1]
        guard keys.count > 1, tResult.sectionKT > 0,
              isLoop || i1 + 1 < keys.count else { return k1.value }
        let k2 = keys[i1 + 1 >= keys.count ? 0 : i1 + 1]
        guard !isMonotone || k1.value != k2.value else { return k1.value }
        if !isLoop && (i1 - 1 < 0 || (keys[i1 - 1].t == k1.t)) {
            let t = tResult.internalKT / tResult.sectionKT
            if i1 + 2 >= keys.count {
                return .lerp(k1.value, k2.value, t: t)
            } else {
                let k3 = keys[i1 + 2]
                return k1.type == .stop ?
                    .spline(k1.value, k1.value, k2.value, k3.value,
                        .init(x0: k1.t, x1: k1.t, x2: k2.t, x3: k3.t, t: t,
                              isMonotone: isMonotone)) :
                    .firstSpline(k1.value, k2.value, k3.value,
                        .init(x1: k1.t, x2: k2.t, x3: k3.t, t: t,
                              isMonotone: isMonotone))
            }
        }
        let k0 = keys[i1 - 1 < 0 ? keys.count - 1 : i1 - 1]
        if !isLoop && i1 + 2 >= keys.count {
            let t = tResult.internalKT / tResult.sectionKT
            return k2.type == .stop ?
                .spline(k0.value, k1.value, k2.value, k2.value,
                        .init(x0: k0.t, x1: k1.t, x2: k2.t, x3: k2.t, t: t,
                              isMonotone: isMonotone)) :
                .lastSpline(k0.value, k1.value, k2.value,
                            .init(x0: k0.t, x1: k1.t, x2: k2.t, t: t,
                                  isMonotone: isMonotone))
        }
        let k3 = keys[i1 + 2 >= keys.count ? i1 + 2 - keys.count : i1 + 2]
        let t = tResult.internalKT / tResult.sectionKT
        return if k2.type == .normal {
            if k0.type == .normal {
                .spline(k0.value, k1.value, k2.value, k3.value,
                        .init(x0: k0.t, x1: k1.t, x2: k2.t, x3: k3.t, t: t,
                              isMonotone: isMonotone))
            } else {
                k1.type == .stop ?
                    .spline(k1.value, k1.value, k2.value, k3.value,
                            .init(x0: k1.t, x1: k1.t, x2: k2.t, x3: k3.t, t: t,
                                  isMonotone: isMonotone)) :
                    .firstSpline(k1.value, k2.value, k3.value,
                                 .init(x1: k1.t, x2: k2.t, x3: k3.t, t: t,
                                       isMonotone: isMonotone))
            }
        } else {
            if k0.type == .normal {
                k2.type == .stop ?
                    .spline(k0.value, k1.value, k2.value, k2.value,
                            .init(x0: k0.t, x1: k1.t, x2: k2.t, x3: k2.t, t: t,
                                  isMonotone: isMonotone)) :
                    .lastSpline(k0.value, k1.value, k2.value,
                                .init(x0: k0.t, x1: k1.t, x2: k2.t, t: t,
                                      isMonotone: isMonotone))
            } else {
                .lerp(k1.value, k2.value, t: t)
            }
        }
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
        if let f0 {
            if let f1 {
                Wrapped.lerp(f0, f1, t: t)
            } else {
                nil
            }
        } else {
            nil
        }
    }
}
extension Optional: Interpolatable where Wrapped: Interpolatable {
    static func firstSpline(_ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self {
        if let f1 {
            if let f2 {
                if let f3 {
                    Wrapped.firstSpline(f1, f2, f3, s)
                } else {
                    Wrapped.lerp(f1, f2, t: s.t)
                }
            } else {
                nil
            }
        } else {
            nil
        }
    }
    static func spline(_ f0: Self, _ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self {
        if let f1 {
            if let f2 {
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
        } else {
            nil
        }
    }
    static func lastSpline(_ f0: Self, _ f1: Self, _ f2: Self, _ s: Spline) -> Self {
        if let f1 {
            if let f2 {
                if let f0 {
                    Wrapped.lastSpline(f0, f1, f2, s)
                } else {
                    Wrapped.lerp(f1, f2, t: s.t)
                }
            } else {
                nil
            }
        } else {
            nil
        }
    }
}

struct Spline {
    let isMonotone: Bool
    let h0: Double, h1: Double, h2: Double
    let reciprocalH0: Double, reciprocalH1: Double, reciprocalH2: Double
    let reciprocalH0H1: Double, reciprocalH1H2: Double, reciprocalH1H1: Double
    private(set) var xx3: Double, xx2: Double, xx1: Double
    enum XType {
        case empty, lerp, first, last, firstAndLast
    }
    let xType: XType
    
    var t: Double {
        didSet {
            xx1 = h1 * t
            xx2 = xx1 * xx1
            xx3 = xx1 * xx1 * xx1
        }
    }
    init(x1: Double, x2: Double, x3: Double, t: Double, isMonotone: Bool) {
        if x1 == x2 {
            xType = .empty
        } else if x2 == x3 {
            xType = .lerp
        } else {
            xType = .last
        }
        if isMonotone {
            h0 = 0
            h1 = x2 - x1
            h2 = x3 - x2
            reciprocalH0 = 0
            reciprocalH1 = 1 / h1
            reciprocalH2 = 1 / h2
            reciprocalH0H1 = 0
            reciprocalH1H2 = 1 / (h1 + h2)
            reciprocalH1H1 = 1 / (h1 * h1)
            xx1 = h1 * t
            xx2 = xx1 * xx1
            xx3 = xx1 * xx1 * xx1
        } else {
            h0 = 0
            h1 = 0
            h2 = 0
            reciprocalH0 = 0
            reciprocalH1 = 0
            reciprocalH2 = 0
            reciprocalH0H1 = 0
            reciprocalH1H2 = 0
            reciprocalH1H1 = 0
            xx1 = 0
            xx2 = 0
            xx3 = 0
        }
        self.isMonotone = isMonotone
        self.t = t
    }
    init(x0: Double, x1: Double, x2: Double, x3: Double, t: Double, isMonotone: Bool) {
        if x1 == x2 {
            xType = .empty
        } else if x0 == x1 || x2 == x3 {
            if x0 == x1 && x2 == x3 {
                xType = .lerp
            } else if x0 == x1 {
                xType = .last
            } else {
                xType = .first
            }
        } else {
            xType = .firstAndLast
        }
        if isMonotone {
            h0 = x1 - x0
            h1 = x2 - x1
            h2 = x3 - x2
            reciprocalH0 = xType == .last ? 0 : 1 / h0
            reciprocalH1 = 1 / h1
            reciprocalH2 = xType == .first ? 0 : 1 / h2
            reciprocalH0H1 = xType == .last ? 0 : 1 / (h0 + h1)
            reciprocalH1H2 = xType == .first ? 0 : 1 / (h1 + h2)
            reciprocalH1H1 = 1 / (h1 * h1)
            xx1 = h1 * t
            xx2 = xx1 * xx1
            xx3 = xx1 * xx1 * xx1
        } else {
            h0 = 0
            h1 = 0
            h2 = 0
            reciprocalH0 = 0
            reciprocalH1 = 0
            reciprocalH2 = 0
            reciprocalH0H1 = 0
            reciprocalH1H2 = 0
            reciprocalH1H1 = 0
            xx1 = 0
            xx2 = 0
            xx3 = 0
        }
        self.isMonotone = isMonotone
        self.t = t
    }
    init(x0: Double, x1: Double, x2: Double, t: Double, isMonotone: Bool) {
        if x1 == x2 {
            xType = .empty
        } else if x0 == x1 {
            xType = .lerp
        } else {
            xType = .first
        }
        if isMonotone {
            h0 = x1 - x0
            h1 = x2 - x1
            h2 = 0
            reciprocalH0 = 1 / h0
            reciprocalH1 = 1 / h1
            reciprocalH2 = 0
            reciprocalH0H1 = 1 / (h0 + h1)
            reciprocalH1H2 = 0
            reciprocalH1H1 = 1 / (h1 * h1)
            xx1 = h1 * t
            xx2 = xx1 * xx1
            xx3 = xx1 * xx1 * xx1
        } else {
            h0 = 0
            h1 = 0
            h2 = 0
            reciprocalH0 = 0
            reciprocalH1 = 0
            reciprocalH2 = 0
            reciprocalH0H1 = 0
            reciprocalH1H2 = 0
            reciprocalH1H1 = 0
            xx1 = 0
            xx2 = 0
            xx3 = 0
        }
        self.isMonotone = isMonotone
        self.t = t
    }
    
    func firstInterpolatedValue(_ f1: Double, _ f2: Double, _ f3: Double) -> Double {
        if isMonotone {
            switch xType {
            case .empty: return f1
            case .lerp: return .lerp(f1, f2, t: t)
            default: break
            }
            guard f1 != f2 else { return f1 }
            let s1 = (f2 - f1) * reciprocalH1, s2 = (f3 - f2) * reciprocalH2
            let s3 = 0.5 * abs((h2 * s1 + h1 * s2) * reciprocalH1H2)
            let signS1 = s1.signValue, signS2 = s2.signValue
            let yPrime1 = s1
            let yPrime2 = (signS1 + signS2) * min(abs(s1), abs(s2), s3)
            return interpolatedValue(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2)
        } else {
            return Double.catmullRomSpline(2 * f1 - f2, f1, f2, f3, t: t)
        }
    }
    func interpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double, _ f3: Double) -> Double {
        if isMonotone {
            switch xType {
            case .empty: return f1
            case .lerp: return .lerp(f1, f2, t: t)
            case .first: return firstInterpolatedValue(f1, f2, f3)
            case .last: return lastInterpolatedValue(f0, f1, f2)
            default: break
            }
            guard f1 != f2 else { return f1 }
            let s0 = (f1 - f0) * reciprocalH0
            let s1 = (f2 - f1) * reciprocalH1, s2 = (f3 - f2) * reciprocalH2
            let s3 = 0.5 * abs((h1 * s0 + h0 * s1) * reciprocalH0H1)
            let s4 = 0.5 * abs((h2 * s1 + h1 * s2) * reciprocalH1H2)
            let signS0 = s0.signValue, signS1 = s1.signValue, signS2 = s2.signValue
            let yPrime1 = (signS0 + signS1) * min(abs(s0), abs(s1), s3)
            let yPrime2 = (signS1 + signS2) * min(abs(s1), abs(s2), s4)
            return interpolatedValue(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2)
        } else {
            return Double.catmullRomSpline(f0, f1, f2, f3, t: t)
        }
    }
    func lastInterpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double) -> Double {
        if isMonotone {
            switch xType {
            case .empty: return f1
            case .lerp: return .lerp(f1, f2, t: t)
            default: break
            }
            guard f1 != f2 else { return f1 }
            let s0 = (f1 - f0) * reciprocalH0, s1 = (f2 - f1) * reciprocalH1
            let s2 = 0.5 * abs((h1 * s0 + h0 * s1) * reciprocalH0H1)
            let signS0 = s0.signValue, signS1 = s1.signValue
            let yPrime1 = (signS0 + signS1) * min(abs(s0), abs(s1), s2)
            let yPrime2 = s1
            return interpolatedValue(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2)
        } else {
            return Double.catmullRomSpline(f0, f1, f2, 2 * f2 - f1, t: t)
        }
    }
    private func interpolatedValue(f1: Double, s1: Double,
                                   yPrime1: Double, yPrime2: Double) -> Double {
        let a = (yPrime1 + yPrime2 - 2 * s1) * reciprocalH1H1
        let b = (3 * s1 - 2 * yPrime1 - yPrime2) * reciprocalH1, c = yPrime1, d = f1
        return a * xx3 + b * xx2 + c * xx1 + d
    }
    
    func integralFirstInterpolatedValue(_ f1: Double, _ f2: Double, _ f3: Double,
                                        a: Double, b: Double) -> Double {
        let s1 = (f2 - f1) * reciprocalH1, s2 = (f3 - f2) * reciprocalH2
        let s3 = 0.5 * abs((h2 * s1 + h1 * s2) * reciprocalH1H2)
        let signS1 = s1.signValue, signS2 = s2.signValue
        let yPrime1 = s1
        let yPrime2 = (signS1 + signS2) * min(abs(s1), abs(s2), s3)
        return integral(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2, a: a, b: b)
    }
    func integralInterpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double, _ f3: Double,
                                   a: Double, b: Double) -> Double {
        let s0 = (f1 - f0) * reciprocalH0
        let s1 = (f2 - f1) * reciprocalH1, s2 = (f3 - f2) * reciprocalH2
        let s3 = 0.5 * abs((h1 * s0 + h0 * s1) * reciprocalH0H1)
        let s4 = 0.5 * abs((h2 * s1 + h1 * s2) * reciprocalH1H2)
        let signS0 = s0.signValue, signS1 = s1.signValue, signS2 = s2.signValue
        let yPrime1 = (signS0 + signS1) * min(abs(s0), abs(s1), s3)
        let yPrime2 = (signS1 + signS2) * min(abs(s1), abs(s2), s4)
        return integral(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2, a: a, b: b)
    }
    func integralLastInterpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double,
                                       a: Double, b: Double) -> Double {
        let s0 = (f1 - f0) * reciprocalH0, s1 = (f2 - f1) * reciprocalH1
        let s2 = 0.5 * abs((h1 * s0 + h0 * s1) * reciprocalH0H1)
        let signS0 = s0.signValue, signS1 = s1.signValue
        let yPrime1 = (signS0 + signS1) * min(abs(s0), abs(s1), s2)
        let yPrime2 = s1
        return integral(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2, a: a, b: b)
    }
    private func integral(f1: Double, s1: Double, yPrime1: Double, yPrime2: Double,
                          a xa: Double, b xb: Double) -> Double {
        let a = (yPrime1 + yPrime2 - 2 * s1) * reciprocalH1H1
        let b = (3 * s1 - 2 * yPrime1 - yPrime2) * reciprocalH1, c = yPrime1, nd = f1
        
        let xa2 = xa * xa, xb2 = xb * xb, h1_2 = h1 * h1
        let xa3 = xa2 * xa, xb3 = xb2 * xb, h1_3 = h2 * h1
        let xa4 = xa3 * xa, xb4 = xb3 * xb
        let na = a * h1_3 / 4, nb = b * h1_2 / 3, nc = c * h1 / 2
        let fa = na * xa4 + nb * xa3 + nc * xa2 + nd * xa
        let fb = nb * xb4 + nb * xb3 + nc * xb2 + nd * xb
        return fb - fa
    }
}

struct XYSpline {
    var xs, ys, cls, c2s, c3s : [Double]
    init(xs oxs: [Double], ys oys: [Double]) {
        guard !oxs.isEmpty, oxs.count == oys.count else { fatalError() }
        xs = oxs.sorted()
        ys = oys.sorted()
        
        var dxs = [Double](), dys = [Double](), ms = [Double]()
        for i in 0 ..< (xs.count - 1) {
            let dx = xs[i + 1] - xs[i]
            let dy = ys[i + 1] - ys[i]
            dxs.append(dx)
            dys.append(dy)
            ms.append(dy / dx)
        }
        
        cls = [ms[0]]
        for i in 0 ..< (dxs.count - 1) {
            let m = ms[i], mNext = ms[i + 1]
            if m * mNext <= 0 {
                cls.append(0)
            } else {
                let dx = dxs[i], dxNext = dxs[i + 1], common = dx + dxNext
                cls.append(3 * common / ((common + dxNext) / m + (common + dx) / mNext))
            }
        }
        cls.append(ms[ms.count - 1])
        
        c2s = [Double]()
        c3s = [Double]()
        for i in 0 ..< (cls.count - 1) {
            let c1 = cls[i], m = ms[i]
            let invDx = 1 / dxs[i], common = c1 + cls[i + 1] - m * 2
            c2s.append((m - c1 - common) * invDx)
            c3s.append(common * invDx * invDx)
        }
    }
    func y(atX x: Double) -> Double {
        var i = xs.count - 1
        if x == xs[i] {
            return ys[i]
        }
        var low = 0, mid = 0, high = c3s.count - 1
        while low <= high {
            mid = Int(0.5 * Double(low + high))
            let xHere = xs[mid]
            if xHere < x {
                low = mid + 1
            } else if xHere > x {
                high = mid - 1
            } else {
                return ys[mid]
            }
        }
        i = max(0, high)
        
        let diff = x - xs[i]
        let diffSq = diff * diff
        return ys[i] + cls[i] * diff + c2s[i] * diffSq + c3s[i] * diff * diffSq
    }
}
