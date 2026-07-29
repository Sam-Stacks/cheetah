import Foundation

extension Bundle {
    var displayName: String? {
        return object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String
    }
}

var cacheDirectory: URL {
    let parent = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    return parent.appending(path: Bundle.main.bundleIdentifier!)
}

enum ModelDownloadError: Error, LocalizedError {
    case httpStatus(Int, body: String?)
    case fileTooSmall(Int)

    var errorDescription: String? {
        switch self {
        case .httpStatus(let code, let body):
            if let body = body, !body.isEmpty {
                return "Model download failed (HTTP \(code)): \(body)"
            }
            return "Model download failed (HTTP \(code))."
        case .fileTooSmall(let size):
            return "Downloaded model file is only \(size) bytes, which is too small to be valid. The server may have returned an error page instead of the model."
        }
    }
}

class ModelDownloader {
    enum State {
        case pending
        case completed
        case failed(Error?)
    }

    @Published var state = State.pending

    let baseURL = URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main")!

    // Real ggml models start in the tens of MB (the smallest, tiny.en, is
    // ~75MB); anything drastically smaller is an error page or truncated
    // download that got saved as if it were the model.
    static let minimumValidModelSize = 10 * 1024 * 1024

    let modelName: String
    let session: URLSession
    let filename: String
    let modelURL: URL

    var task: URLSessionDownloadTask?

    init(modelName: String, configuration: URLSessionConfiguration = .default) {
        self.modelName = modelName
        session = URLSession(configuration: configuration)
        filename = "\(modelName).bin"
        modelURL = cacheDirectory.appending(path: filename)
    }

    func resume() {
        do {
            if !FileManager.default.fileExists(atPath: cacheDirectory.absoluteURL.path) {
                try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            }
        } catch {
            state = .failed(error)
            return
        }

        let destination = modelURL.absoluteURL
        if let size = try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? Int,
           size >= Self.minimumValidModelSize {
            state = .completed
            return
        } else if FileManager.default.fileExists(atPath: destination.path) {
            // A previous download left an empty/too-small/corrupt file behind
            // (e.g. an HTTP error page saved as if it were the model); remove
            // it so we re-download instead of silently treating it as valid.
            try? FileManager.default.removeItem(at: destination)
        }

        let request = URLRequest(url: baseURL.appending(path: filename))

        let task = session.downloadTask(with: request) { [weak self] location, response, error in
            guard let self = self else { return }

            if let error = error {
                self.state = .failed(error)
                return
            }

            guard let location = location else {
                self.state = .failed(nil)
                return
            }

            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                let body = (try? String(contentsOf: location, encoding: .utf8))?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                self.state = .failed(ModelDownloadError.httpStatus(httpResponse.statusCode, body: body))
                return
            }

            do {
                let attributes = try? FileManager.default.attributesOfItem(atPath: location.path)
                if let size = attributes?[.size] as? Int, size < Self.minimumValidModelSize {
                    self.state = .failed(ModelDownloadError.fileTooSmall(size))
                    return
                }

                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: location, to: destination)
                self.state = .completed
            } catch {
                self.state = .failed(error)
            }
        }
        task.resume()
        self.task = task
    }
}
