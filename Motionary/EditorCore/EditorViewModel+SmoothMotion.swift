import AVFoundation
import Foundation
import os

struct SmoothMotionRecoveryRequest: Equatable {
    let source: URL
    let recipe: SmoothMotionRecipe
}

enum SmoothMotionPreviewStatus: Equatable {
    case preparing
    case updating
    case unavailable
}

extension EditorViewModel {
    func recoverMissingSmoothMotion(in preview: PreparedPreview) {
        let instruction = preview.videoComposition?.instructions.first as? MotionaryVideoCompositionInstruction
        let preparedIDs = Set((instruction?.clips ?? [])
            .compactMap { clip in clip.temporalSource?.activeSmoothMotion == nil ? nil : clip.clipID })
        let frameRate = project.renderSettings.frameRate
        var requests: [UUID: SmoothMotionRecoveryRequest] = [:]
        for track in project.tracks where track.kind == .visual && !track.isMuted {
            for case .media(let item) in track.items where item.usesSmoothMotion && item.canUseSmoothMotion {
                guard !preparedIDs.contains(item.id), item.sourceRange.duration > 0,
                    let source = project.mediaLibrary[item.mediaID]?.url
                else { continue }
                requests[item.id] = SmoothMotionRecoveryRequest(source: source,
                    recipe: item.smoothMotionRecipe(frameRate: frameRate))
            }
        }

        guard requests != smoothMotionRecoveryRequests else {
            if smoothMotionRecoveryTask == nil, smoothMotionPreviewStatus.values.contains(.updating) {
                // A fresh graph still could not open the generated file.
                smoothMotionPreviewStatus = smoothMotionPreviewStatus.mapValues { _ in .unavailable }
            }
            return
        }
        let previousRequests = smoothMotionRecoveryRequests
        let previousStatus = smoothMotionPreviewStatus
        cancelSmoothMotionRecovery()
        guard !requests.isEmpty else { return }
        smoothMotionRecoveryRequests = requests
        smoothMotionPreviewStatus = requests.mapValues { _ in .preparing }
        let pending = requests.filter { id, request in
            previousRequests[id] != request || previousStatus[id] != .unavailable
        }
        for id in requests.keys where pending[id] == nil {
            smoothMotionPreviewStatus[id] = .unavailable
        }
        guard !pending.isEmpty else { return }

        smoothMotionRecoveryTask = Task { [weak self] in
            defer { if !Task.isCancelled { self?.smoothMotionRecoveryTask = nil } }
            var preparedMedia = false
            for (id, request) in pending {
                do {
                    try Task.checkCancellation()
                    _ = try await SmoothMotion.prepare(source: request.source, recipe: request.recipe, progress: { _ in })
                    try Task.checkCancellation()
                    self?.smoothMotionPreviewStatus[id] = .updating
                    preparedMedia = true
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.smoothMotionPreviewStatus[id] = .unavailable
                    AppLogger.rendering.warning("Could not restore Smooth Motion for \(id, privacy: .public): \(error.localizedDescription, privacy: .public)")
                }
            }
            if preparedMedia { self?.schedulePreparedMediaRefresh() }
        }
    }

    func cancelSmoothMotionRecovery() {
        smoothMotionRecoveryTask?.cancel()
        smoothMotionRecoveryTask = nil
        smoothMotionRecoveryRequests = [:]
        if !smoothMotionPreviewStatus.isEmpty { smoothMotionPreviewStatus = [:] }
    }

    func prepareSmoothMotion(for itemID: UUID, mode: SmoothMotionMode) {
        guard !isPerformingLongTask, analysisTask == nil, exportTask == nil,
            let location = project.itemLocation(id: itemID),
            !project.tracks[location.track].isLocked,
            case .media(let item) = project.tracks[location.track].items[location.item],
            item.canUseSmoothMotion,
            let source = project.mediaLibrary[item.mediaID]?.url
        else { return }

        finishInteractiveEdit()
        pausePlaybackForEditing()
        let frameRate = project.renderSettings.frameRate
        let recipe = item.smoothMotionRecipe(frameRate: frameRate, mode: mode)
        let jobID = UUID()
        smoothMotionJobID = jobID
        analysisState = EditorAnalysisState(kind: .smoothMotion, progress: 0)
        analysisTask = Task { [weak self] in
            defer {
                if let self, self.smoothMotionJobID == jobID {
                    self.smoothMotionJobID = nil
                    self.analysisState = nil
                    self.analysisTask = nil
                }
            }
            do {
                _ = try await SmoothMotion.prepare(source: source, recipe: recipe) { [weak self] progress in
                    await self?.updateSmoothMotionProgress(progress, jobID: jobID)
                }
                try Task.checkCancellation()
                guard let self, self.smoothMotionJobID == jobID,
                    case .media(var current) = self.project.item(id: itemID),
                    self.project.renderSettings.frameRate == frameRate,
                    current.canUseSmoothMotion, current.smoothMotionRecipe(frameRate: frameRate, mode: mode) == recipe,
                    self.project.mediaLibrary[current.mediaID]?.url == source
                else { return }
                let needsRefresh = current.usesSmoothMotion && current.smoothMotionMode == mode
                current.usesSmoothMotion = true
                current.smoothMotionMode = mode
                self.mutateProject { project in
                    project.replaceItem(id: itemID, with: .media(current))
                }
                if needsRefresh {
                    self.renderService.invalidatePreviewGraph()
                    self.schedulePreviewRebuild(seekTo: self.currentTime, delay: false,
                        invalidation: [.previewFrame, .compositionTopology])
                }
                self.showConfirmation("Smooth Motion ready")
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.smoothMotionJobID == jobID, !Task.isCancelled else { return }
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func disableSmoothMotion(for id: UUID) {
        guard !isPerformingLongTask, let location = project.itemLocation(id: id),
            !project.tracks[location.track].isLocked,
            case .media(var item) = project.tracks[location.track].items[location.item]
        else { return }
        item.usesSmoothMotion = false
        mutateProject { $0.replaceItem(id: id, with: .media(item)) }
    }

    private func updateSmoothMotionProgress(_ progress: Double, jobID: UUID) {
        guard smoothMotionJobID == jobID, let state = analysisState,
            state.kind == .smoothMotion, progress > state.progress else { return }
        analysisState?.progress = progress
    }
}
