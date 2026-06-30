import Foundation
import Combine
import AppKit

@MainActor
final class VMStore: ObservableObject {
    @Published var vms: [VirtualMachine] = []
    @Published var statuses: [UUID: VMStatus] = [:]
    @Published var logs: [UUID: [String]] = [:]
    @Published var binaryPath: String = ""
    @Published var binaryResolved: Bool = false

    private var processes: [UUID: Process] = [:]
    private let runner = ProcessRunner()
    private let fm = FileManager.default

    private var appSupportDir: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("MacosVMGUI", isDirectory: true)
    }
    private var registryURL: URL { appSupportDir.appendingPathComponent("vms.json") }
    private var defaultVMsRoot: URL { appSupportDir.appendingPathComponent("VMs", isDirectory: true) }
    private var settingsURL: URL { appSupportDir.appendingPathComponent("settings.json") }

    init() {
        try? fm.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: defaultVMsRoot, withIntermediateDirectories: true)
        loadSettings()
        loadRegistry()
        refreshBinaryResolution()
    }

    // MARK: - Settings

    private struct Settings: Codable {
        var binaryPath: String
    }

    func loadSettings() {
        if let data = try? Data(contentsOf: settingsURL),
           let settings = try? JSONDecoder().decode(Settings.self, from: data) {
            binaryPath = settings.binaryPath
        }
    }

    func saveSettings() {
        let settings = Settings(binaryPath: binaryPath)
        if let data = try? JSONEncoder().encode(settings) {
            try? data.write(to: settingsURL)
        }
        refreshBinaryResolution()
    }

    func refreshBinaryResolution() {
        binaryResolved = BinaryLocator.resolve(userOverride: binaryPath) != nil
    }

    var resolvedBinaryPath: String? {
        BinaryLocator.resolve(userOverride: binaryPath)
    }

    // MARK: - Registry persistence

    private func loadRegistry() {
        guard let data = try? Data(contentsOf: registryURL),
              let list = try? JSONDecoder().decode([VirtualMachine].self, from: data) else {
            return
        }
        vms = list
        for vm in vms { statuses[vm.id] = .stopped }
    }

    private func saveRegistry() {
        if let data = try? JSONEncoder().encode(vms) {
            try? data.write(to: registryURL)
        }
    }

    // MARK: - VM CRUD

    func status(for vm: VirtualMachine) -> VMStatus {
        statuses[vm.id] ?? .stopped
    }

    func appendLog(_ id: UUID, _ line: String) {
        logs[id, default: []].append(line)
        if logs[id]!.count > 2000 {
            logs[id]!.removeFirst(logs[id]!.count - 2000)
        }
    }

    /// Creates a new VM directory + runs `macosvm --restore` to install macOS.
    func createVM(
        name: String,
        ipswPath: String,
        diskSizeGB: Int,
        ramGB: Int,
        cpus: Int,
        ephemeral: Bool
    ) async throws -> VirtualMachine {
        guard let bin = resolvedBinaryPath else {
            throw ProcessRunner.RunnerError.binaryNotFound(binaryPath.isEmpty ? "macosvm" : binaryPath)
        }

        let safeName = name.isEmpty ? "VM-\(Int(Date().timeIntervalSince1970))" : name
        let dir = defaultVMsRoot.appendingPathComponent(safeName, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let id = UUID()
        let vm = VirtualMachine(
            id: id,
            name: safeName,
            directoryPath: dir.path,
            createdAt: Date(),
            lastUsedIPSW: ipswPath,
            isEphemeral: ephemeral
        )

        statuses[id] = .starting
        appendLog(id, "Creating VM '\(safeName)' — this can take several minutes…")

        var args = [
            "--disk", "disk.img,size=\(diskSizeGB)g",
            "--aux", "aux.img",
            "--restore", ipswPath,
            "-c", "\(cpus)",
            "-r", "\(ramGB)g"
        ]
        if ephemeral {
            args.append("--ephemeral")
        }
        args.append("config.json")

        do {
            _ = try await runner.run(
                binaryPath: bin,
                arguments: args,
                currentDirectory: dir,
                onOutputLine: { [weak self] line in
                    self?.appendLog(id, line)
                }
            )
        } catch {
            statuses[id] = .error(error.localizedDescription)
            throw error
        }

        statuses[id] = .stopped
        vms.append(vm)
        saveRegistry()
        return vm
    }

    /// Imports an already-existing macosvm directory (with config.json) into the registry.
    func importVM(name: String, directory: URL) throws -> VirtualMachine {
        let configPath = directory.appendingPathComponent("config.json")
        guard fm.fileExists(atPath: configPath.path) else {
            throw NSError(domain: "MacosVMGUI", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "No config.json found in that folder."
            ])
        }
        let vm = VirtualMachine(
            id: UUID(),
            name: name,
            directoryPath: directory.path,
            createdAt: Date(),
            lastUsedIPSW: nil,
            isEphemeral: false
        )
        vms.append(vm)
        statuses[vm.id] = .stopped
        saveRegistry()
        return vm
    }

    func deleteVM(_ vm: VirtualMachine, removeFiles: Bool) {
        stopVM(vm)
        vms.removeAll { $0.id == vm.id }
        statuses.removeValue(forKey: vm.id)
        logs.removeValue(forKey: vm.id)
        saveRegistry()
        if removeFiles {
            try? fm.removeItem(at: vm.directoryURL)
        }
    }

    func loadConfig(for vm: VirtualMachine) -> VMConfig? {
        guard let data = try? Data(contentsOf: vm.configURL) else { return nil }
        return try? JSONDecoder().decode(VMConfig.self, from: data)
    }

    func saveConfig(_ config: VMConfig, for vm: VirtualMachine) throws {
        let data = try JSONEncoder().encode(config)
        try data.write(to: vm.configURL)
    }

    // MARK: - Lifecycle

    func startVM(_ vm: VirtualMachine, gui: Bool) {
        guard let bin = resolvedBinaryPath else {
            statuses[vm.id] = .error("macosvm binary not found. Set it in Settings.")
            return
        }
        guard case .stopped = status(for: vm) else { return }
        guard fm.fileExists(atPath: vm.configURL.path) else {
            statuses[vm.id] = .error("config.json missing in \(vm.directoryPath)")
            return
        }

        statuses[vm.id] = .starting
        logs[vm.id] = []
        appendLog(vm.id, "Launching macosvm \(gui ? "-g " : "")config.json …")

        var args: [String] = []
        if gui { args.append("-g") }
        args.append("config.json")

        do {
            let process = try runner.launch(
                binaryPath: bin,
                arguments: args,
                currentDirectory: vm.directoryURL,
                onOutputLine: { [weak self] line in
                    self?.appendLog(vm.id, line)
                },
                onTermination: { [weak self] code in
                    self?.processes.removeValue(forKey: vm.id)
                    if code == 0 {
                        self?.statuses[vm.id] = .stopped
                        self?.appendLog(vm.id, "VM exited normally (code 0).")
                    } else {
                        self?.statuses[vm.id] = .error("exit code \(code)")
                        self?.appendLog(vm.id, "VM exited with code \(code).")
                    }
                }
            )
            processes[vm.id] = process
            // macosvm gives no explicit "ready" signal on stdout, so optimistically
            // mark the VM as running shortly after launch (it will flip to .stopped/.error
            // via the termination handler if it actually fails fast).
            let pid = process.processIdentifier
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                if case .starting = self?.statuses[vm.id] {
                    self?.statuses[vm.id] = .running(pid: pid)
                }
            }
        } catch {
            statuses[vm.id] = .error(error.localizedDescription)
        }
    }

    func stopVM(_ vm: VirtualMachine) {
        guard let process = processes[vm.id], process.isRunning else {
            if case .running = status(for: vm) {
                statuses[vm.id] = .stopped
            }
            return
        }
        statuses[vm.id] = .stopping
        appendLog(vm.id, "Terminating macosvm process (SIGTERM). Note: guest OS should be shut down from inside the VM for a clean stop.")
        process.terminate()
    }

    func revealInFinder(_ vm: VirtualMachine) {
        NSWorkspace.shared.activateFileViewerSelecting([vm.directoryURL])
    }
}
