import AppKit
import LibWhisper
import SwiftUI

struct CoachView: View {
    @ObservedObject var viewModel: AppViewModel

    @State private var answer: String
    @State private var answerSelection = NSRange()
    @State private var showError = false
    @State private var errorDescription = ""
    @State private var showInterviewProfile = false
    @State private var transcriptExpanded = true
    @State private var copiedAnswer = false

    init(viewModel: AppViewModel) {
        self.viewModel = viewModel
        _answer = State(initialValue: viewModel.answer ?? "")
    }

    private var hasTranscript: Bool {
        !(viewModel.transcript ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isGenerating: Bool {
        if case .none = viewModel.answerRequest { return false }
        return true
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            transcriptPanel
            answerPanel
            actionBar
        }
        .sheet(isPresented: $showInterviewProfile) {
            InterviewProfileView(controller: viewModel.interviewProfileController)
        }
        .onReceive(viewModel.$errorDescription) {
            if let error = $0 {
                showError = true
                errorDescription = error
            }
        }
        .onChange(of: viewModel.answer) {
            answer = $0 ?? ""
        }
        .alert(errorDescription, isPresented: $showError) {
            Button("OK", role: .cancel) { showError = false }
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Interview Copilot")
                    .font(.title2.bold())
                Spacer()
                Button("Interview Profile…") { showInterviewProfile = true }
                    .accessibilityHint("Opens local interview profile settings")
            }

            HStack(spacing: 8) {
                listeningBadge
                StatusBadge(
                    title: viewModel.interviewProfileController.status.isReady ? "Profile Ready" : "Profile Needs Attention",
                    systemImage: viewModel.interviewProfileController.status.isReady
                        ? "person.crop.circle.badge.checkmark"
                        : "person.crop.circle.badge.exclamationmark",
                    color: viewModel.interviewProfileController.status.isReady ? .green : .orange
                )
                StatusBadge(
                    title: isGenerating ? "Generating" : "Ready",
                    systemImage: isGenerating ? "sparkles" : "checkmark.circle",
                    color: isGenerating ? .blue : .secondary,
                    showsProgress: isGenerating
                )
                Spacer(minLength: 8)
                Picker("Microphone", selection: $viewModel.selectedDevice) {
                    Text("Select Microphone").tag(nil as CaptureDevice?)
                    ForEach(viewModel.devices, id: \.self) {
                        Text($0.name).tag($0 as CaptureDevice?)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 190)
                .accessibilityLabel("Audio input device")
            }
        }
        .padding(.horizontal, 4)
    }

    private var transcriptPanel: some View {
        GroupBox {
            DisclosureGroup(isExpanded: $transcriptExpanded) {
                ScrollView {
                    Text(viewModel.transcript ?? "Waiting for the interviewer…")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .font(.callout)
                        .foregroundColor(hasTranscript ? .primary : .secondary)
                        .textSelection(.enabled)
                        .padding(.top, 6)
                }
                .frame(maxHeight: 92)
            } label: {
                Label("Live Transcript", systemImage: "waveform")
                    .font(.headline)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var answerPanel: some View {
        GroupBox {
            VStack(spacing: 0) {
                HStack {
                    Label("Suggested Answer", systemImage: "text.bubble")
                        .font(.headline)
                    Spacer()
                    Button(action: copyAnswer) {
                        Label(copiedAnswer ? "Copied" : "Copy Answer",
                              systemImage: copiedAnswer ? "checkmark" : "doc.on.doc")
                    }
                    .disabled(answer.isEmpty)
                    .accessibilityHint("Copies the complete suggested answer to the clipboard")
                }
                .padding(.bottom, 8)

                Divider()

                if answer.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "text.bubble")
                            .font(.largeTitle)
                            .foregroundColor(.secondary)
                        Text("No Suggested Answer Yet")
                            .font(.headline)
                        Text("Select a microphone and use Answer when a question appears in the transcript.")
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 8) {
                        NSTextFieldWrapper(text: $answer, selectedRange: $answerSelection)
                            .accessibilityLabel("Suggested answer")

                        if let solution = viewModel.codeAnswer, !solution.isEmpty {
                            Divider()
                            ScrollView {
                                Text(solution)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .font(.footnote.monospaced())
                                    .textSelection(.enabled)
                            }
                            .frame(maxHeight: 130)
                            .accessibilityLabel("Analysis details")
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var actionBar: some View {
        HStack(spacing: 8) {
            Button("Answer") { viewModel.answerRequest = .answerQuestion }
                .keyboardShortcut(.return, modifiers: [.command])
            Button("Refine") {
                viewModel.answerRequest = .refineAnswer(selection: Range(answerSelection, in: answer))
            }
            Button("Analyze") { viewModel.answerRequest = .analyzeCode }

            Spacer()

            if isGenerating {
                ProgressView().controlSize(.small)
                Text("Generating response…")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .disabled((viewModel.authToken == nil || viewModel.analyzer == nil || !hasTranscript)
                  && !viewModel.buttonsAlwaysEnabled)
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var listeningBadge: some View {
        switch viewModel.streamState {
        case .none:
            StatusBadge(title: "Not Listening", systemImage: "mic.slash", color: .secondary)
        case .starting:
            StatusBadge(title: "Model Loading", systemImage: "hourglass", color: .orange, showsProgress: true)
        case .listening:
            StatusBadge(
                title: viewModel.audioLevel > 0.01 ? "Listening" : "Listening · Quiet",
                systemImage: "waveform",
                color: viewModel.audioLevel > 0.01 ? .green : .orange
            )
        case .failed:
            StatusBadge(title: "Audio Error", systemImage: "exclamationmark.triangle.fill", color: .red)
        }
    }

    private func copyAnswer() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(answer, forType: .string)
        copiedAnswer = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            copiedAnswer = false
        }
    }
}

private struct StatusBadge: View {
    let title: String
    let systemImage: String
    let color: Color
    var showsProgress = false

    var body: some View {
        HStack(spacing: 5) {
            if showsProgress {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: systemImage)
            }
            Text(title)
        }
        .font(.caption.weight(.medium))
        .foregroundColor(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(color.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}
