import Foundation

private func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

private func chatText(_ input: ModelInput) -> (system: String, user: String) {
    guard case .chatPrompt(let system, let user, _) = input else {
        fputs("FAIL: expected chat prompt\n", stderr)
        exit(1)
    }
    return (system, user)
}

@main
private enum PromptGeneratorInterviewProfileTests {
    static func main() {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("CheetahPromptGeneratorTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? fileManager.removeItem(at: root) }

        do {
            let store = InterviewProfileStore(rootDirectory: root, profileID: "fixture-profile")
            var profile = InterviewProfile.defaultProfile
            profile.isActive = true
            profile.company = "Example Health"
            profile.targetRole = "Program Coordinator"
            profile.interviewAudience = "Quality partner"
            profile.responseLength = "about one minute"
            profile.responseStyle = "plain spoken"
            profile.verifiedCandidateContext = "Verified fixture fact A."
            profile.preparedResponses = "Prepared fixture story B."
            try store.save(profile)

            let generator = PromptGenerator(profileRootDirectory: root, profileIDProvider: { "fixture-profile" })
            let answer = chatText(try generator.answerQuestion("What did you coordinate?"))
            require(answer.system.contains("first person"), "answer should apply interview response rules")
            require(answer.user.contains("Verified fixture fact A."), "answer should include verified context")
            require(answer.user.contains("Prepared fixture story B."), "answer should include prepared responses")

            try "Verified fixture fact C.".write(to: store.practiceContextURL, atomically: true, encoding: .utf8)
            let refined = chatText(try generator.answerQuestion("Can you clarify?", previousAnswer: "Earlier answer"))
            require(refined.user.contains("Verified fixture fact C."), "refine should reload current profile files")
            require(refined.user.contains("PREVIOUS ANSWER"), "refine should include the earlier answer")

            let expanded = chatText(try generator.answerQuestion(
                "Can you expand?",
                highlightedAnswer: "[start highlighted text]fixture[end highlighted text]"
            ))
            require(expanded.user.contains("ANSWER WITH HIGHLIGHT MARKERS"),
                    "highlight expansion should use the active profile path")
            require(expanded.user.contains("Verified fixture fact C."),
                    "highlight expansion should load the current profile")

            print("PASS: PromptGeneratorInterviewProfileTests")
        } catch {
            fputs("FAIL: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}
