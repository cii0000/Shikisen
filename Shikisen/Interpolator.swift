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
        let k2 = keys[i1 + 1 >= keys.count ? 0 : i1 + 1]
        guard !isMonotone || k1.value != k2.value else { return k1.value }
        if !isLoop && (i1 - 1 < 0 || (keys[i1 - 1].t == k1.t)) {
            let t = internalKT / sectionKT
            if i1 + 2 < keys.count {
                let k3 = keys[i1 + 2]
//                switch k1.type {
//                case .normal:
//                    switch k2.type {
//                    case .normal:
//                        return .firstSpline(k1.value, k2.value, k3.value,
//                                            .init(t1: k1.t, t2: k2.t, t3: k3.t, t: t,
//                                                  isMonotone: isMonotone,
//                                                  isZeroSlope: false))
//                    case .split:
//                        return .lerp(k1.value, k2.value, t: .hermite01T(t: <#T##Double#>))
//                    case .stop:
//                        return .lerp(k1.value, k2.value, t: t)
//                    }
//                case .split:
//                    
//                case .stop:
//                    
//                }
                return .firstSpline(k1.value, k2.value, k3.value,
                                    .init(t1: k1.t, t2: k2.t, t3: k3.t, t: t,
                                          isMonotone: isMonotone,
                                          isZeroSlope: k1.type == .stop))
            } else {
                return .lerp(k1.value, k2.value,
                             t: .hermiteLerpT(isZeroM0: k1.type == .stop,
                                              isZeroM1: k2.type == .stop, t: t))
            }
        }
        let k0 = keys[i1 - 1 < 0 ? keys.count - 1 : i1 - 1]
        if !isLoop && i1 + 2 >= keys.count {
            let t = internalKT / sectionKT
            return .lastSpline(k0.value, k1.value, k2.value,
                               .init(t0: k0.t, t1: k1.t, t2: k2.t, t: t,
                                     isMonotone: isMonotone, isZeroSlope: k2.type == .stop))
        }
        let k3 = keys[i1 + 2 >= keys.count ? i1 + 2 - keys.count : i1 + 2]
        let t = internalKT / sectionKT
        return if k2.type == .normal {
            if k0.type == .normal {
                .spline(k0.value, k1.value, k2.value, k3.value,
                        .init(t0: k0.t, t1: k1.t, t2: k2.t, t3: k3.t, t: t,
                              isMonotone: isMonotone, isZeroSlope: false))
            } else {
                .firstSpline(k1.value, k2.value, k3.value,
                             .init(t1: k1.t, t2: k2.t, t3: k3.t, t: t,
                                   isMonotone: isMonotone, isZeroSlope: k1.type == .stop))
            }
        } else {
            if k0.type == .normal {
                .lastSpline(k0.value, k1.value, k2.value,
                            .init(t0: k0.t, t1: k1.t, t2: k2.t, t: t,
                                  isMonotone: isMonotone, isZeroSlope: k2.type == .stop))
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
    let isMonotone: Bool, t0, t1, t2, t3: Double
    let h0: Double, h1: Double, h2: Double
    let rH0: Double, rH1: Double, rH2: Double
    let rH0H1: Double, rH1H2: Double, rH1H1: Double
    private(set) var xx3: Double, xx2: Double, xx1: Double
    enum XType {
        case empty, lerp, first, last, firstAndLast
    }
    let xType: XType
    
    enum LineType {
        case catmullRom, pchip, steffen
    }
    var isZeroSlope: Bool
    
    var t: Double {
        didSet {
            xx1 = h1 * t
            xx2 = xx1 * xx1
            xx3 = xx1 * xx1 * xx1
        }
    }
    init(t1: Double, t2: Double, t3: Double, t: Double, isMonotone: Bool,
         isZeroSlope: Bool) {
        if t1 == t2 {
            xType = .empty
        } else if t2 == t3 {
            xType = .lerp
        } else {
            xType = .last
        }
        
        if isMonotone {
            h1 = t2 - t1
            h2 = t3 - t2
            rH1 = 1 / h1
            rH2 = 1 / h2
            h0 = h1
            rH0 = rH1
            rH1H2 = 1 / (h1 + h2)
            rH1H1 = 1 / (h1 * h1)
            rH0H1 = rH1H1
            xx1 = h1 * t
            xx2 = xx1 * xx1
            xx3 = xx1 * xx1 * xx1
        } else {
            h0 = 0
            h1 = 0
            h2 = 0
            rH0 = 0
            rH1 = 0
            rH2 = 0
            rH0H1 = 0
            rH1H2 = 0
            rH1H1 = 0
            xx1 = 0
            xx2 = 0
            xx3 = 0
        }
        self.isMonotone = isMonotone
        self.t = t
        self.t0 = 0
        self.t1 = t1
        self.t2 = t2
        self.t3 = t3
        self.isZeroSlope = isZeroSlope
    }
    init(t0: Double, t1: Double, t2: Double, t3: Double, t: Double, isMonotone: Bool,
         isZeroSlope: Bool) {
        if t1 == t2 {
            xType = .empty
        } else if t0 == t1 || t2 == t3 {
            if t0 == t1 && t2 == t3 {
                xType = .lerp
            } else if t0 == t1 {
                xType = .last
            } else {
                xType = .first
            }
        } else {
            xType = .firstAndLast
        }
        
        if isMonotone {
            h0 = t1 - t0
            h1 = t2 - t1
            h2 = t3 - t2
            rH0 = xType == .last ? 0 : 1 / h0
            rH1 = 1 / h1
            rH2 = xType == .first ? 0 : 1 / h2
            rH0H1 = xType == .last ? 0 : 1 / (h0 + h1)
            rH1H2 = xType == .first ? 0 : 1 / (h1 + h2)
            rH1H1 = 1 / (h1 * h1)
            xx1 = h1 * t
            xx2 = xx1 * xx1
            xx3 = xx1 * xx1 * xx1
        } else {
            h0 = 0
            h1 = 0
            h2 = 0
            rH0 = 0
            rH1 = 0
            rH2 = 0
            rH0H1 = 0
            rH1H2 = 0
            rH1H1 = 0
            xx1 = 0
            xx2 = 0
            xx3 = 0
        }
        self.isMonotone = isMonotone
        self.t = t
        self.t0 = t0
        self.t1 = t1
        self.t2 = t2
        self.t3 = t3
        self.isZeroSlope = isZeroSlope
    }
    init(t0: Double, t1: Double, t2: Double, t: Double, isMonotone: Bool,
         isZeroSlope: Bool) {
        if t1 == t2 {
            xType = .empty
        } else if t0 == t1 {
            xType = .lerp
        } else {
            xType = .first
        }
        
        if isMonotone {
            h0 = t1 - t0
            h1 = t2 - t1
            h2 = h1
            rH0 = 1 / h0
            rH1 = 1 / h1
            rH2 = rH1
            rH0H1 = 1 / (h0 + h1)
            rH1H2 = 0
            rH1H1 = 1 / (h1 * h1)
            xx1 = h1 * t
            xx2 = xx1 * xx1
            xx3 = xx1 * xx1 * xx1
        } else {
            h0 = 0
            h1 = 0
            h2 = 0
            rH0 = 0
            rH1 = 0
            rH2 = 0
            rH0H1 = 0
            rH1H2 = 0
            rH1H1 = 0
            xx1 = 0
            xx2 = 0
            xx3 = 0
        }
        self.isMonotone = isMonotone
        self.t = t
        self.t0 = t0
        self.t1 = t1
        self.t2 = t2
        self.t3 = 0
        self.isZeroSlope = isZeroSlope
    }
    
    func firstInterpolatedValue(_ f1: Double, _ f2: Double, _ f3: Double) -> Double {
//        Double.catmullRomSpline(2 * f1 - f2, f1, f2, f3, t: t)
        Double.firstCatmullRomSpline(f1, f2, f3, t1: t1, t2: t2, t3: t3, t: t,
                                     isZeroSlope: isZeroSlope)
//        _interpolatedValue(nil, f1, f2, f3)
    }
    func interpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double, _ f3: Double) -> Double {
//        Double.catmullRomSpline(f0, f1, f2, f3, t: t)
        Double.catmullRomSpline(f0, f1, f2, f3, t0: t0, t1: t1, t2: t2, t3: t3, t: t)
//        _interpolatedValue(f0, f1, f2, f3)
    }
    func lastInterpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double) -> Double {
//        Double.catmullRomSpline(f0, f1, f2, 2 * f2 - f1, t: t)
        Double.lastCatmullRomSpline(f0, f1, f2, t0: t0, t1: t1, t2: t2, t: t,
                                    isZeroSlope: isZeroSlope)
//        _interpolatedValue(f0, f1, f2, nil)
    }
    private func _interpolatedValue(_ f0: Double?, _ f1: Double,
                                    _ f2: Double, _ f3: Double?) -> Double {
        if t <= 0 { return f1 }
        if t >= 1 { return f2 }
        let h1 = t2 - t1
        guard h1 > 0 else { return f1 }
        let d1 = (f2 - f1) / h1
        
        func slope(_ dPre: Double, _ dNext: Double,
                   _ hPre: Double, _ hNext: Double) -> Double {
            if dPre == 0 || dNext == 0 || dPre.sign != dNext.sign {
                return 0
            }
            let w1 = 2 * hNext + hPre, w2 = hNext + 2 * hPre
            return (w1 + w2) / (w1 / dPre + w2 / dNext)
//            if dPre * dNext <= 0 { return 0 }
//            let p = (dPre * hNext + dNext * hPre) / (hPre + hNext)
//            return dPre.signValue * min(abs(dPre), abs(dNext), abs(p) * 0.5)
        }
        func endpointSlope(h0: Double, h1: Double, d0: Double, d1: Double) -> Double {
            let m = ((2 * h0 + h1) * d0 - h0 * d1) / (h0 + h1)
            return if m * d0 <= 0 {
                0
            } else if d0 * d1 < 0 && abs(m) > abs(3 * d0) {
                3 * d0
            } else {
                m
            }
        }
        
        let m1: Double
        if let f0, t0 < t1 {
            let h0 = t1 - t0
            let d0 = (f1 - f0) / h0
            m1 = slope(d0, d1, h0, h1)
        } else if !isZeroSlope {
            if let f3, t2 < t3 {
                let h2 = t3 - t2
                m1 = endpointSlope(h0: h1, h1: h2, d0: d1, d1: (f3 - f2) / h2)
            } else {
                m1 = d1
            }
        } else {
            m1 = 0
        }
        
        let m2: Double
        if let f3, t2 < t3 {
            let h2 = t3 - t2
            let d2 = (f3 - f2) / h2
            m2 = slope(d1, d2, h1, h2)
        } else if !isZeroSlope {
            if let f0, t0 < t1 {
                let h0 = t1 - t0
                m2 = endpointSlope(h0: h0, h1: h1, d0: (f1 - f0) / h0, d1: d1)
            } else {
                m2 = d1
            }
        } else {
            m2 = 0
        }
        
        let t2 = t * t
        let t3 = t2 * t
        let h00 = 2 * t3 - 3 * t2 + 1
        let h10 = t3 - 2 * t2 + t
        let h01 = -2 * t3 + 3 * t2
        let h11 = t3 - t2
        return h00 * f1 + h10 * h1 * m1 + h01 * f2 + h11 * h1 * m2
    }
    
//    func firstInterpolatedValue(_ f1: Double, _ f2: Double, _ f3: Double) -> Double {
//        if isMonotone {
//            switch xType {
//            case .empty: return f1
//            case .lerp: return .lerp(f1, f2, t: t)
//            default: break
//            }
//            guard f1 != f2 else { return f1 }
//            
//            let s1 = (f2 - f1) * rH1, s2 = (f3 - f2) * rH2
//            let s3 = 0.5 * abs((h2 * s1 + h1 * s2) * rH1H2)
//            let signS1 = s1.signValue, signS2 = s2.signValue
//            let yPrime1 = s1
//            let yPrime2 = (signS1 + signS2) * min(abs(s1), abs(s2), s3)
//            return interpolatedValue(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2)
//        } else {
//            return Double.catmullRomSpline(2 * f1 - f2, f1, f2, f3, t: t)
//        }
//    }
//    func interpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double, _ f3: Double) -> Double {
//        if isMonotone {
//            switch xType {
//            case .empty: return f1
//            case .lerp: return .lerp(f1, f2, t: t)
//            case .first: return firstInterpolatedValue(f1, f2, f3)
//            case .last: return lastInterpolatedValue(f0, f1, f2)
//            default: break
//            }
//            guard f1 != f2 else { return f1 }
//            
//            let d0 = (f1 - f0) / h0
//            let d1 = (f2 - f1) / h1
//            let d2 = (f3 - f2) / h2
////            func slope(_ hPrev: Double, _ hNext: Double,
////                       _ dPrev: Double, _ dNext: Double) -> Double {
////                if hPrev * hNext <= 0 { return 0 }
////                let w1 = 2 * hNext + hPrev, w2 = hNext + 2 * hPrev
////                return (w1 + w2) / (w1 / dPrev + w2 / dNext)
////            }
////            let m1 = slope(h0, h1, d0, d1)
////            let m2 = slope(h1, h2, d1, d2)
//            if t <= 0 { return f1 }
//            if t >= 1 { return f2 }
//            let t2 = t * t
//            let t3 = t2 * t
//            let h00 = 2 * t3 - 3 * t2 + 1
//            let h10 = t3 - 2 * t2 + t
//            let h01 = -2 * t3 + 3 * t2
//            let h11 = t3 - t2
//            return h00 * f1 + h10 * h1 * m1 + h01 * f2 + h11 * h1 * m2
//            
//            func slope(_ dp: Double, _ dn: Double, _ hp: Double, _ hn: Double) -> Double {
//                if dp * dn <= 0 { return 0 }
//                let p = (dp * hn + dn * hp) / (hp + hn)
//                return dp.signValue * 2 * min(abs(dp), abs(dn), abs(p) * 0.5)
//            }
//            let m1 = slope(d0, d1, h0, h1)
//            let m2 = slope(d1, d2, h1, h2)
//            let a = 2 * f1 - 2 * f2 + h1 * (m1 + m2)
//            let b = -3 * f1 + 3 * f2 - h1 * (2 * m1 + m2)
//            let c = h1 * m1
//            let d = f1
//            return (((a * t + b) * t + c) * t + d)
//            
////            let s0 = (f1 - f0) * rH0
////            let s1 = (f2 - f1) * rH1, s2 = (f3 - f2) * rH2
////            let s3 = 0.5 * abs((h1 * s0 + h0 * s1) * rH0H1)
////            let s4 = 0.5 * abs((h2 * s1 + h1 * s2) * rH1H2)
////            let signS0 = s0.signValue, signS1 = s1.signValue, signS2 = s2.signValue
////            let yPrime1 = (signS0 + signS1) * min(abs(s0), abs(s1), s3)
////            let yPrime2 = (signS1 + signS2) * min(abs(s1), abs(s2), s4)
////            return interpolatedValue(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2)
//        } else {
//            return Double.catmullRomSpline(f0, f1, f2, f3, t: t)
//        }
//    }
//    func lastInterpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double) -> Double {
//        if isMonotone {
//            switch xType {
//            case .empty: return f1
//            case .lerp: return .lerp(f1, f2, t: t)
//            default: break
//            }
//            guard f1 != f2 else { return f1 }
//            
//            let s0 = (f1 - f0) * rH0, s1 = (f2 - f1) * rH1
//            let s2 = 0.5 * abs((h1 * s0 + h0 * s1) * rH0H1)
//            let signS0 = s0.signValue, signS1 = s1.signValue
//            let yPrime1 = (signS0 + signS1) * min(abs(s0), abs(s1), s2)
//            let yPrime2 = s1
//            return interpolatedValue(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2)
//        } else {
//            return Double.catmullRomSpline(f0, f1, f2, 2 * f2 - f1, t: t)
//        }
//    }
    private func interpolatedValue(f1: Double, s1: Double,
                                   yPrime1: Double, yPrime2: Double) -> Double {
        let a = (yPrime1 + yPrime2 - 2 * s1) * rH1H1
        let b = (3 * s1 - 2 * yPrime1 - yPrime2) * rH1, c = yPrime1, d = f1
        return a * xx3 + b * xx2 + c * xx1 + d
    }
    
    func integralFirstInterpolatedValue(_ f1: Double, _ f2: Double, _ f3: Double,
                                        a: Double, b: Double) -> Double {
        let s1 = (f2 - f1) * rH1, s2 = (f3 - f2) * rH2
        let s3 = 0.5 * abs((h2 * s1 + h1 * s2) * rH1H2)
        let signS1 = s1.signValue, signS2 = s2.signValue
        let yPrime1 = s1
        let yPrime2 = (signS1 + signS2) * min(abs(s1), abs(s2), s3)
        return integral(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2, a: a, b: b)
    }
    func integralInterpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double, _ f3: Double,
                                   a: Double, b: Double) -> Double {
        let s0 = (f1 - f0) * rH0
        let s1 = (f2 - f1) * rH1, s2 = (f3 - f2) * rH2
        let s3 = 0.5 * abs((h1 * s0 + h0 * s1) * rH0H1)
        let s4 = 0.5 * abs((h2 * s1 + h1 * s2) * rH1H2)
        let signS0 = s0.signValue, signS1 = s1.signValue, signS2 = s2.signValue
        let yPrime1 = (signS0 + signS1) * min(abs(s0), abs(s1), s3)
        let yPrime2 = (signS1 + signS2) * min(abs(s1), abs(s2), s4)
        return integral(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2, a: a, b: b)
    }
    func integralLastInterpolatedValue(_ f0: Double, _ f1: Double, _ f2: Double,
                                       a: Double, b: Double) -> Double {
        let s0 = (f1 - f0) * rH0, s1 = (f2 - f1) * rH1
        let s2 = 0.5 * abs((h1 * s0 + h0 * s1) * rH0H1)
        let signS0 = s0.signValue, signS1 = s1.signValue
        let yPrime1 = (signS0 + signS1) * min(abs(s0), abs(s1), s2)
        let yPrime2 = s1
        return integral(f1: f1, s1: s1, yPrime1: yPrime1, yPrime2: yPrime2, a: a, b: b)
    }
    private func integral(f1: Double, s1: Double, yPrime1: Double, yPrime2: Double,
                          a xa: Double, b xb: Double) -> Double {
        let a = (yPrime1 + yPrime2 - 2 * s1) * rH1H1
        let b = (3 * s1 - 2 * yPrime1 - yPrime2) * rH1, c = yPrime1, nd = f1
        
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
