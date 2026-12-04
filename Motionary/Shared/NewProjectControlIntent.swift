import AppIntents

enum MotionaryControlDestination: String, AppEnum {
    case newProject

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Motionary action")
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .newProject: "New Project"
    ]
}

struct NewProjectControlIntent: OpenIntent {
    static let controlKind = "com.moysoft.motionary.new-project"
    static let title: LocalizedStringResource = "New Project"

    @Parameter(title: "Action")
    var target: MotionaryControlDestination

    init() { target = .newProject }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !MOTIONARY_WIDGET_EXTENSION
        HomeScreenActions.shared.pendingAction = .newProject
        #endif
        return .result()
    }
}
