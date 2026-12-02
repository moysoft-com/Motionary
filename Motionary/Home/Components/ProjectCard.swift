// Project card presentation and asynchronously generated cover artwork.

import SwiftUI
import UIKit

struct ProjectCard: View {
    @Binding var project: Project
    let isRenaming: Bool
    let onOpen: () -> Void
    let onRename: () -> Void
    let onRenameCommit: () -> Void
    let onDelete: () -> Void
    let onExport: () -> Void
    @ObservedObject var projectStore: ProjectStore

    @State private var coverImage: UIImage?
    @State private var confirmsProjectDeletion = false
    @State private var confirmsContextProjectDeletion = false
    @State private var deleteConfirmationHapticTrigger = UUID()
    @State private var contextDeleteConfirmationHapticTrigger = UUID()
    @FocusState private var isProjectNameFocused: Bool

    var body: some View {
        ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 10) {
                    cover
                        .frame(maxWidth: .infinity)
                        .frame(height: 100)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .motionaryGlassEffect(in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                    if isRenaming {
                        HStack(spacing: 8) {
                            TextField("Project name", text: $project.title)
                                .textFieldStyle(.plain)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(MotionaryTheme.textPrimary)
                                .lineLimit(1)
                                .multilineTextAlignment(.leading)
                                .submitLabel(.done)
                                .focused($isProjectNameFocused)
                                .onAppear { isProjectNameFocused = true }
                                .onSubmit(onRenameCommit)

                            Button(action: onRenameCommit) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(MotionaryTheme.accent)
                                    .frame(width: 28, height: 28)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Confirm project name")
                        }
                    } else {
                        HStack {
                            Text(project.title)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(MotionaryTheme.textPrimary)
                                .lineLimit(1)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Menu {
                                Button("Share Project", systemImage: "square.and.arrow.up", action: onExport)
                                Button("Rename", systemImage: "pencil", action: onRename)
                                DeleteMenuButton {
                                    deleteConfirmationHapticTrigger = UUID()
                                    confirmsProjectDeletion = true
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.primary)
                                    .frame(width: 16, height: 16)
                                    .clipShape(Rectangle())
                            }
                            .confirmationDialog(
                                "Delete project?",
                                isPresented: $confirmsProjectDeletion,
                                titleVisibility: .visible
                            ) {
                                Button("Delete Project", role: .destructive, action: onDelete)
                                    .keyboardShortcut(.defaultAction)
                                Button("Cancel", role: .cancel) {}
                            } message: {
                                Text("This cannot be undone.")
                            }
                        }
                    }

                    Text("\(project.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(MotionaryTheme.textSecondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .motionaryGlass(cornerRadius: 20)
            }
        .contentShape(Rectangle())
        .onTapGesture { if !isRenaming { onOpen() } }
        .contextMenu {
            Button("Share Project", systemImage: "square.and.arrow.up", action: onExport)
            Button("Rename", systemImage: "pencil", action: onRename)
            DeleteMenuButton {
                contextDeleteConfirmationHapticTrigger = UUID()
                confirmsContextProjectDeletion = true
            }
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if !isRenaming { onOpen() } }
        .sensoryFeedback(.error, trigger: deleteConfirmationHapticTrigger)
        .sensoryFeedback(.error, trigger: contextDeleteConfirmationHapticTrigger)
        .confirmationDialog(
            "Delete project?",
            isPresented: $confirmsContextProjectDeletion,
            titleVisibility: .visible
        ) {
            Button("Delete Project", role: .destructive, action: onDelete)
                .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
        .task(id: "\(project.id.uuidString)-\(project.updatedAt.timeIntervalSinceReferenceDate)-\(projectStore.posterRevision)") {
            coverImage = await ProjectCoverLoader.cover(for: project, projectStore: projectStore)
        }
    }

    @ViewBuilder
    private var cover: some View {
        GeometryReader { geo in
            ZStack {
                if let coverImage {
                    Image(uiImage: coverImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
                        .clipped()
                } else {
                    ZStack {
                        LinearGradient(
                            colors: [Color.primary.opacity(0.12), Color.primary.opacity(0.035)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: "film.stack")
                            .font(.title2)
                            .foregroundStyle(MotionaryTheme.accent)
                    }
                }
            }

        }
        .frame(maxWidth: .infinity)
        .frame(height: 100)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

enum ProjectCoverLoader {
    static func cover(for project: Project, projectStore: ProjectStore) async -> UIImage? {
        guard let url = projectStore.existingPosterURL(for: project.id) else { return nil }
        return await Task<UIImage?, Never>.detached(priority: .utility) {
            guard let data = try? Data(contentsOf: url) else { return nil }
            return UIImage(data: data)
        }.value
    }
}
