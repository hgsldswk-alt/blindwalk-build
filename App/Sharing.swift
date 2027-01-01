import SwiftUI
import WalkCore
import UniformTypeIdentifiers

private struct Postcard: View {
    let walk: Walk
    let runs: [[Dot]]
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(L("app"), systemImage: "safari")
                Spacer()
                Text(number(walk.card))
            }.font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(Palette.lime)
            Text(walk.demo ? L("demoMode") : L("card"))
                .font(.system(size: 30, weight: .bold, design: .rounded))
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.08))
                if runs.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "lock.shield").font(.largeTitle)
                        Text(L("short")).multilineTextAlignment(.center).padding(.horizontal, 20)
                    }
                } else {
                    TraceDrawing(routes: runs, ink: Palette.lime).padding(8)
                }
            }.frame(height: 200)
            HStack {
                Text(km(walk.distance))
                Spacer()
                Text(duration(walk.elapsed))
            }.font(.system(size: 25, weight: .bold, design: .rounded)).monospacedDigit()
            Text(mission(walk.card)).font(.system(size: 16, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            Text(L("marked", walk.marks.count)).font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.lime)
            Divider().overlay(Color.white.opacity(0.4))
            Label(L("masked"), systemImage: "lock.fill").font(.system(size: 12))
        }
        .padding(24).frame(width: 360, alignment: .leading).foregroundStyle(.white)
        .background(Palette.forest)
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .medium)
    }
}

struct AdventureCard: View {
    @State private var preview: UIImage?
    @State private var failed = false
    let walk: Walk

    @MainActor private func render() {
        let renderer = ImageRenderer(content: Postcard(walk: walk, runs: walk.redacted()))
        renderer.scale = 3
        renderer.isOpaque = true
        preview = renderer.uiImage
        failed = preview == nil
    }

    var body: some View {
        PaperScreen("card") {
            if let preview {
                Image(uiImage: preview).resizable().scaledToFit()
                    .frame(maxWidth: 360).clipShape(RoundedRectangle(cornerRadius: 18))
                    .frame(maxWidth: .infinity).accessibilityLabel(L("card"))
                    .accessibilityIdentifier("card.image")
            } else if failed {
                Button(L("retry")) { render() }.buttonStyle(ActionStyle())
            } else { ProgressView() }
            Text(L("maskHelp")).hint()
        }
        .safeAreaInset(edge: .bottom) {
            if let preview {
                let image = Image(uiImage: preview)
                ShareLink(item: image, preview: SharePreview(L("card"), image: image)) {
                    Label(L("share"), systemImage: "square.and.arrow.up")
                }.buttonStyle(ActionStyle()).frame(maxWidth: 720).padding(14)
                    .background(Palette.base).accessibilityIdentifier("card.share")
            }
        }
        .onAppear { render() }
    }
}

struct Backup: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var bytes: Data
    init(_ archive: Archive) throws { bytes = try archive.encoded() }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw ArchiveError.invalid }
        _ = try Archive.restore(data)
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

struct Storage: View {
    @EnvironmentObject private var session: Session
    @State private var file: Backup?
    @State private var exporting = false
    @State private var importing = false
    @State private var confirm = false
    @State private var pending: Archive?
    @State private var message = ""

    private func inspect(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard let size, size <= Archive.maxBytes else { throw ArchiveError.invalid }
        pending = try Archive.restore(Data(contentsOf: url, options: .mappedIfSafe))
        confirm = true
    }

    var body: some View {
        PaperScreen("storage") {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "externaldrive.badge.checkmark").font(.largeTitle).foregroundStyle(Palette.green)
                Text(session.locked ? L("repair") : L("count", session.archive.walks.count)).font(.title2.bold())
                Text(L("backupHelp")).hint()
            }.panel()
            Button {
                do {
                    file = try Backup(session.archive)
                    exporting = true
                } catch { message = L("writeFailed") }
            } label: {
                Label(L("export"), systemImage: "square.and.arrow.up")
            }.buttonStyle(ActionStyle()).disabled(session.locked).accessibilityIdentifier("backup.export")
            Button { importing = true } label: {
                Label(L("restore"), systemImage: "square.and.arrow.down")
            }.buttonStyle(ActionStyle(prominent: false))
                .disabled(session.draft != nil).accessibilityIdentifier("backup.restore")
            if session.draft != nil { Text(L("finishFirst")).hint() }
            if !message.isEmpty { Text(message).font(.headline).foregroundStyle(Palette.green) }
            Divider()
            Text(L("privacy")).hint()
            Text(L("mapPrivacy")).hint()
        }
        .fileExporter(isPresented: $exporting, document: file, contentType: .json,
                      defaultFilename: "BlindWalk-backup") { result in
            switch result {
            case .success: message = L("exported")
            case .failure: message = L("writeFailed")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do { try inspect(result.get()) }
            catch { pending = nil; message = L("badFile") }
        }
        .confirmationDialog(session.locked ? L("repairConfirm", pending?.walks.count ?? 0) :
                            L("replace", pending?.walks.count ?? 0, session.archive.walks.count),
                            isPresented: $confirm, titleVisibility: .visible) {
            Button(L("replaceNow"), role: .destructive) {
                if let pending, session.restore(pending) { message = L("restored") }
                pending = nil
            }
            Button(L("cancel"), role: .cancel) { pending = nil }
        }
    }
}
