import Foundation

struct WidgetProject: Codable, Identifiable {
    let id: UUID
    let title: String
    let updatedAt: Date
    let posterFile: String?
}

enum WidgetSnapshot {
    static let groupID = "group.com.moysoft.motionary"
    static let kind = "com.moysoft.motionary.projects"

    static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("ProjectWidgets", isDirectory: true)
    }

    static func read() -> [WidgetProject] {
        guard let directory, let data = try? Data(contentsOf: directory.appendingPathComponent("projects.json")),
              let projects = try? JSONDecoder().decode([WidgetProject].self, from: data) else { return [] }
        return projects
    }
}
