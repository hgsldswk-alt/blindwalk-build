import Foundation

public struct Comparison {
    public let actual: [Dot]
    public let estimated: [Dot]
    public let errors: [Double]
    public let candidates: [Int]
    public let average: Double?
    public let peak: Int?

    public init(_ walk: Walk) {
        let origin = walk.fixes.first
        let route = walk.fixes.compactMap { fix in origin.map { fix.offset(from: $0) } }
        actual = route
        let sketch = Self.aligned(walk.drawing, to: route)
        estimated = sketch
        let lengths = Self.cumulative(route)
        let ink = Self.cumulative(sketch)
        guard let total = lengths.last, total > 0, let drawn = ink.last, drawn > 0,
              !walk.fixes.contains(where: { $0.breakBefore }) else {
            errors = []; candidates = []; average = nil; peak = nil
            return
        }
        var j = 1
        var offsets = [Double]()
        var area = 0.0
        for i in route.indices {
            let target = lengths[i] / total * drawn
            while j + 1 < ink.count && ink[j] < target { j += 1 }
            let t = (target - ink[j-1]) / max(0.000001, ink[j] - ink[j-1])
            let projected = sketch[j-1].toward(sketch[j], by: t)
            let error = route[i].minus(projected).length
            if i > 0 { area += (offsets[i-1] + error) / 2 * (lengths[i] - lengths[i-1]) }
            offsets.append(error)
        }
        errors = offsets
        average = area / total
        peak = offsets.indices.max(by: { offsets[$0] < offsets[$1] })
        candidates = Self.lostPoints(errors: offsets, lengths: lengths)
    }

    private static func aligned(_ line: [Dot], to route: [Dot]) -> [Dot] {
        guard let start = line.first, let reach = route.map(\.length).max(), reach > 0 else { return [] }
        let shifted = line.map { $0.minus(start) }
        guard let radius = shifted.map(\.length).max(), radius > 0.001 else { return [] }
        return shifted.map { $0.times(reach / radius) }
    }

    private static func cumulative(_ path: [Dot]) -> [Double] {
        guard !path.isEmpty else { return [] }
        var result = [0.0]
        var total = 0.0
        for (a,b) in zip(path, path.dropFirst()) {
            total += b.minus(a).length
            result.append(total)
        }
        return result
    }

    public static func lostPoints(errors: [Double], lengths: [Double]) -> [Int] {
        guard errors.count == lengths.count, errors.count > 1, let total = lengths.last else { return [] }
        let threshold = max(35.0, total * 0.06)
        var peaks = [Int]()
        for i in 1..<errors.count {
            guard errors[i] >= threshold, errors[i] > errors[i - 1],
                  i + 1 == errors.count || errors[i] >= errors[i + 1] else { continue }
            peaks.append(i)
        }
        var chosen = [Int]()
        for i in peaks.sorted(by: { errors[$0] > errors[$1] }) {
            if chosen.allSatisfy({ abs(lengths[$0] - lengths[i]) >= 80 }) {
                chosen.append(i)
                if chosen.count == 5 { break }
            }
        }
        return chosen.sorted()
    }
}
