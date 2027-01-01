import Foundation

public struct Fix: Codable, Equatable {
    public let lat: Double
    public let lon: Double
    public let time: Date
    public let breakBefore: Bool

    public init(_ lat: Double, _ lon: Double, at time: Date, breakBefore: Bool = false) {
        self.lat = lat
        self.lon = lon
        self.time = time
        self.breakBefore = breakBefore
    }

    public func distance(to other: Fix) -> Double {
        let rad = Double.pi / 180
        let a = sin((other.lat - lat) * rad / 2)
        let b = sin((other.lon - lon) * rad / 2)
        let h = a * a + cos(lat * rad) * cos(other.lat * rad) * b * b
        return 12_742_000 * asin(sqrt(min(1, max(0, h))))
    }

    public func offset(from start: Fix) -> Dot {
        var delta = lon - start.lon
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        return Dot(delta * 111_195 * cos((lat + start.lat) * .pi / 360), (start.lat - lat) * 111_195)
    }
}

public struct Dot: Codable, Equatable {
    public let x: Double
    public let y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    public var length: Double { hypot(x, y) }
    public func minus(_ other: Dot) -> Dot { Dot(x - other.x, y - other.y) }
    public func times(_ factor: Double) -> Dot { Dot(x * factor, y * factor) }
    public func toward(_ other: Dot, by t: Double) -> Dot {
        Dot(x + (other.x - x) * t, y + (other.y - y) * t)
    }
}

public struct Walk: Identifiable, Equatable, Codable {
    public let id: UUID
    public let started: Date
    public let demo: Bool
    public let card: Int
    public var fixes = [Fix]()
    public var marks = [Int]()
    public var drawing = [Dot]()
    public var guess: Int?
    public var turn: Int?
    public var completed = false
    public var arrived = false

    public init(card: Int = 0, demo: Bool = false, started: Date = Date()) {
        self.id = UUID()
        self.started = started
        self.card = card
        self.demo = demo
    }

    public var distance: Double {
        zip(fixes, fixes.dropFirst()).reduce(0.0) { total, pair in
            total + (pair.1.breakBefore ? 0 : pair.0.distance(to: pair.1))
        }
    }

    public var elapsed: Double {
        guard let first = fixes.first, let last = fixes.last else { return 0 }
        return max(0, last.time.timeIntervalSince(first.time))
    }

    public var direction: Int? {
        guard let first = fixes.first, let last = fixes.last else { return nil }
        let p = last.offset(from: first)
        guard p.length >= 15 else { return nil }
        return (Int((atan2(p.x, -p.y) * 4 / .pi).rounded()) + 8) % 8
    }

    public mutating func mark(_ index: Int) {
        guard fixes.indices.contains(index), !marks.contains(index) else { return }
        marks.append(index)
    }

    public mutating func undoMark() { _ = marks.popLast() }

    public mutating func accept(lat: Double, lon: Double, time: Date, accuracy: Double, resume: Bool = false) {
        guard (0...35).contains(accuracy), (-90...90).contains(lat), (-180...180).contains(lon),
              time >= started, !demo, !arrived else { return }
        var gap = resume
        if let last = fixes.last {
            let dt = time.timeIntervalSince(last.time)
            let meters = last.distance(to: Fix(lat, lon, at: time))
            guard dt > 0, resume || meters >= 4 else { return }
            if dt < 30 && meters > max(45, dt * 7) { return }
            gap = gap || dt > 120 || meters > max(45, dt * 7)
        }
        fixes.append(Fix(lat, lon, at: time, breakBefore: gap && !fixes.isEmpty))
    }

    public static let sampleCount = 61
    public mutating func advance(to count: Int) {
        guard demo, count > fixes.count, !arrived else { return }
        let knots = [Dot(0,0), Dot(120,-40), Dot(240,-40), Dot(255,-185),
                     Dot(400,-245), Dot(495,-150), Dot(445,-40), Dot(570,30),
                     Dot(690,-30), Dot(695,-210), Dot(600,-340), Dot(740,-410), Dot(850,-355)]
        for i in fixes.count..<min(count, Self.sampleCount) {
            let j = min(i / 5, knots.count - 2)
            let p = knots[j].toward(knots[j + 1], by: Double(i - j * 5) / 5)
            fixes.append(Fix(35.673 - p.y / 111195, 139.748 + p.x / 90337,
                             at: started.addingTimeInterval(Double(i) * 20)))
        }
    }

    public var segments: [[Fix]] {
        var result = [[Fix]]()
        for point in fixes {
            if result.isEmpty || point.breakBefore { result.append([]) }
            result[result.count - 1].append(point)
        }
        return result
    }

    public func redacted(radius: Double = 200) -> [[Dot]] {
        guard let start = fixes.first, let finish = fixes.last else { return [] }
        var runs = [[Dot]]()
        var open = false
        for (a,b) in zip(fixes, fixes.dropFirst()) {
            func near(_ center: Fix) -> Bool {
                let p = a.offset(from: center)
                let q = b.offset(from: center)
                let v = q.minus(p)
                let t = min(1, max(0, -(p.x * v.x + p.y * v.y) / max(0.000001, v.x * v.x + v.y * v.y)))
                return p.toward(q, by: t).length <= radius
            }
            if b.breakBefore || near(start) || near(finish) {
                open = false
                continue
            }
            if !open { runs.append([a.offset(from: start)]) }
            runs[runs.count - 1].append(b.offset(from: start))
            open = true
        }
        return runs
    }
}
