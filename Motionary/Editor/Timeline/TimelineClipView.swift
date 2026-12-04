// Typed timeline item block, trim handles, and item-level gesture state.

import SwiftUI

enum TimelineItemCornerRadius {
    static func value(shortestDuration: Double?, pixelsPerSecond: CGFloat, height: CGFloat) -> CGFloat {
        let maxRadius = min(8, max(height, 0) / 2)
        guard let shortestDuration else { return maxRadius }
        let width = max(CGFloat(max(shortestDuration, 0)) * max(pixelsPerSecond, 0), 6)
        return min(maxRadius, width / 2)
    }
}

struct TimelineTrimPreview {
    let item: TimelineItem
    let result: TimelineTrimResult
}

struct TimelineItemBlock: View {
    static let impactHitWidth: CGFloat = 30
    let item: TimelineItem
    let media: ClipMediaDescriptor?
    let keyframeTimes: [Double]
    let visibleTimelineRange: ClosedRange<Double>
    let isSelected: Bool
    let isDragSourceHidden: Bool
    let isDragGhost: Bool
    var cachedMediaClip: TimelineClip? = nil
    var playbackState: PlaybackState? = nil
    let keyframeTolerance: Double
    let pixelsPerSecond: CGFloat
    let height: CGFloat
    var cornerRadius: CGFloat = 8
    let allowsClipInteraction: Bool
    let onSelect: () -> Void
    let onBeginEdit: () -> Void
    let onClipDragBegan: () -> Void
    let onClipDragChanged: (TimelineLongPressDragValue) -> Void
    let onClipDragEnded: (Bool) -> Void
    let onTrimStart: (Double, TimelineItem?, Bool) -> TimelineTrimResult?
    let onPreviewTrimStart: (Double, TimelineItem?) -> TimelineTrimResult?
    let onTrimEnd: (Double, TimelineItem?, Bool) -> TimelineTrimResult?
    let onPreviewTrimEnd: (Double, TimelineItem?) -> TimelineTrimResult?
    let onFinishInteractiveEdit: (Double?, Bool) -> Void
    let onSnapGuideChanged: (Double?) -> Void
    var onTrimPreviewChanged: ((TimelineItem?) -> Void)? = nil
    var edgeDrag: TimelineEdgeDrag? = nil
    var workspaceContext: TimelineWorkspaceContext? = nil

    @State private var trimBaseline: TimelineItem?
    @State private var trimPreview: TimelineTrimPreview?
    @State private var committedInteractiveEdit = false
    @State private var activeSnapKey: String?
    @State private var lastSnapFeedbackKey: String?
    @State private var lastSnapFeedbackAt: Date = .distantPast

    private let innerOutline = Color.black.opacity(0.42)

    private var waveformSourceSpeedMap: SpeedMap? {
        guard case .media(let baseline) = trimBaseline, baseline.mediaType == .audio else { return nil }
        return baseline.speedMap
    }

    var body: some View {
        let previewItem = displayedItem
        let mediaClip = trimBaseline?.legacyClip() ?? cachedMediaClip ?? previewItem.legacyClip()
        let mediaSampleWidth = trimBaseline.map {
            CGFloat($0.placementDuration) * pixelsPerSecond
        }
        let mediaSampleOffsetX =
            trimBaseline.map {
                CGFloat($0.timelineStart - previewItem.timelineStart) * pixelsPerSecond
            } ?? 0
        let displayDuration = previewItem.placementDuration
        let displayWidth = previewItem.isHapticImpact ? Self.impactHitWidth : max(CGFloat(displayDuration) * pixelsPerSecond, 6)
        let displayOffsetX =
            isDragSourceHidden ? 0 : CGFloat(previewItem.timelineStart - item.timelineStart) * pixelsPerSecond
        let isEditing = trimBaseline != nil
        let visualOpacity = isDragSourceHidden ? 0 : (isDragGhost ? 0.58 : 1)
        let selectionExtension: CGFloat = 9
        let clipShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            if previewItem.isHapticImpact {
                impactMarker
                    .opacity(visualOpacity)
                    .allowsHitTesting(false)
            } else {
                if isSelected && !isDragSourceHidden && !isDragGhost {
                    RoundedRectangle(cornerRadius: cornerRadius + 1, style: .continuous)
                        .fill(MotionaryTheme.selected)
                        .frame(width: displayWidth + selectionExtension * 2, height: height + 4)
                        .overlay {
                            RoundedRectangle(cornerRadius: cornerRadius + 1, style: .continuous)
                                .stroke(MotionaryTheme.selected, lineWidth: 2)
                        }
                        .allowsHitTesting(false)
                        .zIndex(0)
                }

                TimelineItemVisualFill(
                    item: previewItem,
                    media: media,
                    mediaClip: mediaClip,
                    width: displayWidth,
                    height: height,
                    pixelsPerSecond: pixelsPerSecond,
                    sampleWidth: mediaSampleWidth,
                    sampleOffsetX: mediaSampleOffsetX,
                    waveformSourceSpeedMap: waveformSourceSpeedMap,
                    visibleTimelineRange: visibleTimelineRange,
                    thumbnailFocusTime: playbackState?.currentTime
                )
                .frame(width: displayWidth, height: height)
                .foregroundStyle(Color.black.opacity(0.88))
                .background(timelineItemTint(for: previewItem))
                .overlay {
                    TimelineClipEdgeShade(cornerRadius: cornerRadius)
                        .fill(innerOutline, style: FillStyle(eoFill: true))
                        .allowsHitTesting(false)
                }
                .compositingGroup()
                .clipShape(clipShape)
                .overlay {
                    if isSelected && !isDragSourceHidden && isDragGhost {
                        clipShape
                            .stroke(MotionaryTheme.selected, lineWidth: 2)
                            .padding(-1)
                    }
                }
                .opacity(visualOpacity)
                .shadow(color: .black.opacity(isDragGhost ? 0.24 : 0), radius: 10, y: 4)
                .zIndex(1)
            }

            if !isDragSourceHidden && !isDragGhost {
                if case .media(let mediaItem) = previewItem,
                    mediaItem.mediaType == .audio,
                    !mediaItem.visibleBeatMarkers.isEmpty
                {
                    TimelineBeatMarkers(
                        markers: mediaItem.visibleBeatMarkers,
                        duration: displayDuration,
                        width: displayWidth,
                        height: height,
                        itemTimelineStart: previewItem.timelineStart,
                        visibleTimelineRange: visibleTimelineRange
                    )
                    .allowsHitTesting(false)
                    .zIndex(2)
                }

                if let context = workspaceContext, let playbackState {
                    if !displayedKeyframeTimes(for: previewItem).isEmpty || context.graphSegment?.clipID == item.id {
                        TimelinePlayheadKeyframes(
                            playbackState: playbackState, item: previewItem, context: context,
                            tolerance: keyframeTolerance, width: displayWidth, height: height,
                            pixelsPerSecond: pixelsPerSecond, edgeDrag: edgeDrag
                        )
                        .zIndex(4)
                    }
                } else {
                    TimelineKeyframeMarkers(
                        times: displayedKeyframeTimes(for: previewItem),
                        duration: displayDuration,
                        width: displayWidth,
                        height: height,
                        itemTimelineStart: previewItem.timelineStart,
                        visibleTimelineRange: visibleTimelineRange
                    )
                    .allowsHitTesting(false)
                    .zIndex(2)
                }
            }

            if allowsClipInteraction {
                TimelineLongPressInteractionTarget(
                    minimumPressDuration: 0.34,
                    allowableMovement: 16,
                    accessibilityIdentifier: "timeline-item-\(item.id.uuidString)",
                    accessibilityLabel: timelineItemTitle(for: item),
                    onTap: {
                        guard !isEditing else { return }
                        EditorHaptics.selection()
                        onSelect()
                    },
                    onLongPressBegan: {
                        guard !isEditing else { return }
                        onClipDragBegan()
                    },
                    onLongPressChanged: onClipDragChanged,
                    onLongPressEnded: { commit in
                        onClipDragEnded(commit)
                    }
                )
                .frame(width: displayWidth, height: height)
                .zIndex(3)
            }

        }
        .frame(width: displayWidth, height: height)
        .overlay(alignment: .leading) {
            if isSelected && allowsClipInteraction && !isDragSourceHidden && !previewItem.isHapticImpact {
                TrimHandle(edge: .leading, height: height, visibleWidth: selectionExtension)
                    .overlay { trimInteraction(isStart: true) }
                    .offset(x: -(TrimHandle.hitWidth + selectionExtension) * 0.5)
            }
        }
        .overlay(alignment: .trailing) {
            if isSelected && allowsClipInteraction && !isDragSourceHidden && !previewItem.isHapticImpact {
                TrimHandle(edge: .trailing, height: height, visibleWidth: selectionExtension)
                    .overlay { trimInteraction(isStart: false) }
                    .offset(x: (TrimHandle.hitWidth + selectionExtension) * 0.5)
            }
        }
        .offset(x: displayOffsetX - (previewItem.isHapticImpact ? displayWidth / 2 : 0))
        .zIndex(isDragGhost ? 120 : (isSelected ? 100 : (isEditing ? 80 : 0)))
        .transaction { transaction in
            if isEditing || isDragSourceHidden || isDragGhost {
                transaction.animation = nil
            }
        }
        .animation(nil, value: displayWidth)
        .animation(nil, value: displayOffsetX)
        .onDisappear {
            DispatchQueue.main.async {
                finishTimelineGesture()
            }
        }
    }

    private var impactMarker: some View {
        ZStack {
            Capsule()
                .fill(MotionaryTheme.haptics)
                .overlay {
                    Capsule().strokeBorder(innerOutline, lineWidth: 0.5)
                }
                .frame(width: 2, height: max(18, height - 4))
            Image(systemName: "bolt.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(MotionaryTheme.haptics, in: Circle())
                .overlay {
                    Circle().strokeBorder(innerOutline, lineWidth: 1)
                    if isSelected {
                        Circle().strokeBorder(MotionaryTheme.selected, lineWidth: 2)
                            .padding(-2)
                    }
                }
        }
        .accessibilityHidden(true)
    }

    private var displayedItem: TimelineItem {
        trimPreview?.item ?? item
    }

    private func displayedKeyframeTimes(for item: TimelineItem) -> [Double] {
        trimBaseline == nil ? keyframeTimes : item.allKeyframeTimes
    }

    private func trimInteraction(isStart: Bool) -> some View {
        TimelineTrimInteractionTarget(
            accessibilityIdentifier: "timeline-trim-\(item.id.uuidString)-\(isStart ? "start" : "end")",
            onChanged: { translation, location in
                if let edgeDrag {
                    edgeDrag.update(translation: translation, location: location) { adjusted in
                        updateTrimPreview(translation: adjusted, isStart: isStart)
                    }
                } else {
                    updateTrimPreview(translation: translation, isStart: isStart)
                }
            },
            onEnded: { translation, commit in
                let adjusted = translation + (edgeDrag?.scrollOffset ?? 0)
                let edgeTime = edgeDrag?.finish(commit: commit)
                if commit, let trimBaseline {
                    let seconds = Double(adjusted / max(pixelsPerSecond, 1))
                    // Re-evaluate the final finger position; the final move may arrive
                    // with touchesEnded rather than a preceding touchesMoved callback.
                    let preview =
                        isStart
                        ? onPreviewTrimStart(seconds, trimBaseline)
                        : onPreviewTrimEnd(seconds, trimBaseline)
                    if let preview {
                        let result =
                            isStart
                            ? onTrimStart(preview.appliedDelta, trimBaseline, true)
                            : onTrimEnd(preview.appliedDelta, trimBaseline, true)
                        committedInteractiveEdit = result != nil
                    }
                }
                finishTimelineGesture(edgeTime: edgeTime)
            }
        )
    }

    private func updateTrimPreview(translation: CGFloat, isStart: Bool) {
        let baseline = beginTrimIfNeeded()
        let seconds = Double(translation / max(pixelsPerSecond, 1))
        let result = isStart ? onPreviewTrimStart(seconds, baseline) : onPreviewTrimEnd(seconds, baseline)
        guard let result else { return }
        trimPreview = TimelineTrimPreview(
            item: isStart
                ? baseline.trimmingStart(by: result.appliedDelta)
                : baseline.trimmingEnd(by: result.appliedDelta),
            result: result
        )
        onTrimPreviewChanged?(trimPreview?.item)
        onSnapGuideChanged(result.snapped ? result.edgeTime : nil)
        updateSnapHaptic(
            kind: isStart ? "trim-start" : "trim-end",
            snapped: result.snapped,
            value: result.edgeTime
        )
    }

    private func beginTrimIfNeeded() -> TimelineItem {
        if let trimBaseline {
            return trimBaseline
        }

        trimBaseline = item
        EditorHaptics.trimStart()
        onBeginEdit()
        return item
    }

    private func finishTimelineGesture(edgeTime: Double? = nil) {
        let wasTrimming = trimBaseline != nil || trimPreview != nil
        if committedInteractiveEdit || edgeTime != nil {
            onFinishInteractiveEdit(edgeTime, committedInteractiveEdit)
        }
        if committedInteractiveEdit {
            EditorHaptics.editCommit()
        }

        trimBaseline = nil
        trimPreview = nil
        if wasTrimming { onTrimPreviewChanged?(nil) }
        committedInteractiveEdit = false
        activeSnapKey = nil
        onSnapGuideChanged(nil)
    }

    private func updateSnapHaptic(kind: String, snapped: Bool, value: Double?) {
        let key = snapped ? "\(kind)-\(Int(((value ?? 0) * 1000).rounded()))" : nil
        let previousKey = activeSnapKey
        activeSnapKey = key
        guard let key, key != previousKey else { return }

        let now = Date()
        if key == lastSnapFeedbackKey,
            now.timeIntervalSince(lastSnapFeedbackAt) < 0.35
        {
            return
        }

        lastSnapFeedbackKey = key
        lastSnapFeedbackAt = now
        EditorHaptics.snap()
    }
}

private struct TimelineItemLabel: View {
    let icon: String
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct TimelineKeyframeMarkers: View {
    let times: [Double]
    let duration: Double
    let width: CGFloat
    let height: CGFloat
    let itemTimelineStart: Double
    let visibleTimelineRange: ClosedRange<Double>

    var body: some View {
        Canvas { context, size in
            let localVisibleStart = max(visibleTimelineRange.lowerBound - itemTimelineStart, 0)
            let localVisibleEnd = min(
                visibleTimelineRange.upperBound - itemTimelineStart,
                duration
            )
            guard localVisibleEnd >= localVisibleStart else { return }

            let firstIndex = lowerBoundIndex(in: times, value: localVisibleStart)
            var index = firstIndex
            while index < times.count, times[index] <= localVisibleEnd {
                let x = CGFloat(times[index] / max(duration, 0.001)) * size.width
                let y = size.height * 0.5
                var diamond = Path()
                diamond.move(to: CGPoint(x: x, y: y - 4.5))
                diamond.addLine(to: CGPoint(x: x + 4.5, y: y))
                diamond.addLine(to: CGPoint(x: x, y: y + 4.5))
                diamond.addLine(to: CGPoint(x: x - 4.5, y: y))
                diamond.closeSubpath()
                context.stroke(
                    diamond,
                    with: .color(MotionaryTheme.control.opacity(0.72)),
                    lineWidth: 1.2
                )
                index += 1
            }
        }
        .frame(width: width, height: height)
        .clipped()
    }

    private func lowerBoundIndex(in values: [Double], value: Double) -> Int {
        var lower = 0
        var upper = values.count
        while lower < upper {
            let midpoint = (lower + upper) / 2
            if values[midpoint] < value {
                lower = midpoint + 1
            } else {
                upper = midpoint
            }
        }
        return lower
    }
}

private struct TimelineBeatMarkers: View {
    let markers: [TimelineBeatMarker]
    let duration: Double
    let width: CGFloat
    let height: CGFloat
    let itemTimelineStart: Double
    let visibleTimelineRange: ClosedRange<Double>

    var body: some View {
        Canvas { context, size in
            let localVisibleStart = max(
                visibleTimelineRange.lowerBound - itemTimelineStart,
                0
            )
            let localVisibleEnd = min(
                visibleTimelineRange.upperBound - itemTimelineStart,
                duration
            )
            guard localVisibleEnd >= localVisibleStart else { return }

            var index = lowerBoundIndex(
                in: markers,
                localTimelineTime: localVisibleStart
            )
            while index < markers.count,
                markers[index].localTimelineTime <= localVisibleEnd
            {
                let marker = markers[index]
                let x = min(
                    max(CGFloat(marker.localTimelineTime / max(duration, 0.001)) * size.width, 1),
                    max(size.width - 1, 1)
                )
                var path = Path()
                path.move(to: CGPoint(x: x, y: 6))
                path.addLine(to: CGPoint(x: x, y: max(size.height - 6, 6)))
                context.stroke(
                    path,
                    with: .color(.yellow),
                    style: StrokeStyle(
                        lineWidth: 2,
                        lineCap: .round
                    )
                )
                index += 1
            }
        }
        .frame(width: width, height: height)
    }

    private func lowerBoundIndex(
        in values: [TimelineBeatMarker],
        localTimelineTime: Double
    ) -> Int {
        var lower = 0
        var upper = values.count
        while lower < upper {
            let midpoint = (lower + upper) / 2
            if values[midpoint].localTimelineTime < localTimelineTime {
                lower = midpoint + 1
            } else {
                upper = midpoint
            }
        }
        return lower
    }
}

enum TrimHandleEdge {
    case leading
    case trailing
}

struct TimelineItemVisualFill: View {
    let item: TimelineItem
    let media: ClipMediaDescriptor?
    let mediaClip: TimelineClip?
    let width: CGFloat
    let height: CGFloat
    let pixelsPerSecond: CGFloat
    let sampleWidth: CGFloat?
    let sampleOffsetX: CGFloat
    var waveformSourceSpeedMap: SpeedMap? = nil
    var visibleTimelineRange: ClosedRange<Double>? = nil
    var thumbnailFocusTime: Double? = nil

    @ViewBuilder
    var body: some View {
        switch item {
        case .shape:
            if let mediaClip, let media {
                TimelineClipFill(
                    clip: mediaClip,
                    media: media,
                    speedMap: .constant,
                    width: width,
                    height: height,
                    pixelsPerSecond: pixelsPerSecond,
                    sampleWidth: sampleWidth,
                    sampleOffsetX: sampleOffsetX,
                    timelineStart: item.timelineStart,
                    visibleTimelineRange: visibleTimelineRange,
                    thumbnailFocusTime: thumbnailFocusTime
                )
                .overlay {
                    TimelineItemLabel(icon: timelineItemIcon(for: item), title: timelineItemTitle(for: item))
                }
            } else {
                Color.orange
                    .overlay {
                        TimelineItemLabel(icon: timelineItemIcon(for: item), title: timelineItemTitle(for: item))
                    }
            }
        case .media(let mediaItem):
            if let mediaClip, let media {
                TimelineClipFill(
                    clip: mediaClip,
                    media: media,
                    speedMap: waveformSourceSpeedMap ?? mediaItem.speedMap,
                    width: width,
                    height: height,
                    pixelsPerSecond: pixelsPerSecond,
                    sampleWidth: sampleWidth,
                    sampleOffsetX: sampleOffsetX,
                    timelineStart: item.timelineStart,
                    visibleTimelineRange: visibleTimelineRange,
                    thumbnailFocusTime: thumbnailFocusTime
                )
            } else {
                TimelineItemLabel(icon: timelineItemIcon(for: item), title: timelineItemTitle(for: item))
            }
        case .haptic(let haptic):
            TimelineHapticWaveformView(
                item: haptic, pixelsPerSecond: pixelsPerSecond, visibleTimelineRange: visibleTimelineRange
            )
            .padding(.vertical, 5)
            .accessibilityHidden(true)
        case .text, .caption, .adjustment, .compound:
            TimelineItemLabel(icon: timelineItemIcon(for: item), title: timelineItemTitle(for: item))
        }
    }
}

private struct TimelineClipEdgeShade: Shape {
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            // Extend the shade past the mask so the final clip defines the only outer edge.
            path.addRect(rect.insetBy(dx: -2, dy: -2))
            path.addPath(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .inset(by: 1)
                    .path(in: rect)
            )
        }
    }
}

func timelineItemTint(for item: TimelineItem) -> Color {
    switch item {
    case .media(let mediaItem):
        mediaItem.mediaType == .audio ? MotionaryTheme.audio : MotionaryTheme.video
    case .shape:
        .orange
    case .text:
        Color(red: 0.96, green: 0.48, blue: 0.70)
    case .caption:
        Color(red: 0.96, green: 0.68, blue: 0.32)
    case .adjustment:
        Color(red: 0.38, green: 0.82, blue: 0.64)
    case .compound:
        Color(red: 0.48, green: 0.70, blue: 0.96)
    case .haptic:
        MotionaryTheme.haptics
    }
}

private func timelineItemIcon(for item: TimelineItem) -> String {
    switch item {
    case .media(let mediaItem): mediaItem.mediaType == .audio ? "waveform" : "film"
    case .shape: "square.on.circle"
    case .text: "textformat"
    case .caption: "captions.bubble"
    case .adjustment: "slider.horizontal.3"
    case .compound: "rectangle.stack"
    case .haptic: "waveform.path"
    }
}

private func timelineItemTitle(for item: TimelineItem) -> String {
    switch item {
    case .media(let mediaItem): mediaItem.name
    case .shape(let shapeItem): shapeItem.name
    case .text(let textItem): timelineFirstLine(of: textItem.text)
    case .caption(let caption): timelineFirstLine(of: caption.text)
    case .adjustment(let adjustment): adjustment.name
    case .compound(let compound): compound.name
    case .haptic(let haptic): haptic.style == .impact ? "Impact" : "Haptic"
    }
}

private func timelineFirstLine(of text: String) -> String {
    let firstLine =
        text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        .first
        .map(String.init)?
        .trimmingCharacters(in: .whitespacesAndNewlines)
        ?? ""
    return firstLine.isEmpty ? "Text" : firstLine
}

struct TimelineClipFill: View {
    let clip: TimelineClip
    let media: ClipMediaDescriptor
    let speedMap: SpeedMap
    let width: CGFloat
    let height: CGFloat
    let pixelsPerSecond: CGFloat
    let sampleWidth: CGFloat?
    let sampleOffsetX: CGFloat
    let timelineStart: Double
    var visibleTimelineRange: ClosedRange<Double>? = nil
    var thumbnailFocusTime: Double? = nil

    @Environment(\.displayScale) private var displayScale
    @State private var waveform: (mappingID: String, samples: [CGFloat])?

    var body: some View {
        let thumbnailWidth = timelineThumbnailWidth
        let secondsPerThumbnail = Double(thumbnailWidth / thumbnailSamplingPixelsPerSecond)
        let focusX = CGFloat((thumbnailFocusTime ?? timelineStart) - timelineStart) * pixelsPerSecond
        ZStack {
            if clip.shape != nil {
                Color.orange
            } else if clip.mediaType == .audio {
                Color.clear
                    .frame(width: width, height: height)
                    .overlay(alignment: .leading) {
                        if let waveformLayout {
                            TimelineWaveformView(
                                samples: activeWaveformSamples,
                                sampleRange: waveformLayout.sampleRange
                            )
                            .padding(.vertical, 5)
                            .frame(width: waveformLayout.drawingRange.upperBound - waveformLayout.drawingRange.lowerBound,
                                   height: height)
                            .clipped()
                            .offset(x: waveformLayout.drawingRange.lowerBound)
                        }
                    }
                    .task(id: "\(waveformMappingID)|\(quantizedWaveformSampleCount)") {
                        let mappingID = waveformMappingID
                        let samples = await TimelineAudioWaveformLoader.samples(
                            for: clip,
                            media: media,
                            speedMap: speedMap,
                            targetCount: quantizedWaveformSampleCount
                        )
                        guard !Task.isCancelled, !samples.isEmpty else { return }
                        waveform = (mappingID, samples)
                    }
            } else {
                ZStack(alignment: .leading) {
                    ForEach(visibleThumbnailIndices.sorted {
                        thumbnailDistance($0, width: thumbnailWidth, focusX: focusX)
                            < thumbnailDistance($1, width: thumbnailWidth, focusX: focusX)
                    }, id: \.self) { index in
                        TimelineThumbnailTile(
                            clip: clip,
                            media: media,
                            speedMap: speedMap,
                            tileIndex: index,
                            tileWidth: thumbnailWidth,
                            height: height,
                            secondsPerTile: secondsPerThumbnail,
                            displayScale: displayScale,
                            distanceFromPlayhead: thumbnailDistance(index, width: thumbnailWidth, focusX: focusX)
                        )
                        .offset(x: CGFloat(index) * thumbnailWidth)
                    }
                }
                .allowsHitTesting(false)
                .frame(width: width, height: height, alignment: .leading)
                .clipped()
            }

        }
    }

    private var waveformLayout: TimelineAudioWaveformLayout? {
        let viewport = visibleTimelineRange.map {
            let start = CGFloat($0.lowerBound - timelineStart) * pixelsPerSecond
            let end = CGFloat($0.upperBound - timelineStart) * pixelsPerSecond
            return start...end
        } ?? 0...width
        return TimelineAudioWaveformLayout(
            clipWidth: width,
            sampleWidth: sampleWidth ?? width,
            sampleOffsetX: sampleOffsetX,
            viewport: viewport
        )
    }

    private var activeWaveformSamples: [CGFloat] {
        guard let waveform, waveform.mappingID == waveformMappingID else { return [0.02] }
        return waveform.samples
    }

    private var timelineThumbnailWidth: CGFloat {
        let storedSize = media.naturalSize?.cgSize ?? CGSize(width: 16, height: 9)
        let naturalSize = CGSize(width: max(abs(storedSize.width), 1), height: max(abs(storedSize.height), 1))
        let aspectRatio = min(max(naturalSize.width / max(naturalSize.height, 1), 0.35), 4)
        return max(height * aspectRatio, 24)
    }

    private var quantizedWaveformSampleCount: Int {
        let rawCount = min(max(Int((sampleWidth ?? width) / 2), 80), 900)
        return max(Int((Double(rawCount) / 24).rounded()) * 24, 72)
    }

    private var thumbnailSamplingPixelsPerSecond: CGFloat {
        max((pixelsPerSecond / 4).rounded() * 4, 4)
    }

    private func thumbnailDistance(_ index: Int, width: CGFloat, focusX: CGFloat) -> CGFloat {
        abs((CGFloat(index) + 0.5) * width - focusX)
    }

    private var visibleThumbnailIndices: Range<Int> {
        let thumbnailWidth = max(timelineThumbnailWidth, 1)
        let totalCount = max(Int(ceil(width / thumbnailWidth)) + 1, 1)
        guard let visibleTimelineRange else { return 0..<totalCount }
        let localStart = max(
            CGFloat(visibleTimelineRange.lowerBound - timelineStart) * pixelsPerSecond,
            0
        )
        let localEnd = min(
            max(
                CGFloat(visibleTimelineRange.upperBound - timelineStart) * pixelsPerSecond,
                localStart
            ),
            width
        )
        let first = max(Int(floor(localStart / thumbnailWidth)) - 1, 0)
        let end = min(Int(ceil(localEnd / thumbnailWidth)) + 2, totalCount)
        return first..<max(first, end)
    }

    private var waveformMappingID: String {
        [
            clip.id.uuidString,
            media.mediaID.rawValue.uuidString,
            "\(speedMap.topologySignature)",
            String(clip.sourceRange.start),
            String(clip.sourceRange.duration)
        ].joined(separator: "|")
    }
}

struct TrimHandle: View {
    static let hitWidth: CGFloat = 22

    let edge: TrimHandleEdge
    let height: CGFloat
    let visibleWidth: CGFloat

    var body: some View {
        Color.clear
            .frame(width: Self.hitWidth, height: height + 8)
            .overlay {
                Capsule()
                    .fill(Color.gray.opacity(0.72))
                    .frame(width: 2, height: max(min(height * 0.42, 18), 12))
            }
            .contentShape(Rectangle())
            .accessibilityLabel(edge == .leading ? "Trim start" : "Trim end")
    }
}

/// Transport updates affect only the keyframe highlight in the workspace.
private struct TimelinePlayheadKeyframes: View {
    @ObservedObject var playbackState: PlaybackState
    let item: TimelineItem
    let context: TimelineWorkspaceContext
    let tolerance: Double
    let width: CGFloat
    let height: CGFloat
    let pixelsPerSecond: CGFloat
    let edgeDrag: TimelineEdgeDrag?

    var body: some View {
        TimelineContextKeyframes(
            item: item, currentTime: playbackState.currentTime, tolerance: tolerance, width: width,
            activeSection: context.activeSection, activeEffectID: context.activeEffectID,
            graphSegment: context.graphSegment, height: height,
            pixelsPerSecond: pixelsPerSecond, edgeDrag: edgeDrag,
            onMove: context.itemID == item.id ? { section, from, to in
                context.viewModel?.moveTimelineKeyframes(itemID: item.id, section: section, effectID: context.activeEffectID, from: from, to: to, interactive: true) ?? false
            } : nil,
            onEndMove: { time, didEdit in
                context.viewModel?.finishTimelineEdgeEdit(at: time, didEdit: didEdit, rebuild: context.activeSection != .haptics)
            }
        )
    }
}
