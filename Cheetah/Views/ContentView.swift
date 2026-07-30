import SwiftUI
import LibWhisper

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel
    
    @ViewBuilder
    var body: some View {
        Group {
            if viewModel.authToken?.isEmpty == false {
                VStack(spacing: 16) {
                    switch viewModel.downloadState {
                    case .pending:
                        Text("Downloading \(viewModel.whisperModel)...")

                    case .failed(let error):
                        if let error = error {
                            Text("Failed to download model. \(error.localizedDescription)")
                        } else {
                            Text("Failed to download model. An unknown error occurred.")
                        }

                    case .completed:
                        CoachView(viewModel: viewModel)
                    }
                }
                .padding()
            } else {
                AuthTokenView(storedToken: viewModel.$authToken,
                              useGPT4: viewModel.$useGPT4.nonEmpty)
            }
        }
        .frame(minWidth: 560, minHeight: 440)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            ContentView(viewModel: previewViewModel())
                .previewDisplayName("Answer Ready")

            ContentView(viewModel: previewViewModel(isGenerating: true))
                .previewDisplayName("Generating")

            ContentView(viewModel: previewViewModel(includeAnswer: false))
                .previewDisplayName("Waiting for Answer")
        }
        .previewLayout(.fixed(width: 720, height: 600))
        .preferredColorScheme(.dark)
    }

    @MainActor
    private static func previewViewModel(isGenerating: Bool = false,
                                         includeAnswer: Bool = true) -> AppViewModel {
        let previewRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("CheetahGenericPreviewProfiles", isDirectory: true)
        let profileController = InterviewProfileController(rootDirectory: previewRoot)
        profileController.status = .init(level: .ready, message: "Generic fixture profile is ready.")

        let viewModel = AppViewModel(interviewProfileController: profileController)
        let previewDevice = CaptureDevice(id: 0, name: "Interview Audio")
        viewModel.devices = [previewDevice]
        viewModel.selectedDevice = previewDevice
        viewModel.buttonsAlwaysEnabled = true
        viewModel.authToken = "preview-token"
        viewModel.downloadState = .completed
        viewModel.transcript = "Tell me about a time you aligned clinical and technical teams around a difficult delivery risk."
        if includeAnswer {
            viewModel.answer = """
            I bring a structured, cross-functional approach to complex delivery risks. In one project, clinical and technical stakeholders were working from different assumptions about requirements and timing. I aligned the owners around a shared plan, made dependencies and decisions visible, and established a clear escalation path for unresolved risks. That gave each team the context needed to drive follow-through without losing sight of the clinical objective. I would bring that same combination of translation, visibility, and execution leadership to this role.
            """
        }
        if isGenerating {
            viewModel.answerRequest = .answerQuestion
        }
        return viewModel
    }
}

extension Binding where Value == Bool? {
    var nonEmpty: Binding<Bool> {
        Binding<Bool>(
            get: { self.wrappedValue ?? false },
            set: { self.wrappedValue = $0 }
        )
    }
}
