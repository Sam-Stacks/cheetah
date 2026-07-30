import Foundation

private func requireEqual(_ actual: String?, _ expected: String, _ message: String) {
    guard actual == expected else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
private enum AnswerParserTests {
    static func main() {
        requireEqual(
            AnswerParser.parse("Clinical-imaging and medical-software environments are regulated."),
            "Clinical-imaging and medical-software environments are regulated.",
            "hyphenated opening word must be preserved byte-for-byte"
        )
        requireEqual(
            AnswerParser.parse("I bring more than ten years of clinical-imaging experience."),
            "I bring more than ten years of clinical-imaging experience.",
            "plain prose must be preserved byte-for-byte"
        )
        requireEqual(AnswerParser.parse("Paris."), "Paris.",
                     "short plain text must be preserved byte-for-byte")
        requireEqual(
            AnswerParser.parse(#"{"answer":"Clinical-imaging experience matters."}"#),
            "Clinical-imaging experience matters.",
            "JSON answer content must retain the complete first word"
        )
        requireEqual(
            AnswerParser.parse("Final answer:\n• Clinical-imaging experience matters."),
            "• Clinical-imaging experience matters.",
            "labeled bullet output must retain the complete first word"
        )

        print("PASS: AnswerParserTests")
    }
}
