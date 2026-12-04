import SwiftUI

struct SmoothMotionControl: View {
    @ObservedObject var viewModel: EditorViewModel
    let item: MediaTimelineItem
    let isEditable: Bool

    private var previewStatus: SmoothMotionPreviewStatus? {
        item.usesSmoothMotion ? viewModel.smoothMotionPreviewStatus[item.id] : nil
    }

    private var title: String {
        switch previewStatus {
        case .preparing: "Preparing…"
        case .updating: "Updating…"
        case .unavailable: "Unavailable"
        case nil: item.usesSmoothMotion ? item.smoothMotionMode.title : "Off"
        }
    }

    var body: some View {
        Menu {
            ForEach(SmoothMotionMode.allCases, id: \.self) { mode in
                Button {
                    EditorHaptics.tap()
                    viewModel.prepareSmoothMotion(for: item.id, mode: mode)
                } label: {
                        if item.usesSmoothMotion && item.smoothMotionMode == mode && previewStatus == nil {
                        Label(mode.title, systemImage: "checkmark")
                    } else {
                        Text(mode.title)
                    }
                }
                    .disabled(mode == item.smoothMotionMode && (previewStatus == .preparing || previewStatus == .updating))
            }
            if item.usesSmoothMotion {
                Divider()
                Button("Turn Off") {
                    EditorHaptics.tap()
                    viewModel.disableSmoothMotion(for: item.id)
                }
            }
        } label: {
            HStack(spacing: EditorWorkspaceControlStyle.horizontalSpacing) {
                Text("Smooth Motion")
                    .font(MotionaryDesign.Typography.controlTitleStrong)
                    .foregroundStyle(.primary)
                Spacer()
                Text(title)
                    .font(MotionaryDesign.Typography.pillLabel)
                    .foregroundStyle(item.usesSmoothMotion ? MotionaryTheme.accent : MotionaryTheme.textSecondary)
            }
            .padding(.horizontal, EditorWorkspaceControlStyle.horizontalPadding)
            .frame(maxWidth: .infinity)
            .frame(height: EditorWorkspaceControlStyle.height)
            .background(EditorWorkspaceControlStyle.backgroundColor(),
                in: RoundedRectangle(cornerRadius: EditorWorkspaceControlStyle.cornerRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEditable || viewModel.isPerformingLongTask)
        .accessibilityLabel("Smooth Motion")
        .accessibilityValue(item.usesSmoothMotion ? item.smoothMotionMode.title : "Off")
    }
}
