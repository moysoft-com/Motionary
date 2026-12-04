import SwiftUI

extension View {
    /// Applies Motionary's standard Liquid Glass, with an optional material on earlier iOS versions.
    @ViewBuilder
    func motionaryGlassEffect<S: Shape>(in shape: S, materialFallback: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else if materialFallback {
            background(.regularMaterial, in: shape)
        } else {
            self
        }
    }
}
