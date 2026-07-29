import LibWhisper
import Combine

enum ContextKey: String {
    case transcript
    case question
    case answerInCode
    case answer
    case previousAnswer
    case highlightedAnswer
    case codeAnswer
    case browserCode
    case browserLogs
}

typealias AnalysisContext = [ContextKey: String]

extension AnalysisContext {
    var answerInCode: Bool {
        return self[.answerInCode]?.first?.lowercased() == "y"
    }
}

enum AnalysisError: Error, LocalizedError {
    case missingRequiredContextKey(ContextKey)
    case emptyTranscript

    var errorDescription: String? {
        switch self {
        case .missingRequiredContextKey(let key):
            return "The model response didn't include the expected \"\(key.rawValue)\" field. Try again, or rephrase what was said."
        case .emptyTranscript:
            return "No speech has been transcribed yet. Wait for a sentence to appear before pressing Answer."
        }
    }
}

extension PromptGenerator {
    func extractQuestion(context: AnalysisContext) throws -> ModelInput? {
        if let transcript = context[.transcript] {
            return extractQuestion(transcript: transcript)
        } else {
            throw AnalysisError.missingRequiredContextKey(.transcript)
        }
    }
    
    func answerQuestion(context: AnalysisContext) throws -> ModelInput? {
        guard let question = context[.question] else {
            throw AnalysisError.missingRequiredContextKey(.question)
        }
        if context.answerInCode {
            return nil
        } else if let answer = context[.previousAnswer] {
            return try answerQuestion(question, previousAnswer: answer)
        } else if let answer = context[.highlightedAnswer] {
            return try answerQuestion(question, highlightedAnswer: answer)
        } else {
            return try answerQuestion(question)
        }
    }
    
    func analyzeBrowserCode(context: AnalysisContext) -> ModelInput? {
        if let code = context[.browserCode], let logs = context[.browserLogs] {
            return analyzeBrowserCode(code, logs: logs, task: context[.question])
        } else {
            return nil
        }
    }
}

extension ContextKey {
    var `set`: (String, inout AnalysisContext) -> () {
        return { output, context in
            context[self] = output
        }
    }
}

let extractQuestion: (String, inout AnalysisContext) -> () = { output, context in
    let regex = /Extracted question: (?<question>[^\n]+)(?:\nAnswer in code: (?<answerInCode>Yes|No))?/.ignoresCase()
    if let match = output.firstMatch(of: regex) {
        context[.question] = String(match.question)
        if let answerInCode = match.answerInCode {
            context[.answerInCode] = String(answerInCode)
        }
    }
}

let finalAnswerRegex = /Final answer:\n(?<answer>[-•].+$)/.dotMatchesNewlines()
let answerOnlyRegex = /(?<answer>[-•].+$)/.dotMatchesNewlines()

private struct AnswerField: Decodable {
    let answer: String
}

// The model is asked for a bullet-point "Final answer:", but it doesn't
// always comply -- it may return raw JSON (e.g. `{"answer": "..."}`) or
// plain prose with no bullets at all. Rather than silently dropping the
// response when it doesn't match the expected shape, fall through JSON,
// then the bullet-point formats, then finally accept any non-empty
// plain-text response as-is so a real answer is never discarded.
let extractAnswer: (String, inout AnalysisContext) -> () = { output, context in
    let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)

    if let data = trimmed.data(using: .utf8),
       let field = try? JSONDecoder().decode(AnswerField.self, from: data) {
        let answer = field.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !answer.isEmpty {
            context[.answer] = answer
            return
        }
    }

    if let match = trimmed.firstMatch(of: finalAnswerRegex) {
        context[.answer] = String(match.answer)
        return
    }

    if let match = trimmed.firstMatch(of: answerOnlyRegex) {
        context[.answer] = String(match.answer)
        return
    }

    if !trimmed.isEmpty {
        context[.answer] = trimmed
    }
}

class ConversationAnalyzer {
    let stream: WhisperStream
    let generator: PromptGenerator
    let executor: OpenAIExecutor
    
    init(stream: WhisperStream, generator: PromptGenerator, executor: OpenAIExecutor) {
        self.stream = stream
        self.generator = generator
        self.executor = executor
    }
    
    var context = [ContextKey: String]()
    
    func answer(refine: Bool = false, selection: Range<String.Index>? = nil) async throws {
        let transcript = String(stream.segments.text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !transcript.isEmpty else {
            throw AnalysisError.emptyTranscript
        }

        // The transcript already *is* the question -- no need to make a
        // separate model call just to have OpenAI echo it back in a
        // specific "Extracted question:" format. That round-trip was a
        // single point of failure: if the model's response didn't match
        // the expected format exactly, .question was never set and the
        // whole request failed.
        var newContext: AnalysisContext = [
            .transcript: transcript,
            .question: transcript,
        ]

        if refine, let previousAnswer = context[.answer] {
            if let selection = selection {
                let highlightedAnswer = previousAnswer[..<selection.lowerBound] + " [start highlighted text] " + previousAnswer[selection] + " [end highlighted text] " + previousAnswer[selection.upperBound...]
                newContext[.highlightedAnswer] = String(highlightedAnswer)
            } else {
                newContext[.previousAnswer] = previousAnswer
            }
        }

        let chain = Prompt(generator: generator.answerQuestion,
                            updateContext: extractAnswer,
                            maxTokens: 500)

        context = try await executor.execute(chain: chain, context: newContext)
    }
    
    func analyzeCode(extensionState: BrowserExtensionState) async throws {
        guard String(stream.segments.text).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
            throw AnalysisError.emptyTranscript
        }

        let newContext: AnalysisContext = [
            .transcript: String(stream.segments.text),
            .browserCode: extensionState.codeDescription,
            .browserLogs: extensionState.logsDescription
        ]
        
        let chain = PromptChain(
            generator: generator.extractQuestion,
            updateContext: extractQuestion,
            maxTokens: 250,
            children: [
                Prompt(generator: generator.analyzeBrowserCode,
                       updateContext: ContextKey.answer.set,
                       maxTokens: 500)
            ])
        
        context = try await executor.execute(chain: chain, context: newContext)
    }
}
