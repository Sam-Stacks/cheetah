import Foundation
import Combine

struct InterviewProfile: Equatable {
    var isActive: Bool
    var company: String
    var targetRole: String
    var interviewAudience: String
    var responseLength: String
    var responseStyle: String
    var systemInstructions: String
    var verifiedCandidateContext: String
    var preparedResponses: String

    static let defaultProfile = InterviewProfile(
        isActive: false,
        company: "",
        targetRole: "",
        interviewAudience: "",
        responseLength: "30–60 seconds",
        responseStyle: "Natural, direct, and conversational",
        systemInstructions: "",
        verifiedCandidateContext: "",
        preparedResponses: ""
    )
}

struct InterviewProfileStatus: Equatable {
    enum Level: Equatable {
        case inactive
        case ready
        case error
    }

    let level: Level
    let message: String

    var isReady: Bool { level == .ready }
}

struct LoadedInterviewProfile: Equatable {
    let profile: InterviewProfile
    let status: InterviewProfileStatus
}

enum InterviewProfileError: LocalizedError {
    case metadataMissing(URL)
    case unreadable(URL, Error)
    case invalidMetadata(URL, Error)
    case notReady(String, String)
    case saveFailed(URL, Error)

    var errorDescription: String? {
        switch self {
        case .metadataMissing(let url):
            return "Interview profile metadata is missing: \(url.path)"
        case .unreadable(let url, let error):
            return "Interview profile file is unreadable: \(url.path). \(error.localizedDescription)"
        case .invalidMetadata(let url, let error):
            return "Interview profile metadata is invalid: \(url.path). \(error.localizedDescription)"
        case .notReady(let profileID, let message):
            return "Interview profile \"\(profileID)\" is not ready. \(message)"
        case .saveFailed(let url, let error):
            return "Could not save interview profile at \(url.path). \(error.localizedDescription)"
        }
    }
}

final class InterviewProfileStore {
    private struct Metadata: Codable {
        var isActive: Bool
        var company: String
        var targetRole: String
        var interviewAudience: String
        var responseLength: String
        var responseStyle: String
    }

    static var defaultRootDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Cheetah/InterviewProfiles", isDirectory: true)
    }

    let rootDirectory: URL
    let profileID: String
    private let fileManager: FileManager

    init(rootDirectory: URL = InterviewProfileStore.defaultRootDirectory,
         profileID: String,
         fileManager: FileManager = .default) {
        self.rootDirectory = rootDirectory
        self.profileID = profileID
        self.fileManager = fileManager
    }

    var directoryURL: URL { rootDirectory.appendingPathComponent(profileID, isDirectory: true) }
    var metadataURL: URL { directoryURL.appendingPathComponent("profile.json") }
    var systemPromptURL: URL { directoryURL.appendingPathComponent("system_prompt.md") }
    var practiceContextURL: URL { directoryURL.appendingPathComponent("practice_context.md") }
    var preparedResponsesURL: URL { directoryURL.appendingPathComponent("prepared_responses.md") }

    func load() throws -> LoadedInterviewProfile {
        guard fileManager.fileExists(atPath: metadataURL.path) else {
            throw InterviewProfileError.metadataMissing(metadataURL)
        }

        let metadataData: Data
        do {
            metadataData = try Data(contentsOf: metadataURL)
        } catch {
            throw InterviewProfileError.unreadable(metadataURL, error)
        }

        let metadata: Metadata
        do {
            metadata = try JSONDecoder().decode(Metadata.self, from: metadataData)
        } catch {
            throw InterviewProfileError.invalidMetadata(metadataURL, error)
        }

        let profile = InterviewProfile(
            isActive: metadata.isActive,
            company: metadata.company,
            targetRole: metadata.targetRole,
            interviewAudience: metadata.interviewAudience,
            responseLength: metadata.responseLength,
            responseStyle: metadata.responseStyle,
            systemInstructions: try readOptionalText(at: systemPromptURL),
            verifiedCandidateContext: try readOptionalText(at: practiceContextURL),
            preparedResponses: try readOptionalText(at: preparedResponsesURL)
        )

        let hasGrounding = !profile.verifiedCandidateContext.trimmed.isEmpty
            || !profile.preparedResponses.trimmed.isEmpty
        let status: InterviewProfileStatus
        if !profile.isActive {
            status = .init(level: .inactive, message: "Profile is saved but inactive.")
        } else if !hasGrounding {
            status = .init(level: .error,
                           message: "Active profile has no grounding content. Add verified candidate context or prepared responses.")
        } else {
            status = .init(level: .ready,
                           message: "Active and ready. Profile content will be sent to OpenAI when generating an answer.")
        }
        return LoadedInterviewProfile(profile: profile, status: status)
    }

    func save(_ profile: InterviewProfile) throws {
        do {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let metadata = Metadata(
                isActive: profile.isActive,
                company: profile.company,
                targetRole: profile.targetRole,
                interviewAudience: profile.interviewAudience,
                responseLength: profile.responseLength,
                responseStyle: profile.responseStyle
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(metadata).write(to: metadataURL, options: .atomic)
            try writeText(profile.systemInstructions, to: systemPromptURL)
            try writeText(profile.verifiedCandidateContext, to: practiceContextURL)
            try writeText(profile.preparedResponses, to: preparedResponsesURL)
        } catch {
            throw InterviewProfileError.saveFailed(directoryURL, error)
        }
    }

    static func discoverProfileIDs(rootDirectory: URL = defaultRootDirectory,
                                   fileManager: FileManager = .default) -> [String] {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return urls.filter {
            (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                && fileManager.fileExists(atPath: $0.appendingPathComponent("profile.json").path)
        }.map(\.lastPathComponent).sorted()
    }

    static func preferredProfileID(rootDirectory: URL = defaultRootDirectory,
                                   fileManager: FileManager = .default) -> String? {
        let ids = discoverProfileIDs(rootDirectory: rootDirectory, fileManager: fileManager)
        return ids.first { id in
            let store = InterviewProfileStore(rootDirectory: rootDirectory, profileID: id, fileManager: fileManager)
            return (try? store.load().profile.isActive) == true
        } ?? ids.first
    }

    private func readOptionalText(at url: URL) throws -> String {
        guard fileManager.fileExists(atPath: url.path) else { return "" }
        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw InterviewProfileError.unreadable(url, error)
        }
    }

    private func writeText(_ text: String, to url: URL) throws {
        if text.isEmpty {
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
        } else {
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

@MainActor
final class InterviewProfileController: ObservableObject {
    @Published var profileID: String
    @Published var availableProfileIDs: [String] = []
    @Published var profile = InterviewProfile.defaultProfile
    @Published var status = InterviewProfileStatus(level: .inactive, message: "No interview profile loaded.")

    private let rootDirectory: URL

    init(rootDirectory: URL = InterviewProfileStore.defaultRootDirectory) {
        self.rootDirectory = rootDirectory
        self.profileID = InterviewProfileStore.preferredProfileID(rootDirectory: rootDirectory) ?? "Default"
        reload()
    }

    var directoryPath: String {
        InterviewProfileStore(rootDirectory: rootDirectory, profileID: profileID).directoryURL.path
    }

    func select(_ id: String) {
        profileID = id
        reload()
    }

    func save() {
        do {
            try InterviewProfileStore(rootDirectory: rootDirectory, profileID: profileID).save(profile)
            reload()
        } catch {
            status = .init(level: .error, message: error.localizedDescription)
        }
    }

    func reload() {
        availableProfileIDs = InterviewProfileStore.discoverProfileIDs(rootDirectory: rootDirectory)
        do {
            let loaded = try InterviewProfileStore(rootDirectory: rootDirectory, profileID: profileID).load()
            profile = loaded.profile
            status = loaded.status
        } catch InterviewProfileError.metadataMissing {
            profile = .defaultProfile
            status = .init(level: .inactive,
                           message: "No saved profile at \(directoryPath). Enter values and choose Save.")
        } catch {
            status = .init(level: .error, message: error.localizedDescription)
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
