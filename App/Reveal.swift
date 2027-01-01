import SwiftUI
import MapKit
import WalkCore
import Combine

struct Reveal: View {
    @EnvironmentObject private var session: Session
    @State private var remove = false
    let walk: Walk

    var body: some View {
        let comparison = Comparison(walk)
        PaperScreen(walk.demo ? "demoResult" : "result") {
            HStack {
                Stat("distance", km(walk.distance))
                Stat("time", duration(walk.elapsed))
                Stat("error", comparison.average.map { "\(Int($0.rounded())) m" } ?? "—")
            }
            Text(L("samples", walk.fixes.count)).hint().accessibilityIdentifier("result.samples")
            RoutePaper(walk: walk, comparison: comparison).frame(height: 235)
            HStack(spacing: 10) {
                NavigationLink(value: Page.replay(walk.id, 0)) {
                    Label(L("replay"), systemImage: "play.fill")
                }.buttonStyle(ActionStyle()).accessibilityIdentifier("result.replay")
                NavigationLink(value: Page.map(walk.id)) {
                    Label(L("map"), systemImage: "map")
                }.buttonStyle(ActionStyle(prominent: false)).accessibilityIdentifier("result.map")
            }
            if let peak = comparison.peak, comparison.candidates.contains(peak) {
                NavigationLink(value: Page.replay(walk.id, peak)) {
                    HStack {
                        Image(systemName: "scope")
                        Text(L("largest", Int(comparison.errors[peak].rounded()))).font(.subheadline.bold())
                        Spacer()
                        Text(duration(walk.fixes[peak].time.timeIntervalSince(walk.fixes[0].time)))
                            .font(.subheadline.monospacedDigit())
                        Image(systemName: "play.fill")
                    }.foregroundStyle(Palette.orange).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("result.peak")
            }
            if walk.fixes.contains(where: { $0.breakBefore }) {
                Text(L("gap")).hint()
            } else if walk.drawing.isEmpty {
                Text(L("noInk")).hint()
            } else {
                Text(L("method")).hint()
            }
            if let guess = walk.guess {
                HStack {
                    Stat("myGuess", compass(guess))
                    Stat("realDirection", compass(walk.direction))
                }.panel()
            }
            VStack(spacing: 10) {
                RouteRow("spots", "flag", L("spotCount", walk.marks.count, comparison.candidates.count), .spots(walk.id))
                Divider()
                RouteRow("card", "square.and.arrow.up", L("masked"), .card(walk.id))
            }.panel()
            VStack(alignment: .leading, spacing: 6) {
                Label(number(walk.card), systemImage: walk.completed ? "checkmark.seal.fill" : "seal")
                    .foregroundStyle(Palette.green)
                Text(mission(walk.card)).font(.headline)
                Text(walk.started.formatted(date: .abbreviated, time: .shortened)).hint()
            }.panel()
            Button(L("delete"), role: .destructive) { remove = true }.frame(minHeight: 44)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("home")) { session.path = [] }.accessibilityIdentifier("result.home")
            }
        }
        .confirmationDialog(L("deleteConfirm"), isPresented: $remove, titleVisibility: .visible) {
            Button(L("delete"), role: .destructive) { session.delete(walk.id) }
            Button(L("cancel"), role: .cancel) {}
        }
    }
}

struct TrackMap: View {
    let walk: Walk
    var cursorIndex: Int?
    private func coordinate(_ fix: Fix) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: fix.lat, longitude: fix.lon)
    }
    var body: some View {
        let sections = walk.segments
        Map {
            ForEach(sections.indices, id: \.self) { i in
                if sections[i].count >= 2 {
                    MapPolyline(coordinates: sections[i].map(coordinate))
                        .stroke(Palette.green, lineWidth: 5)
                }
            }
            Marker(L("origin"), systemImage: "circle", coordinate: coordinate(walk.fixes[0]))
                .tint(Palette.green)
            Marker(L("finish"), systemImage: "flag.fill", coordinate: coordinate(walk.fixes[walk.fixes.count - 1]))
                .tint(Palette.orange)
            ForEach(walk.marks, id: \.self) { i in
                Marker(duration(walk.fixes[i].time.timeIntervalSince(walk.fixes[0].time)),
                       systemImage: "questionmark", coordinate: coordinate(walk.fixes[i]))
                    .tint(.indigo)
            }
            if let i = cursorIndex {
                Annotation(L("seek"), coordinate: coordinate(walk.fixes[i])) {
                    Circle().fill(Palette.forest).frame(width: 20, height: 20)
                        .overlay(Circle().stroke(.white, lineWidth: 3))
                        .shadow(radius: 3)
                }
            }
        }
        .mapStyle(.standard(elevation: .flat))
        .mapControls { MapCompass(); MapScaleView() }
    }
}

struct RouteMap: View {
    let walk: Walk
    var body: some View {
        TrackMap(walk: walk)
        .navigationTitle(L("map")).navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Text(km(walk.distance)).font(.headline)
                Spacer()
                NavigationLink(value: Page.replay(walk.id, 0)) {
                    Label(L("replay"), systemImage: "play.fill").frame(minHeight: 44)
                }.accessibilityIdentifier("map.replay")
            }.padding(.horizontal, 20).background(.regularMaterial)
        }
    }
}

struct Spots: View {
    let walk: Walk
    var body: some View {
        let comparison = Comparison(walk)
        let all = Set(walk.marks + comparison.candidates).sorted()
        PaperScreen("spots") {
            Text(L("spotHelp")).hint()
            if all.isEmpty {
                Text(L("noSpots")).font(.headline)
                NavigationLink(value: Page.replay(walk.id, 0)) {
                    Text(L("replay"))
                }.buttonStyle(ActionStyle())
            }
            ForEach(all, id: \.self) { index in
                NavigationLink(value: Page.replay(walk.id, index)) {
                    HStack {
                        Image(systemName: walk.marks.contains(index) ? "flag.fill" : "sparkle.magnifyingglass")
                            .foregroundStyle(Palette.orange)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L(walk.marks.contains(index) ? "manual" : "candidate")).font(.headline)
                            if comparison.errors.indices.contains(index) {
                                Text(L("deviation", Int(comparison.errors[index].rounded()))).hint()
                            }
                        }
                        Spacer()
                        Text(duration(walk.fixes[index].time.timeIntervalSince(walk.fixes[0].time)))
                            .monospacedDigit()
                        Image(systemName: "play.fill").foregroundStyle(Palette.green)
                    }.panel()
                }.buttonStyle(.plain).accessibilityIdentifier("spot.\(index)")
            }
        }
    }
}

struct Replay: View {
    @EnvironmentObject private var session: Session
    @Environment(\.scenePhase) private var phase
    @State private var playhead: Double
    @State private var playing = false
    @State private var showMap = false
    @State private var speed = 1.0
    let walk: Walk
    private let analysis: Comparison
    private let tick = Timer.publish(every: 1.0 / 20, on: .main, in: .common).autoconnect()

    init(walk: Walk, start: Int) {
        self.walk = walk
        self.analysis = Comparison(walk)
        _playhead = State(initialValue: Double(start))
    }

    private var last: Int { walk.fixes.count - 1 }
    private var index: Int { min(last, max(0, Int(playhead))) }

    var body: some View {
        let next = min(last, index + 1)
        let t = walk.fixes[next].breakBefore ? 0.0 : playhead - Double(index)
        let cursor = analysis.actual[index].toward(analysis.actual[next], by: t)
        let jumps = Set(analysis.candidates + walk.marks).sorted()
        PaperScreen("replay") {
            if showMap {
                TrackMap(walk: walk, cursorIndex: index)
                    .frame(height: 255).clipShape(RoundedRectangle(cornerRadius: 20))
            } else {
                RoutePaper(walk: walk, comparison: analysis, cursor: cursor).frame(height: 255)
            }
            HStack {
                Text(duration(walk.fixes[index].time.timeIntervalSince(walk.fixes[0].time))).monospacedDigit()
                    .accessibilityIdentifier("replay.time")
                Spacer()
                Text("\(index + 1) / \(walk.fixes.count)").monospacedDigit()
                if analysis.errors.indices.contains(index) {
                    Text("· \(Int(analysis.errors[index].rounded())) m").foregroundStyle(Palette.orange)
                }
            }.font(.headline)
            Slider(value: $playhead, in: 0...Double(last), onEditingChanged: { _ in playing = false })
                .accessibilityLabel(L("seek"))
            HStack(spacing: 12) {
                Button {
                    if playhead >= Double(last) { playhead = 0 }
                    playing.toggle()
                } label: {
                    Label(L(playing ? "pause" : "play"), systemImage: playing ? "pause.fill" : "play.fill")
                }.buttonStyle(ActionStyle()).accessibilityIdentifier("replay.play")
                Button { speed = speed == 1 ? 2 : (speed == 2 ? 4 : 1) } label: {
                    Text("\(Int(speed))×").frame(width: 56, height: 50).background(Palette.paper, in: Capsule())
                }.accessibilityLabel(L("speed", Int(speed)))
                Button {
                    playing = false
                    session.toggleMark(walk.id, index)
                } label: {
                    Image(systemName: walk.marks.contains(index) ? "flag.fill" : "flag")
                        .frame(width: 50, height: 50).background(Palette.paper, in: Circle())
                }.foregroundStyle(Palette.orange)
                    .accessibilityLabel(L(walk.marks.contains(index) ? "unmark" : "lost"))
                    .accessibilityIdentifier("replay.mark")
            }
            Text(L("playHelp")).hint()
            if !jumps.isEmpty {
                Text(L("jump")).font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108))]) {
                    ForEach(jumps, id: \.self) { i in
                        Button {
                            playing = false
                            playhead = Double(i)
                        } label: {
                            Label(duration(walk.fixes[i].time.timeIntervalSince(walk.fixes[0].time)),
                                  systemImage: walk.marks.contains(i) ? "flag.fill" : "circle.dashed")
                                .font(.subheadline.monospacedDigit()).frame(maxWidth: .infinity, minHeight: 44)
                                .background(Palette.paper, in: Capsule())
                        }.accessibilityIdentifier("jump.\(i)")
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showMap.toggle() } label: {
                    Label(L(showMap ? "plot" : "map"), systemImage: showMap ? "scribble" : "map")
                }.accessibilityIdentifier("replay.layer")
            }
        }
        .onReceive(tick) { _ in
            guard playing else { return }
            playhead = min(Double(last), playhead + Double(last) * speed / 300)
            if playhead >= Double(last) { playing = false }
        }
        .onDisappear { playing = false }
        .onChange(of: phase) { _, newPhase in if newPhase != .active { playing = false } }
    }
}
