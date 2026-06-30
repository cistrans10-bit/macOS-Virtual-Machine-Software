import Foundation

// MARK: - macosvm JSON config schema
// Mirrors the structure macosvm reads/writes, e.g.:
// {
//   "hardwareModel":"...","storage":[{"type":"disk","file":"disk.img","readOnly":false},
//   {"type":"aux","file":"aux.img","readOnly":false}],"ram":4294967296,"machineId":"...",
//   "displays":[{"dpi":200,"width":2560,"height":1600}],"version":1,"cpus":2,
//   "networks":[{"type":"nat"}],"audio":false
// }

struct StorageEntry: Codable, Identifiable, Equatable {
    var type: String           // "disk" or "aux"
    var file: String
    var readOnly: Bool?

    var id: String { file }

    enum CodingKeys: String, CodingKey {
        case type, file, readOnly
    }
}

struct DisplayEntry: Codable, Identifiable, Equatable {
    var dpi: Int?
    var width: Int
    var height: Int

    var id: String { "\(width)x\(height)@\(dpi ?? 0)" }
}

struct NetworkEntry: Codable, Identifiable, Equatable {
    var type: String           // "nat", "bridge", "unix"
    var iface: String?
    var mac: String?

    var id: String { "\(type)-\(iface ?? "")-\(mac ?? "")" }

    // NOTE: macosvm's README only documents the JSON shape for the simple
    // {"type":"nat"} case. The exact field names macosvm writes for bridge
    // interface / MAC override are not documented and may differ from what's
    // guessed here. If you see "unrecognized key" errors loading a config that
    // uses --net bridge or --mac, open config.json and adjust these CodingKeys
    // to match the actual key names, or just edit config.json by hand for those
    // less-common cases — NAT (the default) round-trips correctly as-is.
    enum CodingKeys: String, CodingKey {
        case type, iface = "interface", mac
    }
}

struct SharedFolderEntry: Codable, Identifiable, Equatable {
    var path: String
    var automount: Bool
    var name: String?

    var id: String { path }
}

/// Matches macosvm's on-disk JSON config (vm.json).
/// Extra/unknown fields (hardwareModel, machineId, version) are preserved via rawJSON merge on save.
struct VMConfig: Codable, Equatable {
    var cpus: Int
    var ram: Int64                  // bytes
    var storage: [StorageEntry]
    var displays: [DisplayEntry]
    var networks: [NetworkEntry]
    var audio: Bool?
    var hardwareModel: String?
    var machineId: String?
    var version: Int?

    static func defaultNew() -> VMConfig {
        VMConfig(
            cpus: 4,
            ram: 8 * 1024 * 1024 * 1024,
            storage: [],
            displays: [DisplayEntry(dpi: 200, width: 2560, height: 1600)],
            networks: [NetworkEntry(type: "nat", iface: nil, mac: nil)],
            audio: true,
            hardwareModel: nil,
            machineId: nil,
            version: 1
        )
    }

    var ramGB: Double {
        get { Double(ram) / (1024 * 1024 * 1024) }
        set { ram = Int64(newValue * 1024 * 1024 * 1024) }
    }
}

/// Represents a managed VM: a directory containing config.json, disk.img, aux.img,
/// plus our own metadata (display name, creation date, last ipsw used).
struct VirtualMachine: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var directoryPath: String       // absolute path to the VM's folder
    var createdAt: Date
    var lastUsedIPSW: String?
    var isEphemeral: Bool

    var directoryURL: URL { URL(fileURLWithPath: directoryPath, isDirectory: true) }
    var configURL: URL { directoryURL.appendingPathComponent("config.json") }
    var diskURL: URL { directoryURL.appendingPathComponent("disk.img") }
    var auxURL: URL { directoryURL.appendingPathComponent("aux.img") }

    static func == (lhs: VirtualMachine, rhs: VirtualMachine) -> Bool {
        lhs.id == rhs.id
    }
}

enum VMStatus: Equatable {
    case stopped
    case starting
    case running(pid: Int32)
    case stopping
    case error(String)

    var label: String {
        switch self {
        case .stopped: return "Stopped"
        case .starting: return "Starting…"
        case .running: return "Running"
        case .stopping: return "Stopping…"
        case .error(let msg): return "Error: \(msg)"
        }
    }
}
