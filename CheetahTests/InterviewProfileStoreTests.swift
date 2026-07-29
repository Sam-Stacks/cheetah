import Foundation

private func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
private enum InterviewProfileStoreTests {
static func main() {
    let fileManager = FileManager.default
    let root = fileManager.temporaryDirectory
        .appendingPathComponent("CheetahInterviewProfileTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? fileManager.removeItem(at: root) }

    do {
        let store = InterviewProfileStore(rootDirectory: root, profileID: "fixture-profile")
    var profile = InterviewProfile.defaultProfile
    profile.isActive = true
    profile.company = "Example Health"
    profile.targetRole = "Program Coordinator"
    profile.interviewAudience = "Quality partner"
    profile.responseLength = "About one minute"
    profile.responseStyle = "Direct and conversational"
    profile.systemInstructions = "Use only the supplied fixture facts."
    profile.verifiedCandidateContext = "The candidate coordinated a generic imaging workflow."
    profile.preparedResponses = "A generic example with no personal information."

    try store.save(profile)
    let loaded = try store.load()
    require(loaded.profile == profile, "save/load should round-trip every profile field")
    require(loaded.status.isReady, "a complete active fixture profile should be ready")

    try fileManager.removeItem(at: store.systemPromptURL)
    let contextOnly = try store.load()
    require(contextOnly.profile.systemInstructions.isEmpty,
            "system_prompt.md must be optional")
    require(contextOnly.profile.verifiedCandidateContext == profile.verifiedCandidateContext,
            "practice_context.md must load independently")
    require(contextOnly.status.isReady,
            "an active context-only profile should remain usable")

    try "Updated fixture context".write(to: store.practiceContextURL, atomically: true, encoding: .utf8)
    let reloaded = try store.load()
    require(reloaded.profile.verifiedCandidateContext == "Updated fixture context",
            "each load must read the current files instead of cached initialization data")

    try fileManager.removeItem(at: store.practiceContextURL)
    try fileManager.removeItem(at: store.preparedResponsesURL)
    let emptyContent = try store.load()
    require(!emptyContent.status.isReady,
            "an active profile with no grounding content must report an error")
    require(emptyContent.status.message.contains("grounding content"),
            "missing-content error should explain what is required")

        print("PASS: InterviewProfileStoreTests")
    } catch {
        fputs("FAIL: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}
}
