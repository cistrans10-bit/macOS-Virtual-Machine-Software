import Foundation

/// Downloads .ipsw restore images via URLSession (not a browser, so no quarantine flag issue
/// that the macosvm README warns about). Reports progress for the UI.
final class IPSWDownloader: NSObject, ObservableObject, URLSessionDownloadDelegate {

    @Published var progress: Double = 0           // 0...1
    @Published var bytesWritten: Int64 = 0
    @Published var totalBytes: Int64 = 0
    @Published var isDownloading = false
    @Published var lastError: String?

    private var session: URLSession!
    private var continuation: CheckedContinuation<URL, Error>?
    private var destinationURL: URL?

    override init() {
        super.init()
        let config = URLSessionConfiguration.default
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    /// Downloads the ipsw at `url` to `destination`. Returns once the file is fully written.
    func download(from url: URL, to destination: URL) async throws -> URL {
        isDownloading = true
        progress = 0
        bytesWritten = 0
        totalBytes = 0
        lastError = nil
        destinationURL = destination

        return try await withCheckedThrowingContinuation { cont in
            self.continuation = cont
            let task = session.downloadTask(with: url)
            task.resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        DispatchQueue.main.async {
            self.bytesWritten = totalBytesWritten
            self.totalBytes = totalBytesExpectedToWrite
            if totalBytesExpectedToWrite > 0 {
                self.progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard let destination = destinationURL else { return }
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: location, to: destination)
            DispatchQueue.main.async {
                self.isDownloading = false
                self.progress = 1.0
                self.continuation?.resume(returning: destination)
                self.continuation = nil
            }
        } catch {
            DispatchQueue.main.async {
                self.isDownloading = false
                self.lastError = error.localizedDescription
                self.continuation?.resume(throwing: error)
                self.continuation = nil
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error else { return }
        DispatchQueue.main.async {
            self.isDownloading = false
            self.lastError = error.localizedDescription
            self.continuation?.resume(throwing: error)
            self.continuation = nil
        }
    }

    static func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
