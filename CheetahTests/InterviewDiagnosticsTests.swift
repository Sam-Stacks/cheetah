import Foundation

private func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

private struct FixtureNetworkError: LocalizedError {
    var errorDescription: String? { "Fixture network failure." }
}

@main
private enum InterviewDiagnosticsTests {
    static func main() async {
        require(DiagnosticAnswerParser.identifiesParis(InterviewDiagnosticsEngine.stubAnswer),
                "the offline stub should identify Paris")
        require(DiagnosticAnswerParser.parse("Paris.") == "Paris.",
                "plain text should parse")
        require(DiagnosticAnswerParser.parse(#"{"answer":"Paris."}"#) == "Paris.",
                "an answer JSON object should parse")
        require(DiagnosticAnswerParser.parse(#"{"choices":[{"message":{"content":"Paris."}}]}"#) == "Paris.",
                "an OpenAI-style JSON response should parse")
        require(DiagnosticAnswerParser.parse("   ") == nil,
                "an empty response should fail parsing")

        let missingKey = await InterviewDiagnosticsEngine.runLive(apiKey: nil) { _, _ in
            fatalError("a request must not run without a key")
        }
        require(missingKey.connection.state == .failed,
                "a missing key should fail the connection check")
        require(missingKey.overall.state == .failed,
                "a missing key should fail the overall live test")

        let networkFailure = await InterviewDiagnosticsEngine.runLive(apiKey: "generic-fixture-key") { _, _ in
            throw FixtureNetworkError()
        }
        require(networkFailure.connection.state == .failed,
                "a network failure should fail the connection check")
        require(networkFailure.connection.message == "Fixture network failure.",
                "the underlying network failure should be preserved")

        let plainSuccess = await InterviewDiagnosticsEngine.runLive(apiKey: "generic-fixture-key") { _, question in
            require(question == "What is the capital of France?", "the live question must remain generic and fixed")
            return "Paris."
        }
        require(plainSuccess.overall.state == .passed,
                "a plain-text Paris answer should pass")

        let jsonSuccess = await InterviewDiagnosticsEngine.runLive(apiKey: "generic-fixture-key") { _, _ in
            #"{"answer":"Paris."}"#
        }
        require(jsonSuccess.response.state == .passed,
                "a JSON Paris answer should pass response parsing")

        let emptyLiveResponse = await InterviewDiagnosticsEngine.runLive(apiKey: "generic-fixture-key") { _, _ in "" }
        require(emptyLiveResponse.response.state == .failed,
                "an empty live response should fail response parsing")

        let topObservation = DiagnosticRenderObservation(displayedText: "Paris.",
                                                         firstVisibleCharacter: "P",
                                                         selectionLocation: 0,
                                                         verticalOffset: 0)
        require(DiagnosticRenderVerifier.passed(expectedAnswer: "Paris.", observation: topObservation),
                "first-character and scroll-top observation should pass")

        let scrolledObservation = DiagnosticRenderObservation(displayedText: "Paris.",
                                                              firstVisibleCharacter: "a",
                                                              selectionLocation: 1,
                                                              verticalOffset: 20)
        require(!DiagnosticRenderVerifier.passed(expectedAnswer: "Paris.", observation: scrolledObservation),
                "a displaced first character and scroll offset should fail")

        print("PASS: InterviewDiagnosticsTests")
    }
}
