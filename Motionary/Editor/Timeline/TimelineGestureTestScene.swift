// Deterministic Debug-only fixture that exercises the production timeline gestures.
#if DEBUG
    import SwiftUI

    struct TimelineGestureTestScene: View {
        @StateObject private var viewModel: EditorViewModel
        @State private var pixelsPerSecond: CGFloat = 88
        private let includesKeyframes: Bool

        init() {
            let includesAudioLayer = ProcessInfo.processInfo.arguments.contains("--layer-mute-tests")
            let includesKeyframes = ProcessInfo.processInfo.arguments.contains("--timeline-keyframe-tests")
            self.includesKeyframes = includesKeyframes
            let tracks = (1...16).map { index -> TimelineTrack in
                if includesAudioLayer && index == 2 {
                    return TimelineTrack(id: Self.identifier(index + 100), name: "Audio", kind: .audio)
                }
                let testsKeyframes = includesKeyframes && index == 1
                var item = TextTimelineItem(
                    id: Self.identifier(index), name: "Item \(index)", text: "Test",
                    timelineStart: 0.5, duration: testsKeyframes ? 6 : 2
                )
                if testsKeyframes {
                    item.visuals.transform.positionX.keyframes = [Keyframe(time: 0.6, value: 0.5)]
                }
                return TimelineTrack(
                    id: Self.identifier(index + 100), name: "Layer \(index)", kind: .text,
                    items: [.text(item)]
                )
            }
            _viewModel = StateObject(
                wrappedValue: EditorViewModel(
                    projectID: UUID(), projectStore: ProjectStore(),
                    initialContent: ProjectContent(editorProject: EditorProject(title: "Gesture tests", tracks: tracks))
                ))
        }

        private static func identifier(_ index: Int) -> UUID {
            UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(index)))
        }

        var body: some View {
            VStack(spacing: 20) {
                TimelineGestureTestStatus(
                    viewModel: viewModel, pixelsPerSecond: pixelsPerSecond, includesKeyframes: includesKeyframes)
                CoreTimelineView(viewModel: viewModel, pixelsPerSecond: $pixelsPerSecond, workspaceContext: workspaceContext)
                    .frame(height: 300)
                if includesKeyframes {
                    SectionKeyframeButton(viewModel: viewModel, itemID: Self.identifier(1), section: .transform, isEnabled: true)
                }
                Button("Deselect") { viewModel.deselectTimeline() }
                Button("Set playing") { viewModel.isPlaying = true }
            }
            .padding(12)
        }

        private var workspaceContext: TimelineWorkspaceContext? {
            guard includesKeyframes else { return nil }
            return TimelineWorkspaceContext(
                itemID: Self.identifier(1), activeSection: .transform,
                activeEffectID: nil, graphSegment: nil, viewModel: viewModel
            )
        }
    }

    private struct TimelineGestureTestStatus: View {
        let viewModel: EditorViewModel
        let pixelsPerSecond: CGFloat
        let includesKeyframes: Bool
        @ObservedObject private var selection: SelectionState
        @ObservedObject private var timeline: TimelineState
        @ObservedObject private var playback: PlaybackState

        init(viewModel: EditorViewModel, pixelsPerSecond: CGFloat, includesKeyframes: Bool) {
            self.viewModel = viewModel
            self.pixelsPerSecond = pixelsPerSecond
            self.includesKeyframes = includesKeyframes
            _selection = ObservedObject(wrappedValue: viewModel.selectionState)
            _timeline = ObservedObject(wrappedValue: viewModel.timelineState)
            _playback = ObservedObject(wrappedValue: viewModel.playbackState)
        }

        var body: some View {
            let items = viewModel.project.tracks.flatMap(\.items)
            let first = items.first { $0.id.uuidString.hasSuffix("000000000001") }
            VStack {
                Text(selection.clipID?.uuidString ?? "none").accessibilityIdentifier("test-selection")
                Text(String(format: "%.3f", first?.timelineStart ?? -1)).accessibilityIdentifier("test-start")
                Text(String(format: "%.3f", first?.placementDuration ?? -1)).accessibilityIdentifier("test-duration")
                Text(
                    String(
                        viewModel.project.tracks.firstIndex { track in
                            track.items.contains { $0.id.uuidString.hasSuffix("000000000001") }
                        } ?? -1)
                ).accessibilityIdentifier("test-first-track-index")
                Text(playback.isPlaying ? "playing" : "paused").accessibilityIdentifier("test-playback")
                Text(String(format: "%.3f", playback.currentTime))
                    .accessibilityIdentifier("test-time")
                    .accessibilityValue(String(describing: pixelsPerSecond))
                if includesKeyframes {
                    let times = first?.keyframeTimes(in: .transform) ?? []
                    Text(String(times.count)).accessibilityIdentifier("test-keyframe-count")
                    Text(String(format: "%.3f", times.last ?? -1)).accessibilityIdentifier("test-last-keyframe")
                }
            }
            .font(.caption2)
        }
    }
#endif
