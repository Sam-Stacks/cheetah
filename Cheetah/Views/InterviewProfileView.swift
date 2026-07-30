import SwiftUI

struct InterviewProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("authToken") private var authToken: String?
    @ObservedObject var controller: InterviewProfileController
    @StateObject private var diagnostics = InterviewDiagnosticsController()

    private var statusColor: Color {
        switch controller.status.level {
        case .ready: return .green
        case .inactive: return .secondary
        case .error: return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Interview Profile").font(.title2.bold())
                Spacer()
                Button("Reload") { controller.reload() }
                Button("Save") { controller.save() }
                    .keyboardShortcut(.defaultAction)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            HStack {
                if !controller.availableProfileIDs.isEmpty {
                    Picker("Profile", selection: Binding(
                        get: { controller.profileID },
                        set: { controller.select($0) }
                    )) {
                        ForEach(controller.availableProfileIDs, id: \.self) { Text($0).tag($0) }
                    }
                }
                Toggle("Active", isOn: $controller.profile.isActive)
                    .toggleStyle(.switch)
            }

            Label(controller.status.message,
                  systemImage: controller.status.isReady ? "checkmark.circle.fill" : "info.circle.fill")
                .foregroundColor(statusColor)
                .font(.callout)

            Text("Privacy: When this profile is active, its system instructions, verified candidate context, and prepared responses are sent to OpenAI with each generated answer.")
                .font(.caption)
                .foregroundColor(.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Form {
                        TextField("Company", text: $controller.profile.company)
                        TextField("Target role", text: $controller.profile.targetRole)
                        TextField("Interview audience", text: $controller.profile.interviewAudience)
                        TextField("Response length", text: $controller.profile.responseLength)
                        TextField("Response style", text: $controller.profile.responseStyle)

                        ProfileTextEditor(title: "System instructions", text: $controller.profile.systemInstructions)
                        ProfileTextEditor(title: "Verified candidate context", text: $controller.profile.verifiedCandidateContext)
                        ProfileTextEditor(title: "Prepared stories / responses", text: $controller.profile.preparedResponses)
                    }
                    .formStyle(.grouped)
                    .frame(minHeight: 620)

                    InterviewDiagnosticsView(controller: diagnostics, authToken: authToken)
                }
            }

            Text("Stored locally at \(controller.directoryPath)")
                .font(.caption2)
                .foregroundColor(.secondary)
                .textSelection(.enabled)
        }
        .padding()
        .frame(minWidth: 620, idealWidth: 680, minHeight: 480, idealHeight: 720)
    }
}

private struct InterviewDiagnosticsView: View {
    @ObservedObject var controller: InterviewDiagnosticsController
    let authToken: String?
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 14) {
                Text("The offline test uses the fixed question “What is the capital of France?” and the stub answer “Paris.” It does not use the microphone, network, API key, active profile, or personal content.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Button("Run Offline Test") { controller.runOffline() }
                    .disabled(controller.offlineUI.state == .running)

                NSTextFieldWrapper(text: $controller.renderedAnswer,
                                   selectedRange: $controller.renderedSelection,
                                   onScrollReset: controller.recordOfflineRendering)
                    .frame(minHeight: 62, idealHeight: 72)
                    .background(Color(nsColor: .textBackgroundColor).opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("Offline self-test answer")

                Divider()

                Text("Optional live test")
                    .font(.headline)
                Text("Run Live Test sends one small generic question to OpenAI. It uses the saved API key without displaying or changing it, and it does not load or send the active interview profile.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Button("Run Live Test") {
                    Task {
                        await controller.runLive(apiKey: authToken) { apiKey, question in
                            let openAI = OpenAISwift(authToken: apiKey)
                            let result = try await openAI.sendChat(
                                with: [
                                    ChatMessage(role: .system,
                                                content: "Answer the generic factual question with only the city name."),
                                    ChatMessage(role: .user, content: question)
                                ],
                                model: .chat(.chatgpt),
                                maxTokens: 16)
                            if let error = result.error { throw error }
                            return result.choices?.first?.message.content
                        }
                    }
                }
                .disabled(controller.openAIConnection.state == .running)

                VStack(alignment: .leading, spacing: 8) {
                    DiagnosticResultRow(title: "Offline UI / rendering", check: controller.offlineUI)
                    DiagnosticResultRow(title: "OpenAI connection", check: controller.openAIConnection)
                    DiagnosticResultRow(title: "Response / parsing", check: controller.responseParsing)
                    DiagnosticResultRow(title: "Overall", check: controller.overall)
                    HStack(alignment: .firstTextBaseline) {
                        Text("Last test time").fontWeight(.semibold)
                        Spacer()
                        Text(controller.lastTestTime?.formatted(date: .abbreviated, time: .standard) ?? "Not run")
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .font(.callout)
            }
            .padding(.top, 12)
        } label: {
            Label("Diagnostics", systemImage: "stethoscope")
                .font(.headline)
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .contain)
    }
}

private struct DiagnosticResultRow: View {
    let title: String
    let check: DiagnosticCheck

    private var presentation: (icon: String, color: Color) {
        switch check.state {
        case .notRun: return ("minus.circle", .secondary)
        case .running: return ("clock.arrow.circlepath", .blue)
        case .passed: return ("checkmark.circle.fill", .green)
        case .failed: return ("xmark.octagon.fill", .red)
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: presentation.icon)
                .foregroundColor(presentation.color)
                .accessibilityHidden(true)
            Text(title).fontWeight(.semibold)
            Spacer(minLength: 16)
            Text(check.message)
                .foregroundColor(check.state == .failed ? .red : .secondary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ProfileTextEditor: View {
    let title: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline)
            TextEditor(text: $text)
                .font(.body)
                .frame(minHeight: 110)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.25)))
        }
    }
}
