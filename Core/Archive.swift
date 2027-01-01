import Foundation

public enum ArchiveError: Error { case invalid }

public struct Archive: Codable, Equatable {
    public let version: Int
    public var walks: [Walk]
    public var selected: Int
    public static let maxBytes = 64 * 1024 * 1024
    public static let cards = 30

    public init(walks: [Walk] = [], selected: Int = 0) {
        version = 1
        self.walks = walks
        self.selected = selected
    }

    public static func restore(_ data: Data) throws -> Archive {
        guard data.count <= maxBytes else { throw ArchiveError.invalid }
        let book = try JSONDecoder().decode(Archive.self, from: data)
        guard book.version == 1, (0..<cards).contains(book.selected),
              Set(book.walks.map(\.id)).count == book.walks.count,
              book.walks.allSatisfy({ $0.isValid && $0.arrived && $0.fixes.count >= 2 })
        else { throw ArchiveError.invalid }
        return book
    }

    public func encoded() throws -> Data {
        let bytes = try JSONEncoder().encode(self)
        guard bytes.count <= Self.maxBytes else { throw ArchiveError.invalid }
        return bytes
    }

    public var earned: [Bool] {
        let real = walks.filter { !$0.demo }
        return [!real.isEmpty, real.contains { $0.direction != nil && $0.direction == $0.guess },
                real.contains { !$0.marks.isEmpty }, real.contains { !$0.drawing.isEmpty },
                real.contains { $0.distance >= 3000 },
                Set(real.filter(\.completed).map(\.card)).count >= 5]
    }
}

public extension Walk {
    var isValid: Bool {
        guard (0..<Archive.cards).contains(card), (guess.map { (0..<8).contains($0) } ?? true),
              (turn.map { (0..<3).contains($0) } ?? true),
              abs(started.timeIntervalSinceReferenceDate) < 1.0e11,
              drawing.count <= 4096, drawing.allSatisfy({ (0...1).contains($0.x) && (0...1).contains($0.y) }),
              !demo || fixes.count <= Self.sampleCount,
              Set(marks).count == marks.count, marks.allSatisfy({ fixes.indices.contains($0) }),
              !arrived || fixes.count >= 2 else { return false }
        var previous: Date?
        for point in fixes {
            guard (-90...90).contains(point.lat), (-180...180).contains(point.lon),
                  point.time >= started, abs(point.time.timeIntervalSinceReferenceDate) < 1.0e11 else { return false }
            if let previous, point.time <= previous { return false }
            previous = point.time
        }
        return true
    }
}
