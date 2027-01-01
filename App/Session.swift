import SwiftUI
import CoreLocation
import WalkCore

enum Page: Hashable {
    case tracking, sketch, history, missions, titles, storage
    case result(UUID), replay(UUID, Int), spots(UUID), card(UUID), map(UUID)
}

final class Tracker: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var requested = false
    var incoming: (([CLLocation]) -> Void)?
    var status: ((String) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .fitness
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
    }

    func start() {
        requested = true
        check()
    }

    private func check() {
        guard requested else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            status?("waiting")
            manager.allowsBackgroundLocationUpdates = true
            manager.startUpdatingLocation()
        default:
            status?("denied")
        }
    }

    func stop() {
        requested = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        check()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if requested { incoming?(locations) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if requested { status?((error as? CLError)?.code == .denied ? "denied" : "weak") }
    }
}

@MainActor
final class Session: ObservableObject {
    @Published var path = [Page]()
    @Published private(set) var archive = Archive()
    @Published private(set) var draft: Walk?
    @Published var signal = "waiting"
    @Published var issue: String?
    @Published private(set) var locked = false
    private let tracker = Tracker()
    private var resumed = false
    private let directory: URL
    private var libraryURL: URL { directory.appendingPathComponent("walks.json") }
    private var draftURL: URL { directory.appendingPathComponent("current.json") }

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var name = "BlindWalk"
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-BlindWalkScreenshots") {
            let args = ProcessInfo.processInfo.arguments
            var token = UUID()
            if let i = args.firstIndex(of: "-TestJournal"), args.indices.contains(i + 1),
               let known = UUID(uuidString: args[i + 1]) { token = known }
            name = "UITest-" + token.uuidString
        }
        #endif
        directory = base.appendingPathComponent(name, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var local = directory
            var options = URLResourceValues()
            options.isExcludedFromBackup = true
            try local.setResourceValues(options)
            if FileManager.default.fileExists(atPath: libraryURL.path) {
                archive = try Archive.restore(Data(contentsOf: libraryURL))
            }
            if FileManager.default.fileExists(atPath: draftURL.path) {
                let old = try JSONDecoder().decode(Walk.self, from: Data(contentsOf: draftURL))
                guard old.isValid else { throw ArchiveError.invalid }
                if walk(old.id) == nil { draft = old }
            }
        } catch {
            locked = true
            issue = "readFailed"
        }
        tracker.incoming = { [weak self] locations in self?.add(locations) }
        tracker.status = { [weak self] message in self?.signal = message }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-BlindWalkScreenshots"),
           ProcessInfo.processInfo.arguments.contains("-LongFixture") {
            var walk = Walk(started: Date(timeIntervalSince1970: 1_750_000_000))
            for i in 0...3600 {
                let x = Double(i)
                walk.fixes.append(Fix(35.68 + sin(x / 130) * 0.002, 139.7 + x * 0.000016,
                                      at: walk.started.addingTimeInterval(x)))
                if i > 0 && i % 300 == 0 { walk.mark(i) }
            }
            walk.arrived = true
            save(Archive(walks: [walk]))
        }
        #endif
    }

    func walk(_ id: UUID) -> Walk? { archive.walks.first { $0.id == id } }

    @discardableResult private func save(_ updated: Archive) -> Bool {
        guard !locked else { issue = "readFailed"; return false }
        do {
            try updated.encoded().write(to: libraryURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            archive = updated
            return true
        } catch { issue = "writeFailed"; return false }
    }

    func persistDraft() {
        guard let draft, !locked else { return }
        do {
            try JSONEncoder().encode(draft).write(to: draftURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch { issue = "writeFailed" }
    }

    func restore(_ replacement: Archive) -> Bool {
        guard draft == nil else { issue = "finishFirst"; return false }
        if locked {
            let folder = directory.appendingPathComponent("Recovery-" + UUID().uuidString, isDirectory: true)
            let files = FileManager.default
            do {
                let bytes = try replacement.encoded()
                _ = try Archive.restore(bytes)
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                if files.fileExists(atPath: libraryURL.path) {
                    try files.copyItem(at: libraryURL, to: folder.appendingPathComponent("walks.json"))
                }
                if files.fileExists(atPath: draftURL.path) {
                    try files.moveItem(at: draftURL, to: folder.appendingPathComponent("current.json"))
                }
                try bytes.write(to: libraryURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                archive = replacement
                locked = false
                return true
            } catch {
                let preserved = folder.appendingPathComponent("current.json")
                if files.fileExists(atPath: preserved.path), !files.fileExists(atPath: draftURL.path) {
                    try? files.moveItem(at: preserved, to: draftURL)
                }
                issue = "writeFailed"
                return false
            }
        }
        return save(replacement)
    }

    func choose(_ card: Int) {
        var next = archive
        next.selected = card
        if save(next) { path = [] }
    }

    func start(demo: Bool) {
        guard !locked else { issue = "readFailed"; return }
        if draft != nil { resume(); return }
        var route = Walk(card: archive.selected, demo: demo,
                         started: demo ? Date().addingTimeInterval(-1200) : Date())
        if demo { route.advance(to: 16) }
        draft = route
        resumed = false
        persistDraft()
        path = [.tracking]
        if !demo { signal = "waiting"; tracker.start() }
    }

    func useExample() {
        guard let draft, draft.fixes.count < 2, !draft.demo else { return }
        discard()
        if self.draft == nil { start(demo: true) }
    }

    func resume() {
        guard let draft else { return }
        if draft.arrived { path = [.sketch]; return }
        path = [.tracking]
        if !draft.demo {
            resumed = !draft.fixes.isEmpty
            signal = "waiting"
            tracker.start()
        }
    }

    private func add(_ locations: [CLLocation]) {
        guard var walk = draft, !walk.demo, !walk.arrived else { return }
        let before = walk.fixes.count
        for point in locations {
            let n = walk.fixes.count
            walk.accept(lat: point.coordinate.latitude, lon: point.coordinate.longitude,
                        time: point.timestamp, accuracy: point.horizontalAccuracy, resume: resumed)
            if walk.fixes.count > n { resumed = false }
        }
        if walk.fixes.count > before {
            signal = "gps"
            draft = walk
            persistDraft()
        } else if let a = locations.last?.horizontalAccuracy, a > 35 || a < 0 {
            signal = "weak"
        }
    }

    func edit(_ change: (inout Walk) -> Void) {
        guard var walk = draft else { return }
        change(&walk)
        draft = walk
        persistDraft()
    }

    func arrive() {
        guard let walk = draft, walk.fixes.count >= 2 else { return }
        tracker.stop()
        edit { route in
            if route.demo { route.advance(to: Walk.sampleCount) }
            route.arrived = true
        }
        path = [.sketch]
    }

    func continueWalk() {
        edit { $0.arrived = false }
        resume()
    }

    func finish() {
        guard let walk = draft, walk.arrived, walk.isValid else { return }
        var next = archive
        next.walks.insert(walk, at: 0)
        if save(next) {
            draft = nil
            clearDraft()
            path = [.result(walk.id)]
        }
    }

    func toggleMark(_ id: UUID, _ index: Int) {
        var next = archive
        guard let k = next.walks.firstIndex(where: { $0.id == id }) else { return }
        if let i = next.walks[k].marks.firstIndex(of: index) {
            next.walks[k].marks.remove(at: i)
        } else { next.walks[k].mark(index) }
        save(next)
    }

    func delete(_ id: UUID) {
        var next = archive
        next.walks.removeAll { $0.id == id }
        if save(next) { path = [] }
    }

    private func clearDraft() {
        if FileManager.default.fileExists(atPath: draftURL.path) {
            do { try FileManager.default.removeItem(at: draftURL) }
            catch { issue = "writeFailed"; return }
        }
        draft = nil
    }

    func discard() {
        tracker.stop()
        clearDraft()
        path = []
    }
}
