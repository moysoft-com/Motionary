// Contextual transform, adjustment, and effect workspaces.

import SwiftUI
import TipKit
import UIKit

struct CanvasWorkspaceView: View {
    @ObservedObject var viewModel: EditorViewModel

    var body: some View {
        EditorWorkspaceShell(
            title: "Canvas",
            systemImage: "aspectratio"
        ) {
            VStack(spacing: 12) {
                HStack {
                    Text("Format")
                        .font(MotionaryDesign.Typography.controlTitle)
                    Spacer()
                    Text(currentResolution)
                        .font(MotionaryDesign.Typography.controlValue)
                        .foregroundStyle(MotionaryTheme.textSecondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        CanvasFormatButton(
                            title: "Original",
                            aspectRatio: originalAspectRatio ?? currentAspectRatio,
                            isSelected: isOriginalSelected,
                            isEnabled: viewModel.canApplySelectedClipOriginalRatio
                        ) {
                            viewModel.setCanvasToSelectedClipOriginalRatio()
                        }

                        ForEach(CanvasRatioPreset.presets) { preset in
                            CanvasFormatButton(
                                title: preset.title,
                                aspectRatio: CGFloat(preset.width) / CGFloat(preset.height),
                                isSelected: isSelected(preset)
                            ) {
                                viewModel.setCanvasPreset(preset)
                            }
                        }
                    }
                }
                HStack {
                    Text("Background color")
                        .font(MotionaryDesign.Typography.controlTitle)
                    Spacer()
                    ColorPicker(
                        "Canvas background",
                        selection: Binding(
                            get: { viewModel.project.renderSettings.backgroundColor.swiftUIColor },
                            set: { viewModel.setCanvasBackgroundColor(RGBAColor($0)) }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                }
            }
        }
    }

    private var isOriginalSelected: Bool {
        guard let clip = viewModel.selectedClip,
            clip.mediaType != .audio,
            let size = viewModel.project.naturalSize(for: clip)?.cgSize
        else { return false }
        let width = max(Int(abs(size.width).rounded()), 1)
        let height = max(Int(abs(size.height).rounded()), 1)
        return viewModel.project.renderSettings.width == width
            && viewModel.project.renderSettings.height == height
    }

    private func isSelected(_ preset: CanvasRatioPreset) -> Bool {
        viewModel.project.renderSettings.width == preset.width
            && viewModel.project.renderSettings.height == preset.height
    }

    private var currentResolution: String {
        let settings = viewModel.project.renderSettings
        return "\(settings.width) × \(settings.height)"
    }

    private var currentAspectRatio: CGFloat {
        let settings = viewModel.project.renderSettings
        return CGFloat(settings.width) / CGFloat(max(settings.height, 1))
    }

    private var originalAspectRatio: CGFloat? {
        guard let clip = viewModel.selectedClip,
            clip.mediaType != .audio,
            let size = viewModel.project.naturalSize(for: clip)?.displaySafeSize
        else { return nil }
        return size.width / max(size.height, 1)
    }
}

private struct CanvasFormatButton: View {
    let title: String
    let aspectRatio: CGFloat
    let isSelected: Bool
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        EditorWorkspaceTileButton(
            title: title,
            isSelected: isSelected,
            isEnabled: isEnabled,
            accessibilityLabel: "Canvas format \(title)",
            action: action
        ) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .strokeBorder(
                    isSelected ? MotionaryTheme.foregroundOnAccent : MotionaryTheme.textPrimary,
                    lineWidth: 1.5
                )
                .aspectRatio(aspectRatio, contentMode: .fit)
                .frame(width: 28, height: 30)
        }
    }
}

struct ShapeWorkspaceView: View {
    @ObservedObject var viewModel: EditorViewModel
    let clip: TimelineClip?

    var body: some View {
        PropertyWorkspaceShell(
            viewModel: viewModel,
            clip: clip,
            title: "Shape",
            systemImage: "slider.horizontal.3",
            section: .shape
        ) { clip, isEnabled in
            if let shape = clip.shape {
                VStack(spacing: 12) {
                    PropertyScrubber(
                        viewModel: viewModel,
                        clip: clip,
                        target: .shapeWidth,
                        isEnabled: isEnabled
                    )
                    PropertyScrubber(
                        viewModel: viewModel,
                        clip: clip,
                        target: .shapeHeight,
                        isEnabled: isEnabled
                    )

                    if shape.kind.supportsCornerRadius {
                        PropertyScrubber(
                            viewModel: viewModel,
                            clip: clip,
                            target: .shapeCornerRadius,
                            isEnabled: isEnabled
                        )
                    }

                    EditorWorkspaceColorRow(
                        title: "Color",
                        color: shape.color.swiftUIColor
                    ) {
                        viewModel.setSelectedShape(color: RGBAColor($0))
                    }
                    .disabled(!isEnabled)
                }
            }
        }
    }
}

struct TransformWorkspaceView: View {
    @ObservedObject var viewModel: EditorViewModel
    let clip: TimelineClip?
    let text: TextTimelineItem?

    var body: some View {
        Group {
            if let text {
                TextTransformWorkspace(viewModel: viewModel, item: text)
            } else {
                PropertyWorkspaceShell(
                    viewModel: viewModel,
                    clip: clip,
                    title: "Transform",
                    systemImage: "crop.rotate",
                    section: .transform
                ) { clip, isEnabled in
                    VStack(spacing: 12) {
                        ForEach([
                            KeyframeTarget.positionX,
                            .positionY,
                            .rotation,
                        ]) { target in
                            PropertyScrubber(
                                viewModel: viewModel,
                                clip: clip,
                                target: target,
                                isEnabled: isEnabled
                            )
                        }

                        if clip.transform.scale.isLinked {
                            PropertyScrubber(viewModel: viewModel, clip: clip, target: .scale, isEnabled: isEnabled)
                        } else {
                            PropertyScrubber(viewModel: viewModel, clip: clip, target: .scaleX, isEnabled: isEnabled)
                            PropertyScrubber(viewModel: viewModel, clip: clip, target: .scaleY, isEnabled: isEnabled)
                        }

                        TransformMirrorSection(
                            isHorizontallyMirrored: clip.transform.isFlippedHorizontally,
                            isVerticallyMirrored: clip.transform.isFlippedVertically,
                            isEnabled: isEnabled,
                            onHorizontalChange: { enabled in
                                viewModel.setSelectedTransform(
                                    isFlippedHorizontally: enabled
                                )
                            },
                            onVerticalChange: { enabled in
                                viewModel.setSelectedTransform(
                                    isFlippedVertically: enabled
                                )
                            },
                            onReset: {
                                viewModel.updateSelectedClip { $0.transform = ClipTransform() }
                            }
                        )
                    }
                }
            }
        }
    }
}

private struct TransformMirrorSection: View {
    let isHorizontallyMirrored: Bool
    let isVerticallyMirrored: Bool
    let isEnabled: Bool
    let onHorizontalChange: (Bool) -> Void
    let onVerticalChange: (Bool) -> Void
    let onReset: () -> Void

    var body: some View {
        EditorWorkspaceSection(title: "Mirror", systemImage: "rectangle.on.rectangle") {
            EditorWorkspaceMirrorButtons(
                isHorizontallyMirrored: isHorizontallyMirrored,
                isVerticallyMirrored: isVerticallyMirrored,
                isEnabled: isEnabled,
                onHorizontalChange: onHorizontalChange,
                onVerticalChange: onVerticalChange
            )

            HStack {
                Spacer()
                EditorWorkspaceCapsuleIconButton(
                    systemName: "arrow.counterclockwise",
                    accessibilityLabel: "Reset transform",
                    isEnabled: isEnabled,
                    action: onReset
                )
            }
        }
    }
}

private struct TextTransformWorkspace: View {
    @ObservedObject var viewModel: EditorViewModel
    @ObservedObject private var playbackState: PlaybackState
    let item: TextTimelineItem

    init(viewModel: EditorViewModel, item: TextTimelineItem) {
        self.viewModel = viewModel
        _playbackState = ObservedObject(wrappedValue: viewModel.playbackState)
        self.item = item
    }

    var body: some View {
        let isEnabled =
            viewModel.selectedTimelineItemID == item.id
            && playbackState.currentTime >= item.timelineStart
            && playbackState.currentTime < item.timelineEnd
        EditorWorkspaceShell(
            title: "Transform",
            systemImage: "crop.rotate",
            isEnabled: isEnabled,
            disablesContentWhenUnavailable: true,
            accessory: {
                SectionKeyframeButton(
                    viewModel: viewModel,
                    itemID: item.id,
                    section: .transform,
                    isEnabled: isEnabled
                )
            },
            content: {
                let unitSpace = EditorUnitSpace(size: viewModel.project.renderSettings.size)
                VStack(spacing: 12) {
                    ForEach(TextTransformControl.allCases) { control in
                        let rawValue = control.value(in: item, at: localTime)
                        EditorValueScrubber(
                            title: control.title,
                            systemImage: control.systemImage,
                            value: control.displayValue(rawValue, in: unitSpace),
                            range: control.displayRange(in: unitSpace),
                            step: control.displayStep,
                            isAngle: control.isAngle,
                            format: control.format,
                            onBegan: viewModel.beginInteractiveEdit,
                            onChanged: { value in
                                set(control.rawValue(value, in: unitSpace), for: control)
                            },
                            onEnded: viewModel.finishTextEditing
                        )
                    }

                    TransformMirrorSection(
                        isHorizontallyMirrored: item.visuals.transform.isFlippedHorizontally,
                        isVerticallyMirrored: item.visuals.transform.isFlippedVertically,
                        isEnabled: isEnabled,
                        onHorizontalChange: { enabled in
                            updateTransform { transform in
                                transform.isFlippedHorizontally = enabled
                            }
                        },
                        onVerticalChange: { enabled in
                            updateTransform { transform in
                                transform.isFlippedVertically = enabled
                            }
                        },
                        onReset: {
                            viewModel.updateTextItem(item.id) { $0.visuals.transform = ClipTransform() }
                        }
                    )
                }
            }
        )
    }

    private var localTime: Double {
        min(max(playbackState.currentTime - item.timelineStart, 0), item.duration)
    }

    private func set(_ value: Double, for control: TextTransformControl) {
        viewModel.setSelectedTextKeyframeValue(
            value,
            target: control.keyframeTarget,
            interactive: true
        )
    }

    private func updateTransform(_ update: @escaping (inout ClipTransform) -> Void) {
        viewModel.updateTextItem(item.id) { item in
            update(&item.visuals.transform)
        }
    }

}

private enum TextTransformControl: String, CaseIterable, Identifiable {
    case positionX
    case positionY
    case rotation
    case scale

    var id: String { rawValue }

    var keyframeTarget: KeyframeTarget {
        switch self {
        case .positionX: .positionX
        case .positionY: .positionY
        case .rotation: .rotation
        case .scale: .scale
        }
    }

    var title: String {
        switch self {
        case .positionX: "Position X"
        case .positionY: "Position Y"
        case .rotation: "Rotation"
        case .scale: "Scale"
        }
    }

    var systemImage: String {
        switch self {
        case .positionX: "arrow.left.and.right"
        case .positionY: "arrow.up.and.down"
        case .rotation: "rotate.right"
        case .scale: "arrow.up.left.and.arrow.down.right"
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .positionX, .positionY: -2...2
        case .rotation: -10_000...10_000
        case .scale: 0.01...100
        }
    }

    var displayStep: Double {
        switch self {
        case .positionX, .positionY: 1
        case .scale: 0.01
        case .rotation: 1
        }
    }

    var format: (Double) -> String {
        switch self {
        case .positionX, .positionY:
            { "\(Int($0.rounded()))" }
        case .rotation:
            AngleScrubberFormat.string
        case .scale:
            { $0.formatted(.number.precision(.fractionLength(2))) + "×" }
        }
    }

    var isAngle: Bool {
        self == .rotation
    }

    func displayValue(_ rawValue: Double, in space: EditorUnitSpace) -> Double {
        switch self {
        case .positionX:
            space.horizontalUnits(fromNormalizedPosition: rawValue)
        case .positionY:
            space.verticalUnits(fromNormalizedPosition: rawValue)
        case .rotation, .scale:
            rawValue
        }
    }

    func rawValue(_ displayValue: Double, in space: EditorUnitSpace) -> Double {
        switch self {
        case .positionX:
            space.normalizedHorizontalPosition(fromUnits: displayValue)
        case .positionY:
            space.normalizedVerticalPosition(fromUnits: displayValue)
        case .rotation, .scale:
            displayValue
        }
    }

    func displayRange(in space: EditorUnitSpace) -> ClosedRange<Double> {
        return switch self {
        case .positionX:
            ClosedRange(
                uncheckedBounds: (
                    space.horizontalUnits(fromNormalizedPosition: range.lowerBound),
                    space.horizontalUnits(fromNormalizedPosition: range.upperBound)
                )
            )
        case .positionY:
            ClosedRange(
                uncheckedBounds: (
                    space.verticalUnits(fromNormalizedPosition: range.lowerBound),
                    space.verticalUnits(fromNormalizedPosition: range.upperBound)
                )
            )
        case .rotation, .scale:
            range
        }
    }

    func value(in item: TextTimelineItem, at time: Double) -> Double {
        switch self {
        case .positionX: item.visuals.transform.positionX.value(at: time)
        case .positionY: item.visuals.transform.positionY.value(at: time)
        case .rotation: item.visuals.transform.rotationDegrees.value(at: time)
        case .scale: item.visuals.transform.scale.value(at: time).x
        }
    }
}

struct AudioWorkspaceView: View {
    @ObservedObject var viewModel: EditorViewModel
    let clip: TimelineClip?

    var body: some View {
        PropertyWorkspaceShell(
            viewModel: viewModel,
            clip: clip,
            title: "Audio",
            systemImage: "speaker.wave.2",
            section: .audio
        ) { clip, isEnabled in
            VStack(spacing: 12) {
                if clip.mediaType == .audio || clip.mediaType == .video {
                    PropertyScrubber(
                        viewModel: viewModel,
                        clip: clip,
                        target: .volume,
                        isEnabled: isEnabled
                    )
                } else {
                    Text("Audio controls are available for audio and video clips.")
                        .font(.caption)
                        .foregroundStyle(MotionaryTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

struct AdjustWorkspaceView: View {
    @ObservedObject var viewModel: EditorViewModel
    let clip: TimelineClip?

    var body: some View {
        PropertyWorkspaceShell(
            viewModel: viewModel,
            clip: clip,
            title: "Adjust",
            systemImage: "slider.horizontal.3",
            section: .adjust
        ) { clip, isEnabled in
            VStack(spacing: 12) {
                if clip.mediaType != .audio {
                    ForEach([
                        KeyframeTarget.opacity,
                        .brightness,
                        .contrast,
                        .saturation,
                        .exposure,
                    ]) { target in
                        PropertyScrubber(
                            viewModel: viewModel,
                            clip: clip,
                            target: target,
                            isEnabled: isEnabled
                        )
                    }
                }
            }
        }
    }
}

/// Keep the native effect pager mounted while editing its graph. Recreating
/// it can put its scroll position and the selected effect on different pages.
struct EffectsGraphWorkspaceView: View {
    @ObservedObject var viewModel: EditorViewModel
    let clip: TimelineClip?
    @Binding var activeEffectID: UUID?
    let showsGraph: Bool

    var body: some View {
        ZStack {
            EffectsWorkspaceView(
                viewModel: viewModel, clip: clip, activeEffectID: $activeEffectID,
                allowsTips: !showsGraph
            )
                .opacity(showsGraph ? 0 : 1)
                .allowsHitTesting(!showsGraph)
                .accessibilityHidden(showsGraph)
            if showsGraph {
                KeyframeWorkspaceView(viewModel: viewModel)
            }
        }
    }
}

struct EffectsWorkspaceView: View {
    @Environment(\.editorUsesSideWorkspace) private var usesSideWorkspace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: EditorViewModel
    let clip: TimelineClip?
    @Binding var activeEffectID: UUID?
    var allowsTips = true
    var onPullProgressChanged: ((CGFloat) -> Void)? = nil

    @State private var isLibraryPresented = false
    @State private var workspacePage: Int? = 0
    @State private var sideListPage: Int? = 0
    @State private var visibleEffectID: UUID?
    @State private var pullToAddEffectDistance: CGFloat = 0
    @GestureState private var effectPullIsHorizontal: Bool?
    @State private var effectPagerIsOverscrolled = false
    @State private var pullToAddEffectBounceTrigger = false
    @State private var suppressActiveEffectCloseAnimation = false
    @State private var listWorkspaceMaxX: CGFloat?
    @State private var pagerMinX: CGFloat?
    @State private var effectDrag: EffectListDragState?
    @State private var effectDragTranslation: CGFloat = 0
    @State private var isPagerTransitioning = false
    @State private var pagerTransitionToken = UUID()

    var body: some View {
        let isEnabled = clip.map(isWorkspaceEnabled) ?? false
        let canAddEffects = isEnabled && clip?.mediaType != .audio
        GeometryReader { geometry in
            ZStack {
                if usesSideWorkspace {
                    ZStack {
                        if let clip, let visibleEffectID,
                            let effect = clip.effectStack.effects.first(where: { $0.id == visibleEffectID })
                        {
                            EffectDetailWorkspaceView(
                                viewModel: viewModel, clip: clip, effect: effect,
                                isEnabled: isEnabled, onBack: { closeEffectDetail() }
                            )
                            .id(effect.id)
                            .transition(effectNavigationTransition(isDetail: true))
                        } else {
                            effectPager(size: geometry.size, isEnabled: isEnabled, canAddEffects: canAddEffects)
                                .transition(effectNavigationTransition(isDetail: false))
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .animation(reduceMotion ? nil : EditorWorkspaceNavigation.animation, value: visibleEffectID)
                } else {
                    effectPager(size: geometry.size, isEnabled: isEnabled, canAddEffects: canAddEffects)
                }

                if isPagerTransitioning && !usesSideWorkspace {
                    Color.clear
                        .contentShape(Rectangle())
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .allowsHitTesting(true)
                }

                pullToAddEffectIndicator(in: geometry.size)
            }
            .background {
                Color.clear.preference(
                    key: EffectsPagerMinXPreferenceKey.self,
                    value: geometry.frame(in: .global).minX
                )
            }
        }
        .environment(\.workspaceViewModel, viewModel)
        .contentShape(Rectangle())
        .simultaneousGesture(pullToAddEffectGesture(isEnabled: canAddEffects && effectDrag == nil))
        .onChange(of: usesSideWorkspace) { _, _ in
            pagerTransitionToken = UUID()
            isPagerTransitioning = false
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                workspacePage = visibleEffectID == nil ? 0 : 1
            }
        }
        .onPreferenceChange(EffectsListWorkspaceMaxXPreferenceKey.self) { maxX in
            guard listWorkspaceMaxX != maxX else { return }
            listWorkspaceMaxX = maxX
        }
        .onPreferenceChange(EffectsPagerMinXPreferenceKey.self) { minX in
            guard !isLibraryPresented, pagerMinX != minX else { return }
            DispatchQueue.main.async {
                pagerMinX = minX
            }
        }
        .sheet(isPresented: $isLibraryPresented) {
            EffectLibrarySheet(depthMapAvailable: clip.map {
                viewModel.selectedTimelineItem?.isAdjustmentLayer != true && !$0.effectStack.effects.contains(where: { $0.moduleID == .depthMap })
            } ?? false) { moduleID in
                if let effectID = viewModel.addEffect(moduleID: moduleID),
                   moduleID != .invert && moduleID != .horizontalMirror {
                    openEffectDetail(effectID)
                }
                isLibraryPresented = false
            }
        }
        .onChange(of: clip?.id) { _, _ in
            DispatchQueue.main.async {
                activeEffectID = nil
                visibleEffectID = nil
                workspacePage = 0
            }
        }
        .onChange(of: clip?.effectStack.effects.map(\.id)) { _, ids in
            DispatchQueue.main.async {
                guard let visibleEffectID,
                    ids?.contains(visibleEffectID) == true
                else {
                    activeEffectID = nil
                    self.visibleEffectID = nil
                    workspacePage = 0
                    return
                }
            }
        }
        .onChange(of: activeEffectID) { _, effectID in
            DispatchQueue.main.async {
                guard activeEffectID == effectID else { return }
                if usesSideWorkspace {
                    visibleEffectID = effectID
                    viewModel.activeKeyframeTarget = effectID.flatMap { id in clip?.effectStack.effects.first { $0.id == id }?.parameterTargets.first }
                    workspacePage = effectID == nil ? 0 : 1
                    return
                }
                if let effectID {
                    suppressActiveEffectCloseAnimation = false
                    visibleEffectID = effectID
                    viewModel.activeKeyframeTarget = clip?.effectStack.effects.first { $0.id == effectID }?.parameterTargets.first
                    animateWorkspacePage(to: 1)
                } else if suppressActiveEffectCloseAnimation {
                    suppressActiveEffectCloseAnimation = false
                    viewModel.activeKeyframeTarget = nil
                    scheduleVisibleEffectRemoval()
                } else if visibleEffectID != nil {
                    animateWorkspacePage(to: 0)
                    scheduleVisibleEffectRemoval()
                } else {
                    workspacePage = 0
                }
            }
        }
        .onChange(of: workspacePage) { _, page in
            DispatchQueue.main.async {
                guard !usesSideWorkspace, workspacePage == page else { return }
                if page == 0, visibleEffectID != nil {
                    if activeEffectID != nil {
                        suppressActiveEffectCloseAnimation = true
                        activeEffectID = nil
                        viewModel.activeKeyframeTarget = nil
                    }
                    scheduleVisibleEffectRemoval()
                } else if page == 1, activeEffectID == nil {
                    workspacePage = 0
                }
            }
        }
    }

    /// Both layouts use this original native scroller for pull-to-add. Only
    /// the compact layout also uses its second page for effect navigation.
    private func effectPager(size: CGSize, isEnabled: Bool, canAddEffects: Bool) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                effectList(isEnabled: isEnabled, canAddEffects: canAddEffects)
                .frame(width: size.width)
                .effectPagerOpacity(pageWidth: size.width)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: EffectsListWorkspaceMaxXPreferenceKey.self,
                            value: proxy.frame(in: .global).maxX
                        )
                    }
                }
                .id(0)

                if !usesSideWorkspace, let clip,
                    let visibleEffectID,
                    let effect = clip.effectStack.effects.first(where: { $0.id == visibleEffectID })
                {
                    EffectDetailWorkspaceView(
                        viewModel: viewModel,
                        clip: clip,
                        effect: effect,
                        isEnabled: isEnabled,
                        onBack: { closeEffectDetail() }
                    )
                    .frame(width: size.width)
                    .effectPagerOpacity(pageWidth: size.width)
                    .id(1)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .modifier(SideEffectPagerScrollEdges())
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: usesSideWorkspace ? $sideListPage : $workspacePage)
        .scrollDisabled(effectDrag != nil)
        .coordinateSpace(name: EffectsWorkspacePagerOpacity.coordinateSpaceName)
        .frame(width: size.width, height: size.height)
        .scrollBounceBehavior(.always, axes: .horizontal)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.x > max(
                geometry.contentSize.width + geometry.contentInsets.trailing - geometry.containerSize.width,
                -geometry.contentInsets.leading
            ) + 0.5
        } action: { _, overscrolled in
            effectPagerIsOverscrolled = overscrolled
        }
    }

    private func effectList(isEnabled: Bool, canAddEffects: Bool) -> some View {
        EditorWorkspaceShell(
            title: "Effects",
            systemImage: "sparkles.2",
            isEnabled: isEnabled,
            emptyState: clip == nil
                ? EditorWorkspaceEmptyState(title: "Select a clip", systemImage: "cursorarrow.click.2")
                : nil,
            contentStyle: .fixed,
            accessory: {
                Button {
                    guard canAddEffects else { return }
                    EditorHaptics.tap()
                    isLibraryPresented = true
                } label: {
                    Image(systemName: "plus")
                        .resizable()
                        .scaledToFit()
                        .font(.system(size: 16, weight: .semibold))
                        .workspaceHeaderAccessoryFrame()
                }
                .buttonStyle(.plain)
                .disabled(!canAddEffects)
                .opacity(canAddEffects ? 1 : 0.3)
                .accessibilityLabel("Add effect")
            },
            content: {
                if let clip {
                    ScrollView {
                        effectsContent(clip: clip, isEnabled: isEnabled)
                            .padding(.bottom, 6)
                    }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .scrollDisabled(effectDrag != nil)
                }
            }
        )
    }

    @ViewBuilder
    private func effectsContent(clip: TimelineClip, isEnabled: Bool) -> some View {
        VStack(spacing: 12) {
            if clip.mediaType == .audio {
                Text("Effects are available for visual clips.")
                    .font(.caption)
                    .foregroundStyle(MotionaryTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                if clip.effectStack.effects.isEmpty {
                    EffectsWorkspaceEmptyState()
                } else {
                    ForEach(displayEffects(for: clip), id: \.effect.id) { item in
                        EffectStackDisclosureRow(
                            viewModel: viewModel,
                            clip: clip,
                            effect: item.effect,
                            index: item.displayIndex,
                            totalCount: clip.effectStack.effects.count,
                            isEnabled: isEnabled,
                            allowsTip: allowsTips && visibleEffectID == nil && !isLibraryPresented
                                && !isPagerTransitioning,
                            dragState: effectDrag,
                            dragTranslation: effectDragTranslation,
                            onToggleExpanded: {
                                MotionaryTipEvents.effectOpened.sendDonation()
                                openEffectDetail(item.effect.id)
                            },
                            onDragChanged: { translation in
                                updateEffectDrag(
                                    effectID: item.effect.id,
                                    startIndex: item.displayIndex,
                                    translation: translation,
                                    totalCount: clip.effectStack.effects.count
                                )
                            },
                            onDragEnded: {
                                finishEffectDrag()
                            }
                        )
                    }
                }
            }
        }
        .animation(.snappy(duration: 0.22, extraBounce: 0), value: clip.effectStack.effects.map(\.id))
    }

    private func isWorkspaceEnabled(_ clip: TimelineClip) -> Bool {
        viewModel.selectedClipID == clip.id && isTimeInsideTimelineItem(clip)
    }

    private func isTimeInsideTimelineItem(_ clip: TimelineClip) -> Bool {
        guard let item = viewModel.project.item(id: clip.id) else {
            return viewModel.isTimeInside(clip)
        }
        return viewModel.currentTime >= item.timelineStart
            && viewModel.currentTime < item.timelineEnd
    }

    private func displayEffects(for clip: TimelineClip) -> [EffectStackDisplayItem] {
        clip.effectStack.effects.enumerated().reversed().enumerated().map {
            EffectStackDisplayItem(
                displayIndex: $0.offset,
                effect: $0.element.element
            )
        }
    }

    private func effectDisplayName(_ effect: EffectInstance) -> String {
        guard EffectRegistry.shared.availability(of: effect) == .available else {
            return "Unavailable Effect"
        }
        return EffectRegistry.shared.descriptor(for: effect.moduleID)?.name ?? "Effect"
    }

    private func updateEffectDrag(
        effectID: UUID,
        startIndex: Int,
        translation: CGFloat,
        totalCount: Int
    ) {
        guard totalCount > 1 else { return }
        let rowDistance = EditorWorkspaceControlStyle.height + 12
        let state = effectDrag ?? EffectListDragState(
            effectID: effectID,
            startIndex: startIndex,
            targetIndex: startIndex,
            totalCount: totalCount
        )
        let targetIndex = min(
            max(state.startIndex + Int((translation / rowDistance).rounded()), 0),
            totalCount - 1
        )
        if targetIndex != state.targetIndex {
            EditorHaptics.tap()
            withAnimation(.snappy(duration: 0.18, extraBounce: 0)) {
                effectDrag = EffectListDragState(
                    effectID: effectID,
                    startIndex: state.startIndex,
                    targetIndex: targetIndex,
                    totalCount: totalCount
                )
            }
        } else if effectDrag == nil {
            effectDrag = state
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            effectDragTranslation = translation
        }
    }

    private func finishEffectDrag() {
        guard let effectDrag else { return }
        self.effectDrag = nil
        effectDragTranslation = 0
        guard effectDrag.startIndex != effectDrag.targetIndex else { return }
        withAnimation(.snappy(duration: 0.22, extraBounce: 0)) {
            viewModel.moveEffect(
                effectDrag.effectID,
                offset: -(effectDrag.targetIndex - effectDrag.startIndex)
            )
        }
    }

    private func pullToAddEffectGesture(isEnabled: Bool) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($effectPullIsHorizontal) { gesture, direction, _ in
                if direction == nil {
                    direction = abs(gesture.translation.width) > abs(gesture.translation.height) * 1.2
                }
            }
            .onChanged { gesture in
                guard isEnabled, activeEffectID == nil, visibleEffectID == nil else { return }
                guard effectPullIsHorizontal == true, effectPagerIsOverscrolled,
                    gesture.translation.width < 0
                else {
                    pullToAddEffectDistance = 0
                    return
                }
                let distance = min(-gesture.translation.width, effectPullToAddThreshold * 1.35)
                let wasReady = pullToAddEffectDistance >= effectPullToAddThreshold
                pullToAddEffectDistance = distance
                onPullProgressChanged?(min(distance / effectPullToAddThreshold, 1))
                let isReady = distance >= effectPullToAddThreshold
                if isReady && !wasReady {
                    pullToAddEffectBounceTrigger.toggle()
                    EditorHaptics.tap()
                }
            }
            .onEnded { gesture in
                defer {
                    withAnimation(.interactiveSpring(response: 0.2, dampingFraction: 0.82)) {
                        pullToAddEffectDistance = 0
                    }
                }
                guard isEnabled, activeEffectID == nil, visibleEffectID == nil else { return }
                guard pullToAddEffectDistance >= effectPullToAddThreshold,
                    -gesture.translation.width >= effectPullToAddThreshold
                else { return }
                // Finish the pull's spring transaction before asking UIKit
                // to present its independently animated sheet.
                DispatchQueue.main.async {
                    withTransaction(Transaction(animation: nil)) {
                        isLibraryPresented = true
                    }
                }
            }
    }

    private func pullToAddEffectIndicator(in size: CGSize) -> some View {
        let threshold = effectPullToAddThreshold
        let progress = min(max(pullToAddEffectDistance / threshold, 0), 1)
        let localScreenRightEdge = currentScreenWidth(fallback: size.width) - (pagerMinX ?? 0)
        let localWorkspaceRightEdge = (listWorkspaceMaxX ?? localScreenRightEdge) - (pagerMinX ?? 0)
        let gapCenterX = (localWorkspaceRightEdge + localScreenRightEdge) * 0.5

        return Image(systemName: "plus")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(MotionaryTheme.foregroundOnAccent)
            .frame(width: 30, height: 30)
            .symbolEffect(.bounce, value: pullToAddEffectBounceTrigger)
            .background {
                Circle()
                    .fill(progress >= 1 ? MotionaryTheme.accent : Color.gray)
            }
            .opacity(min(max((progress - 0.18) / 0.82, 0), 1))
            .scaleEffect(progress)
            .position(x: gapCenterX, y: size.height * 0.5)
            .allowsHitTesting(false)
    }

    private var effectPullToAddThreshold: CGFloat { 124 }

    private func currentScreenWidth(fallback: CGFloat) -> CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen.bounds.width }
            .first ?? fallback
    }

    private func effectNavigationTransition(isDetail: Bool) -> AnyTransition {
        // Fixed roles make both halves retrace their path on back navigation:
        // detail enters/exits at the right, list exits/returns at the left.
        reduceMotion ? .opacity : .offset(x: isDetail ? 24 : -24).combined(with: .opacity)
    }

    private func openEffectDetail(_ effectID: UUID) {
        visibleEffectID = effectID
        activeEffectID = effectID
        viewModel.activeKeyframeTarget = clip?.effectStack.effects.first { $0.id == effectID }?.parameterTargets.first
        animateWorkspacePage(to: 1)
    }

    private func closeEffectDetail() {
        activeEffectID = nil
        viewModel.activeKeyframeTarget = nil
        if usesSideWorkspace {
            visibleEffectID = nil
            workspacePage = 0
            return
        }
        animateWorkspacePage(to: 0)
        scheduleVisibleEffectRemoval()
    }

    private func animateWorkspacePage(to page: Int) {
        guard !usesSideWorkspace else {
            pagerTransitionToken = UUID()
            isPagerTransitioning = false
            workspacePage = page
            return
        }
        let token = UUID()
        pagerTransitionToken = token
        isPagerTransitioning = true
        DispatchQueue.main.async {
            guard pagerTransitionToken == token else { return }
            withAnimation(.snappy(duration: 0.32, extraBounce: 0)) {
                workspacePage = page
            }
            settleWorkspacePage(page, token: token)
        }
    }

    private func settleWorkspacePage(_ page: Int, token: UUID) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
            guard pagerTransitionToken == token else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                workspacePage = page
                isPagerTransitioning = false
            }
        }
    }

    private func scheduleVisibleEffectRemoval() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard activeEffectID == nil, workspacePage != 1 else { return }
            visibleEffectID = nil
            workspacePage = 0
        }
    }
}

private struct EffectStackDisplayItem {
    let displayIndex: Int
    let effect: EffectInstance
}

private struct EffectListDragState: Equatable {
    let effectID: UUID
    let startIndex: Int
    let targetIndex: Int
    let totalCount: Int
}

private struct EffectsWorkspaceEmptyState: View {
    var body: some View {
        VStack(spacing: 9) {
            Image(systemName: "tray")
                .font(.system(size: 30))
                .foregroundStyle(MotionaryTheme.textSecondary)
            
            Text("No effects yet")
                .font(MotionaryDesign.Typography.controlTitleStrong)
                .foregroundStyle(MotionaryTheme.textPrimary)

            Text("Add an effect by tapping \"+\" or swiping left.")
                .font(MotionaryDesign.Typography.pillLabel)
                .foregroundStyle(MotionaryTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 220)
        }
        .frame(maxWidth: .infinity, minHeight: 172)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }
}

private struct EffectsListWorkspaceMaxXPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat?

    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

private struct EffectsPagerMinXPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat?

    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

private enum EffectsWorkspacePagerOpacity {
    static let coordinateSpaceName = "EffectsWorkspacePager"

    static func opacity(for frame: CGRect, pageWidth: CGFloat) -> Double {
        let safeWidth = max(pageWidth, 1)
        let outsideFraction = min(abs(frame.minX) / safeWidth, 1)
        guard outsideFraction > 0.75 else { return 1 }
        return max(0, 1 - Double((outsideFraction - 0.75) / 0.25))
    }
}

private struct EffectPagerOpacityModifier: ViewModifier {
    let pageWidth: CGFloat

    func body(content: Content) -> some View {
        content.visualEffect { content, proxy in
            content.opacity(
                EffectsWorkspacePagerOpacity.opacity(
                    for: proxy.frame(in: .named(EffectsWorkspacePagerOpacity.coordinateSpaceName)),
                    pageWidth: pageWidth
                )
            )
        }
    }
}

/// The automatic edge effect can spread across the sidebar's fixed header.
private struct SideEffectPagerScrollEdges: ViewModifier {
    @Environment(\.editorUsesSideWorkspace) private var usesSideWorkspace

    func body(content: Content) -> some View {
        if #available(iOS 26, *), usesSideWorkspace {
            content.scrollEdgeEffectHidden()
        } else {
            content
        }
    }
}

private extension View {
    func effectPagerOpacity(pageWidth: CGFloat) -> some View {
        modifier(EffectPagerOpacityModifier(pageWidth: pageWidth))
    }
}

extension View {
    func workspaceHeaderAccessoryFrame() -> some View {
        self
            .frame(width: 16, height: 16)
            .offset(x: 7)
            .frame(width: 36, height: 32)
    }
}

private struct EffectKeyframeButton: View {
    @ObservedObject var viewModel: EditorViewModel
    @ObservedObject private var playbackState: PlaybackState
    let clip: TimelineClip?
    let effectID: UUID?
    let isEnabled: Bool

    init(
        viewModel: EditorViewModel,
        clip: TimelineClip?,
        effectID: UUID?,
        isEnabled: Bool
    ) {
        self.viewModel = viewModel
        _playbackState = ObservedObject(wrappedValue: viewModel.playbackState)
        self.clip = clip
        self.effectID = effectID
        self.isEnabled = isEnabled
    }

    var body: some View {
        Button {
            guard let effectID else { return }
            viewModel.toggleEffectKeyframe(effectID)
            MotionaryTipEvents.keyframeEdited.sendDonation()
            EditorHaptics.tap()
        } label: {
            KeyframeDiamondShape()
                .fill(isCurrent ? MotionaryTheme.accent : Color.clear)
                .overlay {
                    KeyframeDiamondShape()
                        .stroke(
                            hasAny ? MotionaryTheme.accent : MotionaryTheme.textSecondary,
                            lineWidth: 1.6
                        )
                }
                .workspaceHeaderAccessoryFrame()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canEdit)
        .opacity(canEdit ? 1 : 0.3)
        .accessibilityLabel("Effect keyframe")
        .accessibilityValue(isCurrent ? "At playhead" : (hasAny ? "Active" : "Inactive"))
    }

    private var canEdit: Bool {
        isEnabled
            && selectedEffect.map { EffectRegistry.shared.availability(of: $0) == .available }
                == true
    }

    private var selectedEffect: EffectInstance? {
        guard let effectID else { return nil }
        return clip?.effectStack.effects.first { $0.id == effectID }
    }

    private var localTime: Double {
        guard let clip else { return 0 }
        return playbackState.currentTime - clip.timelineStart
    }

    private var hasAny: Bool {
        !effectKeyframeTimes.isEmpty
    }

    private var isCurrent: Bool {
        let time = snappedLocalTime
        return effectKeyframeTimes.contains {
            abs($0 - time) <= viewModel.keyframeTimeTolerance
        }
    }

    private var snappedLocalTime: Double {
        guard let clip else { return localTime }
        return viewModel.snappedKeyframeTime(localTime, clip: clip)
    }

    private var effectKeyframeTimes: [Double] {
        guard let selectedEffect else { return [] }
        return KeyframeMergeSupport.mergedTimes([
            selectedEffect.mix.keyframes.map(\.time),
            selectedEffect.parameters.values.flatMap { $0.keyframes.map(\.time) }
        ])
    }
}

private struct EffectDetailWorkspaceView: View {
    @ObservedObject var viewModel: EditorViewModel
    let clip: TimelineClip
    let effect: EffectInstance
    let isEnabled: Bool
    let onBack: () -> Void

    private var isAvailable: Bool {
        EffectRegistry.shared.availability(of: effect) == .available
    }

    private var displayName: String {
        isAvailable
            ? (EffectRegistry.shared.descriptor(for: effect.moduleID)?.name ?? "Effect")
            : "Unavailable Effect"
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 9) {
                Button {
                    onBack()
                    EditorHaptics.tap()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(MotionaryDesign.Typography.workspaceHeader)
                        .frame(height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to effects")
                .accessibilityIdentifier("motionary-effect-detail-back")

                Text(displayName)
                    .font(MotionaryDesign.Typography.workspaceHeader)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("motionary-effect-detail-title")

                EffectKeyframeButton(
                    viewModel: viewModel,
                    clip: clip,
                    effectID: effect.id,
                    isEnabled: isEnabled
                )
            }
            .frame(height: 22)

            EditorWorkspaceScrollView {
                VStack(spacing: 12) {
                    if isAvailable {
                        ForEach(EffectRegistry.shared.descriptor(for: effect.moduleID)?.parameters.filter {
                            $0.valueType == .option
                        } ?? []) { parameter in
                            HStack {
                                Text(parameter.title)
                                    .font(MotionaryDesign.Typography.controlTitleStrong)
                                Spacer()
                                Picker(parameter.title, selection: Binding(
                                    get: {
                                        if case .option(let value)? = EffectRegistry.shared.resolvedValue(
                                            for: parameter.id, in: effect, at: 0) { return value }
                                        return parameter.optionValues.first ?? ""
                                    },
                                    set: { viewModel.setEffectOption(effect.id, parameterID: parameter.id, value: $0) }
                                )) {
                                    ForEach(parameter.optionValues, id: \.self) { value in
                                        Text(value).tag(value)
                                    }
                                }
                                .pickerStyle(.menu)
                                .disabled(!isEnabled || !effect.isEnabled)
                                .accessibilityIdentifier("motionary-effect-option-\(parameter.id.rawValue)")
                            }
                        }
                        ForEach(effect.parameterTargets.filter { target in
                            guard effect.moduleID == .depthMap,
                                case .effectParameter(_, let parameterID, _) = target,
                                parameterID.rawValue == "depthBands" else { return true }
                            return EffectRegistry.shared.resolvedValue(for: "depthStyle", in: effect, at: 0) == .option("Bands")
                        }) { target in
                            PropertyScrubber(
                                viewModel: viewModel,
                                clip: clip,
                                target: target,
                                isEnabled: isEnabled && effect.isEnabled
                            )
                        }
                    } else {
                        EditorWorkspaceMessage(
                            text: effect.moduleID.rawValue,
                            systemImage: "exclamationmark.triangle"
                        )
                    }
                }
                .padding(.bottom, 6)
            }
        }
        .padding(MotionaryDesign.Spacing.xl)
        .opacity(isEnabled ? 1 : 0.42)
        .motionaryGlass(cornerRadius: MotionaryDesign.Radius.panel)
        .onAppear {
            viewModel.activeKeyframeTarget = effect.parameterTargets.first
        }
    }
}

private struct EffectStackDisclosureRow: View {
    @ObservedObject var viewModel: EditorViewModel
    let clip: TimelineClip
    let effect: EffectInstance
    let index: Int
    let totalCount: Int
    let isEnabled: Bool
    let allowsTip: Bool
    let dragState: EffectListDragState?
    let dragTranslation: CGFloat
    let onToggleExpanded: () -> Void
    let onDragChanged: (CGFloat) -> Void
    let onDragEnded: () -> Void

    private var descriptor: EffectModuleDescriptor? {
        EffectRegistry.shared.descriptor(for: effect.moduleID)
    }

    private var isAvailable: Bool {
        EffectRegistry.shared.availability(of: effect) == .available
    }

    private var displayName: String {
        isAvailable ? (descriptor?.name ?? "Effect") : "Unavailable Effect"
    }

    private var isDragging: Bool {
        dragState?.effectID == effect.id
    }

    private var rowDistance: CGFloat {
        EditorWorkspaceControlStyle.height + 12
    }

    private var rowOffset: CGFloat {
        guard let dragState else { return 0 }
        if dragState.effectID == effect.id {
            return dragTranslation
        }
        guard dragState.startIndex != dragState.targetIndex else { return 0 }
        if dragState.targetIndex > dragState.startIndex {
            return index > dragState.startIndex && index <= dragState.targetIndex ? -rowDistance : 0
        } else {
            return index >= dragState.targetIndex && index < dragState.startIndex ? rowDistance : 0
        }
    }

    private var reorderGesture: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { gesture in
                guard isEnabled, totalCount > 1 else { return }
                onDragChanged(gesture.translation.height)
            }
            .onEnded { _ in
                guard isEnabled, totalCount > 1 else { return }
                onDragEnded()
            }
    }

    var body: some View {
        HStack(spacing: EditorWorkspaceControlStyle.horizontalSpacing) {
            Image(systemName: "line.3.horizontal")
                .font(MotionaryDesign.Typography.compactIcon)
                .foregroundStyle(MotionaryTheme.textSecondary)
                .frame(width: 28, height: EditorWorkspaceControlStyle.height)
                .contentShape(Rectangle())
                .gesture(reorderGesture)
                .accessibilityLabel("Reorder \(displayName)")

            Button {
                guard isEnabled,
                    effect.moduleID != .invert,
                    effect.moduleID != .horizontalMirror
                else { return }
                onToggleExpanded()
            } label: {
                HStack(spacing: EditorWorkspaceControlStyle.horizontalSpacing) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(displayName)
                            .font(MotionaryDesign.Typography.controlTitleStrong)
                            .foregroundStyle(MotionaryTheme.textPrimary)
                            .lineLimit(1)
                        if !isAvailable {
                            Text(effect.moduleID.rawValue)
                                .font(.caption2.monospaced())
                                .foregroundStyle(MotionaryTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .minimumScaleFactor(0.78)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)

            HStack(spacing: 6) {
                EditorWorkspaceIconButton(
                    systemName: effect.isEnabled ? "eye" : "eye.slash",
                    accessibilityLabel: effect.isEnabled ? "Hide effect" : "Show effect",
                    isEnabled: isEnabled
                ) {
                    viewModel.setEffectEnabled(effect.id, enabled: !effect.isEnabled)
                }

                EditorWorkspaceIconButton(
                    systemName: "trash",
                    accessibilityLabel: "Remove effect",
                    isEnabled: isEnabled,
                    role: .destructive
                ) {
                    viewModel.removeEffect(effect.id)
                }
            }
        }
        .padding(.horizontal, EditorWorkspaceControlStyle.horizontalPadding)
        .frame(maxWidth: .infinity)
        .frame(height: EditorWorkspaceControlStyle.height)
        .background(
            EditorWorkspaceControlStyle.backgroundColor(isActive: isDragging),
            in: RoundedRectangle(
                cornerRadius: EditorWorkspaceControlStyle.cornerRadius,
                style: .continuous
            )
        )
        .offset(y: rowOffset)
        .zIndex(isDragging ? 10 : 0)
        .animation(isDragging ? nil : .snappy(duration: 0.18, extraBounce: 0), value: rowOffset)
        .contextMenu {
            Button("Cut", systemImage: "scissors") {
                EffectOptionsTip().invalidate(reason: .actionPerformed)
                viewModel.cutEffect(effect.id)
            }
                .disabled(!isEnabled)
            Button("Copy", systemImage: "doc.on.doc") {
                EffectOptionsTip().invalidate(reason: .actionPerformed)
                viewModel.copyEffect(effect.id)
            }
            Button("Paste", systemImage: "doc.on.clipboard") {
                EffectOptionsTip().invalidate(reason: .actionPerformed)
                viewModel.pasteEffect()
            }
                .disabled(!isEnabled)
            Divider()
            DeleteMenuButton {
                EffectOptionsTip().invalidate(reason: .actionPerformed)
                viewModel.removeEffect(effect.id)
            }
            .disabled(!isEnabled)
        }
        .popoverTip(index == 0 && isEnabled && allowsTip ? EffectOptionsTip() : nil, arrowEdge: .top)
    }
}

private struct EffectLibrarySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedModuleID: EffectModuleID?
    let depthMapAvailable: Bool
    let onConfirm: (EffectModuleID) -> Void

    @State private var query = ""
    @State private var selectedCategory: EffectCategory?

    private let columns = [
        GridItem(.adaptive(minimum: 100), spacing: MotionaryDesign.Spacing.lg)
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: MotionaryDesign.Spacing.xl) {
                EffectSearchField(text: $query)
                    .padding(.horizontal, MotionaryDesign.Spacing.xxl)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: MotionaryDesign.Spacing.sm) {
                        EffectCategoryChip(title: "All", isSelected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(EffectCategory.allCases) { category in
                            EffectCategoryChip(
                                title: category.rawValue,
                                isSelected: selectedCategory == category
                            ) {
                                selectedCategory = category
                            }
                        }
                    }
                    .padding(.horizontal, MotionaryDesign.Spacing.xxl)
                    .padding(.vertical, 2)
                }

                ScrollView {
                    VStack(spacing: MotionaryDesign.Spacing.xxl) {
                        if filteredModules.isEmpty {
                            ContentUnavailableView.search(text: query)
                                .frame(maxWidth: .infinity)
                                .padding(.top, MotionaryDesign.Spacing.xxl)
                        } else {
                            EffectLibraryGlassGroup {
                                LazyVGrid(columns: columns, spacing: MotionaryDesign.Spacing.xl) {
                                    ForEach(filteredModules) { module in
                                        EffectLibraryTile(
                                            module: module,
                                            isSelected: selectedModuleID == module.id
                                        ) {
                                            selectedModuleID = selectedModuleID == module.id ? nil : module.id
                                        }
                                    }
                                }
                            }
                        }

                        NavigationLink {
                            SuggestionsListView(
                                opensComposer: true,
                                initialComposerTitle: String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
                            )
                        } label: {
                            HStack(spacing: MotionaryDesign.Spacing.lg) {
                                Image(systemName: "lightbulb")
                                    .foregroundStyle(MotionaryTheme.accent)
                                Text("Got an effect in mind?")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(MotionaryTheme.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MotionaryTheme.textSecondary)
                            }
                            .padding(EditorWorkspaceControlStyle.horizontalPadding)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(MotionaryDesign.Surface.control(), in: RoundedRectangle(cornerRadius: MotionaryDesign.Radius.panel, style: .continuous))
                            .motionaryGlassEffect(in: RoundedRectangle(cornerRadius: MotionaryDesign.Radius.panel, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, MotionaryDesign.Spacing.xxl)
                    .padding(.bottom, MotionaryDesign.Spacing.xxl)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
            .padding(.top, MotionaryDesign.Spacing.lg)
            .background {
                MotionaryTheme.background(for: colorScheme).opacity(0.75).ignoresSafeArea()
            }
            .navigationTitle("Effect Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard let selectedModuleID else { return }
                        onConfirm(selectedModuleID)
                    }
                        .disabled(selectedModuleID == nil)
                        .fontWeight(.semibold)
                        .accessibilityLabel("Add selected effect")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear { selectedModuleID = nil }
        .task(priority: .utility) {
            for module in EffectRegistry.shared.modules {
                guard !Task.isCancelled else { return }
                _ = await EffectThumbnailCache.shared.previews(for: module.id, scale: 2)
                await Task.yield()
            }
        }
    }

    private var filteredModules: [EffectModuleDescriptor] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return EffectRegistry.shared.modules.filter { module in
            guard module.id != .depthMap || depthMapAvailable else { return false }
            let matchesCategory = selectedCategory.map { module.category == $0 } ?? true
            let matchesQuery =
                search.isEmpty
                || module.name.localizedCaseInsensitiveContains(search)
                || module.summary.localizedCaseInsensitiveContains(search)
                || module.category.rawValue.localizedCaseInsensitiveContains(search)
            return matchesCategory && matchesQuery
        }
    }
}

private struct EffectLibraryGlassGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: MotionaryDesign.Spacing.xl) { content() }
        } else {
            content()
        }
    }
}

private struct EffectSearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(MotionaryDesign.Typography.compactIcon)
                .foregroundStyle(MotionaryTheme.textSecondary)
            TextField("Search effects", text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.callout)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(MotionaryDesign.Typography.compactIcon)
                        .foregroundStyle(MotionaryTheme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, EditorWorkspaceControlStyle.horizontalPadding)
        .frame(height: EditorWorkspaceControlStyle.height)
        .foregroundStyle(MotionaryTheme.textPrimary)
        .background(
            MotionaryDesign.Surface.control(),
            in: Capsule()
        )
        .motionaryGlass()
    }
}

private struct EffectCategoryChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        EditorWorkspacePillButton(
            title: title,
            isSelected: isSelected,
            horizontalPadding: MotionaryDesign.Spacing.lg,
            action: action
        )
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct EffectLibraryTile: View {
    let module: EffectModuleDescriptor
    let isSelected: Bool
    let action: () -> Void
    @State private var preview: EffectThumbnailPair?
    @State private var isVisible = false

    var body: some View {
        Button {
            EditorHaptics.tap()
            action()
        } label: {
            VStack(alignment: .center) {
                EffectPreviewTileImage(moduleID: module.id, isSelected: isSelected, preview: preview)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: MotionaryDesign.Radius.panel, style: .continuous))
                    .overlay {
                        RoundedRectangle(
                            cornerRadius: MotionaryDesign.Radius.panel,
                            style: .continuous
                        )
                        .strokeBorder(
                            MotionaryTheme.accent,
                            lineWidth: isSelected ? 4 : 0
                        )
                        .opacity(isSelected ? 1 : 0)
                    }
                    .animation(.smooth(duration: 0.25), value: isSelected)
                    .motionaryGlassEffect(in: RoundedRectangle(cornerRadius: MotionaryDesign.Radius.panel, style: .continuous))
                Text(module.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MotionaryTheme.textPrimary)
                    .lineLimit(1, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(module.name)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint(module.summary)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .onScrollVisibilityChange(threshold: 0.15) { isVisible = $0 }
        .task(priority: .utility) {
            guard preview == nil else { return }
            let loaded = await EffectThumbnailCache.shared.previews(for: module.id, scale: 2)
            guard !Task.isCancelled else { return }
            preview = loaded
        }
    }
}

private struct EffectPreviewTileImage: View {
    let moduleID: EffectModuleID
    let isSelected: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let preview: EffectThumbnailPair?
    private var originalPreview: UIImage? {
        preview?.original ?? EffectRegistry.shared.descriptor(for: moduleID).flatMap {
            UIImage(named: $0.category.showcaseImageAssetName)
        }
    }
    private var renderedPreview: UIImage? { preview?.rendered ?? originalPreview }
    @State private var loopFrames: [UIImage] = []
    @State private var isVisible = false
    @State private var splitAtEnd = false

    private var animates: Bool {
        EffectRegistry.shared.descriptor(for: moduleID)?.hasAnimatedPreview == true
            && !reduceMotion && isVisible && scenePhase == .active
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                TimelineView(.animation(minimumInterval: 1 / 12, paused: !animates || loopFrames.isEmpty)) { timeline in
                    let frame = loopFrames.isEmpty || !animates ? renderedPreview
                        : loopFrames[Int(timeline.date.timeIntervalSinceReferenceDate * 12) % loopFrames.count]
                    thumbnailLayer(frame)
                }
                    .frame(width: size.width, height: size.height)
                    .clipped()

                if isSelected, !reduceMotion, originalPreview != nil, renderedPreview != nil {
                    ZStack {
                        thumbnailLayer(originalPreview)
                            .frame(width: size.width, height: size.height)
                            .clipped()
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: size.width * (splitAtEnd ? 1 : 0))
                                    .frame(width: size.width, height: size.height, alignment: .leading)
                            }
                        Rectangle()
                            .fill(.white.opacity(0.9))
                            .frame(width: 2, height: size.height)
                            .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 0)
                            .offset(x: size.width * (splitAtEnd ? 0.5 : -0.5))
                    }
                    .frame(width: size.width, height: size.height)
                    .onAppear {
                        splitAtEnd = false
                        withAnimation(.easeInOut(duration: .pi / 1.35).repeatForever(autoreverses: true)) {
                            splitAtEnd = true
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(width: size.width, height: size.height)
            .background(.black)
        }
        .accessibilityIdentifier("effect-preview-\(moduleID.rawValue)")
        .onScrollVisibilityChange(threshold: 0.15) { isVisible = $0 }
        .onDisappear { isVisible = false; loopFrames = [] }
        .task(id: animates) {
            guard animates else { return }
            let frames = await EffectThumbnailCache.shared.animation(for: moduleID)
            guard !Task.isCancelled else { return }
            loopFrames = frames
        }

    }

    @ViewBuilder
    private func thumbnailLayer(_ image: UIImage?) -> some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
            } else {
                Image(systemName: "photo.badge.exclamationmark")
                    .font(.title)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .scaledToFill()
    }


}

private struct EffectThumbnailPair: @unchecked Sendable {
    let original: UIImage?
    let rendered: UIImage?
}

private struct EffectPreviewLoop: @unchecked Sendable {
    let frames: [UIImage]
}

private actor EffectThumbnailCache {
    static let shared = EffectThumbnailCache()

    private struct Key: Hashable {
        let moduleID: EffectModuleID
        let scaleHundredths: Int
    }

    private var entries: [Key: EffectThumbnailPair] = [:]
    private var animations: [EffectModuleID: EffectPreviewLoop] = [:]
    private var originals: [EffectCategory: UIImage] = [:]

    func animation(for moduleID: EffectModuleID) async -> [UIImage] {
        if let cached = animations[moduleID] { return cached.frames }
        var frames: [UIImage] = []
        for index in 0..<24 {
            guard !Task.isCancelled else { return [] }
            if let frame = EffectThumbnailRenderer.preview(for: moduleID, scale: 1,
                at: Double(index) / 12, animated: true) { frames.append(frame) }
            await Task.yield()
        }
        guard !Task.isCancelled else { return [] }
        animations[moduleID] = EffectPreviewLoop(frames: frames)
        // All built-in loops fit in a bounded ~30 MB working set. Keep them
        // across scrolling so returning tiles never rebuild their animations.
        return frames
    }

    func previews(for moduleID: EffectModuleID, scale: CGFloat) -> EffectThumbnailPair {
        let key = Key(
            moduleID: moduleID,
            scaleHundredths: Int((max(scale, 1) * 100).rounded())
        )
        if let cached = entries[key] { return cached }
        // A dismissed sheet must not leave its queued thumbnail work running
        // through the next editor/presentation animation.
        guard !Task.isCancelled else { return EffectThumbnailPair(original: nil, rendered: nil) }
        let category = EffectRegistry.shared.descriptor(for: moduleID)?.category
        let original = category.flatMap { originals[$0] }
            ?? EffectThumbnailRenderer.originalPreview(for: moduleID, scale: scale)
        if let category, let original { originals[category] = original }
        let result = EffectThumbnailPair(
            original: original,
            rendered: EffectThumbnailRenderer.preview(for: moduleID, scale: scale)
        )
        entries[key] = result
        return result
    }
}

struct PropertyWorkspaceShell<Content: View>: View {
    @ObservedObject var viewModel: EditorViewModel
    let clip: TimelineClip?
    let title: String
    let systemImage: String
    let section: KeyframeSection?
    @ViewBuilder let content: (TimelineClip, Bool) -> Content

    var body: some View {
        let isEnabled = clip.map(isWorkspaceEnabled) ?? false
        EditorWorkspaceShell(
            title: title,
            systemImage: systemImage,
            isEnabled: isEnabled,
            emptyState: clip == nil
                ? EditorWorkspaceEmptyState(title: "Select a clip", systemImage: "cursorarrow.click.2")
                : nil,
            accessory: {
                if let clip, let section {
                    SectionKeyframeButton(
                        viewModel: viewModel,
                        itemID: clip.id,
                        section: section,
                        isEnabled: isEnabled
                    )
                }
            },
            content: {
                if let clip {
                    content(clip, isEnabled)
                }
            }
        )
    }

    private func isWorkspaceEnabled(_ clip: TimelineClip) -> Bool {
        viewModel.selectedClipID == clip.id && isTimeInsideTimelineItem(clip)
    }

    private func isTimeInsideTimelineItem(_ clip: TimelineClip) -> Bool {
        guard let item = viewModel.project.item(id: clip.id) else {
            return viewModel.isTimeInside(clip)
        }
        return viewModel.currentTime >= item.timelineStart
            && viewModel.currentTime < item.timelineEnd
    }
}

struct PropertyScrubber: View {
    @Environment(\.workspaceScrollRevision) private var workspaceScrollRevision
    @ObservedObject var viewModel: EditorViewModel
    @ObservedObject private var playbackState: PlaybackState
    private let clip: TimelineClip?
    private let haptic: HapticTimelineItem?
    let target: KeyframeTarget
    let isEnabled: Bool

    @State private var rulerTickPosition: CGFloat?
    @State private var lastHapticBucket: Int?
    @State private var isDragging = false
    @State private var isScrubbing = false
    @State private var momentumTask: Task<Void, Never>?

    init(
        viewModel: EditorViewModel,
        clip: TimelineClip,
        target: KeyframeTarget,
        isEnabled: Bool = true
    ) {
        self.viewModel = viewModel
        _playbackState = ObservedObject(wrappedValue: viewModel.playbackState)
        self.clip = clip
        haptic = nil
        self.target = target
        self.isEnabled = isEnabled
    }

    init(viewModel: EditorViewModel, haptic: HapticTimelineItem, target: KeyframeTarget, isEnabled: Bool) {
        self.viewModel = viewModel
        _playbackState = ObservedObject(wrappedValue: viewModel.playbackState)
        clip = nil
        self.haptic = haptic
        self.target = target
        self.isEnabled = isEnabled
    }

    private var metadata: KeyframePropertyMetadata {
        clip?.keyframeMetadata(for: target) ?? target.hapticMetadata
    }

    var body: some View {
        let value = rulerTickPosition.map { value(at: $0, metadata: metadata) }
            ?? displayedValue
        VStack {
            HStack(spacing: 8) {
                Label(metadata.title, systemImage: metadata.systemImage)
                    .font(MotionaryDesign.Typography.controlTitle)
                    .labelStyle(.titleOnly)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(formatted(value, metadata: metadata))
                    .font(MotionaryDesign.Typography.controlValue)
                    .frame(width: MotionaryDesign.Control.scrubberValueWidth, alignment: .trailing)
            }
            InfiniteScrubberTrack(
                tickPosition: rulerTickPosition
                    ?? tickPosition(for: value, metadata: metadata),
                isEditing: isScrubbing,
                maximumTickPosition: maximumTickPosition(metadata: metadata)
            )
            .contentShape(Rectangle())
            .overlay {
                HorizontalScrubInteraction(
                    onBegan: {
                        beginScrub(metadata: metadata)
                    },
                    onChanged: { delta in
                        updateScrub(
                            delta: delta,
                            metadata: metadata
                        )
                    },
                    onEnded: { velocity in
                        endScrub(
                            velocity: velocity,
                            metadata: metadata
                        )
                    }
                )
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(metadata.title)
            .accessibilityIdentifier("motionary-property-scrubber-\(target.id)")
            .accessibilityValue(formatted(value, metadata: metadata))
            .accessibilityHint("Swipe left to increase or right to decrease.")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    adjustValue(by: interactionStep(metadata: metadata), metadata: metadata)
                case .decrement:
                    adjustValue(by: -interactionStep(metadata: metadata), metadata: metadata)
                @unknown default:
                    break
                }
            }

        }
        .disabled(!isEnabled)
        .onChange(of: workspaceScrollRevision) { _, _ in
            stopMomentumForScroll()
        }
        .onDisappear {
            momentumTask?.cancel()
            momentumTask = nil
            if isScrubbing { finishScrubbing() }
        }
    }

    private func stopMomentumForScroll() {
        guard isScrubbing, !isDragging else { return }
        momentumTask?.cancel()
        momentumTask = nil
        finishScrubbing()
    }

    private var displayedValue: Double {
        if viewModel.selectedClipID == (clip?.id ?? haptic?.id) {
            return viewModel.displayedValue(for: target)
        }
        if let clip {
            return clip.animatableProperty(for: target)?.value(at: viewModel.timelineLocalTime(for: clip)) ?? 0
        }
        guard let haptic, let property = target.hapticProperty else { return 0 }
        return haptic[keyPath: property].value(at: viewModel.hapticKeyframeTime(for: haptic))
    }

    private func beginScrub(metadata: KeyframePropertyMetadata) {
        momentumTask?.cancel()
        momentumTask = nil
        if isScrubbing {
            viewModel.finishInteractiveEdit(rebuild: haptic == nil)
        }
        let currentValue = displayedValue
        rulerTickPosition = tickPosition(
            for: currentValue,
            metadata: metadata
        )
        isDragging = true
        isScrubbing = true
        viewModel.activeKeyframeTarget = target
        viewModel.beginInteractiveEdit()
        EditorHaptics.scrubStart()
    }

    private func updateScrub(
        delta: CGFloat,
        metadata: KeyframePropertyMetadata
    ) {
        guard isDragging, let currentPosition = rulerTickPosition else { return }
        let position = boundedTickPosition(
            currentPosition - delta / InfiniteScrubberTrack.tickSpacing,
            metadata: metadata
        )
        rulerTickPosition = position
        let value = value(at: position, metadata: metadata)
        viewModel.setSelectedKeyframeValue(
            value,
            target: target,
            interactive: true
        )
        updateHaptic(for: value, metadata: metadata)
    }

    private func endScrub(
        velocity: CGFloat,
        metadata: KeyframePropertyMetadata
    ) {
        guard isDragging else { return }
        isDragging = false
        guard let position = rulerTickPosition else {
            finishScrubbing()
            return
        }
        startMomentum(
            distance: min(max(-velocity * 0.18, -480), 480),
            from: position,
            metadata: metadata
        )
    }

    private func startMomentum(
        distance: CGFloat,
        from startPosition: CGFloat,
        metadata: KeyframePropertyMetadata
    ) {
        guard abs(distance) >= 2 else {
            momentumTask = Task { @MainActor in
                await settleRulerAndFinish()
                momentumTask = nil
            }
            return
        }

        momentumTask = Task { @MainActor in
            var remaining = distance
            var position = startPosition

            while !Task.isCancelled, abs(remaining) >= 0.35 {
                let frameDistance = remaining * 0.12
                remaining *= 0.88
                let nextPosition = boundedTickPosition(
                    position + frameDistance / InfiniteScrubberTrack.tickSpacing,
                    metadata: metadata
                )
                guard abs(nextPosition - position) > 0.0001 else { break }
                position = nextPosition
                rulerTickPosition = position
                let value = value(at: position, metadata: metadata)
                viewModel.setSelectedKeyframeValue(
                    value,
                    target: target,
                    interactive: true
                )
                updateHaptic(for: value, metadata: metadata)
                try? await Task.sleep(for: .milliseconds(16))
            }

            guard !Task.isCancelled else { return }
            await settleRulerAndFinish()
            guard !Task.isCancelled else { return }
            momentumTask = nil
        }
    }

    @MainActor
    private func settleRulerAndFinish() async {
        guard let position = rulerTickPosition else {
            finishScrubbing()
            return
        }
        let currentValue = value(at: position, metadata: metadata)
        let snappedPosition = tickPosition(for: currentValue, metadata: metadata)
        withAnimation(.spring(duration: 0.22, bounce: 0.12)) {
            rulerTickPosition = snappedPosition
        }

        try? await Task.sleep(for: .milliseconds(220))
        guard !Task.isCancelled else { return }
        viewModel.setSelectedKeyframeValue(
            currentValue,
            target: target,
            interactive: true
        )
        finishScrubbing()
    }

    private func finishScrubbing() {
        rulerTickPosition = nil
        isScrubbing = false
        lastHapticBucket = nil
        viewModel.finishInteractiveEdit(rebuild: haptic == nil)
    }

    private func value(
        at position: CGFloat,
        metadata: KeyframePropertyMetadata
    ) -> Double {
        let rawValue: Double
        if target.isScaleTarget {
            rawValue =
                effectiveRange(metadata: metadata).lowerBound * pow(1.05, Double(position))
        } else if usesZeroAnchoredTicks(metadata: metadata) {
            rawValue =
                Double(position - zeroAnchorTickPosition(metadata: metadata))
                * interactionStep(metadata: metadata)
        } else {
            rawValue =
                effectiveRange(metadata: metadata).lowerBound
                + Double(position) * interactionStep(metadata: metadata)
        }
        return quantized(rawValue, metadata: metadata)
    }

    private func tickPosition(
        for value: Double,
        metadata: KeyframePropertyMetadata
    ) -> CGFloat {
        if target.isScaleTarget {
            let range = effectiveRange(metadata: metadata)
            return boundedTickPosition(
                CGFloat(
                    log(max(value, range.lowerBound) / range.lowerBound)
                        / log(1.05)
                ),
                metadata: metadata
            )
        }
        if usesZeroAnchoredTicks(metadata: metadata) {
            return boundedTickPosition(
                zeroAnchorTickPosition(metadata: metadata)
                    + CGFloat(value / interactionStep(metadata: metadata)),
                metadata: metadata
            )
        }
        let range = effectiveRange(metadata: metadata)
        return boundedTickPosition(
            CGFloat((value - range.lowerBound) / interactionStep(metadata: metadata)),
            metadata: metadata
        )
    }

    private func maximumTickPosition(
        metadata: KeyframePropertyMetadata
    ) -> CGFloat {
        let range = effectiveRange(metadata: metadata)
        if target.isScaleTarget {
            return CGFloat(
                log(range.upperBound / range.lowerBound)
                    / log(1.05)
            )
        }
        if usesZeroAnchoredTicks(metadata: metadata) {
            return zeroAnchorTickPosition(metadata: metadata)
                + CGFloat(range.upperBound / interactionStep(metadata: metadata))
        }
        return CGFloat(
            (range.upperBound - range.lowerBound) / interactionStep(metadata: metadata)
        )
    }

    private func boundedTickPosition(
        _ position: CGFloat,
        metadata: KeyframePropertyMetadata
    ) -> CGFloat {
        min(max(position, 0), maximumTickPosition(metadata: metadata))
    }

    private func adjustValue(by delta: Double, metadata: KeyframePropertyMetadata) {
        viewModel.activeKeyframeTarget = target
        let range = effectiveRange(metadata: metadata)
        let value = min(max(displayedValue + delta, range.lowerBound), range.upperBound)
        viewModel.setSelectedKeyframeValue(quantized(value, metadata: metadata), target: target)
        EditorHaptics.tap()
    }

    private func updateHaptic(for value: Double, metadata: KeyframePropertyMetadata) {
        guard isDragging else { return }
        let bucket: Int
        if target.isScaleTarget {
            bucket = Int((log(max(value, 0.01)) / log(1.05)).rounded())
        } else {
            bucket = Int((value / interactionStep(metadata: metadata)).rounded())
        }
        guard bucket != lastHapticBucket else { return }
        if lastHapticBucket != nil {
            EditorHaptics.selection()
        }
        lastHapticBucket = bucket
    }

    private func quantized(_ value: Double, metadata: KeyframePropertyMetadata) -> Double {
        let step = interactionStep(metadata: metadata)
        let range = effectiveRange(metadata: metadata)
        let stepped = (value / step).rounded() * step
        let bounded = min(max(stepped, range.lowerBound), range.upperBound)
        return bounded == 0 ? 0 : bounded
    }

    private func formatted(_ value: Double, metadata: KeyframePropertyMetadata) -> String {
        switch target {
        case .positionX:
            "\(Int(canvasUnitSpace.horizontalUnits(fromNormalizedPosition: value).rounded()))"
        case .positionY:
            "\(Int(canvasUnitSpace.verticalUnits(fromNormalizedPosition: value).rounded()))"
        case .shapeWidth, .shapeHeight, .shapeCornerRadius:
            "\(Int(canvasUnitSpace.units(fromPixels: value).rounded()))"
        case .rotation:
            AngleScrubberFormat.string(for: value)
        case .scale, .scaleX, .scaleY:
            "\(value.formatted(.number.precision(.fractionLength(2))))×"
        case .opacity, .effectMix, .volume:
            "\(Int((value * 100).rounded()))%"
        case .effectParameter(_, _, _) where metadata.range.lowerBound == 0 && metadata.range.upperBound == 1:
            "\(Int((value * 100).rounded()))%"
        default:
            metadata.formattedValue(value)
        }
    }

    private var canvasUnitSpace: EditorUnitSpace {
        EditorUnitSpace(size: viewModel.project.renderSettings.size)
    }

    private func interactionStep(metadata: KeyframePropertyMetadata) -> Double {
        switch target {
        case .positionX:
            canvasUnitSpace.normalizedHorizontalPosition(fromUnits: 1)
        case .positionY:
            canvasUnitSpace.normalizedVerticalPosition(fromUnits: 1)
        case .shapeWidth, .shapeHeight, .shapeCornerRadius:
            canvasUnitSpace.pixelsPerUnit
        default:
            metadata.step
        }
    }

    private func effectiveRange(metadata: KeyframePropertyMetadata) -> ClosedRange<Double> {
        switch target {
        case .positionX, .positionY, .shapeCornerRadius:
            viewModel.propertyRange(for: target, clip: clip)
        case _ where metadata.isAngle:
            -10_000...10_000
        default:
            metadata.range
        }
    }

    private func usesZeroAnchoredTicks(metadata: KeyframePropertyMetadata) -> Bool {
        target == .positionX || target == .positionY || metadata.isAngle
    }

    private func zeroAnchorTickPosition(
        metadata: KeyframePropertyMetadata
    ) -> CGFloat {
        let range = effectiveRange(metadata: metadata)
        return CGFloat(max(-range.lowerBound / interactionStep(metadata: metadata), 0))
    }
}

struct SectionKeyframeButton: View {
    @ObservedObject var viewModel: EditorViewModel
    @ObservedObject private var playbackState: PlaybackState
    let itemID: UUID
    let section: KeyframeSection
    let isEnabled: Bool

    init(
        viewModel: EditorViewModel,
        itemID: UUID,
        section: KeyframeSection,
        isEnabled: Bool
    ) {
        self.viewModel = viewModel
        _playbackState = ObservedObject(wrappedValue: viewModel.playbackState)
        self.itemID = itemID
        self.section = section
        self.isEnabled = isEnabled
    }

    var body: some View {
        let times = item?.keyframeTimes(in: section) ?? []
        let hasAny = !times.isEmpty
        let isSelectedItem = viewModel.selectedTimelineItemID == itemID
        let isCurrent = isSelectedItem && hasKeyframeAtCurrentTime

        Button {
            viewModel.toggleKeyframeSection(section)
            MotionaryTipEvents.keyframeEdited.sendDonation()
            EditorHaptics.tap()
        } label: {
            KeyframeDiamondShape()
                .fill(isCurrent ? MotionaryTheme.accent : Color.clear)
                .overlay {
                    KeyframeDiamondShape()
                        .stroke(
                            hasAny ? MotionaryTheme.accent : MotionaryTheme.textSecondary,
                            lineWidth: 1.6
                        )
                }
                .workspaceHeaderAccessoryFrame()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || availableTargetCount == 0)
        .opacity(availableTargetCount == 0 ? 0.3 : 1)
        .accessibilityLabel(section == .speed ? "Time Remapping keyframe" : "\(section.rawValue) keyframe")
        .accessibilityValue(isCurrent ? "At playhead" : (hasAny ? "Active" : "Inactive"))
        .accessibilityHint(
            isCurrent ? "Removes the keyframe at the playhead." : "Adds a keyframe at the playhead."
        )
    }

    private var item: TimelineItem? {
        viewModel.project.item(id: itemID)
    }

    private var availableTargetCount: Int {
        guard let item else { return 0 }
        if section == .speed, case .media(let media) = item {
            return media.speedMap.timeRemap == nil ? 0 : 1
        }
        if section == .mask { return item.editableVisuals?.mask == nil ? 0 : 1 }
        return item.keyframeTargets(in: section).count
    }

    private var hasKeyframeAtCurrentTime: Bool {
        guard let item else { return false }
        if section == .mask { return viewModel.hasKeyframe(atPlayhead: .mask) }
        switch item {
        case .media(let media) where section == .speed:
            return media.speedMap.timeRemap?.keyframeIndex(
                at: playbackState.currentTime - item.timelineStart,
                tolerance: viewModel.keyframeTimeTolerance
            ) != nil
        case .haptic(let haptic) where section == .haptics:
            return haptic.hasKeyframe(
                at: viewModel.hapticKeyframeTime(for: haptic), tolerance: viewModel.keyframeTimeTolerance
            )
        case .text(let text):
            let time = viewModel.snappedTextKeyframeTime(
                playbackState.currentTime - text.timelineStart,
                item: text
            )
            return text.keyframeTargets(in: section, includingInactiveEffects: true).contains { target in
                text.animatableProperty(for: target)?.keyframeIndex(
                    at: time,
                    tolerance: viewModel.keyframeTimeTolerance
                ) != nil
            }
        default:
            guard let clip = item.visualEditingClip() else { return false }
            let time = viewModel.snappedKeyframeTime(
                playbackState.currentTime - item.timelineStart,
                clip: clip
            )
            let effectID = section == .effects ? viewModel.activeKeyframeTarget?.effectID : nil
            return clip.keyframeTargets(in: section, effectID: effectID).contains { target in
                clip.animatableProperty(for: target)?.keyframeIndex(
                    at: time,
                    tolerance: viewModel.keyframeTimeTolerance
                ) != nil
            }
        }
    }
}

struct EditorValueScrubber: View {
    @Environment(\.workspaceScrollRevision) private var workspaceScrollRevision
    let title: String
    let systemImage: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    var isAngle = false
    var allowsUpperOverflow = false
    let format: (Double) -> String
    let onBegan: () -> Void
    let onChanged: (Double) -> Void
    let onEnded: () -> Void

    @State private var tickPosition: CGFloat?
    @State private var lastHapticBucket: Int?
    @State private var isDragging = false
    @State private var isEditing = false
    @State private var momentumTask: Task<Void, Never>?

    var body: some View {
        let displayedValue = tickPosition.map { value(at: $0) } ?? clamped(value)
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Label(title, systemImage: systemImage)
                    .font(MotionaryDesign.Typography.controlTitle)
                    .labelStyle(.titleOnly)
                    .lineLimit(1)
                Spacer()
                Text(format(displayedValue))
                    .font(MotionaryDesign.Typography.controlValue)
                    .foregroundStyle(MotionaryTheme.textSecondary)
            }

            InfiniteScrubberTrack(
                tickPosition: tickPosition ?? position(for: value),
                isEditing: isEditing,
                maximumTickPosition: maximumPosition
            )
            .contentShape(Rectangle())
            .overlay {
                HorizontalScrubInteraction(
                    onBegan: beginScrub,
                    onChanged: updateScrub,
                    onEnded: endScrub
                )
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(format(displayedValue))
            .accessibilityHint("Swipe left to increase or right to decrease.")
            .accessibilityAdjustableAction { direction in
                let delta: Double
                switch direction {
                case .increment: delta = safeStep
                case .decrement: delta = -safeStep
                @unknown default: return
                }
                onBegan()
                onChanged(quantized(value + delta))
                onEnded()
                EditorHaptics.tap()
            }
        }
        .disabled(maximumPosition.map { $0 <= 0 } ?? false)
        .onChange(of: workspaceScrollRevision) { _, _ in
            guard isEditing, !isDragging else { return }
            momentumTask?.cancel()
            momentumTask = nil
            finishScrub()
        }
        .onDisappear {
            momentumTask?.cancel()
            if isEditing { finishScrub() }
        }
    }

    private var safeStep: Double { max(abs(step), 0.000_001) }

    private var maximumPosition: CGFloat? {
        guard !allowsUpperOverflow else { return nil }
        let effectiveRange = effectiveRange
        return CGFloat(max((effectiveRange.upperBound - effectiveRange.lowerBound) / safeStep, 0))
    }

    private func position(for value: Double) -> CGFloat {
        boundedPosition(CGFloat((clamped(value) - effectiveRange.lowerBound) / safeStep))
    }

    private func value(at position: CGFloat) -> Double {
        quantized(effectiveRange.lowerBound + Double(position) * safeStep)
    }

    private func clamped(_ value: Double) -> Double {
        let effectiveRange = effectiveRange
        let lowerBounded = max(value, effectiveRange.lowerBound)
        return allowsUpperOverflow ? lowerBounded : min(lowerBounded, effectiveRange.upperBound)
    }

    private func quantized(_ value: Double) -> Double {
        let steps = ((value - effectiveRange.lowerBound) / safeStep).rounded()
        let result = clamped(effectiveRange.lowerBound + steps * safeStep)
        return result == 0 ? 0 : result
    }

    private func beginScrub() {
        momentumTask?.cancel()
        momentumTask = nil
        isDragging = true
        if !isEditing {
            tickPosition = position(for: value)
            isEditing = true
            onBegan()
        }
        // A new touch during momentum continues the same edit from the
        // visible ruler position, even if the model value is still catching up.
        EditorHaptics.scrubStart()
    }

    private func updateScrub(_ delta: CGFloat) {
        guard isDragging, let currentPosition = tickPosition else { return }
        let nextPosition = boundedPosition(
            currentPosition - delta / InfiniteScrubberTrack.tickSpacing
        )
        tickPosition = nextPosition
        publish(value(at: nextPosition))
    }

    private func endScrub(_ velocity: CGFloat) {
        guard isDragging else { return }
        isDragging = false
        guard let startPosition = tickPosition else {
            finishScrub()
            return
        }
        let distance = min(max(-velocity * 0.18, -480), 480)
        guard abs(distance) >= 2 else {
            finishScrub()
            return
        }

        momentumTask = Task { @MainActor in
            var remaining = distance
            var position = startPosition
            while !Task.isCancelled, abs(remaining) >= 0.35 {
                let frameDistance = remaining * 0.12
                remaining *= 0.88
                let nextPosition = boundedPosition(
                    position + frameDistance / InfiniteScrubberTrack.tickSpacing
                )
                guard abs(nextPosition - position) > 0.0001 else { break }
                position = nextPosition
                tickPosition = position
                publish(value(at: position))
                try? await Task.sleep(for: .milliseconds(16))
            }
            guard !Task.isCancelled else { return }
            finishScrub()
            momentumTask = nil
        }
    }

    private func publish(_ value: Double) {
        onChanged(value)
        let bucket = Int(((value - effectiveRange.lowerBound) / safeStep).rounded())
        guard bucket != lastHapticBucket else { return }
        if isDragging, lastHapticBucket != nil { EditorHaptics.selection() }
        lastHapticBucket = bucket
    }

    private func boundedPosition(_ position: CGFloat) -> CGFloat {
        let lowerBounded = max(position, 0)
        guard let maximumPosition else { return lowerBounded }
        return min(lowerBounded, maximumPosition)
    }

    private func finishScrub() {
        guard isEditing else { return }
        tickPosition = nil
        lastHapticBucket = nil
        isEditing = false
        onEnded()
    }

    private var effectiveRange: ClosedRange<Double> {
        isAngle ? -10_000...10_000 : range
    }
}

struct InfiniteScrubberTrack: View {
    static let tickSpacing = MotionaryDesign.Control.scrubberTickSpacing
    let tickPosition: CGFloat
    let isEditing: Bool
    let maximumTickPosition: CGFloat?

    var body: some View {
        ScrubberRulerSurface(tickPosition: tickPosition, isEditing: isEditing,
                             maximumTickPosition: maximumTickPosition)
            .frame(minWidth: 72, maxWidth: .infinity)
            .frame(height: EditorWorkspaceControlStyle.height)
    }
}

/// A ruler changes pixels, not layout. Drawing its ticks in one retained view
/// avoids rebuilding GeometryReader/Canvas/mask trees during momentum and
/// avoids propagating a scrubber's spring transaction into a scrolling panel.
private struct ScrubberRulerSurface: UIViewRepresentable {
    let tickPosition: CGFloat
    let isEditing: Bool
    let maximumTickPosition: CGFloat?

    final class RulerView: UIView {
        var tickPosition: CGFloat = 0
        var isEditing = false
        var maximumTickPosition: CGFloat?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            isUserInteractionEnabled = false
            contentMode = .redraw
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func draw(_ rect: CGRect) {
            guard let context = UIGraphicsGetCurrentContext(), bounds.width > 0 else { return }
            let background = UIColor(EditorWorkspaceControlStyle.backgroundColor(isActive: isEditing))
            background.setFill()
            UIBezierPath(roundedRect: bounds, cornerRadius: EditorWorkspaceControlStyle.cornerRadius).fill()
            let spacing = InfiniteScrubberTrack.tickSpacing
            let halfVisibleTicks = Int(ceil(bounds.width * 0.5 / spacing))
            let first = max(0, Int(floor(tickPosition)) - halfVisibleTicks - 1)
            let visibleLast = Int(ceil(tickPosition)) + halfVisibleTicks + 1
            let last = maximumTickPosition.map { min(Int(ceil($0)), visibleLast) } ?? visibleLast
            if first <= last {
                for index in first...last {
                    let position = maximumTickPosition.map { min(CGFloat(index), $0) } ?? CGFloat(index)
                    let x = bounds.midX + (position - tickPosition) * spacing
                    let edgeDistance = min(x, bounds.width - x) / bounds.width
                    let fade = min(max(edgeDistance / 0.14, 0), 1)
                    UIColor.label.withAlphaComponent((index.isMultiple(of: 10) ? 0.52 : 0.24) * fade).setFill()
                    UIBezierPath(roundedRect: CGRect(x: x - 0.6, y: bounds.midY - 4, width: 1.2, height: 8),
                                 cornerRadius: 0.6).fill()
                }
            }
            let accent = UIColor(MotionaryTheme.accent)
            context.setShadow(offset: .zero, blur: isEditing ? 3 : 1,
                              color: accent.withAlphaComponent(isEditing ? 0.5 : 0.15).cgColor)
            accent.setFill()
            let width: CGFloat = isEditing ? 2.5 : 1.5
            let height: CGFloat = isEditing ? 24 : 9
            UIBezierPath(roundedRect: CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2,
                                             width: width, height: height), cornerRadius: width / 2).fill()
        }
    }

    func makeUIView(context: Context) -> RulerView { RulerView() }
    func updateUIView(_ view: RulerView, context: Context) {
        view.tickPosition = tickPosition
        view.isEditing = isEditing
        view.maximumTickPosition = maximumTickPosition
        view.setNeedsDisplay()
    }
}

struct HorizontalScrubInteraction: UIViewRepresentable {
    let onBegan: () -> Void
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onBegan: onBegan, onChanged: onChanged, onEnded: onEnded)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear

        let pan = UIPanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handlePan(_:))
        )
        pan.delegate = context.coordinator
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onBegan = onBegan
        context.coordinator.onChanged = onChanged
        context.coordinator.onEnded = onEnded
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onBegan: () -> Void
        var onChanged: (CGFloat) -> Void
        var onEnded: (CGFloat) -> Void

        init(
            onBegan: @escaping () -> Void,
            onChanged: @escaping (CGFloat) -> Void,
            onEnded: @escaping (CGFloat) -> Void
        ) {
            self.onBegan = onBegan
            self.onChanged = onChanged
            self.onEnded = onEnded
        }

        @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view else { return }
            switch recognizer.state {
            case .began:
                onBegan()
                recognizer.setTranslation(.zero, in: view)
            case .changed:
                let delta = recognizer.translation(in: view).x
                onChanged(delta)
                recognizer.setTranslation(.zero, in: view)
            case .ended, .cancelled:
                let velocity = recognizer.velocity(in: view).x
                onEnded(velocity)
            default:
                break
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else {
                return true
            }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.5
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            false
        }
    }
}

struct SelectedLayerMiniTimeline: View {
    @ObservedObject var viewModel: EditorViewModel
    let contextClipID: UUID?
    @Binding var pixelsPerSecond: CGFloat
    let activeSection: KeyframeSection?
    let activeEffectID: UUID?
    let graphSegment: KeyframeSegment?

    var body: some View {
        CoreTimelineView(
            viewModel: viewModel, pixelsPerSecond: $pixelsPerSecond,
            workspaceContext: TimelineWorkspaceContext(
                itemID: contextClipID, activeSection: activeSection,
                activeEffectID: activeEffectID, graphSegment: graphSegment,
                showsOnlySelectedTrack: true, viewModel: viewModel
            )
        )
    }
}

struct TimelineContextKeyframes: View {
    let item: TimelineItem
    let currentTime: Double
    let tolerance: Double
    let width: CGFloat
    let activeSection: KeyframeSection?
    let activeEffectID: UUID?
    let graphSegment: KeyframeSegment?
    var height: CGFloat = 38
    let pixelsPerSecond: CGFloat
    let edgeDrag: TimelineEdgeDrag?
    var onMove: ((KeyframeSection, Double, Double) -> Bool)? = nil
    var onEndMove: ((Double?, Bool) -> Void)? = nil
    @State private var draggedTime: Double?
    @State private var draggedSection: KeyframeSection?
    @State private var currentDragTime: Double?
    @State private var isSnapped = false
    @State private var didMove = false

    var body: some View {
        ZStack {
            if let graphSegment, graphSegment.clipID == item.id {
                graphSegmentIndicator(graphSegment)
            }

            ForEach(KeyframeSection.allCases) { section in
                ForEach(keyframeTimes(in: section), id: \.self) { time in
                    marker(time: time, section: section)
                }
            }
        }
        .frame(width: width, height: height)
        .clipped()
    }

    @ViewBuilder
    private func marker(time: Double, section: KeyframeSection) -> some View {
        let isActiveSection = section == activeSection
        let isDragging = draggedSection == section && draggedTime == time
        let displayedTime = isDragging ? (currentDragTime ?? time) : time
        let isCurrent = isActiveSection && abs((item.timelineStart + displayedTime) - currentTime) <= tolerance
        let isGraphEndpoint =
            graphSegment?.clipID == item.id
            && graphSegment?.section == section
            && (abs((graphSegment?.startTime ?? -.infinity) - displayedTime) <= tolerance
                || abs((graphSegment?.endTime ?? -.infinity) - displayedTime) <= tolerance)
        let size: CGFloat = isDragging ? 18 : (isActiveSection ? 12 : 9)
        KeyframeDiamondShape()
            .fill(isCurrent || isGraphEndpoint || isDragging ? MotionaryTheme.control : Color.clear)
            .overlay {
                KeyframeDiamondShape()
                    .stroke(
                        isActiveSection ? MotionaryTheme.control : MotionaryTheme.control.opacity(0.72),
                        lineWidth: isActiveSection ? 1.5 : 1.2
                    )
            }
            .frame(width: size, height: size)
            .animation(.easeOut(duration: 0.16), value: isDragging)
            .frame(width: 32, height: height)
            .overlay {
                if isActiveSection, onMove != nil {
                    TimelineLongPressInteractionTarget(
                        minimumPressDuration: 0.3, allowableMovement: 6,
                        accessibilityIdentifier: "timeline-keyframe-\(section.rawValue)-\(time)",
                        accessibilityLabel: "Keyframe",
                        onTap: {},
                        onLongPressBegan: {
                            guard draggedTime == nil else { return }
                            draggedSection = section
                            draggedTime = time
                            currentDragTime = time
                            isSnapped = false
                            didMove = false
                            EditorHaptics.dragStart()
                        },
                        onLongPressChanged: { value in
                            guard draggedSection == section, draggedTime == time else { return }
                            if let edgeDrag {
                                edgeDrag.update(translation: value.translation.width, location: value.locationInWindow) { adjusted in
                                    moveMarker(time: time, section: section, translation: adjusted)
                                }
                            } else {
                                moveMarker(time: time, section: section, translation: value.translation.width)
                            }
                        },
                        onLongPressEnded: { commit in
                            guard draggedSection == section, draggedTime == time else { return }
                            let edgeTime = edgeDrag?.finish(commit: commit)
                            if !commit, let currentDragTime, abs(currentDragTime - time) > 0.0000001 {
                                _ = onMove?(section, currentDragTime, time)
                            }
                            if didMove || edgeTime != nil { onEndMove?(edgeTime, didMove) }
                            if didMove && commit { EditorHaptics.editCommit() }
                            draggedTime = nil
                            draggedSection = nil
                            currentDragTime = nil
                            isSnapped = false
                            didMove = false
                        }
                    )
                }
            }
            .allowsHitTesting(isActiveSection && onMove != nil)
            .position(x: markerX(for: displayedTime), y: height * 0.5)
            .zIndex(isDragging ? 3 : (isActiveSection ? 2 : 1))
    }

    private func moveMarker(time: Double, section: KeyframeSection, translation: CGFloat) {
        guard let previous = currentDragTime else { return }
        let scale = max(pixelsPerSecond, 1)
        let proposed = min(max(time + Double(translation / scale), 0), item.placementDuration)
        let playhead = currentTime - item.timelineStart + Double((edgeDrag?.scrollOffset ?? 0) / scale)
        let snapped = (0...item.placementDuration).contains(playhead) && abs(proposed - playhead) <= Double(10 / scale)
        let destination = snapped ? playhead : proposed
        if abs(destination - previous) > 0.0000001,
           onMove?(section, previous, destination) == true {
            currentDragTime = destination
            didMove = true
        }
        if snapped && !isSnapped && abs((currentDragTime ?? time) - playhead) < 0.000001 {
            EditorHaptics.snap()
        }
        isSnapped = snapped
    }

    private func graphSegmentIndicator(_ segment: KeyframeSegment) -> some View {
        let startX = markerX(for: segment.startTime)
        let endX = markerX(for: segment.endTime)
        return Capsule()
            .fill(MotionaryTheme.accent.opacity(0.9))
            .frame(width: max(endX - startX, 2), height: 2)
            .position(x: (startX + endX) * 0.5, y: height * 0.5)
            .shadow(color: MotionaryTheme.accent.opacity(0.55), radius: 2)
            .allowsHitTesting(false)
            .zIndex(0)
    }

    private func markerX(for time: Double) -> CGFloat {
        CGFloat(time / max(item.placementDuration, 0.001)) * width
    }

    private func keyframeTimes(in section: KeyframeSection) -> [Double] {
        var times = item.keyframeTimes(in: section, effectID: section == .effects ? activeEffectID : nil)
        if section == draggedSection, let original = draggedTime, let current = currentDragTime,
           !times.contains(where: { abs($0 - original) < 0.000001 }),
           let index = times.firstIndex(where: { abs($0 - current) < 0.000001 }) {
            // Keep the gesture's view identity stable if a fresh timeline snapshot arrives.
            times[index] = original
        }
        return times
    }
}
