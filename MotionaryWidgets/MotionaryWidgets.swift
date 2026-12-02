import AppIntents
import SwiftUI
import WidgetKit

private struct ProjectEntry: TimelineEntry {
    let date: Date
    let projects: [WidgetProject]
}

private struct ProjectProvider: TimelineProvider {
    func placeholder(in context: Context) -> ProjectEntry {
        ProjectEntry(date: .now, projects: [WidgetProject(id: UUID(), title: "My Project", updatedAt: .now, posterFile: nil)])
    }

    func getSnapshot(in context: Context, completion: @escaping (ProjectEntry) -> Void) {
        let projects = WidgetSnapshot.read()
        completion(projects.isEmpty && context.isPreview ? placeholder(in: context) : ProjectEntry(date: .now, projects: projects))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProjectEntry>) -> Void) {
        completion(Timeline(entries: [ProjectEntry(date: .now, projects: WidgetSnapshot.read())], policy: .never))
    }
}

private struct ProjectTile: View {
    let project: WidgetProject

    private var poster: UIImage? {
        guard let filename = project.posterFile, let directory = WidgetSnapshot.directory else { return nil }
        return UIImage(contentsOfFile: directory.appendingPathComponent(filename).path)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            GeometryReader { geometry in
                ZStack {
                    Rectangle().fill(.secondary.opacity(0.13))
                    if let poster {
                        Image(uiImage: poster)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    } else {
                        Image(systemName: "film.stack").font(.title2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }
            Text(project.title).font(.caption.weight(.semibold)).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ProjectWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProjectEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(family == .systemSmall ? "Continue Editing" : "Recent Projects")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
            if entry.projects.isEmpty {
                Link(destination: URL(string: "motionary://new-project")!) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "plus.circle.fill").font(.title2)
                        Text("Create your first project").font(.caption.weight(.medium))
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            } else {
                GeometryReader { geometry in
                    let projects = Array(entry.projects.prefix(family == .systemSmall ? 1 : 3))
                    let tileWidth = max(0, (geometry.size.width - CGFloat(projects.count - 1) * 10) / CGFloat(projects.count))
                    HStack(spacing: 10) {
                        ForEach(projects) { project in
                            Link(destination: URL(string: "motionary://project/\(project.id.uuidString)")!) {
                                ProjectTile(project: project)
                            }
                            .frame(width: tileWidth, height: geometry.size.height)
                        }
                    }
                }
            }
        }
        .containerBackground(.background, for: .widget)
        .privacySensitive()
    }
}

private struct ProjectWidget: Widget {
    let kind = WidgetSnapshot.kind
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ProjectProvider()) { entry in
            ProjectWidgetView(entry: entry)
        }
        .configurationDisplayName("Recent Projects")
        .description("Continue working on your recent Motionary projects.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct NewProjectControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.moysoft.motionary.new-project") {
            ControlWidgetButton(action: NewProjectControlIntent()) {
                Label("New Project", systemImage: "plus.square")
            }
        }
        .displayName("New Project")
        .description("Start a new Motionary project.")
    }
}

@main
struct MotionaryWidgetBundle: WidgetBundle {
    var body: some Widget {
        ProjectWidget()
        NewProjectControl()
    }
}
