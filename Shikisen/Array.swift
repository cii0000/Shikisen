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

enum FirstOrLast: String {
    case first, last
}
extension FirstOrLast {
    var reversed: Self {
        switch self {
        case .first: .last
        case .last: .first
        }
    }
}
extension Array {
    var removedFirst: [Element] {
        var array = self
        _ = array.removeFirst()
        return array
    }
    var removedLast: [Element] {
        var array = self
        _ = array.removeLast()
        return array
    }
    
    static func insertableIs(from idxs: [Int]) -> [Int] {
        idxs.enumerated().map { $0.element + $0.offset }
    }
    
    mutating func remove(at indexes: [Int]) {
        for i in indexes.reversed() {
            remove(at: i)
        }
    }
    mutating func insert(_ ivs: [IndexValue<Element>]) {
        for iv in ivs {
            insert(iv.value, at: iv.index)
        }
    }
    mutating func replace(_ ivs: [IndexValue<Element>]) {
        for iv in ivs {
            self[iv.index] = iv.value
        }
    }
    subscript(firstOrLast: FirstOrLast) -> Element {
        get {
            switch firstOrLast {
            case .first: self[0]
            case .last: self[count - 1]
            }
        }
        set {
            switch firstOrLast {
            case .first: self[0] = newValue
            case .last: self[count - 1] = newValue
            }
        }
    }
    subscript(indexes: [Int]) -> [Element] {
        var ns = [Element]()
        ns.reserveCapacity(indexes.count)
        for i in indexes {
            ns.append(self[i])
        }
        return ns
    }
    
    init(optional: Element?) {
        if let v = optional {
            self = [v]
        } else {
            self = []
        }
    }
}
extension RangeReplaceableCollection where Element: Equatable {
    static func - (lhs: Self, rhs: Self) -> Self {
        var lhs = lhs
        for element in rhs {
            if let i = lhs.firstIndex(of: element) {
                lhs.remove(at: i)
            }
        }
        return lhs
    }
}

struct ArrayDiff<T: Equatable> {
    var replaces: [IndexValue<T>]
    var removes: [Int]
    var inserts: [IndexValue<T>]
    
    /// O(fromArray * tiArray)
    init(from fromArray: [T], to toArray: [T]) {
        if fromArray.isEmpty {
            replaces = []
            removes = []
            self.inserts = toArray.enumerated().map { .init(value: $0.element,
                                                             index: $0.offset) }
            return
        }
        if toArray.isEmpty {
            replaces = []
            removes = Array(0 ..< fromArray.count)
            self.inserts = []
            return
        }
        let m = fromArray.count, n = toArray.count
        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        for i in 0 ... m { dp[i][0] = 1 }
        for j in 0 ... n { dp[0][j] = j }
        
        for i in 1 ... m {
            for j in 1 ... n {
                if fromArray[i - 1] == toArray[j - 1] {
                    dp[i][j] = dp[i - 1][j - 1]
                } else {
                    dp[i][j] = min(dp[i - 1][j - 1] + 1,
                                   dp[i - 1][j] + 1,
                                   dp[i][j - 1] + 1)
                }
            }
        }
        
        var replaces = [IndexValue<T>]()
        var removes = [Int]()
        var inserts = [IndexValue<T>]()
        var i = m, j = n
        while i > 0 || j > 0 {
            if i > 0, j > 0, fromArray[i - 1] == toArray[j - 1],
               dp[i][j] == dp[i - 1][j - 1] {
                i -= 1
                j -= 1
                continue
            }
            if i > 0, j > 0, dp[i][j] == dp[i - 1][j - 1] + 1 {
                replaces.append(.init(value: toArray[j - 1], index: j - 1))
                i -= 1
                j -= 1
                continue
            }
            if i > 0, dp[i][j] == dp[i - 1][j] + 1 {
                removes.append(i - 1)
                i -= 1
                continue
            }
            if j > 0, dp[i][j] == dp[i][j - 1] + 1 {
                inserts.append(.init(value: toArray[j - 1], index: j - 1))
                j -= 1
                continue
            }
        }
        
        self.replaces = replaces.sorted { $0.index < $1.index }
        self.inserts = inserts.sorted { $0.index < $1.index }
        self.removes = removes.sorted()
    }
}

struct WeakElement<Element: AnyObject> {
    weak var element: Element?
}
extension WeakElement: Equatable where Element: Equatable {}
extension WeakElement: Hashable where Element: Hashable {}

extension Sequence {
    func sum<Result>(_ nextPartialResult: (Element) throws -> Result)
    rethrows -> Result where Result: AdditiveArithmetic {
        try reduce(Result.zero) { $0 + (try nextPartialResult($1)) }
    }
}
extension Sequence where Element: AdditiveArithmetic {
    func sum() -> Element {
        reduce(.zero, +)
    }
}
extension RandomAccessCollection {
    func mean<Result>(_ nextPartialResult: (Element) throws -> Result)
    rethrows -> Result? where Result: FloatingPoint {
        isEmpty ? nil :
        (try reduce(Result.zero) { $0 + (try nextPartialResult($1)) })
        / Result(self.count)
    }
}
extension RandomAccessCollection where Element: FloatingPoint {
    func mean() -> Element? {
        isEmpty ? nil :
        reduce(.zero, +) / Element(self.count)
    }
    func median() -> Element {
        let v = self.sorted()
        return if v.count % 2 == 1 {
            v[(v.count - 1) / 2]
        } else {
            (v[(v.count / 2 - 1)] + v[v.count / 2]) / 2
        }
    }
}

struct Stack<Element> {
    private(set) var elements = [Element]()
}
extension Stack {
    init(minimumCapacity: Int) {
        elements.reserveCapacity(minimumCapacity)
    }
    mutating func push(_ e: Element) {
        elements.append(e)
    }
    mutating func pop() -> Element? {
        elements.popLast()
    }
    var isEmpty: Bool {
        elements.isEmpty
    }
    mutating func removeAll() {
        elements.removeAll()
    }
}

extension Array {
    init(capacity: Int) {
        self.init()
        reserveCapacity(capacity)
    }
    func maxValue<V: Comparable>(_ handler: (Element) -> (V)) -> V? {
        if let firstE = first {
            var maxV = handler(firstE)
            for i in 1 ..< count {
                let v = handler(self[i])
                if v > maxV {
                    maxV = v
                }
            }
            return maxV
        } else {
            return nil
        }
    }
    func minValue<V: Comparable>(_ handler: (Element) -> (V)) -> V? {
        if let firstE = first {
            var minV = handler(firstE)
            for i in 1 ..< count {
                let v = handler(self[i])
                if v < minV {
                    minV = v
                }
            }
            return minV
        } else {
            return nil
        }
    }
}

extension Sequence {
    func minValue<V: Comparable>(by handler: (Element) throws -> V) rethrows -> V? {
        var minV: V?
        for e in self {
            let v = try handler(e)
            if let aMinV = minV {
                if v < aMinV {
                    minV = v
                }
            } else {
                minV = v
            }
        }
        return minV
    }
    func maxValue<V: Comparable>(by handler: (Element) throws -> V) rethrows -> V? {
        var minV: V?
        for e in self {
            let v = try handler(e)
            if let aMinV = minV {
                if v > aMinV {
                    minV = v
                }
            } else {
                minV = v
            }
        }
        return minV
    }
    func min<V: Comparable>(by handler: (Element) throws -> V) rethrows -> Element? {
        var minV: V?, minE: Element?
        for e in self {
            let v = try handler(e)
            if let aMinV = minV {
                if v < aMinV {
                    minV = v
                    minE = e
                }
            } else {
                minV = v
                minE = e
            }
        }
        return minE
    }
    func max<V: Comparable>(by handler: (Element) throws -> V) rethrows -> Element? {
        var maxV: V?, maxE: Element?
        for e in self {
            let v = try handler(e)
            if let aMaxV = maxV {
                if v > aMaxV {
                    maxV = v
                    maxE = e
                }
            } else {
                maxV = v
                maxE = e
            }
        }
        return maxE
    }
}

extension Array {
    func loop(fromLoop li: Int) -> ArraySlice<Element> {
        loop(from: li.loop(start: 0, end: count))
    }
    func loop(from i: Int) -> ArraySlice<Element> {
        self[i...] + self[..<i]
    }
    func loop(where predicate: (Self.Element) throws -> Bool) rethrows -> ArraySlice<Element> {
        if let i = try firstIndex(where: predicate) {
            self[i...] + self[..<i]
        } else {
            self[0...]
        }
    }
    func loopExtended(count nCount: Int) -> Self {
        if count == nCount {
            return self
        } else if count > nCount {
            return Array(self[..<nCount])
        } else {
            var ns = Self(capacity: nCount), i = 0
            for _ in 0 ..< nCount {
                ns.append(self[i])
                i = i + 1 < count ? i + 1 : 0
            }
            return ns
        }
    }
}

extension Dictionary where Value: Hashable {
    func swap() -> [Value: Key] {
        reduce(into: .init()) { $0[$1.value] = $1.key }
    }
}

extension Dictionary where Value: RangeReplaceableCollection {
    mutating func append(_ element: Value.Element, forKey key: Key) {
        if self[key] != nil {
            self[key]!.append(element)
        } else {
            self[key] = Value([element])
        }
    }
    mutating func append(_ elements: [Value.Element], forKey key: Key) {
        if self[key] != nil {
            self[key]! += elements
        } else {
            self[key] = Value(elements)
        }
    }
}

extension Dictionary {
    mutating func insert<T: Hashable>(_ element: T, forKey key: Key) where Value == Set<T> {
        if self[key] != nil {
            self[key]!.insert(element)
        } else {
            self[key] = Value([element])
        }
    }
}
