import SwiftUI
import WalkCore

func L(_ key: String, _ args: CVarArg...) -> String {
    let format = NSLocalizedString(key, comment: "")
    return args.isEmpty ? format : String(format: format, locale: Locale.current, arguments: args)
}

func km(_ meters: Double) -> String { String(format: "%.2f km", meters / 1000) }
func duration(_ seconds: Double) -> String {
    let s = Int(max(0, seconds))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s/3600, s/60%60, s%60)
                     : String(format: "%02d:%02d", s/60, s%60)
}
func mission(_ index: Int) -> String { L("task.\(index)") }
func number(_ index: Int) -> String { String(format: "Nº %02d", index + 1) }
func compass(_ index: Int?) -> String {
    guard let index else { return L("nearStart") }
    return L("dir.\(index)")
}

enum Palette {
    static func tone(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
    static let base = tone(0xF5F3EB, 0x101C1B)
    static let paper = tone(0xFFFEFA, 0x1B2D2B)
    static let green = tone(0x126052, 0x8DE5C3)
    static let text = tone(0x132F2C, 0xF5F3EB)
    static let muted = tone(0x506662, 0xBAD1CB)
    static let orange = tone(0xAB411F, 0xFFA077)
    static let forest = Color(red: 0.045, green: 0.235, blue: 0.205)
    static let lime = Color(red: 0.85, green: 0.955, blue: 0.63)
}

struct PaperScreen<Content: View>: View {
    let title: String
    let content: Content

    init(_ key: String, @ViewBuilder content: () -> Content) {
        self.title = L(key)
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .frame(maxWidth: .infinity)
        }
        .background(Palette.base.ignoresSafeArea())
        .foregroundStyle(Palette.text)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.base, for: .navigationBar)
    }
}

struct ActionStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 10)
            .foregroundStyle(prominent ? Palette.base : Palette.green)
            .background(prominent ? Palette.green : Palette.paper, in: RoundedRectangle(cornerRadius: 16))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

extension View {
    func panel() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
    }

    func hint() -> some View {
        font(.subheadline).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
    }
}

struct Stat: View {
    let label: String
    let value: String
    init(_ label: String, _ value: String) { self.label = L(label); self.value = value }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(Palette.muted)
            Text(value).font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct RouteRow: View {
    let key: String
    let icon: String
    let detail: String
    let page: Page
    init(_ key: String, _ icon: String, _ detail: String, _ page: Page) {
        self.key = key; self.icon = icon; self.detail = detail; self.page = page
    }
    var body: some View {
        NavigationLink(value: page) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3).frame(width: 28).foregroundStyle(Palette.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(key)).font(.headline)
                    if !detail.isEmpty { Text(detail).hint() }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Palette.muted)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("go." + key)
    }
}

struct GridPaper: View {
    var body: some View {
        Canvas { context, size in
            for x in stride(from: CGFloat(12), to: size.width, by: 20) {
                for y in stride(from: CGFloat(12), to: size.height, by: 20) {
                    let dot = CGRect(x: x, y: y, width: 1.8, height: 1.8)
                    context.fill(Path(ellipseIn: dot), with: .color(Palette.muted.opacity(0.28)))
                }
            }
        }.accessibilityHidden(true)
    }
}

struct ExampleButton: View {
    @EnvironmentObject private var session: Session
    var body: some View {
        Button { session.start(demo: true) } label: {
            Label(L(session.draft == nil ? "demo" : "resume"), systemImage: "play.circle")
        }.buttonStyle(ActionStyle(prominent: false)).accessibilityIdentifier("home.demo")
    }
}
