import Foundation

private struct AnswerField: Decodable {
    let answer: String
}

enum AnswerParser {
    private static let finalAnswerRegex = /^Final answer:\r?\n(?<answer>[-•].+)$/
        .dotMatchesNewlines()
    private static let answerOnlyRegex = /^(?<answer>[-•].+)$/
        .dotMatchesNewlines()

    /// Accepts the response formats requested by the legacy prompts while
    /// preserving ordinary prose exactly. Bullet recognition is anchored to
    /// the beginning so punctuation inside words can never remove a prefix.
    static func parse(_ output: String) -> String? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)

        if let data = trimmed.data(using: .utf8),
           let field = try? JSONDecoder().decode(AnswerField.self, from: data) {
            let answer = field.answer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !answer.isEmpty { return answer }
        }

        if let match = trimmed.firstMatch(of: finalAnswerRegex) {
            return String(match.answer)
        }

        if let match = trimmed.firstMatch(of: answerOnlyRegex) {
            return String(match.answer)
        }

        return trimmed.isEmpty ? nil : trimmed
    }
}
