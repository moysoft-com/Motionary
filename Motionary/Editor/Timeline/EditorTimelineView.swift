// Timeline root layout, scrolling surface, playhead, and empty state.

import AVFoundation
import SwiftUI
import UIKit

/// Adds workspace keyframes and emphasis to the normal interactive timeline.
struct TimelineWorkspaceContext: Equatable {
    let itemID: UUID?
    let activeSection: KeyframeSection?
    let activeEffectID: UUID?
    let graphSegment: KeyframeSegment?
    var showsOnlySelectedTrack = false
    var viewModel: EditorViewModel? = nil

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.itemID == rhs.itemID && lhs.activeSection == rhs.activeSection
            && lhs.activeEffectID == rhs.activeEffectID && lhs.graphSegment == rhs.graphSegment
            && lhs.showsOnlySelectedTrack == rhs.showsOnlySelectedTrack
    }

    func track(in tracks: [TimelineTrack]) -> TimelineTrack? {
        guard let itemID else { return nil }
        return tracks.first { $0.items.contains { $0.id == itemID } }
    }

    func displayedTracks(in tracks: [TimelineTrack]) -> [TimelineTrack] {
        showsOnlySelectedTrack ? track(in: tracks).map { [$0] } ?? [] : tracks
    }

    var contentRevision: Int {
        var hasher = Hasher()
        hasher.combine(itemID)
        hasher.combine(showsOnlySelectedTrack)
        hasher.combine(activeSection?.rawValue)
        hasher.combine(activeEffectID)
        hasher.combine(graphSegment?.clipID)
        hasher.combine(graphSegment?.section.rawValue)
        hasher.combine(graphSegment?.effectID)
        hasher.combine(graphSegment?.startTime)
        hasher.combine(graphSegment?.endTime)
        return hasher.finalize()
    }
}

/// Interpolates the viewport itself so its original padding and masks follow the side panel.
struct TimelineViewportWidth: AnimatableModifier {
    var width: CGFloat

    var animatableData: CGFloat {
        get { width }
        set { width = newValue }
    }

    func body(content: Content) -> some View {
        content
            .frame(width: width)
            .clipped()
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}

struct CoreTimelineView: View {
    let viewModel: EditorViewModel
    @Binding var pixelsPerSecond: CGFloat
    var workspaceContext: TimelineWorkspaceContext? = nil
    var verticalPosition: TimelineVerticalScrollPosition? = nil
    var hostedWidth: CGFloat? = nil

    var body: some View {
        CoreTimelineObservationBoundary(
            viewModel: viewModel,
            pixelsPerSecond: $pixelsPerSecond,
            workspaceContext: workspaceContext,
            verticalPosition: verticalPosition,
            hostedWidth: hostedWidth
        )
        .equatable()
    }
}

private struct CoreTimelineObservationBoundary: View, Equatable {
    let viewModel: EditorViewModel
    @ObservedObject private var timelineState: TimelineState
    @ObservedObject private var selectionState: SelectionState
    @Binding var pixelsPerSecond: CGFloat
    let workspaceContext: TimelineWorkspaceContext?
    let verticalPosition: TimelineVerticalScrollPosition?
    let hostedWidth: CGFloat?
    @State private var activeClipDrag: TimelineClipDragState?
    @State private var activeTrackDrag: TimelineTrackDragState?
    @State private var activeTrimSnapTime: Double?
    @State private var activeClipSnapKey: String?
    private let trackHeight: CGFloat = 45
    private let rowSpacing: CGFloat = 6

    init(
        viewModel: EditorViewModel, pixelsPerSecond: Binding<CGFloat>, workspaceContext: TimelineWorkspaceContext?,
        verticalPosition: TimelineVerticalScrollPosition?, hostedWidth: CGFloat?
    ) {
        self.viewModel = viewModel
        _timelineState = ObservedObject(wrappedValue: viewModel.timelineState)
        _selectionState = ObservedObject(wrappedValue: viewModel.selectionState)
        _pixelsPerSecond = pixelsPerSecond
        self.workspaceContext = workspaceContext
        self.verticalPosition = verticalPosition
        self.hostedWidth = hostedWidth
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.viewModel === rhs.viewModel
            && lhs.pixelsPerSecond == rhs.pixelsPerSecond
            && lhs.workspaceContext == rhs.workspaceContext
            && lhs.verticalPosition === rhs.verticalPosition
            && lhs.hostedWidth == rhs.hostedWidth
    }

    var body: some View {
        GeometryReader { geometry in
            CoreTimelineLayout(
                viewModel: viewModel,
                snapshot: viewModel.timelineRenderSnapshot,
                pixelsPerSecond: $pixelsPerSecond,
                activeClipDrag: $activeClipDrag,
                activeTrackDrag: $activeTrackDrag,
                activeTrimSnapTime: $activeTrimSnapTime,
                activeClipSnapKey: $activeClipSnapKey,
                size: geometry.size,
                trackHeight: trackHeight,
                rowSpacing: rowSpacing,
                workspaceContext: workspaceContext,
                verticalPosition: verticalPosition,
                hostedWidth: hostedWidth
            )
        }
    }
}

struct CoreTimelineLayout: View {
    let viewModel: EditorViewModel
    private var playbackState: PlaybackState { viewModel.playbackState }
    let snapshot: TimelineRenderSnapshot
    @Binding var pixelsPerSecond: CGFloat
    @Binding var activeClipDrag: TimelineClipDragState?
    @Binding var activeTrackDrag: TimelineTrackDragState?
    @Binding var activeTrimSnapTime: Double?
    @Binding var activeClipSnapKey: String?
    @State private var pullToAddDistance: CGFloat = 0
    @State private var pullToAddBounceTrigger = false
    @State private var clipDragScrollOffset: CGSize = .zero
    @State private var activeTrimPreview: TimelineItem?
    @StateObject private var edgeDrag = TimelineEdgeDrag()
    @StateObject private var viewportState = TimelineViewportState()
    // Keep the reference stable across UIKit scroll and SwiftUI layout passes.
    @State private var scrollPresentationState = TimelineScrollPresentationState()
    let size: CGSize
    let trackHeight: CGFloat
    let rowSpacing: CGFloat
    var workspaceContext: TimelineWorkspaceContext? = nil
    var verticalPosition: TimelineVerticalScrollPosition? = nil
    var hostedWidth: CGFloat? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            timelineScroll
                .mask {
                    TimelineTrackViewportMask(
                        scrollState: scrollPresentationState,
                        tracks: workspaceContext?.displayedTracks(in: snapshot.tracks) ?? snapshot.tracks,
                        centerPadding: centerPadding,
                        trackHeight: trackHeight,
                        rowStride: trackHeight + rowSpacing,
                        activeTrackDrag: activeTrackDrag,
                        trackOriginY: trackOriginY
                    )
                }
            if !showsOnlySelectedTrack {
                // Track headers can change the mask below the ruler. Give
                // the native ruler only the stationary edge treatment.
                rulerOverlay.mask(alignment: .top) {
                    TimelineHorizontalEdgeMask()
                        .frame(width: size.width, height: size.height)
                }
            }
            TimelineTrackHandlesOverlay(
                snapshot: snapshot, viewModel: viewModel,
                scrollState: scrollPresentationState, viewportState: viewportState,
                activeTrackDrag: $activeTrackDrag, activeClipDrag: activeClipDrag,
                scrollOffset: clipDragScrollOffset, size: size,
                centerPadding: centerPadding, pixelsPerSecond: pixelsPerSecond,
                trackHeight: trackHeight, rowSpacing: rowSpacing,
                trackOriginY: trackOriginY, workspaceContext: workspaceContext
            )
            playhead
            if !showsOnlySelectedTrack { pullToAddIndicator }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .motionaryGlass(cornerRadius: 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editor-timeline")

    }

    private var showsOnlySelectedTrack: Bool { workspaceContext?.showsOnlySelectedTrack == true }
    private var trackOriginY: CGFloat { showsOnlySelectedTrack ? 4 : 38 }

    private var centerPadding: CGFloat { size.width / 2 }
    private var hostedCenterPadding: CGFloat { (hostedWidth ?? size.width) / 2 }
    private var displayDuration: Double {
        let dragEnd = activeClipDrag.map { $0.resolvedPlacement.start + $0.itemSnapshot.placementDuration } ?? 0
        return max(viewModel.duration, dragEnd, activeTrimPreview?.timelineEnd ?? 0)
    }
    private var contentWidth: CGFloat { max(CGFloat(displayDuration) * pixelsPerSecond, 0) + hostedCenterPadding * 2 }
    private var rowCount: Int { max(viewModel.project.tracks.count, 1) }
    // Increased contentHeight to make room for the ruler inside the scroll view.
    private var contentHeight: CGFloat {
        showsOnlySelectedTrack ? size.height : CGFloat(rowCount) * (trackHeight + rowSpacing) + 38 + 30
    }

    private var leadingTrackRevealID: UUID? {
        guard !showsOnlySelectedTrack, let selectedID = snapshot.selectedClipID,
            let first = snapshot.tracks.first, first.kind == .haptic,
            first.items.contains(where: { $0.id == selectedID })
        else { return nil }
        return first.id
    }

    private var timelineScroll: some View {
        TimelineScrollContainer(
            pixelsPerSecond: $pixelsPerSecond,
            currentTime: 0,
            duration: viewModel.duration,
            playbackEndTime: viewModel.lastPlayableTime,
            contentRevision: timelineContentRevision,
            hostedContentOffsetX: centerPadding - hostedCenterPadding,
            contentSize: CGSize(width: contentWidth, height: max(contentHeight, size.height)),
            isScrollDisabled: activeClipDrag != nil || activeTrackDrag != nil || edgeDrag.fingerLocation != nil,
            autoScrollTarget: dragAutoScrollTarget,
            allowsHorizontalAutoScroll: activeTrackDrag == nil,
            allowsVerticalAutoScroll: edgeDrag.fingerLocation == nil,
            onAutoScroll: { delta in
                if edgeDrag.fingerLocation != nil {
                    edgeDrag.scroll(
                        by: delta.width,
                        timelineTime: Double(scrollPresentationState.horizontalOffset / max(pixelsPerSecond, 1))
                    )
                } else {
                    clipDragScrollOffset.width += delta.width
                    clipDragScrollOffset.height += delta.height
                }
            },
            allowsVerticalScrolling: !showsOnlySelectedTrack,
            leadingTrackRevealID: leadingTrackRevealID,
            verticalPosition: verticalPosition,
            playbackState: playbackState,
            scrubFrameRate: Int(viewModel.project.renderSettings.frameRate),
            playerProvider: { [weak viewModel] in
                guard let viewModel, !viewModel.isPreviewSeekInFlight else { return nil }
                return viewModel.player
            },
            viewportState: viewportState,
            scrollPresentationState: scrollPresentationState,
            virtualizationConfiguration: TimelineVirtualizationConfiguration(
                centerPadding: centerPadding,
                trackOriginY: trackOriginY,
                rowStride: trackHeight + rowSpacing,
                trackCount: showsOnlySelectedTrack ? 1 : snapshot.tracks.count,
                duration: displayDuration
            ),
            onScrubStart: { viewModel.beginScrub() },
            onScrubChanged: { viewModel.updateScrub(to: $0) },
            onPlaybackScrubHandoff: { viewModel.updateCurrentTime($0) },
            onScrubEnd: { viewModel.endScrub(at: $0) },
            onPullToAddChanged: { pullToAddDistance = showsOnlySelectedTrack ? 0 : $0 },
            onPullToAddEnded: { shouldAddLayer in
                withAnimation(.interactiveSpring(response: 0.2, dampingFraction: 0.82)) {
                    pullToAddDistance = 0
                }
                if shouldAddLayer && !showsOnlySelectedTrack {
                    viewModel.addLayer()
                }
            }
        ) {
            TimelineTracksContent(
                snapshot: snapshot,
                viewModel: viewModel,
                activeClipDrag: $activeClipDrag,
                activeTrackDrag: $activeTrackDrag,
                activeTrimSnapTime: $activeTrimSnapTime,
                activeClipSnapKey: $activeClipSnapKey,
                activeTrimPreview: $activeTrimPreview,
                viewportState: viewportState,
                scrollPresentationState: scrollPresentationState,
                contentWidth: contentWidth,
                contentHeight: contentHeight,
                containerHeight: size.height,
                centerPadding: hostedCenterPadding,
                pixelsPerSecond: pixelsPerSecond,
                trackHeight: trackHeight,
                rowSpacing: rowSpacing,
                clipDragScrollOffset: $clipDragScrollOffset,
                edgeDrag: edgeDrag,
                workspaceContext: workspaceContext,
                trackOriginY: trackOriginY
            )
        }
        .onChange(of: activeClipDrag?.clipID) { _, _ in
            clipDragScrollOffset = .zero
        }
        .onChange(of: activeTrackDrag?.trackID) { _, _ in
            clipDragScrollOffset = .zero
        }
        .mask(alignment: .top) {
            VStack(spacing: 0) {
                LinearGradient(
                    stops: (0...16).map { step in
                        let progress = CGFloat(step) / 16
                        return Gradient.Stop(color: .black.opacity(Double(1 - (1 - progress) * (1 - progress))), location: progress)
                    },
                    startPoint: .top,
                    endPoint: .bottom
                )
                    .frame(height: showsOnlySelectedTrack ? 0 : 19)
                Rectangle()
            }
        }
    }

    private var rulerOverlay: some View {
        TimelineRulerOverlay(scrollState: scrollPresentationState)
            .frame(width: size.width, height: 30, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var timelineContentRevision: Int {
        guard let context = workspaceContext else { return viewModel.timelineHostingRevision }
        return viewModel.timelineHostingRevision &* 10_007 &+ context.contentRevision
    }

    private var dragAutoScrollTarget: CGPoint? {
        edgeDrag.fingerLocation ?? activeClipDrag?.fingerLocationInWindow ?? activeTrackDrag?.fingerLocationInWindow
    }

    private var playhead: some View {
        Rectangle()
            .fill(MotionaryTheme.selected)
            .frame(width: 2, height: showsOnlySelectedTrack ? size.height : max(size.height - 22, 0))
            .position(x: size.width / 2, y: size.height / 2 + (showsOnlySelectedTrack ? 0 : 8))
            .shadow(color: .black.opacity(0.45), radius: 6)
            .allowsHitTesting(false)
    }

    private var pullToAddIndicator: some View {
        let threshold = TimelineScrollContainerPullToAdd.threshold
        let progress = min(max(pullToAddDistance / threshold, 0), 1)
        let gapCenterY = 30 + max(pullToAddDistance, 0) * 0.5

        return Image(systemName: "plus")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(MotionaryTheme.foregroundOnAccent)
            .frame(width: 30, height: 30)
            .symbolEffect(.bounce, value: pullToAddBounceTrigger)
            .background {
                Circle()
                    .fill(progress >= 1 ? MotionaryTheme.accent : Color.gray)
            }
            .opacity(min(max((progress - 0.18) / 0.82, 0), 1))
            .scaleEffect(progress)
            .position(x: size.width * 0.5, y: gapCenterY)
            .allowsHitTesting(false)
            .onChange(of: progress >= 1) { wasReady, isReady in
                guard !wasReady, isReady else { return }
                DispatchQueue.main.async {
                    pullToAddBounceTrigger.toggle()
                }
            }
    }

}

private struct TimelineTrackHandlesOverlay: View {
    let snapshot: TimelineRenderSnapshot
    let viewModel: EditorViewModel
    @ObservedObject var scrollState: TimelineScrollPresentationState
    @ObservedObject var viewportState: TimelineViewportState
    @Binding var activeTrackDrag: TimelineTrackDragState?
    let activeClipDrag: TimelineClipDragState?
    let scrollOffset: CGSize
    let size: CGSize
    let centerPadding: CGFloat
    let pixelsPerSecond: CGFloat
    let trackHeight: CGFloat
    let rowSpacing: CGFloat
    let trackOriginY: CGFloat
    let workspaceContext: TimelineWorkspaceContext?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(snapshot.tracks.enumerated()), id: \.element.id) { index, track in
                if workspaceContext?.showsOnlySelectedTrack != true,
                    viewportState.window.trackRange.contains(index) || activeTrackDrag?.trackID == track.id {
                    let isDragging = activeTrackDrag?.trackID == track.id
                    let offset = reorderOffset(trackID: track.id, index: index)
                    let handleTop = trackOriginY + CGFloat(index) * (trackHeight + rowSpacing)
                        - scrollState.verticalOffset + offset
                    TimelineTrackReorderHandle(
                        centerPadding: centerPadding, height: trackHeight, scrollState: scrollState,
                        topInViewport: handleTop, viewportHeight: size.height,
                        items: snapshot.items(in: track.id, intersecting: viewportState.window.timeRange,
                                              retaining: Set([snapshot.selectedClipID, activeClipDrag?.clipID].compactMap { $0 })),
                        pixelsPerSecond: pixelsPerSecond, hiddenItemID: activeClipDrag?.clipID,
                        mediaForClip: { viewModel.project.mediaDescriptor(for: $0) }, viewportOverlay: true,
                        onBegan: {
                            activeTrackDrag = TimelineTrackDragState(trackID: track.id, sourceIndex: index, targetIndex: index, translationY: 0)
                            EditorHaptics.tap()
                        },
                        onChanged: { value in updateDrag(trackID: track.id, value: value) },
                        onEnded: { commit in
                            guard let drag = activeTrackDrag else { return }
                            withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.86)) {
                                if commit { viewModel.moveTrack(drag.trackID, to: drag.targetIndex) }
                                activeTrackDrag = nil
                            }
                        }
                    )
                    .frame(width: size.width, height: trackHeight, alignment: .topLeading)
                    .offset(y: handleTop)
                    .animation(isDragging ? nil : .interactiveSpring(response: 0.22, dampingFraction: 0.86), value: offset)
                    .frame(height: size.height, alignment: .top)
                    .zIndex(isDragging ? 1 : 0)
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .mask {
            TimelineHandleVerticalFadeMask(
                topFade: trackOriginY,
                bottomFade: 22
            )
        }
    }

    private func reorderOffset(trackID: UUID, index: Int) -> CGFloat {
        guard let drag = activeTrackDrag else { return 0 }
        if drag.trackID == trackID { return drag.translationY }
        let stride = trackHeight + rowSpacing
        if drag.sourceIndex < drag.targetIndex, index > drag.sourceIndex, index <= drag.targetIndex { return -stride }
        if drag.targetIndex < drag.sourceIndex, index >= drag.targetIndex, index < drag.sourceIndex { return stride }
        return 0
    }

    private func updateDrag(trackID: UUID, value: TimelineLongPressDragValue) {
        guard let drag = activeTrackDrag, drag.trackID == trackID else { return }
        let stride = max(trackHeight + rowSpacing, 1)
        let translation = min(max(value.translation.height + scrollOffset.height, -CGFloat(drag.sourceIndex) * stride),
                              CGFloat(max(snapshot.tracks.count - 1 - drag.sourceIndex, 0)) * stride)
        let position = CGFloat(drag.sourceIndex) + translation / stride
        let target = abs(position - CGFloat(drag.targetIndex)) < 0.6 ? drag.targetIndex
            : min(max(Int(position.rounded()), 0), max(snapshot.tracks.count - 1, 0))
        if target != drag.targetIndex { EditorHaptics.tap() }
        activeTrackDrag = TimelineTrackDragState(trackID: trackID, sourceIndex: drag.sourceIndex,
            targetIndex: target, translationY: translation, fingerTranslation: value.translation,
            fingerLocationInWindow: value.locationInWindow)
    }
}

private struct TimelineHandleVerticalFadeMask: View {
    let topFade: CGFloat
    let bottomFade: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let height = max(geometry.size.height, 1)
            let topFadeEnd = min(max(topFade / height, 0), 1)
            let bottomFadeStart = min(max(1 - bottomFade / height, topFadeEnd), 1)

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: topFadeEnd),
                    .init(color: .black, location: bottomFadeStart),
                    .init(color: .clear, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .allowsHitTesting(false)
    }
}

/// Alpha-only fade following the panel contour, with a wider horizontal transition.
struct TimelineHorizontalEdgeMask: View {
    var fadeWidth: CGFloat = 28
    var cornerRadius: CGFloat = 20
    var verticalFade: CGFloat = 6

    var body: some View {
        Canvas { context, size in
            let horizontalInset = min(max(fadeWidth, 0), size.width * 0.5)
            let verticalInset = min(max(verticalFade, 0), size.height * 0.5)
            let radius = min(max(cornerRadius, 0), min(size.width, size.height) * 0.5)
            var previousOpacity = 0.0

            // Nested contours sample the same ease-out curve on every edge.
            // Source-over increments preserve that curve without darkening the surface.
            for step in 1...64 {
                let progress = Double(step) / 64
                let opacity = 1 - pow(1 - progress, 2)
                let layerOpacity = (opacity - previousOpacity) / (1 - previousOpacity)
                let insetProgress = CGFloat(step - 1) / 64
                let rect = CGRect(origin: .zero, size: size).insetBy(
                    dx: horizontalInset * insetProgress,
                    dy: verticalInset * insetProgress
                )
                let contour = RoundedRectangle(
                    cornerRadius: radius * (1 - insetProgress),
                    style: .continuous
                ).path(in: rect)
                context.fill(contour, with: .color(.white.opacity(layerOpacity)))
                previousOpacity = opacity
            }
        }
        .allowsHitTesting(false)
    }
}

private struct TimelineTrackViewportMask: View {
    @ObservedObject var scrollState: TimelineScrollPresentationState
    let tracks: [TimelineTrack]
    let centerPadding: CGFloat
    let trackHeight: CGFloat
    let rowStride: CGFloat
    let activeTrackDrag: TimelineTrackDragState?
    var trackOriginY: CGFloat = 38

    var body: some View {
        let header = TimelineTrackHeaderLayout(
            centerPadding: centerPadding,
            horizontalOffset: scrollState.horizontalOffset
        )
        TimelineHorizontalEdgeMask()
            .overlay(alignment: .topLeading) {
                GeometryReader { geometry in
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                            let reorder = reorderOffset(for: track.id, index: index)
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(.white.opacity(Double(1 - header.transitionProgress)))
                                .frame(width: TimelineTrackHeaderLayout.width, height: trackHeight)
                                .offset(
                                    x: header.viewportOffset,
                                    y: trackOriginY + CGFloat(index) * rowStride + reorder - scrollState.verticalOffset
                                )
                                .animation(
                                    activeTrackDrag?.trackID == track.id
                                        ? nil
                                        : .interactiveSpring(response: 0.22, dampingFraction: 0.86),
                                    value: reorder
                                )
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                    .mask(alignment: .bottom) {
                        Rectangle().frame(height: max(geometry.size.height - trackOriginY, 0))
                    }
                }
            }
            .allowsHitTesting(false)
    }

    private func reorderOffset(for trackID: UUID, index: Int) -> CGFloat {
        guard let drag = activeTrackDrag else { return 0 }
        if drag.trackID == trackID { return drag.translationY }
        if drag.sourceIndex < drag.targetIndex,
            index > drag.sourceIndex, index <= drag.targetIndex { return -rowStride }
        if drag.targetIndex < drag.sourceIndex,
            index >= drag.targetIndex, index < drag.sourceIndex { return rowStride }
        return 0
    }
}
