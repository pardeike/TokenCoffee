import AppKit
import SwiftUI
import TokenEspresso
import TokenEspressoUI

struct UsageTileView: View {
    let title: String
    let provider: String
    let snapshot: RateLimitSnapshot
    let samples: [QuotaSample]
    let projection: QuotaProjection
    let now: Date
    let kind: PrototypeTile.Kind
    let status: String?
    let prominent: Bool
    let inspecting: Bool
    var accent: Color? = nil
    var syncMessage: String? = nil

    private var content: UsagePredictionView {
        let style: UsagePredictionView.Style
        switch kind {
        case .micro: style = .micro
        case .preview: style = .preview
        case .detail: style = .detail
        }
        let evidence = UsagePredictionEvidence(status: (snapshot.secondary?.usedPercent ?? 0) >= 100 ? .exhausted : .available)
        let prediction = UsagePrediction(projection: projection, evidence: evidence, samples: samples)
        return UsagePredictionView(title: title, provider: provider, snapshot: snapshot, samples: samples,
            prediction: prediction, now: now, style: style, status: status, emphasized: prominent,
            expanded: inspecting, accent: accent ?? UsageProviderStyle.color(for: provider), syncMessage: syncMessage)
    }

    var body: some View { content }
    var tint: Color { content.usageColor }
    var sessionText: String { content.sessionText }
    var estimate: String? { content.estimate }
    var remainingBalance: (amount: String, caption: String)? { content.remainingBalance }
}

enum UsageProviderStyle {
    static func color(for provider: String) -> Color {
        guard provider == "Claude" || provider == "Codex" else { return .secondary }
        return Color(nsColor: NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if provider == "Claude" {
                return dark ? NSColor(srgbRed: 0.91, green: 0.62, blue: 0.48, alpha: 1)
                    : NSColor(srgbRed: 0.62, green: 0.28, blue: 0.17, alpha: 1)
            }
            return dark ? NSColor(srgbRed: 0.37, green: 0.80, blue: 0.67, alpha: 1)
                : NSColor(srgbRed: 0.08, green: 0.43, blue: 0.33, alpha: 1)
        })
    }
}
