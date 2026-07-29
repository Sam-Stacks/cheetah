import SwiftUI
import LibWhisper

struct CoachView: View {
    @ObservedObject var viewModel: AppViewModel
    
    @State var answer: String
    @State var answerSelection = NSRange()
    
    @State var showError = false
    @State var errorDescription = ""
    @State var showInterviewProfile = false
    
    init(viewModel: AppViewModel) {
        self.viewModel = viewModel
        self.answer = viewModel.answer ?? ""
    }
    
    var spinner: some View {
        ProgressView().scaleEffect(0.5)
    }
    
    var hasTranscript: Bool {
        !(viewModel.transcript ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    var statusLine: some View {
        HStack(spacing: 10) {
            if let device = viewModel.selectedDevice {
                Label(device.name, systemImage: "mic.fill")
            } else {
                Label("No microphone selected", systemImage: "mic.slash")
            }

            switch viewModel.streamState {
            case .none:
                EmptyView()
            case .starting:
                Label("Loading model\u{2026}", systemImage: "hourglass")
            case .listening:
                Label(viewModel.audioLevel > 0.01 ? "Listening" : "Listening (no audio detected)",
                      systemImage: "waveform")
                    .foregroundColor(viewModel.audioLevel > 0.01 ? .green : .orange)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundColor(.red)
            }
        }
        .font(.caption)
        .lineLimit(1)
        .truncationMode(.tail)
    }

    @ViewBuilder
    var body: some View {
        Picker("Audio input device", selection: $viewModel.selectedDevice) {
            Text("-").tag(nil as CaptureDevice?)
            ForEach(viewModel.devices, id: \.self) {
                Text($0.name).tag($0 as CaptureDevice?)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        HStack {
            Label(viewModel.interviewProfileController.status.message,
                  systemImage: viewModel.interviewProfileController.status.isReady
                    ? "person.crop.circle.badge.checkmark"
                    : "person.crop.circle")
                .font(.caption)
                .foregroundColor(viewModel.interviewProfileController.status.isReady ? .green : .secondary)
                .lineLimit(1)
            Spacer()
            Button("Interview Profile…") { showInterviewProfile = true }
        }
        .sheet(isPresented: $showInterviewProfile) {
            InterviewProfileView(controller: viewModel.interviewProfileController)
        }
        statusLine
        ZStack {
            HStack(spacing: 10) {
                Button(action: {
                    viewModel.answerRequest = .answerQuestion
                }, label: {
                    Text("Answer")
                })
                Button(action: {
                    viewModel.answerRequest = .refineAnswer(selection: Range(answerSelection, in: answer))
                }, label: {
                    Text("Refine")
                })
                Button(action: {
                    viewModel.answerRequest = .analyzeCode
                }, label: {
                    Text("Analyze")
                })
            }
            .disabled((viewModel.authToken == nil || viewModel.analyzer == nil || !hasTranscript) && !viewModel.buttonsAlwaysEnabled)
            HStack {
                Spacer()
                switch viewModel.answerRequest {
                case .none:
                    spinner.hidden()
                default:
                    spinner
                }
            }
        }
        .onReceive(viewModel.$errorDescription) {
            if let error = $0 {
                self.showError = true
                self.errorDescription = error
            }
        }
        .alert(errorDescription, isPresented: $showError) {
            Button("OK", role: .cancel) {
                self.showError = false
            }
        }
        HStack {
            VStack(alignment: .leading, spacing: 20) {
                if let transcript = viewModel.transcript {
                    Text(transcript)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .font(.footnote.italic())
                }
                ScrollView {
                    if answer != "" {
                        NSTextFieldWrapper(text: $answer, selectedRange: $answerSelection)
                    }
                    if let solution = viewModel.codeAnswer {
                        HStack {
                            Text(solution)
                                .textSelection(.enabled)
                                .font(.footnote)
                                .monospaced()
                                .lineSpacing(1.2)
                            Spacer()
                        }
                    }
                }
                // Must live outside the `if answer != ""` above: that view (and this
                // handler with it) only exists once `answer` is already non-empty,
                // but this handler is the only thing that ever sets `answer` in the
                // first place -- nesting it inside created a permanent deadlock where
                // a real, non-empty viewModel.answer could never make it on screen.
                .onChange(of: viewModel.answer) {
                    self.answer = $0 ?? ""
                }
                .frame(maxHeight: 600)
            }
            Spacer()
        }
    }
}
