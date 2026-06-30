import SwiftUI

struct VMConfigTab: View {
    @EnvironmentObject var store: VMStore
    let vm: VirtualMachine

    @State private var config: VMConfig?
    @State private var cpusText: String = ""
    @State private var ramGB: Double = 8
    @State private var displayWidth: String = ""
    @State private var displayHeight: String = ""
    @State private var displayDPI: String = ""
    @State private var audioEnabled: Bool = true
    @State private var networkType: String = "nat"
    @State private var networkIface: String = ""
    @State private var networkMac: String = ""
    @State private var saveMessage: String?
    @State private var saveError: String?

    private let networkTypes = ["nat", "bridge", "unix"]

    var body: some View {
        Form {
            if config != nil {
                Section("Compute") {
                    Stepper(value: Binding(
                        get: { Int(cpusText) ?? 4 },
                        set: { cpusText = "\($0)" }
                    ), in: 1...32) {
                        HStack {
                            Text("CPUs")
                            Spacer()
                            Text(cpusText)
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Text("RAM")
                        Slider(value: $ramGB, in: 2...64, step: 1)
                        Text(String(format: "%.0f GB", ramGB))
                            .frame(width: 56, alignment: .trailing)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Display") {
                    HStack {
                        TextField("Width", text: $displayWidth)
                            .frame(width: 90)
                        Text("×")
                        TextField("Height", text: $displayHeight)
                            .frame(width: 90)
                        Text("DPI")
                        TextField("DPI", text: $displayDPI)
                            .frame(width: 60)
                    }
                    .textFieldStyle(.roundedBorder)
                }

                Section("Audio") {
                    Toggle("Enable audio output", isOn: $audioEnabled)
                }

                Section("Network") {
                    Picker("Type", selection: $networkType) {
                        ForEach(networkTypes, id: \.self) { t in
                            Text(t).tag(t)
                        }
                    }
                    if networkType == "bridge" {
                        TextField("Interface (blank = first available)", text: $networkIface)
                            .textFieldStyle(.roundedBorder)
                        Text("Bridging requires a special Apple entitlement; it won't work with most builds of macosvm.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    TextField("Override MAC (optional)", text: $networkMac)
                        .textFieldStyle(.roundedBorder)
                }

                Section("Storage") {
                    if let cfg = config {
                        ForEach(cfg.storage) { entry in
                            HStack {
                                Text(entry.file)
                                Spacer()
                                Text(entry.type)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if entry.readOnly == true {
                                    Text("read-only")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Text("Add additional disks by editing config.json directly, or recreate the VM with multiple --disk flags.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    HStack {
                        Button("Save Changes") {
                            saveChanges()
                        }
                        .keyboardShortcut("s", modifiers: .command)

                        Button("Reload from disk") {
                            loadFromVM()
                        }

                        if let saveMessage {
                            Text(saveMessage)
                                .foregroundStyle(.green)
                        }
                        if let saveError {
                            Text(saveError)
                                .foregroundStyle(.red)
                        }
                    }
                }
            } else {
                Text("No config.json found in \(vm.directoryPath).")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { loadFromVM() }
    }

    private func loadFromVM() {
        guard let cfg = store.loadConfig(for: vm) else {
            config = nil
            return
        }
        config = cfg
        cpusText = "\(cfg.cpus)"
        ramGB = cfg.ramGB
        if let display = cfg.displays.first {
            displayWidth = "\(display.width)"
            displayHeight = "\(display.height)"
            displayDPI = "\(display.dpi ?? 200)"
        }
        audioEnabled = cfg.audio ?? false
        if let net = cfg.networks.first {
            networkType = net.type
            networkIface = net.iface ?? ""
            networkMac = net.mac ?? ""
        }
        saveMessage = nil
        saveError = nil
    }

    private func saveChanges() {
        guard var cfg = config else { return }
        cfg.cpus = Int(cpusText) ?? cfg.cpus
        cfg.ram = Int64(ramGB * 1024 * 1024 * 1024)
        if let w = Int(displayWidth), let h = Int(displayHeight) {
            cfg.displays = [DisplayEntry(dpi: Int(displayDPI), width: w, height: h)]
        }
        cfg.audio = audioEnabled
        cfg.networks = [NetworkEntry(
            type: networkType,
            iface: networkIface.isEmpty ? nil : networkIface,
            mac: networkMac.isEmpty ? nil : networkMac
        )]

        do {
            try store.saveConfig(cfg, for: vm)
            config = cfg
            saveMessage = "Saved."
            saveError = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { saveMessage = nil }
        } catch {
            saveError = error.localizedDescription
            saveMessage = nil
        }
    }
}
