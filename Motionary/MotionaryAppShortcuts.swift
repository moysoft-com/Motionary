import AppIntents

struct NewProjectIntent: AppIntent {
    static var title: LocalizedStringResource = "New Project"
    static var description = IntentDescription("Start a new project in Motionary.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        HomeScreenActions.shared.pendingAction = .newProject
        return .result()
    }
}

struct OpenLastProjectIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Last Project"
    static var description = IntentDescription("Continue working on your last opened project.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        HomeScreenActions.shared.pendingAction = .lastProject
        return .result()
    }
}

struct MotionaryAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NewProjectIntent(),
            phrases: [
                "Create a new project in \(.applicationName)",
                "Start a new project in \(.applicationName)"
            ],
            shortTitle: "New Project",
            systemImageName: "plus"
        )
        AppShortcut(
            intent: OpenLastProjectIntent(),
            phrases: [
                "Open my last project in \(.applicationName)",
                "Continue my last project in \(.applicationName)"
            ],
            shortTitle: "Open Last Project",
            systemImageName: "clock.arrow.circlepath"
        )
    }
}
