import SwiftUI

struct InterviewProfileView: View {
    @ObservedObject var controller: InterviewProfileController

    private var statusColor: Color {
        switch controller.status.level {
        case .ready: return .green
        case .inactive: return .secondary
        case .error: return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Interview Profile").font(.title2.bold())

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

            Text("Stored locally at \(controller.directoryPath)")
                .font(.caption2)
                .foregroundColor(.secondary)
                .textSelection(.enabled)

            HStack {
                Spacer()
                Button("Reload") { controller.reload() }
                Button("Save") { controller.save() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(minWidth: 620, minHeight: 720)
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
