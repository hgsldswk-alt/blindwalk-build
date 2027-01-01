import SwiftUI
import WalkCore

@main
struct BlindWalkApp: App {
    @StateObject private var session = Session()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $session.path) {
                Home()
                    .navigationDestination(for: Page.self) { page in
                        switch page {
                        case .tracking:
                            if let walk = session.draft { Recording(walk: walk) }
                        case .sketch:
                            if let walk = session.draft { Sketch(walk: walk) }
                        case .history: History()
                        case .missions: Missions()
                        case .titles: Titles()
                        case .storage: Storage()
                        case .result(let id):
                            if let walk = session.walk(id) { Reveal(walk: walk) }
                        case .spots(let id):
                            if let walk = session.walk(id) { Spots(walk: walk) }
                        case .replay(let id, let index):
                            if let walk = session.walk(id) { Replay(walk: walk, start: index) }
                        case .card(let id):
                            if let walk = session.walk(id) { AdventureCard(walk: walk) }
                        case .map(let id):
                            if let walk = session.walk(id) { RouteMap(walk: walk) }
                        }
                    }
            }
            .environmentObject(session)
            .tint(Palette.green)
            .alert(L("notice"), isPresented: Binding(get: { session.issue != nil }, set: { if !$0 { session.issue = nil } })) {
                Button(L("ok")) { session.issue = nil }
            } message: { Text(L(session.issue ?? "notice")) }
            .onChange(of: phase) { _, newPhase in
                if newPhase == .background { session.persistDraft() }
            }
        }
    }
}
