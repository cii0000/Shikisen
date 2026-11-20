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

import struct Foundation.UUID

typealias UUColor = UU<Color>
extension UU: Serializable where Value == Color {}
extension UU: Protobuf where Value == Color {
    typealias PB = PBUUColor
    init(_ pb: PBUUColor) throws {
        let value = try Color(pb.value)
        let id = try UUID(pb.id)
        self.init(value, id: id)
    }
    var pb: PBUUColor {
        .with {
            $0.value = value.pb
            $0.id = id.pb
        }
    }
}

struct Bloom: Hashable {
    var polygon = Polygon()
}
extension Bloom {
    init(points: [Point]) {
        polygon = Polygon(points: points)
    }
}
extension Bloom: Protobuf {
    init(_ pb: PBBloom) throws {
        polygon = try .init(pb.polygon)
    }
    var pb: PBBloom {
        .with {
            $0.polygon = polygon.pb
        }
    }
}
extension Bloom: AppliableTransform {
    static func * (lhs: Self, rhs: Transform) -> Self {
        .init(polygon: lhs.polygon * rhs)
    }
}
extension Bloom: Interpolatable {
    static func linear(_ f0: Self, _ f1: Self, t: Double) -> Self {
        .init(polygon: .linear(f0.polygon, f1.polygon, t: t))
    }
    static func firstSpline(_ f1: Self, _ f2: Self, _ f3: Self, t: Double) -> Self {
        .init(polygon: .firstSpline(f1.polygon, f2.polygon, f3.polygon, t: t))
    }
    static func spline(_ f0: Self, _ f1: Self, _ f2: Self, _ f3: Self, t: Double) -> Self {
        .init(polygon: .spline(f0.polygon, f1.polygon, f2.polygon, f3.polygon, t: t))
    }
    static func lastSpline(_ f0: Self, _ f1: Self, _ f2: Self, t: Double) -> Self {
        .init(polygon: .lastSpline(f0.polygon, f1.polygon, f2.polygon, t: t))
    }
}

struct Plane: Hashable {
    var topolygon = Topolygon(), uuColor = UU(Color()), bloom: Bloom?
}
extension Plane: Protobuf {
    init(_ pb: PBPlane) throws {
        if let topolygon = try? Topolygon(pb.topolygon), !topolygon.isEmpty {
            self.topolygon = topolygon
        } else {
            let polygon = try Polygon(pb.polygon)
            topolygon = Topolygon(polygon: polygon, holePolygons: [])
        }
        
        uuColor = (try? UUColor(pb.uuColor)) ?? UU(Color())
        bloom = pb.hasBloom ? try? .init(pb.bloom) : nil
    }
    var pb: PBPlane {
        .with {
            if topolygon.holePolygons.isEmpty {
                $0.polygon = topolygon.polygon.pb
            } else {
                $0.topolygon = topolygon.pb
            }
            $0.uuColor = uuColor.pb
            if let bloom {
                $0.bloom = bloom.pb
            }
        }
    }
}
extension Plane: AppliableTransform {
    static func * (lhs: Plane, rhs: Transform) -> Plane {
        Plane(topolygon: lhs.topolygon * rhs, uuColor: lhs.uuColor,
              bloom: lhs.bloom != nil ? lhs.bloom! * rhs : nil)
    }
}
extension Plane {
    static func linear(_ f0: Self, _ f1: Self, t: Double) -> Self {
        .init(topolygon: .init(polygon: .linear(f0.topolygon.polygon, f1.topolygon.polygon, t: t),
                               holePolygons: .linear(f0.topolygon.holePolygons, f1.topolygon.holePolygons, t: t)),
              uuColor: .linear(f0.uuColor, f1.uuColor, t: t),
              bloom: Bloom?.linear(f0.bloom, f1.bloom, t: t))
    }
}
extension Plane {
    var path: Path {
        Path(topolygon)
    }
    var isEmpty: Bool {
        topolygon.isEmpty
    }
    var bounds: Rect? {
        topolygon.bounds
    }
    var pointCentroid: Point? {
        topolygon.pointCentroid
    }
    
    var bloomNode: Node? {
        guard let bloom else { return nil }
        let path = path
        guard let b = path.bounds, let bb = bloom.polygon.bounds else { return nil }
        
        let r = (min(bb.width - b.width, bb.height - b.height) / 2)
            .clipped(min: 0, max: 10000)
        let nb = b.outset(by: r)
        guard let image = CPUNode(path: path, fillType: .color(uuColor.value))
            .image(in: nb, to: nb.size, isLinearFloat: true, backgroundColor: .empty, .sRGB),
              let blurImage = image.blur(r: r),
              let texture = try? Texture(image: blurImage) else { return nil }
        
        return Node(path: Path(nb), fillType: .texture(texture), blendType: .add)
    }
    var bloomCPUNode: CPUNode? {
        guard let bloom else { return nil }
        let path = path
        guard let b = path.bounds, let bb = bloom.polygon.bounds else { return nil }
        
        let r = (min(bb.width - b.width, bb.height - b.height) / 2)
            .clipped(min: 0, max: 10000)
        let nb = b.outset(by: r)
        guard let image = CPUNode(path: path, fillType: .color(uuColor.value))
            .image(in: nb, to: nb.size, isLinearFloat: true, backgroundColor: .empty, .sRGB),
              let blurImgae = image.blur(r: r) else { return nil }
        
        return .init(path: Path(nb), fillType: .image(blurImgae), blendType: .add)
    }
}
extension Array where Element == Plane {
    var bounds: Rect? {
        var rect = Rect?.none
        for element in self {
            rect = rect + element.bounds
        }
        return rect
    }
}
