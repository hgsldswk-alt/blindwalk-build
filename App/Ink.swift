import SwiftUI
import WalkCore

struct Sketch: View {
    @EnvironmentObject private var session: Session
    @State private var current = [Dot]()
    let walk: Walk

    var body: some View {
        VStack(spacing: 12) {
            Text(L("drawHelp")).font(.subheadline).frame(maxWidth: 620, alignment: .leading)
            GeometryReader { geometry in
                let side = max(1, min(geometry.size.width, geometry.size.height))
                let line = current.isEmpty ? walk.drawing : current
                ZStack(alignment: .topLeading) {
                    Palette.paper
                    GridPaper()
                    Label(L("north"), systemImage: "arrow.up").font(.caption.bold())
                        .foregroundStyle(Palette.muted).padding(14)
                    Path { p in
                        for (i, point) in line.enumerated() {
                            let xy = CGPoint(x: CGFloat(point.x) * side, y: CGFloat(point.y) * side)
                            if i == 0 { p.move(to: xy) } else { p.addLine(to: xy) }
                        }
                    }.stroke(Palette.orange, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    if let start = line.first {
                        Circle().fill(Palette.green).frame(width: 13, height: 13)
                            .position(x: CGFloat(start.x) * side, y: CGFloat(start.y) * side)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "hand.draw").font(.largeTitle)
                            Text(L("emptyInk")).font(.callout)
                        }.foregroundStyle(Palette.muted).frame(width: side, height: side)
                    }
                }
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let dot = Dot(Double(min(1, max(0, value.location.x / side))),
                                      Double(min(1, max(0, value.location.y / side))))
                        if current.count < 4096 && (current.last?.minus(dot).length ?? 1) > 0.003 {
                            current.append(dot)
                        }
                    }
                    .onEnded { _ in
                        if current.count > 1 { session.edit { $0.drawing = current } }
                        current = []
                    })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("sketch")).accessibilityIdentifier("ink.pad")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack {
                Button(L("continue")) { session.continueWalk() }.frame(minHeight: 44)
                Spacer()
                Button { session.edit { $0.drawing = [] } } label: {
                    Label(L("clear"), systemImage: "arrow.counterclockwise").frame(minHeight: 44)
                }.disabled(walk.drawing.isEmpty).accessibilityIdentifier("ink.clear")
            }
            Button { session.finish() } label: {
                Label(L(walk.drawing.isEmpty ? "skip" : "reveal"), systemImage: "square.stack.3d.up")
            }.buttonStyle(ActionStyle()).accessibilityIdentifier("ink.reveal")
        }
        .frame(maxWidth: 720).padding(18).frame(maxWidth: .infinity)
        .background(Palette.base.ignoresSafeArea()).foregroundStyle(Palette.text)
        .navigationBarBackButtonHidden()
        .navigationTitle(L("sketch")).navigationBarTitleDisplayMode(.inline)
    }
}

struct TraceDrawing: View {
    let routes: [[Dot]]
    var memory: [Dot] = []
    var flags: [Dot] = []
    var cursor: Dot?
    var ink: Color = Palette.green
    var accent: Color = Palette.orange

    var body: some View {
        Canvas { context, size in
            let all = routes.flatMap { $0 } + memory
            guard let left = all.map(\.x).min(), let right = all.map(\.x).max(),
                  let top = all.map(\.y).min(), let bottom = all.map(\.y).max() else { return }
            let inset = min(20.0, Double(min(size.width, size.height)) * 0.15)
            let scale = min((Double(size.width) - 2 * inset) / max(1, right - left),
                            (Double(size.height) - 2 * inset) / max(1, bottom - top))
            func project(_ point: Dot) -> CGPoint {
                CGPoint(x: size.width / 2 + CGFloat((point.x - (left + right) / 2) * scale),
                        y: size.height / 2 + CGFloat((point.y - (top + bottom) / 2) * scale))
            }
            func trail(_ line: [Dot]) -> Path {
                var p = Path()
                for (n, dot) in line.enumerated() {
                    if n == 0 { p.move(to: project(dot)) } else { p.addLine(to: project(dot)) }
                }
                return p
            }
            func circle(_ dot: Dot, _ radius: CGFloat) -> Path {
                let center = project(dot)
                return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                              width: radius * 2, height: radius * 2))
            }
            for line in routes {
                context.stroke(trail(line), with: .color(ink),
                               style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                if line.count == 1, let only = line.first {
                    context.fill(circle(only, 2.5), with: .color(ink))
                }
            }
            context.stroke(trail(memory), with: .color(accent),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [6, 7]))
            if let start = routes.first?.first {
                context.fill(circle(start, 7), with: .color(ink))
                context.fill(circle(start, 3.5), with: .color(.white))
            }
            if let end = routes.last?.last { context.fill(circle(end, 7), with: .color(ink)) }
            for flag in flags {
                context.fill(circle(flag, 7), with: .color(.white))
                context.fill(circle(flag, 5), with: .color(accent))
            }
            if let cursor {
                context.fill(circle(cursor, 17), with: .color(ink.opacity(0.25)))
                context.fill(circle(cursor, 10), with: .color(.white))
                context.fill(circle(cursor, 7), with: .color(ink))
            }
        }
    }
}

struct RoutePaper: View {
    let walk: Walk
    let comparison: Comparison
    var cursor: Dot?
    var showMemory = true

    var body: some View {
        let origin = walk.fixes[0]
        let routes = walk.segments.map { segment in segment.map { $0.offset(from: origin) } }
        let flags = walk.marks.map { comparison.actual[$0] }
        VStack(spacing: 10) {
            HStack {
                Label(L("actual"), systemImage: "line.diagonal").foregroundStyle(Palette.green)
                if showMemory && !comparison.estimated.isEmpty {
                    Text("┄ " + L("memory")).foregroundStyle(Palette.orange)
                }
                Spacer()
                Text("↑ " + L("north")).foregroundStyle(Palette.muted)
            }.font(.caption.bold())
            TraceDrawing(routes: routes, memory: showMemory ? comparison.estimated : [],
                         flags: flags, cursor: cursor)
                .background(GridPaper())
                .accessibilityLabel(L("plot"))
        }.panel()
    }
}
