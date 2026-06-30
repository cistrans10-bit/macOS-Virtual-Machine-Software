import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct NewVMSheet: View {
    @EnvironmentObject var store: VMStore
    @Environment(\.dismiss) var dismiss
    var onCreated: (VirtualMachine) -> Void

    enum Step: Equatable { case ipsw, configure, creating, done, failed }
    @State private var step: Step = .ipsw

    // IPSW
    @State private var ipswSourceMode: IPSWSourceMode = .download
    @State private var ipswURLText: String = ""
    @State private var localIpswPath: String = ""
    @StateObject private var downloader = IPSWDownloader()
    @State private var downloadError: String?

    enum IPSWSourceMode: Hashable { case download, localFile }

    // Config
    @State private var name: String = ""
    @State private var diskSizeGB: Double = 64
    @State private var ramGB: Double = 8
    @State private var cpus: Double = 4
    @State private var ephemeral: Bool = false

    @State private var creationError: String?

    var body: some View {
        VStack(spacing: 0) {
            titleBar

            Divider()

            switch step {
            case .ipsw:
                ipswStep
            case .configure:
                configureStep
            case .creating:
                creatingStep
            case .done:
                doneStep
            case .failed:
                failedStep
            }
        }
        .frame(width: 560, height: 480)
    }

    private var titleBar: some View {
        HStack {
            Text("New Virtual Machine")
                .font(.headline)
            Spacer()
            Button("Cancel") { dismiss() }
                .disabled(step == .creating)
        }
        .padding()
    }

    // MARK: - Step 1: IPSW

    private var ipswStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Choose a macOS restore image (.ipsw)")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Picker("", selection: $ipswSourceMode) {
                Text("Download from URL").tag(IPSWSourceMode.download)
                Text("Use local file").tag(IPSWSourceMode.localFile)
            }
            .pickerStyle(.segmented)

            if ipswSourceMode == .download {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Paste a direct .ipsw URL. Find versions at mrmacintosh.com's Apple Silicon IPSW database.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("https://updates.cdn-apple.com/.../UniversalMac_....ipsw", text: $ipswURLText)
                        .textFieldStyle(.roundedBorder)

                    if downloader.isDownloading {
                        VStack(alignment: .leading, spacing: 4) {
                            ProgressView(value: downloader.progress)
                            HStack {
                                Text(IPSWDownloader.formatBytes(downloader.bytesWritten))
                                Text("/")
                                Text(IPSWDownloader.formatBytes(downloader.totalBytes))
                                Spacer()
                                Text("\(Int(downloader.progress * 100))%")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }

                    if let downloadError {
                        Text(downloadError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    if !localIpswPath.isEmpty && !downloader.isDownloading {
                        Label("Downloaded to \(localIpswPath)", systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }

                    HStack {
                        Button {
                            startDownload()
                        } label: {
                            Label("Download", systemImage: "arrow.down.circle")
                        }
                        .disabled(ipswURLText.isEmpty || downloader.isDownloading)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("Path to .ipsw file", text: $localIpswPath)
                            .textFieldStyle(.roundedBorder)
                        Button("Browse…") {
                            chooseLocalFile()
                        }
                    }
                    Text("Use curl to download manually if you prefer; browsers quarantine the file, which can cause issues.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            HStack {
                Spacer()
                Button("Next") { step = .configure }
                    .keyboardShortcut(.defaultAction)
                    .disabled(localIpswPath.isEmpty)
            }
        }
        .padding()
    }

    private func startDownload() {
        guard let url = URL(string: ipswURLText) else {
            downloadError = "Invalid URL."
            return
        }
        downloadError = nil
        let filename = url.lastPathComponent.isEmpty ? "macos-restore.ipsw" : url.lastPathComponent
        let destDir = FileManager.default.temporaryDirectory.appendingPathComponent("MacosVMGUI-Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        let dest = destDir.appendingPathComponent(filename)

        Task {
            do {
                let saved = try await downloader.download(from: url, to: dest)
                localIpswPath = saved.path
            } catch {
                downloadError = error.localizedDescription
            }
        }
    }

    private func chooseLocalFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if let ipswType = UTType(filenameExtension: "ipsw") {
            panel.allowedContentTypes = [ipswType]
        }
        if panel.runModal() == .OK, let url = panel.url {
            localIpswPath = url.path
        }
    }

    // MARK: - Step 2: Configure

    private var configureStep: some View {
        Form {
            Section("Identity") {
                TextField("Name", text: $name, prompt: Text("e.g. Sequoia-Build-Agent"))
            }
            Section("Hardware") {
                HStack {
                    Text("Disk size")
                    Slider(value: $diskSizeGB, in: 32...512, step: 8)
                    Text("\(Int(diskSizeGB)) GB").frame(width: 56, alignment: .trailing).foregroundStyle(.secondary)
                }
                HStack {
                    Text("RAM")
                    Slider(value: $ramGB, in: 4...64, step: 1)
                    Text("\(Int(ramGB)) GB").frame(width: 56, alignment: .trailing).foregroundStyle(.secondary)
                }
                HStack {
                    Text("CPUs")
                    Slider(value: $cpus, in: 1...16, step: 1)
                    Text("\(Int(cpus))").frame(width: 56, alignment: .trailing).foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle("Ephemeral (discard all changes on shutdown)", isOn: $ephemeral)
            }
            Section {
                Text("Restoring macOS into a new VM can take 10–30+ minutes depending on disk speed and image size.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("Back") { step = .ipsw }
                Spacer()
                Button("Create VM") {
                    beginCreation()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
    }

    private func beginCreation() {
        step = .creating
        Task {
            do {
                let vm = try await store.createVM(
                    name: name,
                    ipswPath: localIpswPath,
                    diskSizeGB: Int(diskSizeGB),
                    ramGB: Int(ramGB),
                    cpus: Int(cpus),
                    ephemeral: ephemeral
                )
                onCreated(vm)
                step = .done
            } catch {
                creationError = error.localizedDescription
                step = .failed
            }
        }
    }

    // MARK: - Step 3: Creating / Done / Failed

    private var creatingStep: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView()
                .controlSize(.large)
            Text("Creating VM and restoring macOS…")
                .font(.headline)
            Text("This runs `macosvm --restore` in the background. You can check the Console tab on the new VM for live progress once it appears in the sidebar.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
        .padding()
    }

    private var doneStep: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)
            Text("VM created successfully")
                .font(.headline)
            Button("Done") { dismiss() }
                .keyboardShortcut(.defaultAction)
            Spacer()
        }
        .padding()
    }

    private var failedStep: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "xmark.octagon.fill")
                .font(.system(size: 48))
                .foregroundStyle(.red)
            Text("Creation failed")
                .font(.headline)
            ScrollView {
                Text(creationError ?? "Unknown error")
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 150)
            .padding(8)
            .background(Color.black.opacity(0.06))
            HStack {
                Button("Back") { step = .configure }
                Button("Close") { dismiss() }
            }
            Spacer()
        }
        .padding()
    }
}
