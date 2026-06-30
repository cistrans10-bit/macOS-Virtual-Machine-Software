import Foundation
import Combine

/// Thin wrapper around Foundation.Process for invoking the `macosvm` CLI binary.
/// Streams stdout/stderr line-by-line via a callback so the UI can show a live log.
final class ProcessRunner: ObservableObject {

    enum RunnerError: LocalizedError {
        case binaryNotFound(String)
        case nonZeroExit(Int32, String)

        var errorDescription: String? {
            switch self {
            case .binaryNotFound(let path):
                return "macosvm binary not found at \(path). Set the correct path in Settings."
            case .nonZeroExit(let code, let tail):
                return "macosvm exited with code \(code).\n\(tail)"
            }
        }
    }

    private var process: Process?
    private(set) var isRunning: Bool = false

    /// Runs the binary and waits for completion, collecting all output.
    /// Use for short-lived commands (create, validate, etc).
    @discardableResult
    func run(
        binaryPath: String,
        arguments: [String],
        currentDirectory: URL? = nil,
        onOutputLine: ((String) -> Void)? = nil
    ) async throws -> String {
        guard FileManager.default.isExecutableFile(atPath: binaryPath) else {
            throw RunnerError.binaryNotFound(binaryPath)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binaryPath)
        process.arguments = arguments
        if let cwd = currentDirectory {
            process.currentDirectoryURL = cwd
        }

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        var collected = ""
        let lock = NSLock()

        func attach(_ pipe: Pipe) {
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else { return }
                if let str = String(data: data, encoding: .utf8) {
                    lock.lock()
                    collected += str
                    lock.unlock()
                    let lines = str.split(separator: "\n", omittingEmptySubsequences: true)
                    for line in lines {
                        DispatchQueue.main.async {
                            onOutputLine?(String(line))
                        }
                    }
                }
            }
        }
        attach(stdoutPipe)
        attach(stderrPipe)

        try process.run()
        process.waitUntilExit()

        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        stderrPipe.fileHandleForReading.readabilityHandler = nil

        if process.terminationStatus != 0 {
            let tail = String(collected.suffix(2000))
            throw RunnerError.nonZeroExit(process.terminationStatus, tail)
        }
        return collected
    }

    /// Launches a long-lived process (e.g. `macosvm -g vm.json`) and does NOT wait.
    /// Returns the running Process so the caller can terminate it later.
    func launch(
        binaryPath: String,
        arguments: [String],
        currentDirectory: URL? = nil,
        onOutputLine: @escaping (String) -> Void,
        onTermination: @escaping (Int32) -> Void
    ) throws -> Process {
        guard FileManager.default.isExecutableFile(atPath: binaryPath) else {
            throw RunnerError.binaryNotFound(binaryPath)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binaryPath)
        process.arguments = arguments
        if let cwd = currentDirectory {
            process.currentDirectoryURL = cwd
        }

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        func attach(_ pipe: Pipe) {
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else { return }
                if let str = String(data: data, encoding: .utf8) {
                    let lines = str.split(separator: "\n", omittingEmptySubsequences: true)
                    for line in lines {
                        DispatchQueue.main.async {
                            onOutputLine(String(line))
                        }
                    }
                }
            }
        }
        attach(stdoutPipe)
        attach(stderrPipe)

        process.terminationHandler = { proc in
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async {
                onTermination(proc.terminationStatus)
            }
        }

        try process.run()
        self.process = process
        return process
    }
}

/// Locates the macosvm binary: checks user override, then common install locations, then PATH.
struct BinaryLocator {
    static func resolve(userOverride: String?) -> String? {
        if let override = userOverride, !override.isEmpty,
           FileManager.default.isExecutableFile(atPath: override) {
            return override
        }
        let candidates = [
            "/usr/local/bin/macosvm",
            "/opt/homebrew/bin/macosvm",
            "/usr/bin/macosvm"
        ]
        for c in candidates where FileManager.default.isExecutableFile(atPath: c) {
            return c
        }
        // Fall back to PATH lookup via /usr/bin/env
        if let path = which("macosvm") {
            return path
        }
        return nil
    }

    private static func which(_ binary: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["which", binary]
        let pipe = Pipe()
        process.standardOutput = pipe
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !str.isEmpty {
                return str
            }
        } catch {
            return nil
        }
        return nil
    }
}
