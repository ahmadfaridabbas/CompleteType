import CryptoKit
import Foundation

/// A model file the app can fetch, pinned to one exact version.
public struct ModelFile: Sendable {
    public let name: String, title: String, url: URL, bytes: Int64, sha256: String
    public init(name: String, title: String, url: URL, bytes: Int64, sha256: String) {
        self.name = name; self.title = title; self.url = url; self.bytes = bytes; self.sha256 = sha256
    }
    public static let gemma = ModelFile(
        name: "gemma-4-E2B-it-Q4_0.gguf", title: "Gemma 4 E2B",
        url: URL(string: "https://huggingface.co/ggml-org/gemma-4-E2B-it-GGUF/resolve/2a8538c2e2d4687953a86c422c7c623cfd022880/gemma-4-E2B-it-Q4_0.gguf")!,
        bytes: 2_841_481_184, sha256: "8e30dff3ac4c8434c49a7036fa15564bdbb6044e42bf04550bf1a096ad7e6a52")
}

/// Downloads a model, checks it is intact and puts it in place.
public final class ModelDownloader: NSObject, ObservableObject, URLSessionDownloadDelegate, @unchecked Sendable {
    public enum State: Equatable, Sendable { case idle, downloading(Double), checking, done, failed(String) }

    /// Changed on the main queue only.
    @Published public private(set) var state = State.idle
    private let file: ModelFile
    private let folder: URL
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var resumeData: Data?

    public init(file: ModelFile, folder: URL) { self.file = file; self.folder = folder }

    public var isBusy: Bool {
        switch state { case .downloading, .checking: true; default: false }
    }

    /// Call on the main queue. Picks up where a stopped download left off.
    public func start() {
        guard !isBusy else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let free = try folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage ?? .max
            guard free > file.bytes + 500_000_000 else {
                let need = ByteCountFormatter.string(fromByteCount: file.bytes + 500_000_000, countStyle: .file)
                state = .failed("Not enough free space. \(need) is needed.")
                return
            }
        } catch { state = .failed(error.localizedDescription); return }
        state = .downloading(0)
        let s = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        session = s
        let t = resumeData.map { s.downloadTask(withResumeData: $0) } ?? s.downloadTask(with: file.url)
        resumeData = nil
        task = t
        t.resume()
    }

    /// Call on the main queue.
    public func stop() {
        guard case .downloading = state else { return }
        state = .idle
        task?.cancel { data in DispatchQueue.main.async { self.resumeData = data } }
    }

    private func set(_ s: State) { DispatchQueue.main.async { self.state = s } }

    public func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData: Int64, totalBytesWritten n: Int64, totalBytesExpectedToWrite: Int64) {
        let f = min(1, Double(n) / Double(file.bytes))
        DispatchQueue.main.async {
            // Publish whole steps only, so the window is not redrawn constantly.
            if case .downloading(let old) = self.state, f - old >= 0.005 { self.state = .downloading(f) }
        }
    }

    public func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo tmp: URL) {
        guard (t.response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? false else {
            return set(.failed("The download server did not send the model. Try again later."))
        }
        set(.checking)
        do {
            guard try Self.hash(tmp) == file.sha256 else {
                return set(.failed("The downloaded file was damaged, so it was discarded. Try again."))
            }
            let target = folder.appending(path: file.name)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: tmp, to: target)
            set(.done)
        } catch { set(.failed(error.localizedDescription)) }
    }

    public func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        s.finishTasksAndInvalidate()
        guard let e = error as NSError?, e.code != NSURLErrorCancelled else { return }
        let data = e.userInfo[NSURLSessionDownloadTaskResumeData] as? Data
        DispatchQueue.main.async { self.resumeData = data; self.state = .failed(e.localizedDescription) }
    }

    static func hash(_ url: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        var sha = SHA256()
        while try autoreleasepool(invoking: {
            guard let d = try h.read(upToCount: 4 << 20), !d.isEmpty else { return false }
            sha.update(data: d)
            return true
        }) {}
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
