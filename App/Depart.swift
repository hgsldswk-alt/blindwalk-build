import SwiftUI
import WalkCore

struct Home: View {
    @EnvironmentObject private var session: Session
    private var archive: Archive { session.archive }
    private var index: Int { archive.selected }

    var body: some View {
        PaperScreen("app") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(number(index), systemImage: "safari").font(.headline.monospacedDigit())
                    Spacer()
                    Text(L("challenge")).font(.caption.weight(.bold))
                }.foregroundStyle(Palette.lime)
                Text(L("headline")).font(.system(.title, design: .rounded, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(mission(index)).font(.body).fixedSize(horizontal: false, vertical: true)
                if session.draft == nil {
                    NavigationLink(value: Page.missions) {
                        HStack {
                            Text(L("choose")).font(.subheadline.bold())
                            Image(systemName: "arrow.right")
                        }.frame(minHeight: 44)
                    }.foregroundStyle(Palette.lime).accessibilityIdentifier("go.missions")
                }
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .background(alignment: .topTrailing) {
                ZStack(alignment: .topTrailing) {
                    Palette.forest
                    Image(systemName: "location.north.circle").font(.system(size: 175, weight: .ultraLight))
                        .rotationEffect(.degrees(35)).foregroundStyle(Palette.lime.opacity(0.10)).offset(x: 30, y: -38)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 26))
            VStack(spacing: 10) {
                Button { session.start(demo: false) } label: {
                    Label(L(session.draft == nil ? "start" : "resume"), systemImage: "figure.walk")
                }.buttonStyle(ActionStyle()).accessibilityIdentifier("home.start")
                if session.draft == nil { ExampleButton() }
                Text(L(session.draft == nil ? "safety" : "recovered")).hint()
            }.disabled(session.locked)
            VStack(spacing: 12) {
                RouteRow("history", "clock.arrow.circlepath", L("count", archive.walks.count), .history)
                Divider()
                RouteRow("titles", "seal", L("achieved", archive.earned.filter { $0 }.count), .titles)
                Divider()
                RouteRow("storage", "externaldrive", L("device"), .storage)
            }.panel()
            Text(L("privacy")).hint()
        }
    }
}

struct Recording: View {
    @EnvironmentObject private var session: Session
    @State private var cancel = false
    @State private var switchToSample = false
    let walk: Walk

    var body: some View {
        PaperScreen(walk.demo ? "demoMode" : "walking") {
            HStack {
                Image(systemName: walk.demo ? "figure.walk" : "location.fill")
                Text(L(walk.demo ? "sim" : session.signal)).font(.subheadline.bold())
            }.foregroundStyle(Palette.green)
            HStack {
                Stat("distance", km(walk.distance))
                Stat("time", duration(walk.elapsed))
            }.panel()
            Text(L("safety")).font(.headline)
            if walk.fixes.count < 2 {
                if !walk.fixes.isEmpty { Text(L("needMore")).hint() }
                Button {
                    if walk.fixes.isEmpty { session.useExample() } else { switchToSample = true }
                } label: { Text(L("demo")) }
                    .buttonStyle(ActionStyle(prominent: false)).accessibilityIdentifier("fallback")
                    .confirmationDialog(L("replacePoint"), isPresented: $switchToSample, titleVisibility: .visible) {
                        Button(L("demo"), role: .destructive) { session.useExample() }
                        Button(L("cancel"), role: .cancel) {}
                    }
            }
            HStack {
                Button {
                    session.edit { route in route.mark(route.fixes.count - 1) }
                } label: { Label(L("lost"), systemImage: "flag.fill") }
                    .buttonStyle(ActionStyle(prominent: false))
                    .disabled(walk.fixes.isEmpty || walk.marks.contains(walk.fixes.count - 1))
                    .accessibilityIdentifier("walk.mark")
                if !walk.marks.isEmpty {
                    Button { session.edit { $0.undoMark() } } label: {
                        Image(systemName: "arrow.uturn.backward").frame(width: 50, height: 50)
                            .background(Palette.paper, in: Circle())
                    }.accessibilityLabel(L("undo")).accessibilityIdentifier("walk.undo")
                }
            }
            Text(L("marked", walk.marks.count)).hint().accessibilityIdentifier("walk.count")
            if walk.demo {
                Button { session.edit { $0.advance(to: $0.fixes.count + 10) } } label: {
                    Label(L("advance"), systemImage: "forward.end")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.disabled(walk.fixes.count == Walk.sampleCount).accessibilityIdentifier("walk.advance")
            }
            VStack(alignment: .leading, spacing: 12) {
                Text(number(walk.card)).font(.caption.monospacedDigit().bold()).foregroundStyle(Palette.green)
                Text(mission(walk.card)).font(.headline)
                Toggle(L("doneMission"), isOn: Binding(get: { walk.completed },
                                                       set: { flag in session.edit { $0.completed = flag } }))
                Divider()
                Text(L("guess")).font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(0..<8, id: \.self) { n in
                        Button { session.edit { $0.guess = n } } label: {
                            Text(compass(n)).font(.subheadline.bold()).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(walk.guess == n ? Palette.base : Palette.text)
                                .background(walk.guess == n ? Palette.green : Palette.base,
                                            in: RoundedRectangle(cornerRadius: 10))
                        }.accessibilityIdentifier("guess.\(n)")
                    }
                }
                Button {
                    session.edit { $0.turn = Int.random(in: 0..<3) }
                } label: {
                    Label(L("roll"), systemImage: "die.face.3").frame(minHeight: 44)
                    Spacer()
                    if let turn = walk.turn { Text(L("turn.\(turn)")).bold() }
                }.accessibilityIdentifier("walk.roll")
                Text(L("ignore")).hint()
            }.panel()
        }
        .safeAreaInset(edge: .bottom) {
            Button { session.arrive() } label: {
                Label(L("arrived"), systemImage: "pencil.tip")
            }.buttonStyle(ActionStyle()).frame(maxWidth: 720).padding(14)
                .background(Palette.base).disabled(walk.fixes.count < 2)
                .accessibilityIdentifier("walk.arrive")
        }
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { cancel = true } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel(L("discard")).accessibilityIdentifier("walk.discard")
            }
        }
        .confirmationDialog(L("discardConfirm"), isPresented: $cancel, titleVisibility: .visible) {
            Button(L("discard"), role: .destructive) { session.discard() }
            Button(L("cancel"), role: .cancel) {}
        }
    }
}
