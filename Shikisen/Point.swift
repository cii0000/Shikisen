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

struct IntPoint: Hashable {
    var x, y: Int
    
    init() {
        x = 0
        y = 0
    }
    init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }
}
extension IntPoint: Protobuf {
    init(_ pb: PBIntPoint) throws {
        x = .init(pb.x)
        y = .init(pb.y)
    }
    var pb: PBIntPoint {
        .with {
            $0.x = .init(x)
            $0.y = .init(y)
        }
    }
}
extension Array where Element == IntPoint {
    init(_ pb: PBIntPointArray) throws {
        self = try pb.value.map { try .init($0) }
    }
    var pb: PBIntPointArray {
        .with { $0.value = map { $0.pb } }
    }
}
extension IntPoint {
    func cross(_ other: IntPoint) -> Int {
        x * other.y - y * other.x
    }
    static func + (lhs: IntPoint, rhs: IntPoint) -> IntPoint {
        IntPoint(lhs.x + rhs.x, lhs.y + rhs.y)
    }
    static func - (lhs: IntPoint, rhs: IntPoint) -> IntPoint {
        IntPoint(lhs.x - rhs.x, lhs.y - rhs.y)
    }
    func distanceSquared(_ other: IntPoint) -> Int {
        let x = self.x - other.x, y = self.y - other.y
        return x * x + y * y
    }
    static func orientation<T: BidirectionalCollection>(from points: T) -> CircularOrientation? where T.Element == Self {
        guard var p0 = points.last else { return nil }
        var area = 0
        for p1 in points {
            area += p0.cross(p1)
            p0 = p1
        }
        return if area > 0 {
            .counterClockwise
        } else if area < 0 {
            .clockwise
        } else {
            nil
        }
    }
}

struct PolarPoint {
    var r = 0.0, theta = 0.0
}
extension PolarPoint {
    init(_ r: Double, _ theta: Double) {
        self.r = r
        self.theta = theta
    }
    var rectangular: Point {
        r * Point(.cos(theta), .sin(theta))
    }
}

typealias Float3 = SIMD3<Float>
typealias Float4 = SIMD4<Float>
typealias Double4 = SIMD4<Double>
typealias Double3 = SIMD3<Double>
typealias Double2 = SIMD2<Double>
typealias Point = SIMD2<Double>
typealias Point3 = SIMD3<Double>

extension SIMD2: Serializable where Scalar == Double {}

extension Point: Protobuf {
    init(_ pb: PBPoint) throws {
        self.init(try pb.x.notNaN(), try pb.y.notNaN())
    }
    var pb: PBPoint {
        .with {
            $0.x = x
            $0.y = y
        }
    }
}
extension RandomAccessCollection where Element == Point {
    func mean(_ nextPartialResult: (Element) throws -> Point)
    rethrows -> Point? {
        isEmpty ? nil :
        (try reduce(.zero) { $0 + (try nextPartialResult($1)) })
        / self.count
    }
}
extension RandomAccessCollection where Element == Point {
    func mean() -> Element? {
        isEmpty ? nil :
        reduce(.zero, +) / self.count
    }
}
extension Point {
    static func / (lhs: Self, rhs: Int) -> Self {
        let di = Double(rhs)
        return .init(lhs.x / di, lhs.y / di)
    }
}
extension Point: @retroactive AdditiveArithmetic {
    public static let zero = Self.init()
}
extension Point: AppliableTransform {
    static func * (lhs: Self, rhs: Transform) -> Self {
        .init(lhs.normalizedDouble3 * rhs)
    }
}
extension Point: DistanceCalculable {
    func distance(_ other: Self) -> Double {
        (other - self).length()
    }
    func distanceSquared(_ other: Self) -> Double {
        (other - self).lengthSquared()
    }
}
extension Point: Lerpable {
    func mid(_ other: Self) -> Self {
        (self + other) / 2
    }
    static func lerp(_ f0: Self, _ f1: Self, t: Double) -> Self {
        f0 * (1 - t) + f1 * t
    }
}
extension Point: Interpolatable {
    static func catmullRomSpline(_ f0: Self, _ f1: Self, _ f2: Self, _ f3: Self,
                                 alpha: Double = 0.5, t: Double) -> Self {
        if alpha == 0 {
            let a = -f0 + 3 * f1 - 3 * f2 + f3
            let b = 2 * f0 - 5 * f1 + 4 * f2 - f3
            let c = -f0 + f2
            let d = 2 * f1
            return (a * (t * t * t) + b * (t * t) + c * t + d) * 0.5
        } else {
            let t0 = 0.0
            let t1 = t0 + f0.distance(f1) ** alpha
            let t2 = t1 + f1.distance(f2) ** alpha
            let t3 = t2 + f2.distance(f3) ** alpha
            let u = t1 + t * (t2 - t1)
            let a1 = Self.lerp(f0, f1, t: t0 == t1 ? 0 : (u - t0) / (t1 - t0))
            let a2 = Self.lerp(f1, f2, t: t1 == t2 ? 0 : (u - t1) / (t2 - t1))
            let a3 = Self.lerp(f2, f3, t: t2 == t3 ? 0 : (u - t2) / (t3 - t2))
            let b1 = Self.lerp(a1, a2, t: t0 == t2 ? 0 : (u - t0) / (t2 - t0))
            let b2 = Self.lerp(a2, a3, t: t1 == t3 ? 0 : (u - t1) / (t3 - t1))
            return .lerp(b1, b2, t: t1 == t2 ? 0 : (u - t1) / (t2 - t1))
        }
    }
    
    static func firstSpline(_ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self {
        if s.isMonotone {
            .init(.firstSpline(f1.x, f2.x, f3.x, s),
                  .firstSpline(f1.y, f2.y, f3.y, s))
        } else {
            spline(2 * f1 - f2, f1, f2, f3, s)
        }
    }
    static func spline(_ f0: Self, _ f1: Self, _ f2: Self, _ f3: Self, _ s: Spline) -> Self {
        if s.isMonotone {
            .init(.spline(f0.x, f1.x, f2.x, f3.x, s),
                  .spline(f0.y, f1.y, f2.y, f3.y, s))
        } else {
            catmullRomSpline(f0, f1, f2, f3, t: s.t)
//             Point3.catmullRomSpline(Point3(f0.x, f0.y, s.t0 * 512),
//                                     Point3(f1.x, f1.y, s.t1 * 512),
//                                     Point3(f2.x, f2.y, s.t2 * 512),
//                                     Point3(f3.x, f3.y, s.t3 * 512), t: s.t).with2
        }
    }
    static func lastSpline(_ f0: Self, _ f1: Self, _ f2: Self, _ s: Spline) -> Self {
        if s.isMonotone {
            .init(.lastSpline(f0.x, f1.x, f2.x, s),
                  .lastSpline(f0.y, f1.y, f2.y, s))
        } else {
            spline(f0, f1, f2, 2 * f2 - f1, s)
        }
    }
}
extension Point {
    init(_ x: Int, _ y: Int) {
        self.init(Double(x), Double(y))
    }
    init(_ v: IntPoint) {
        self.init(Double(v.x), Double(v.y))
    }
    init(_ double3: Double3) {
        self.init(double3.x, double3.y)
    }
    init(distance r: Double, angle: Double) {
        self.init(r * .cos(angle), r * .sin(angle))
    }
    init(unitWithAngle angle: Double) {
        self.init(.cos(angle), .sin(angle))
    }
    init(_ size: Size) {
        self.init(size.width, size.height)
    }
    
    var normalizedDouble3: Double3 { Double3(x, y, 1) }
    var normalizedDouble4: Double4 { Double4(x, y, 0, 1) }
    var normalizedFloat4: Float4 { Float4(Float(x), Float(y), 0, 1) }
    
    var polar: PolarPoint {
        PolarPoint(length(), angle())
    }
    var isEmpty: Bool {
        x == 0 && y == 0
    }
    func isApproximatelyEqual(_ other: Point,
                              tolerance: Double = .ulpOfOne) -> Bool {
        x.isApproximatelyEqual(other.x, tolerance: tolerance)
            && y.isApproximatelyEqual(other.y, tolerance: tolerance)
    }
    func angle() -> Double {
        .atan2(y: y, x: x)
    }
    func angle(_ other: Point) -> Double {
        (other - self).angle()
    }
    func length() -> Double {
        .sqrt((self * self).sum())
    }
    func lengthSquared() -> Double {
        (self * self).sum()
    }
    func dot(_ other: Point) -> Double {
        (self * other).sum()
    }
    func cross(_ other: Point) -> Double {
        x * other.y - y * other.x
    }
    func perpendicularDeltaPoint(withDistance distance: Double) -> Point {
        if self == Point() {
            return Point(distance, 0)
        } else {
            let r = distance / length()
            return r * Point(-y, x)
        }
    }
    func movedWith(distance: Double, angle: Double) -> Point {
        self + distance * Point(.cos(angle), .sin(angle))
    }
    func movedRoundedWith(distance: Double, angle: Double) -> Point {
        if angle.isApproximatelyEqual(.pi)
            || angle.isApproximatelyEqual(-.pi) {
            
            return Point(x - distance, y)
        } else if angle.isApproximatelyEqual(.pi / 2)
                    || angle.isApproximatelyEqual(-.pi * 3 / 2) {
            return Point(x, y + distance)
        } else if angle.isApproximatelyEqual(-.pi / 2)
                    || angle.isApproximatelyEqual(.pi * 3 / 2) {
            return Point(x, y - distance)
        } else if angle.isApproximatelyEqual(0)
                    || angle.isApproximatelyEqual(.pi2)
                    || angle.isApproximatelyEqual(-.pi2) {
            return Point(x + distance, y)
        } else {
            return self + distance * Point(.cos(angle), .sin(angle))
        }
    }
    static func ccw(_ p0: Point, _ p1: Point, _ p2: Point) -> Double {
        (p1 - p0).cross(p2 - p1)
    }
    static func differenceAngle(_ p0: Point, _ p1: Point,
                                _ p2: Point) -> Double {
        differenceAngle(p1 - p0, p2 - p1)
    }
    
    /// Result: -pi ... pi
    static func differenceAngle(_ a: Point, _ b: Point) -> Double {
        .atan2(y: a.cross(b), x: a.dot(b))
    }
    static func isConvex(_ p0: Point, _ p1: Point, _ p2: Point) -> Bool {
        (p2.y - p0.y) * (p1.x - p0.x) - (p2.x - p0.x) * (p1.y - p0.y) > 0
    }
    func isBelow(_ other: Point) -> Bool {
        y < other.y || (y == other.y && x < other.x)
    }
    func inverted() -> Point {
        Point(y, x)
    }
    
    mutating func round(_ rule: FloatingPointRoundingRule
                            = .toNearestOrAwayFromZero) {
        self = rounded(rule)
    }
    func rounded(_ rule: FloatingPointRoundingRule
                    = .toNearestOrAwayFromZero) -> Point {
        Point(x.rounded(rule), y.rounded(rule))
    }
    mutating func round(decimalPlaces: Int) {
        self = Point(x.rounded(decimalPlaces: decimalPlaces),
                     y.rounded(decimalPlaces: decimalPlaces))
    }
    func rounded(decimalPlaces: Int) -> Point {
        Point(x.rounded(decimalPlaces: decimalPlaces),
              y.rounded(decimalPlaces: decimalPlaces))
    }
    func interval(scale: Double) -> Point {
        Point(x.interval(scale: scale),
              y.interval(scale: scale))
    }
    
    var isInteger: Bool {
        length().isInteger
    }
    static func isUpLeft(_ p0: Point, _ p1: Point) -> Bool {
        p0.y == p1.y ? p0.x < p1.x : p0.y > p1.y
    }
    
    static func < (lhs: Point, rhs: Point) -> Bool {
        lhs.y == rhs.y ? lhs.x < rhs.x : lhs.y < rhs.y
    }
    
    static func ** (lhs: Point, rhs: Double) -> Point {
        Point(lhs.x ** rhs, lhs.y ** rhs)
    }
    
    static func step(_ ps: [Point], t: Double) -> Double {
        if t <= ps.first!.x {
            return ps.first!.y
        } else if t >= ps.last!.x {
            return ps.last!.y
        } else {
            for i in 1 ..< ps.count {
                guard ps[i - 1].x < ps[i].x else { continue }
                if t < ps[i].x {
                    return ps[i - 1].y
                }
            }
            return ps.last!.y
        }
    }
    static func lerp(_ ps: [Point], t: Double) -> Double {
        if t <= ps.first!.x {
            return ps.first!.y
        } else if t >= ps.last!.x {
            return ps.last!.y
        } else {
            for i in 1 ..< ps.count {
                guard ps[i - 1].x < ps[i].x else { continue }
                if t < ps[i].x {
                    let t = (t - ps[i - 1].x) / (ps[i].x - ps[i - 1].x)
                    return Double.lerp(ps[i - 1].y, ps[i].y, t: t)
                }
            }
            return ps.last!.y
        }
    }
    
    func notInfiniteAndNAN() throws -> Point {
        if x.isNaN || x.isInfinite || y.isNaN || y.isInfinite {
            throw ProtobufError()
        } else {
            return self
        }
    }
    func notInfinite() throws -> Point {
        if x.isInfinite || y.isInfinite {
            throw ProtobufError()
        } else {
            return self
        }
    }
}
extension Collection where Element == Point {
    var bounds: Rect? {
        guard let fp = first else { return nil }
        var aabb = AABB(fp)
        for p in self {
            aabb += p
        }
        return aabb.rect
    }
}
extension Sequence where Element == Point {
    static func circle(centerPosition cp: Point = Point(),
                       radius r: Double = 50,
                       firstAngle: Double = .pi / 2,
                       count: Int) -> [Point] {
        var angle = firstAngle, theta = .pi2 / Double(count)
        return (0 ..< count).map { _ in
            let p = cp.movedWith(distance: r, angle: angle)
            angle += theta
            return p
        }
    }
    func nearestIndex(at p: Point) -> Int? {
        var minDS = Double.infinity, minI: Int?
        for (i, op) in enumerated() {
            let ds = op.distanceSquared(p)
            if ds < minDS {
                minDS = ds
                minI = i
            }
        }
        return minI
    }
    func nearestIndex(at p: Point, maxDistance: Double) -> Int {
        var minDS = Double.infinity, minI = 0
        let maxDS = maxDistance * maxDistance
        for (i, op) in enumerated() {
            let ds = op.distanceSquared(p)
            if ds < maxDS && ds < minDS {
                minDS = ds
                minI = i
            }
        }
        return minI
    }
}

extension Point3: DistanceCalculable {
    func length() -> Double {
        .sqrt((self * self).sum())
    }
    func lengthSquared() -> Double {
        (self * self).sum()
    }
    func distance(_ other: Self) -> Double {
        (other - self).length()
    }
    func distanceSquared(_ other: Self) -> Double {
        (other - self).lengthSquared()
    }
}
extension Point3: Lerpable {
    func mid(_ other: Self) -> Self {
        (self + other) / 2
    }
    static func lerp(_ f0: Self, _ f1: Self, t: Double) -> Self {
        f0 * (1 - t) + f1 * t
    }
}
extension Point3 {
    var with2: Point {
        .init(x, y)
    }
    static func catmullRomSpline(_ f0: Self, _ f1: Self, _ f2: Self, _ f3: Self,
                                 alpha: Double = 0.5, t: Double) -> Self {
        if alpha == 0 {
            let a = -f0 + 3 * f1 - 3 * f2 + f3
            let b = 2 * f0 - 5 * f1 + 4 * f2 - f3
            let c = -f0 + f2
            let d = 2 * f1
            return (a * (t * t * t) + b * (t * t) + c * t + d) * 0.5
        } else {
            let t0 = 0.0
            let t1 = t0 + f0.distance(f1) ** alpha
            let t2 = t1 + f1.distance(f2) ** alpha
            let t3 = t2 + f2.distance(f3) ** alpha
            let u = t1 + t * (t2 - t1)
            let a1 = Self.lerp(f0, f1, t: t0 == t1 ? 0 : (u - t0) / (t1 - t0))
            let a2 = Self.lerp(f1, f2, t: t1 == t2 ? 0 : (u - t1) / (t2 - t1))
            let a3 = Self.lerp(f2, f3, t: t2 == t3 ? 0 : (u - t2) / (t3 - t2))
            let b1 = Self.lerp(a1, a2, t: t0 == t2 ? 0 : (u - t0) / (t2 - t0))
            let b2 = Self.lerp(a2, a3, t: t1 == t3 ? 0 : (u - t1) / (t3 - t1))
            return .lerp(b1, b2, t: t1 == t2 ? 0 : (u - t1) / (t2 - t1))
        }
    }
}

enum CrossDirection: Int8, Hashable {
    case left, straight, right
    init(_ v: Double) {
        if v > 0 {
            self = .left
        } else if v < 0 {
            self = .right
        } else {
            self = .straight
        }
    }
    var reversed: CrossDirection {
        switch self {
        case .left: .right
        case .straight: .straight
        case .right: .left
        }
    }
}
