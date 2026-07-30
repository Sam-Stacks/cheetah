import Combine
import Foundation

enum DiagnosticState: Equatable {
    case notRun
    case running
    case passed
    case failed
}

struct DiagnosticCheck: Equatable {
    var state: DiagnosticState
    var message: String

    static let notRun = DiagnosticCheck(state: .notRun, message: "Not run.")
    static func running(_ message: String) -> DiagnosticCheck { .init(state: .running, message: message) }
    static func passed(_ message: String) -> DiagnosticCheck { .init(state: .passed, message: message) }
    static func failed(_ message: String) -> DiagnosticCheck { .init(state: .failed, message: message) }
}

struct DiagnosticRenderObservation: Equatable {
    let displayedText: String
    let firstVisibleCharacter: Character?
    let selectionLocation: Int
    let verticalOffset: CGFloat
}

enum DiagnosticAnswerParser {
    static func parse(_ rawResponse: String?) -> String? {
        guard var raw = rawResponse?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }

        if raw.hasPrefix("```") {
            raw = raw
                .replacingOccurrences(of: "```json", with: "")
                .replacingOccurrences(of: "```", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let data = raw.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data),
           let value = answerValue(in: json)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !value.isEmpty {
            return value
        }

        return raw
    }

    static func identifiesParis(_ answer: String?) -> Bool {
        guard let answer else { return false }
        return answer.range(of: #"\bparis\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func answerValue(in value: Any) -> String? {
        if let string = value as? String { return string }
        if let array = value as? [Any] {
            return array.lazy.compactMap(answerValue).first
        }
        guard let dictionary = value as? [String: Any] else { return nil }

        for key in ["answer", "content", "text"] {
            if let value = dictionary[key], let answer = answerValue(in: value) { return answer }
        }
        for key in ["message", "choices", "data", "response"] {
            if let value = dictionary[key], let answer = answerValue(in: value) { return answer }
        }
        return nil
    }
}

enum DiagnosticRenderVerifier {
    static func passed(expectedAnswer: String, observation: DiagnosticRenderObservation) -> Bool {
        observation.displayedText == expectedAnswer
            && observation.firstVisibleCharacter == expectedAnswer.first
            && observation.selectionLocation == 0
            && abs(observation.verticalOffset) < 1
    }
}

struct LiveDiagnosticOutcome: Equatable {
    let connection: DiagnosticCheck
    let response: DiagnosticCheck
    let overall: DiagnosticCheck
}

enum InterviewDiagnosticsEngine {
    static let question = "What is the capital of France?"
    static let stubAnswer = "Paris."

    typealias LiveRequest = (_ apiKey: String, _ question: String) async throws -> String?

    static func runLive(apiKey: String?, request: LiveRequest) async -> LiveDiagnosticOutcome {
        guard let apiKey, !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            let message = "No saved OpenAI API key is available."
            return .init(connection: .failed(message),
                         response: .failed("Response parsing was not run."),
                         overall: .failed(message))
        }

        do {
            let rawResponse = try await request(apiKey, question)
            let connection = DiagnosticCheck.passed("OpenAI returned a response.")
            guard let parsed = DiagnosticAnswerParser.parse(rawResponse) else {
                let message = "OpenAI returned an empty response."
                return .init(connection: connection,
                             response: .failed(message),
                             overall: .failed(message))
            }
            guard DiagnosticAnswerParser.identifiesParis(parsed) else {
                let message = "Parsed a non-empty answer, but it did not identify Paris."
                return .init(connection: connection,
                             response: .failed(message),
                             overall: .failed(message))
            }
            return .init(connection: connection,
                         response: .passed("Parsed a non-empty answer identifying Paris."),
                         overall: .passed("Live OpenAI self-test passed."))
        } catch {
            let underlyingMessage = error.localizedDescription
                .replacingOccurrences(of: apiKey, with: "[redacted]")
            return .init(connection: .failed(underlyingMessage),
                         response: .failed("Response parsing was not run."),
                         overall: .failed(underlyingMessage))
        }
    }
}

@MainActor
final class InterviewDiagnosticsController: ObservableObject {
    @Published var offlineUI = DiagnosticCheck.notRun
    @Published var openAIConnection = DiagnosticCheck.notRun
    @Published var responseParsing = DiagnosticCheck.notRun
    @Published var overall = DiagnosticCheck.notRun
    @Published var lastTestTime: Date?
    @Published var renderedAnswer = ""
    @Published var renderedSelection = NSRange(location: 0, length: 0)

    private var liveTestWasRun = false

    func runOffline() {
        offlineUI = .running("Rendering the generic stub answer…")
        lastTestTime = Date()
        renderedAnswer = ""
        renderedSelection = NSRange(location: 0, length: 0)

        DispatchQueue.main.async { [weak self] in
            self?.renderedAnswer = InterviewDiagnosticsEngine.stubAnswer
        }
    }

    func recordOfflineRendering(_ observation: DiagnosticRenderObservation) {
        if DiagnosticRenderVerifier.passed(expectedAnswer: InterviewDiagnosticsEngine.stubAnswer,
                                           observation: observation) {
            offlineUI = .passed("Displayed “Paris.” from its first character and reset scrolling to the top.")
        } else {
            offlineUI = .failed("The stub answer did not render from its first character at the top.")
        }
        updateOverall()
    }

    func runLive(apiKey: String?, request: @escaping InterviewDiagnosticsEngine.LiveRequest) async {
        liveTestWasRun = true
        openAIConnection = .running("Contacting OpenAI…")
        responseParsing = .running("Waiting for a response…")
        overall = .running("Running live OpenAI self-test…")
        lastTestTime = Date()

        let outcome = await InterviewDiagnosticsEngine.runLive(apiKey: apiKey, request: request)
        openAIConnection = outcome.connection
        responseParsing = outcome.response
        updateOverall(liveOutcome: outcome.overall)
    }

    private func updateOverall(liveOutcome: DiagnosticCheck? = nil) {
        if offlineUI.state == .running || openAIConnection.state == .running || responseParsing.state == .running {
            overall = .running("A self-test is running…")
        } else if offlineUI.state == .failed {
            overall = .failed("Offline UI/rendering self-test failed.")
        } else if liveTestWasRun {
            guard offlineUI.state == .passed else {
                overall = .failed("Run and pass the offline UI/rendering self-test.")
                return
            }
            if let liveOutcome, liveOutcome.state == .failed {
                overall = liveOutcome
            } else {
                overall = openAIConnection.state == .passed && responseParsing.state == .passed
                    ? .passed("Offline and live self-tests passed.")
                    : .failed("One or more self-tests failed.")
            }
        } else if offlineUI.state == .passed {
            overall = .passed("Offline UI/rendering self-test passed. Live test is optional.")
        } else {
            overall = .notRun
        }
    }
}
