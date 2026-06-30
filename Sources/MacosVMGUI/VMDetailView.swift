import SwiftUI

struct VMDetailView: View {
    @EnvironmentObject var store: VMStore
    let vm: VirtualMachine

    @State private var tab: Tab = .overview
    enum Tab: String, CaseIterable, Identifiable, Equatable {
        case overview = "Overview"
        case config = "Configuration"
        case console = "Console"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { t in
                    Text(t.rawValue).tag(t)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.top, 8)

            Divider()
                .padding(.top, 8)

            switch tab {
            case .overview:
                VMOverviewTab(vm: vm)
            case .config:
                VMConfigTab(vm: vm)
            case .console:
                VMConsoleTab(vm: vm)
            }
        }
        .navigationTitle(vm.name)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.name)
                    .font(.title2)
                    .fontWeight(.semibold)
                Text(vm.directoryPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            controls
        }
        .padding()
    }

    @ViewBuilder
    private var controls: some View {
        let status = store.status(for: vm)
        HStack(spacing: 10) {
            switch status {
            case .stopped, .error:
                Button {
                    store.startVM(vm, gui: true)
                } label: {
                    Label("Start with GUI", systemImage: "play.fill")
                }
                Button {
                    store.startVM(vm, gui: false)
                } label: {
                    Label("Start Headless", systemImage: "terminal")
                }
            case .starting:
                ProgressView()
                    .controlSize(.small)
                Text("Starting…")
                    .foregroundStyle(.secondary)
            case .running:
                Label("Running", systemImage: "circle.fill")
                    .foregroundStyle(.green)
                Button(role: .destructive) {
                    store.stopVM(vm)
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
            case .stopping:
                ProgressView()
                    .controlSize(.small)
                Text("Stopping…")
                    .foregroundStyle(.secondary)
            }
        }
        .controlSize(.large)
    }
}

struct VMOverviewTab: View {
    @EnvironmentObject var store: VMStore
    let vm: VirtualMachine
    @State private var config: VMConfig?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let config = config {
                    GroupBox("Hardware") {
                        VStack(alignment: .leading, spacing: 8) {
                            InfoRow(label: "CPUs", value: "\(config.cpus)")
                            InfoRow(label: "RAM", value: String(format: "%.1f GB", config.ramGB))
                            if let display = config.displays.first {
                                InfoRow(label: "Display", value: "\(display.width) × \(display.height) @ \(display.dpi ?? 0) DPI")
                            }
                            InfoRow(label: "Audio", value: (config.audio ?? false) ? "Enabled" : "Disabled")
                        }
                        .padding(8)
                    }

                    GroupBox("Storage") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(config.storage) { entry in
                                HStack {
                                    Image(systemName: entry.type == "disk" ? "internaldrive" : "lock.square")
                                        .foregroundStyle(.secondary)
                                    Text(entry.file)
                                    Spacer()
                                    if entry.readOnly == true {
                                        Text("read-only")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(entry.type)
                                        .font(.caption)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.15))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        .padding(8)
                    }

                    GroupBox("Networking") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(config.networks) { net in
                                HStack {
                                    Image(systemName: "network")
                                        .foregroundStyle(.secondary)
                                    Text(net.type)
                                    if let mac = net.mac {
                                        Text(mac).font(.caption).foregroundStyle(.secondary)
                                    }
                                    if let iface = net.iface {
                                        Text("via \(iface)").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                            }
                        }
                        .padding(8)
                    }

                    if vm.isEphemeral {
                        GroupBox {
                            Label("This VM runs in ephemeral mode — changes are discarded on shutdown.", systemImage: "wand.and.stars")
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Button("Reveal Files in Finder") {
                            store.revealInFinder(vm)
                        }
                        Spacer()
                        Button("Delete VM…", role: .destructive) {
                            store.deleteVM(vm, removeFiles: false)
                        }
                    }
                    Text("Tip: to keep a pristine base image, clone the disk with copy-on-write before first boot customization: cp -c disk.img master.img (Terminal, APFS only).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ContentUnavailableMessage(text: "No config.json found for this VM yet.")
                }
            }
            .padding()
        }
        .onAppear { config = store.loadConfig(for: vm) }
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
    }
}

struct ContentUnavailableMessage: View {
    let text: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(text)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(40)
    }
}
