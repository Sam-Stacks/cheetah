import AVFoundation

public struct Segment {
    let text: String
    let t0: Int64
    let t1: Int64
}

public typealias OrderedSegments = [Segment]

public extension OrderedSegments {
    var text: any StringProtocol {
        map { $0.text }.joined()
    }
}

public enum StreamState: Equatable {
    case starting
    case listening
    case failed(String)
}

public enum StreamError: Error, LocalizedError {
    case audioDeviceUnavailable(String)
    case unknownLanguage
    case modelLoadFailed(URL)
    case transcriptionFailed

    public var errorDescription: String? {
        switch self {
        case .audioDeviceUnavailable(let name):
            return "Couldn't open microphone \"\(name)\". It may be in use by another app, or no longer connected."
        case .unknownLanguage:
            return "Unsupported transcription language configuration."
        case .modelLoadFailed(let url):
            return "Failed to load the Whisper model at \(url.path). The download may be incomplete or corrupt \u{2014} try restarting the app to re-download it."
        case .transcriptionFailed:
            return "Transcription stopped unexpectedly while processing audio."
        }
    }
}

public class WhisperStream: Thread {
    let waiter = DispatchGroup()

    @Published public private(set) var segments = OrderedSegments()
    @Published public private(set) var alive = true
    @Published public private(set) var state = StreamState.starting
    @Published public private(set) var level: Float = 0

    let model: URL
    let device: CaptureDevice?
    let window: TimeInterval

    public init(model: URL, device: CaptureDevice? = nil, window: TimeInterval = 300) {
        self.model = model
        self.device = device
        self.window = window
        super.init()
    }
    
    public override func start() {
        waiter.enter()
        super.start()
    }
    
    public override func main() {
        task()
        waiter.leave()
    }
    
    public func join() {
        waiter.wait()
    }
    
    func task() {
        model.path.withCString { modelCStr in
            var params = stream_default_params()
            params.model = modelCStr

            if let device = device {
                params.capture_id = device.id
            }

            var initError = STREAM_OK
            let ctx = stream_init(params, &initError)
            if ctx == nil {
                state = .failed(mapError(initError).localizedDescription)
                alive = false
                return
            }

            state = .listening

            while !self.isCancelled {
                let errno = stream_run(ctx, Unmanaged.passUnretained(self).toOpaque()) {
                    return Unmanaged<WhisperStream>.fromOpaque($3!).takeUnretainedValue().callback(
                        text: $0 != nil ? String(cString: $0!) : nil,
                        t0: $1,
                        t1: $2
                    )
                }
                level = stream_last_level(ctx)
                if errno != 0 {
                    if !self.isCancelled {
                        state = .failed(StreamError.transcriptionFailed.localizedDescription)
                    }
                    break
                }
            }

            stream_free(ctx)
            alive = false
        }
    }

    private func mapError(_ error: stream_error_t) -> StreamError {
        switch error {
        case STREAM_ERR_AUDIO_DEVICE:
            return .audioDeviceUnavailable(device?.name ?? "default device")
        case STREAM_ERR_UNKNOWN_LANGUAGE:
            return .unknownLanguage
        case STREAM_ERR_MODEL_LOAD:
            return .modelLoadFailed(model)
        default:
            return .transcriptionFailed
        }
    }
    
    func callback(text: String?, t0: Int64, t1: Int64) -> Int32 {
        if segments.isEmpty || text == nil {
            segments.append(Segment(text: "", t0: -1, t1: -1))
        }
        if let text = text {
            segments[segments.count - 1] = Segment(text: text, t0: t0, t1: t1)
        }
        
        var k = 0
        for segment in segments {
            if let last = segments.last, last.t0 - segment.t0 > Int64(window * 1000) {
                k += 1
            }
        }
        segments.removeFirst(k)
        
        return 0
    }
}
