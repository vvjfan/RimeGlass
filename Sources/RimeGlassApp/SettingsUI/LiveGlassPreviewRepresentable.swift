import AppKit
import RimeGlassCore
import SwiftUI

@MainActor
struct LiveGlassPreviewRepresentable: NSViewRepresentable {
    let appearance: AppearanceConfiguration
    let backdropStyle: PreviewBackdropStyle

    func makeNSView(context: Context) -> LiveCandidatePreviewView {
        LiveCandidatePreviewView(appearance: appearance, backdropStyle: backdropStyle)
    }

    func updateNSView(_ nsView: LiveCandidatePreviewView, context: Context) {
        nsView.apply(appearance: appearance, backdropStyle: backdropStyle)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: LiveCandidatePreviewView,
        context: Context
    ) -> CGSize? {
        let intrinsic = nsView.intrinsicContentSize
        let width = proposal.width ?? 520
        let height = intrinsic.height > 0 ? intrinsic.height : 112
        return CGSize(width: width, height: height)
    }
}
