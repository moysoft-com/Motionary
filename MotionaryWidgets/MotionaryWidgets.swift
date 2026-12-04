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
    private let posterShape = RoundedRectangle(cornerRadius: 9)

    private var poster: UIImage? {
        guard let filename = project.posterFile, let directory = WidgetSnapshot.directory else { return nil }
        return UIImage(contentsOfFile: directory.appendingPathComponent(filename).path)
    }

    var body: some View {
        VStack(alignment: .center, spacing: 7) {
            GeometryReader { geometry in
                let poster = poster
                ZStack {
                    Rectangle().fill(.secondary.opacity(0.13))
                    if let poster {
                        Image(uiImage: poster)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .clipShape(posterShape)
                .overlay {
                    if poster != nil {
                        Color.clear
                            .motionaryGlassEffect(in: posterShape, materialFallback: false)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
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
            HStack {
                Text(family == .systemSmall ? "Continue Editing" : "Recent Projects")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Image("MotionarySF")
                    .font(.system(size: 16, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color(red: 0.44, green: 0.84, blue: 1))
                    .accessibilityHidden(true)
            }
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
                    if #available(iOS 26.0, *), projects.count > 1 {
                        GlassEffectContainer(spacing: 10) {
                            projectTiles(projects, width: tileWidth, height: geometry.size.height)
                        }
                    } else {
                        projectTiles(projects, width: tileWidth, height: geometry.size.height)
                    }
                }
            }
        }
        .containerBackground(.background, for: .widget)
    }

    private func projectTiles(_ projects: [WidgetProject], width: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 10) {
            ForEach(projects) { project in
                Link(destination: URL(string: "motionary://project/\(project.id.uuidString)")!) {
                    ProjectTile(project: project)
                }
                .privacySensitive()
                .frame(width: width, height: height)
            }
        }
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
        StaticControlConfiguration(kind: NewProjectControlIntent.controlKind) {
            ControlWidgetButton(action: NewProjectControlIntent()) {
                Label {
                    Text("New Project")
                } icon: {
                    Image("MotionaryNewProjectSF", bundle: .main)
                }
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
