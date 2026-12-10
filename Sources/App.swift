import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct Item: Identifiable {
    enum Status {
        case waiting, converting, done
        case failed(String)
    }

    let id = UUID()
    let source: URL
    let type: UTType?
    var status: Status = .waiting
}

@MainActor
final class Model: ObservableObject {
    private static let destinationKey = "destinationPath"
    static let defaultDestination = FileManager.default
        .urls(for: .picturesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Imagio", isDirectory: true)

    @Published var items: [Item] = []
    @Published var destination: URL
    @Published var isConverting = false
    @Published var outputFolder: URL?
    @Published var errorMessage: String?
    @Published var format = OutputFormat(
        rawValue: UserDefaults.standard.string(forKey: "format") ?? "") ?? .png {
        didSet { UserDefaults.standard.set(format.rawValue, forKey: "format") }
    }
    @Published var quality = UserDefaults.standard.object(forKey: "quality") as? Double ?? 0.9 {
        didSet { UserDefaults.standard.set(quality, forKey: "quality") }
    }

    init() {
        if let path = UserDefaults.standard.string(forKey: Self.destinationKey) {
            destination = URL(fileURLWithPath: path, isDirectory: true)
        } else {
            destination = Self.defaultDestination
        }
    }

    var doneCount: Int {
        items.filter { if case .done = $0.status { return true } else { return false } }.count
    }

    var finishedCount: Int {
        items.filter {
            switch $0.status {
            case .done, .failed: return true
            case .waiting, .converting: return false
            }
        }.count
    }

    func setDestination(_ url: URL?) {
        if let url {
            destination = url
            UserDefaults.standard.set(url.path, forKey: Self.destinationKey)
        } else {
            destination = Self.defaultDestination
            UserDefaults.standard.removeObject(forKey: Self.destinationKey)
        }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = "Convert"
        if panel.runModal() == .OK { convert(panel.urls) }
    }

    func chooseDestination() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = destination
        panel.prompt = "Select"
        if panel.runModal() == .OK { setDestination(panel.url) }
    }

    /// Starts a batch. Returns false if one is already running.
    @discardableResult
    func convert(_ urls: [URL]) -> Bool {
        guard !isConverting, !urls.isEmpty else { return false }
        errorMessage = nil
        outputFolder = nil
        items = urls.map { Item(source: $0, type: Converter.detect($0)) }

        // Don't create an empty folder when nothing is convertible.
        guard items.contains(where: { $0.type != nil }) else {
            for i in items.indices {
                items[i].status = .failed(ConversionError.unsupported.localizedDescription)
            }
            return true
        }

        let folder: URL
        do {
            folder = try Converter.makeBatchFolder(in: destination)
        } catch {
            items = []
            errorMessage = "Can't create output folder: \(error.localizedDescription)"
            return true
        }

        isConverting = true
        let format = format, quality = quality
        Task {
            for i in items.indices {
                items[i].status = .converting
                let source = items[i].source
                let result = await Task.detached(priority: .userInitiated) {
                    Result { try autoreleasepool { try Converter.convert(source, into: folder, as: format, quality: quality) } }
                }.value
                switch result {
                case .success: items[i].status = .done
                case .failure(let error): items[i].status = .failed(error.localizedDescription)
                }
            }
            isConverting = false
            if doneCount > 0 {
                outputFolder = folder
            } else {
                // rmdir only removes an empty directory.
                rmdir(folder.path)
            }
        }
        return true
    }
}

struct ContentView: View {
    @ObservedObject var model: Model
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 12) {
            formatRow
            dropZone
            if !model.items.isEmpty { fileList }
            if let message = model.errorMessage {
                Text(message).foregroundStyle(.red)
            }
            if !model.items.isEmpty { statusBar }
            Divider()
            destinationRow
        }
        .padding(16)
        .frame(minWidth: 380, minHeight: 360)
        .dropDestination(for: URL.self) { urls, _ in
            model.convert(urls)
        } isTargeted: {
            isTargeted = $0
        }
    }

    private var formatRow: some View {
        VStack(spacing: 6) {
            Picker("Convert to:", selection: $model.format) {
                ForEach(OutputFormat.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            if model.format.isLossy {
                HStack {
                    Text("Quality \(Int((model.quality * 100).rounded()))%").monospacedDigit()
                    Slider(value: $model.quality, in: 0.1...1).frame(width: 160)
                }
            }
        }
        .disabled(model.isConverting)
    }

    private var dropZone: some View {
        Button(action: model.chooseFiles) {
            VStack(spacing: 8) {
                Image(systemName: "photo.on.rectangle.angled").font(.system(size: 36))
                Text(model.isConverting ? "Converting…" : "Drop images here, or click to choose")
                    .font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 90, maxHeight: model.items.isEmpty ? .infinity : 90)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.accentColor.opacity(isTargeted ? 0.15 : 0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isTargeted ? Color.accentColor : .secondary,
                                  style: StrokeStyle(lineWidth: 1.5, dash: [6]))
            )
        }
        .buttonStyle(.plain)
        .disabled(model.isConverting)
    }

    private var fileList: some View {
        List(model.items) { item in
            HStack {
                Text(item.source.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Spacer()
                if let type = item.type {
                    Text(type.preferredFilenameExtension?.uppercased() ?? type.identifier)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                switch item.status {
                case .waiting:
                    Text("Waiting").foregroundStyle(.secondary)
                case .converting:
                    ProgressView().controlSize(.small)
                case .done:
                    Label("Done", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed(let reason):
                    Label(reason, systemImage: "xmark.circle.fill").foregroundStyle(.red)
                }
            }
        }
    }

    @ViewBuilder private var statusBar: some View {
        if model.isConverting {
            ProgressView(value: Double(model.finishedCount), total: Double(model.items.count)) {
                Text("Converting \(model.finishedCount) of \(model.items.count)")
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Converted \(model.doneCount) of \(model.items.count)").font(.headline)
                    Spacer()
                    if let folder = model.outputFolder {
                        Button("Open Folder") { NSWorkspace.shared.open(folder) }
                    }
                }
                if let folder = model.outputFolder {
                    Text(folder.path).font(.caption).textSelection(.enabled)
                }
            }
        }
    }

    private var destinationRow: some View {
        HStack {
            Text("Save to:")
            Text((model.destination.path as NSString).abbreviatingWithTildeInPath)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(model.destination.path)
            Spacer()
            if model.destination.path != Model.defaultDestination.path {
                Button("Reset") { model.setDestination(nil) }
            }
            Button("Change…", action: model.chooseDestination)
        }
        .disabled(model.isConverting)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct ImagioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = Model()

    var body: some Scene {
        Window("Imagio", id: "main") {
            ContentView(model: model)
        }
        .defaultSize(width: 400, height: 360)
    }
}
