// Project metadata, content, and imported-media persistence.

import Foundation
import WidgetKit

enum ProjectStoreError: LocalizedError {
    case mediaCopyFailed(String)

    var errorDescription: String? {
        switch self {
        case .mediaCopyFailed(let message):
            "The media could not be copied into the project: \(message)"
        }
    }
}

/// Owns dashboard projects and their on-disk content directories.
final class ProjectStore: ObservableObject {
    private static let lastOpenedProjectKey = "motionary.lastOpenedProjectID"

    var lastOpenedProject: Project? {
        if let value = UserDefaults.standard.string(forKey: Self.lastOpenedProjectKey),
            let id = UUID(uuidString: value),
            let project = projects.first(where: { $0.id == id }) {
            return project
        }
        return projects.max { $0.updatedAt < $1.updatedAt }
    }

    func recordOpenedProject(_ id: UUID) {
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return }
        UserDefaults.standard.set(id.uuidString, forKey: Self.lastOpenedProjectKey)
        projects[index].updatedAt = Date()
        sortProjectsByLastEdited()
    }
    @Published var projects: [Project] = [] {
        didSet {
            save()
            if !isLoading { scheduleWidgetSnapshot() }
        }
    }
    @Published private(set) var posterRevision: Int = 0

    private let storageURL: URL
    let repository: ProjectRepository
    private var contentCache: [UUID: ProjectContent] = [:]
    private var contentWarmupTasks: [UUID: Task<Void, Never>] = [:]
    private var posterTasks: [UUID: Task<Void, Never>] = [:]
    private var posterGenerations: [UUID: UUID] = [:]
    private var posterPreparationIDs: Set<UUID> = []
    private let posterVersion = "2"
    private var isLoading = false
    private let fileManager = FileManager.default
    private var widgetSnapshotTask: Task<Void, Never>?

    init() {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let rootURL = documentsURL ?? FileManager.default.temporaryDirectory
        storageURL = rootURL
            .appendingPathComponent("projects.json")
        repository = ProjectRepository(rootURL: rootURL)
        load()
        warmRecentProjectContent()
        scheduleWidgetSnapshot()
    }

    @MainActor
    func importArchive(at url: URL, id: UUID = UUID()) async throws {
        guard !projects.contains(where: { $0.id == id }) else { return }
        let accessible = url.startAccessingSecurityScopedResource()
        defer { if accessible { url.stopAccessingSecurityScopedResource() } }
        let folder = projectFolderURL(for: id)
        do {
            var imported = try await Task.detached(priority: .userInitiated) {
                try ProjectArchive.extract(url: url, to: folder, projectID: id)
            }.value
            imported.editorProject.updatedAt = Date()
            try await repository.save(imported, projectID: id)
            recordSavedContent(imported, projectID: id)
            notePosterChanged()
            schedulePosterRender(for: imported.editorProject, projectID: id)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    func addProject(title: String? = nil) -> Project {
        let newProject = Project(title: title ?? "Project #\(projects.count + 1)")
        projects.append(newProject)
        sortProjectsByLastEdited()
        return newProject
    }

    func deleteProject(with id: UUID) {
        projects.removeAll { $0.id == id }
        deleteContent(for: id)
    }

    func finalizeRename(projectID: UUID) {
        guard let index = projects.firstIndex(where: { $0.id == projectID }) else { return }
        let trimmedTitle = projects[index].title
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmedTitle.isEmpty ? "Untitled Project" : trimmedTitle
        projects[index].title = title
        projects[index].updatedAt = Date()
        sortProjectsByLastEdited()

        let repository = repository
        Task {
            do {
                _ = try await repository.load(
                    projectID: projectID,
                    preferredTitle: title
                )
            } catch ProjectRepositoryError.missingContent {
                try? await repository.save(
                    ProjectContent(editorProject: EditorProject.empty(title: title)),
                    projectID: projectID
                )
            } catch {
                AppLogger.persistence.error(
                    "Failed to synchronize renamed project: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }
        guard let data = try? Data(contentsOf: storageURL) else { return }
        do {
            let loadedProjects = try JSONDecoder().decode([Project].self, from: data)
            projects = loadedProjects.sorted { $0.updatedAt > $1.updatedAt }
        } catch {
            AppLogger.persistence.error("Failed to load projects: \(error.localizedDescription, privacy: .public)")
        }
    }

    func save() {
        guard !isLoading else { return }
        do {
            let data = try JSONEncoder().encode(projects)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            AppLogger.persistence.error("Failed to save projects: \(error.localizedDescription, privacy: .public)")
        }
    }

    func recordSavedContent(_ content: ProjectContent, projectID: UUID) {
        contentCache[projectID] = content
        syncProjectMetadata(projectID: projectID, content: content)
    }

    func cachedContent(for projectID: UUID) -> ProjectContent? {
        contentCache[projectID]
    }

    func bestAvailableContent(for project: Project) -> ProjectContent {
        contentCache[project.id] ?? ProjectContent(editorProject: EditorProject.empty(title: project.title))
    }

    func warmContent(for project: Project) {
        guard contentCache[project.id] == nil,
            contentWarmupTasks[project.id] == nil
        else { return }

        let projectID = project.id
        let title = project.title
        let repository = repository
        contentWarmupTasks[projectID] = Task { @MainActor [weak self] in
            defer {
                self?.contentWarmupTasks[projectID] = nil
            }
            do {
                let result = try await repository.load(
                    projectID: projectID,
                    preferredTitle: title
                )
                guard !Task.isCancelled else { return }
                self?.contentCache[projectID] = result.content
            } catch ProjectRepositoryError.missingContent {
                let content = ProjectContent(editorProject: EditorProject.empty(title: title))
                self?.contentCache[projectID] = content
            } catch {
                AppLogger.persistence.warning(
                    "Failed to warm project content: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    func storeMedia(from url: URL, projectID: UUID) throws -> URL {
        let folderURL = projectFolderURL(for: projectID)
        if url.deletingLastPathComponent() == folderURL {
            return url
        }
        let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
        let destinationURL = folderURL.appendingPathComponent("\(UUID().uuidString).\(ext)")
        do {
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.copyItem(at: url, to: destinationURL)
            return destinationURL
        } catch {
            AppLogger.persistence.error("Failed to store media: \(error.localizedDescription, privacy: .public)")
            throw ProjectStoreError.mediaCopyFailed(error.localizedDescription)
        }
    }

    func resolvedMediaURL(_ url: URL, projectID: UUID) -> URL {
        if fileManager.fileExists(atPath: url.path) {
            return url
        }

        let candidate = projectFolderURL(for: projectID).appendingPathComponent(url.lastPathComponent)
        if fileManager.fileExists(atPath: candidate.path) {
            return candidate
        }

        return url
    }

    func derivedMediaURL(fileName: String, projectID: UUID) -> URL {
        projectFolderURL(for: projectID).appendingPathComponent(fileName)
    }

    func posterURL(for projectID: UUID) -> URL {
        projectFolderURL(for: projectID).appendingPathComponent("poster.png")
    }

    func existingPosterURL(for projectID: UUID) -> URL? {
        let url = posterURL(for: projectID)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func removePoster(for projectID: UUID) {
        let url = posterURL(for: projectID)
        if fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
        notePosterChanged()
    }

    @MainActor
    func preparePosterIfNeeded(for project: Project) {
        let folder = projectFolderURL(for: project.id)
        let versionURL = folder.appendingPathComponent("poster.version")
        guard (try? String(contentsOf: versionURL, encoding: .utf8)) != posterVersion,
              posterTasks[project.id] == nil,
              posterPreparationIDs.insert(project.id).inserted else { return }
        Task { [weak self, repository] in
            guard let self else { return }
            defer { self.posterPreparationIDs.remove(project.id) }
            do {
                let content = try await repository.load(projectID: project.id, preferredTitle: project.title).content
                guard self.projects.contains(where: { $0.id == project.id }),
                      self.posterTasks[project.id] == nil else { return }
                self.schedulePosterRender(for: content.editorProject, projectID: project.id)
            } catch ProjectRepositoryError.missingContent {
                return
            } catch {
                AppLogger.persistence.warning("Failed to prepare project poster: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    @MainActor
    func schedulePosterRender(for project: EditorProject, projectID: UUID) {
        posterTasks[projectID]?.cancel()
        let outputURL = posterURL(for: projectID)
        try? fileManager.removeItem(at: outputURL.deletingLastPathComponent().appendingPathComponent("poster.version"))
        let generation = UUID()
        posterGenerations[projectID] = generation
        posterTasks[projectID] = Task(priority: .utility) { [weak self] in
            defer {
                if self?.posterGenerations[projectID] == generation {
                    self?.posterTasks[projectID] = nil
                    self?.posterGenerations[projectID] = nil
                }
            }
            do {
                try await ProjectPosterService.shared.renderPoster(for: project, outputURL: outputURL)
                guard !Task.isCancelled, let self,
                    self.projects.contains(where: { $0.id == projectID }) else { return }
                try? self.posterVersion.data(using: .utf8)?.write(
                    to: outputURL.deletingLastPathComponent().appendingPathComponent("poster.version"), options: .atomic
                )
                self.notePosterChanged()
            } catch is CancellationError {
                return
            } catch ProjectPosterError.noVisualContent {
                guard !Task.isCancelled else { return }
                guard let self, self.projects.contains(where: { $0.id == projectID }) else { return }
                self.removePoster(for: projectID)
                try? self.posterVersion.data(using: .utf8)?.write(
                    to: outputURL.deletingLastPathComponent().appendingPathComponent("poster.version"), options: .atomic
                )
            } catch {
                AppLogger.rendering.warning(
                    "Failed to render project poster: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    func notePosterChanged() {
        posterRevision &+= 1
        scheduleWidgetSnapshot()
    }

    private func scheduleWidgetSnapshot() {
        widgetSnapshotTask?.cancel()
        widgetSnapshotTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            self.writeWidgetSnapshot()
        }
    }

    private func writeWidgetSnapshot() {
        guard let directory = WidgetSnapshot.directory else { return }
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let recent = Array(projects.sorted { $0.updatedAt > $1.updatedAt }.prefix(3))
            let entries = recent.map { project in
                let filename = "\(project.id.uuidString).png"
                let destination = directory.appendingPathComponent(filename)
                var posterFile: String?
                if let source = existingPosterURL(for: project.id) {
                    let sourceDate = (try? source.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                    let copiedDate = (try? destination.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                    if let sourceDate, let copiedDate, copiedDate >= sourceDate {
                        posterFile = filename
                    } else if let data = try? Data(contentsOf: source),
                              (try? data.write(to: destination, options: .atomic)) != nil {
                        posterFile = filename
                    }
                } else {
                    try? fileManager.removeItem(at: destination)
                }
                return WidgetProject(id: project.id, title: project.title, updatedAt: project.updatedAt, posterFile: posterFile)
            }
            let data = try JSONEncoder().encode(entries)
            try data.write(to: directory.appendingPathComponent("projects.json"), options: .atomic)
            let used = Set(entries.compactMap(\.posterFile))
            for url in try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                where url.pathExtension == "png" && !used.contains(url.lastPathComponent) {
                try? fileManager.removeItem(at: url)
            }
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshot.kind)
        } catch {
            AppLogger.persistence.warning("Failed to update project widgets: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func deleteContent(for projectID: UUID) {
        posterTasks[projectID]?.cancel()
        posterTasks[projectID] = nil
        posterGenerations[projectID] = nil
        contentCache[projectID] = nil
        contentWarmupTasks[projectID]?.cancel()
        contentWarmupTasks[projectID] = nil
        let contentURL = contentURL(for: projectID)
        if fileManager.fileExists(atPath: contentURL.path) {
            try? fileManager.removeItem(at: contentURL)
        }
        let folderURL = projectFolderURL(for: projectID)
        if fileManager.fileExists(atPath: folderURL.path) {
            try? fileManager.removeItem(at: folderURL)
        }
    }

    private func contentURL(for projectID: UUID) -> URL {
        projectFolderURL(for: projectID).appendingPathComponent("content.json")
    }

    func projectFolderURL(for projectID: UUID) -> URL {
        let documentsURL =
            fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let folderURL = documentsURL.appendingPathComponent("project_\(projectID.uuidString)", isDirectory: true)
        if !fileManager.fileExists(atPath: folderURL.path) {
            try? fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true)
        }
        return folderURL
    }

    private func syncProjectMetadata(projectID: UUID, content: ProjectContent) {
        if let index = projects.firstIndex(where: { $0.id == projectID }) {
            // Loading older content must not undo the timestamp recorded when
            // the project was opened in the dashboard.
            projects[index].updatedAt = max(projects[index].updatedAt, content.editorProject.updatedAt)
        } else {
            projects.append(
                Project(
                    id: projectID,
                    title: content.editorProject.title,
                    createdAt: content.editorProject.createdAt,
                    updatedAt: content.editorProject.updatedAt
                )
            )
        }
        sortProjectsByLastEdited()
    }

    private func sortProjectsByLastEdited() {
        projects.sort {
            if $0.updatedAt == $1.updatedAt {
                return $0.createdAt > $1.createdAt
            }
            return $0.updatedAt > $1.updatedAt
        }
    }

    private func warmRecentProjectContent() {
        for project in projects.prefix(12) {
            warmContent(for: project)
        }
    }
}
