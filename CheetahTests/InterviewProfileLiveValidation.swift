import Foundation

@main
private enum InterviewProfileLiveValidation {
    static func main() async {
        let arguments = CommandLine.arguments
        guard arguments.count >= 3 else {
            fputs("Usage: validation <profile-id> <question> [<question> ...]\n", stderr)
            exit(2)
        }

        let profileID = arguments[1]
        let store = InterviewProfileStore(profileID: profileID)
        do {
            let loaded = try store.load()
            guard loaded.status.isReady else {
                fputs("Profile is not ready: \(loaded.status.message)\n", stderr)
                exit(2)
            }
        } catch {
            fputs("Profile load failed: \(error.localizedDescription)\n", stderr)
            exit(2)
        }

        guard let authToken = UserDefaults(suiteName: "org.phrack.Cheetah")?.string(forKey: "authToken"),
              !authToken.isEmpty else {
            fputs("No Cheetah OpenAI API key is available in local preferences.\n", stderr)
            exit(2)
        }

        let generator = PromptGenerator(profileIDProvider: { profileID })
        let executor = OpenAIExecutor(authToken: authToken, useGPT4: true)

        for question in arguments.dropFirst(2) {
            do {
                let input = try generator.answerQuestion(question)
                let output: String?
                switch input {
                case .chatPrompt(let system, let user, let model):
                    output = try await executor.execute(
                        messages: [
                            ChatMessage(role: .system, content: system),
                            ChatMessage(role: .user, content: user)
                        ],
                        model: .chat(executor.adjustModel(model)),
                        maxTokens: 500
                    )
                case .messages(let messages, let model):
                    output = try await executor.execute(
                        messages: messages,
                        model: .chat(executor.adjustModel(model)),
                        maxTokens: 500
                    )
                case .prompt:
                    output = nil
                }
                print("QUESTION: \(question)\nANSWER: \(output ?? "<no answer>")\n")
            } catch {
                fputs("Generation failed for \(question): \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
    }
}
