import SwiftUI
import WalkCore

struct History: View {
    @EnvironmentObject private var session: Session
    var body: some View {
        let walks = session.archive.walks
        let actual = walks.filter { !$0.demo }
        PaperScreen("history") {
            if walks.isEmpty {
                Image(systemName: "map").font(.largeTitle).foregroundStyle(Palette.green)
                Text(L("emptyHistory")).font(.title2.bold())
                Text(L("try")).hint()
                ExampleButton()
            } else {
                HStack {
                    Stat("realWalks", String(actual.count))
                    Stat("total", km(actual.reduce(0.0) { $0 + $1.distance }))
                }.panel()
                LazyVStack(spacing: 12) {
                    ForEach(walks) { walk in
                        NavigationLink(value: Page.result(walk.id)) {
                            HStack(spacing: 16) {
                                TraceDrawing(routes: walk.segments.map { group in
                                    group.map { $0.offset(from: walk.fixes[0]) }
                                }).frame(width: 76, height: 76).background(GridPaper())
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(walk.demo ? L("demoMode") : walk.started.formatted(date: .abbreviated, time: .shortened))
                                        .font(.subheadline).foregroundStyle(Palette.green)
                                    Text(km(walk.distance) + "  ·  " + duration(walk.elapsed))
                                        .font(.headline.monospacedDigit()).minimumScaleFactor(0.7)
                                    Text(number(walk.card) + "  ·  " + L("marked", walk.marks.count)).hint()
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption)
                            }.panel()
                        }.buttonStyle(.plain).accessibilityIdentifier("history.row")
                    }
                }
            }
        }
    }
}

struct Missions: View {
    @EnvironmentObject private var session: Session
    @State private var group = 0
    var body: some View {
        let selected = session.archive.selected
        let done = Set(session.archive.walks.filter { $0.completed && !$0.demo }.map(\.card))
        PaperScreen("choose") {
            HStack {
                Text(L("deck", done.count)).font(.headline)
                Spacer()
                Button {
                    let choices = (0..<Archive.cards).filter { $0 != selected && !done.contains($0) }
                    session.choose(choices.randomElement() ?? (selected + 1) % Archive.cards)
                } label: { Label(L("shuffle"), systemImage: "shuffle").frame(minHeight: 44) }
            }
            Picker(L("type"), selection: $group) {
                ForEach(0..<3, id: \.self) { i in Text(L("group.\(i)")).tag(i) }
            }.pickerStyle(.segmented)
            Text(L("deckHelp")).hint()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 12)], spacing: 12) {
                ForEach((group * 10)..<(group * 10 + 10), id: \.self) { index in
                    Button { session.choose(index) } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(number(index)).font(.headline.monospacedDigit())
                                Spacer()
                                if done.contains(index) {
                                    Image(systemName: "checkmark.seal.fill").accessibilityLabel(L("doneMission"))
                                }
                                if selected == index { Text(L("selected")).font(.caption.bold()) }
                                Image(systemName: "arrow.up.right")
                            }.foregroundStyle(Palette.green)
                            Text(mission(index)).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }.frame(minHeight: 91, alignment: .top).panel()
                    }.buttonStyle(.plain).accessibilityIdentifier("mission.\(index)")
                }
            }
        }.onAppear { group = selected / 10 }
    }
}

struct Titles: View {
    @EnvironmentObject private var session: Session
    private let icons = ["figure.walk", "safari", "flag", "pencil.and.outline", "mountain.2", "star"]
    var body: some View {
        let earned = session.archive.earned
        PaperScreen("titles") {
            Text(L("achieved", earned.filter { $0 }.count)).font(.title2.bold())
                .accessibilityIdentifier("titles.progress")
            Text(L("onlyReal")).hint()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 12)], spacing: 12) {
                ForEach(icons.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: icons[i]).font(.title2)
                                .frame(width: 48, height: 48)
                                .background(earned[i] ? Palette.lime : Palette.base, in: Circle())
                                .foregroundStyle(earned[i] ? Palette.forest : Palette.muted)
                            Spacer()
                            Image(systemName: earned[i] ? "checkmark.seal.fill" : "lock")
                                .foregroundStyle(Palette.green)
                                .accessibilityLabel(L(earned[i] ? "earned" : "locked"))
                        }
                        Text(L("title.\(i)")).font(.headline)
                        Text(L("rule.\(i)")).hint()
                    }.frame(minHeight: 132, alignment: .top).panel()
                }
            }
            if session.archive.walks.isEmpty { ExampleButton() }
        }
    }
}
