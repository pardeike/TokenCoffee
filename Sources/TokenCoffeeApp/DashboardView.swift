import TokenEspressoUI
import TokenEspresso
import AppKit
import Charts
import SwiftUI
import TokenCoffeeCore

struct DashboardView: View {
    @ObservedObject var model: AppModel
    let closeWindow: () -> Void
    let showAbout: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var selectedPowerMode: PowerSessionMode = .off

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            powerControls

            if let powerErrorMessage = model.powerErrorMessage {
                Text(powerErrorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }

            contentSection
        }
        .padding(EdgeInsets(top: 12, leading: 12, bottom: 4, trailing: 12))
        .frame(width: 480, height: 272, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var powerControls: some View {
        HStack(spacing: 8) {
            Picker("Power", selection: $selectedPowerMode) {
                Text("Off").tag(PowerSessionMode.off)
                Text("Keep Mac awake").tag(PowerSessionMode.keepAwake)
                Text("Keep screen on").tag(PowerSessionMode.keepAwakeDisplay)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .font(.system(size: 12, weight: .semibold))
            .frame(width: 340)
            .onAppear {
                selectedPowerMode = model.powerMode
            }
            .onChange(of: selectedPowerMode) { _, mode in
                guard mode != model.powerMode else {
                    return
                }
                Task { @MainActor in
                    model.setPowerMode(mode)
                }
            }
            .onReceive(model.$powerMode) { mode in
                guard mode != selectedPowerMode else {
                    return
                }
                selectedPowerMode = mode
            }

            Spacer(minLength: 0)

            PanelMenuButton(
                model: model,
                closeWindow: closeWindow,
                showAbout: showAbout
            )
            .frame(width: 22, height: 22)
            .help("Menu")
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }

    @ViewBuilder
    private var contentSection: some View {
        if showsQuotaDashboard {
            quotaSection
        } else {
            codexAuthSection
        }
    }

    private var showsQuotaDashboard: Bool {
        switch model.codexSignInState {
        case .signedIn:
            return true
        case .unknown:
            return model.quotaSnapshot != nil
        case .needsSignIn, .startingSignIn, .signingIn, .failed:
            return false
        }
    }

    private var quotaSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            quotaReadout
            UsageHistoryChart(
                samples: model.graphSamples,
                projection: model.projection,
                snapshot: model.quotaSnapshot,
                now: model.referenceDate
            )
            .frame(height: 146)
            .padding(.bottom, 4)
            quotaFooter
        }
    }

    private var quotaReadout: some View {
        let projection = model.projection
        let forecast = projection.cycleRunForecast
        let riskEstimate = forecast?.highProjectedUsedPercentAtReset
            ?? projection.projectedUsedPercentAtReset
        let readoutColor = riskEstimate.map(estimateColor) ?? paceColor(projection.paceState)
        return HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text(percent(projection.currentUsedPercent))
                .font(.system(size: 32, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(readoutColor)

            if let forecast {
                Text("estimate \(percentRange(low: forecast.lowProjectedUsedPercentAtReset, high: forecast.highProjectedUsedPercentAtReset))")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(estimateColor(forecast.highProjectedUsedPercentAtReset))
                    .help("Low/high pattern forecast at renew")
            } else if let estimate = projection.projectedUsedPercentAtReset {
                Text("estimate \(percent(estimate))")
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(estimateColor(estimate))
                    .help("Fallback forecast at renew")
            }

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "calendar")
                Text(renewalValue)
            }
            .font(.headline.monospacedDigit())
            .foregroundStyle(.primary)
            .help(model.lastQuotaErrorMessage ?? "Weekly renew date")
        }
    }

    private var quotaFooter: some View {
        HStack(spacing: 10) {
            Label(primaryLegendValue, systemImage: "clock")
                .foregroundStyle(.secondary)
                .help("5h usage and reset time")

            if model.lastQuotaErrorDate != nil, let lastQuotaRefresh = model.lastQuotaRefresh {
                Label("stale \(DateFormatter.panelTime.string(from: lastQuotaRefresh))", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }

            if model.lastQuotaErrorDate != nil, let errorMessage = model.lastQuotaErrorMessage {
                Label(shortQuotaErrorMessage(errorMessage), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .help(errorMessage)
            }

            let syncStatusValue = syncStatusDisplay
            Label(syncStatusValue.text, systemImage: syncStatusValue.systemImage)
                .foregroundStyle(syncStatusValue.color)
                .help(syncStatusValue.help)

            Spacer(minLength: 0)

            Text(paceText(model.projection.paceState))
                .foregroundStyle(paceColor(model.projection.paceState))
        }
        .font(.caption.monospacedDigit())
        .lineLimit(1)
    }

    @ViewBuilder
    private var codexAuthSection: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 4)

            switch model.codexSignInState {
            case .unknown:
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.regular)
                    authHeader(
                        title: "Checking Codex",
                        detail: "Looking for an existing ChatGPT sign-in."
                    )
                }

            case .needsSignIn:
                VStack(spacing: 14) {
                    authHeader(
                        systemImage: "person.crop.circle.badge.plus",
                        title: "Sign in to Codex",
                        detail: "Use your ChatGPT account to read Codex usage limits on this Mac."
                    )

                    Button {
                        model.beginCodexSignIn()
                    } label: {
                        Label("Sign in", systemImage: "arrow.right.circle.fill")
                            .frame(minWidth: 112)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .help("Start ChatGPT device-code sign-in")
                }

            case .startingSignIn:
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.regular)
                    authHeader(
                        title: "Starting Sign-In",
                        detail: "Contacting Codex for a device code."
                    )
                }

            case let .signingIn(login):
                VStack(spacing: 10) {
                    authHeader(
                        systemImage: "keyboard",
                        title: "Token Coffee Device Code",
                        detail: "If ChatGPT asks for an Authenticator code, use your Authenticator app first."
                    )

                    Text(login.userCode ?? "Waiting...")
                        .font(.system(size: 28, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity)
                        .help("Codex device code")

                    Text("Enter this code only when the browser asks for a device code.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button {
                            if let url = login.verificationURL {
                                openURL(url)
                            }
                        } label: {
                            Label("Open", systemImage: "safari")
                                .frame(minWidth: 82)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(login.verificationURL == nil)
                        .help("Open Codex sign-in page")

                        Button {
                            copyCodexCode(login.userCode)
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                                .frame(minWidth: 76)
                        }
                        .buttonStyle(.bordered)
                        .disabled(login.userCode == nil)
                        .help("Copy device code")

                        Button {
                            model.cancelCodexSignIn()
                        } label: {
                            Label("Cancel", systemImage: "xmark.circle")
                                .frame(minWidth: 82)
                        }
                        .buttonStyle(.bordered)
                        .help("Cancel Codex sign-in")
                    }
                    .controlSize(.regular)
                }

            case .signedIn:
                EmptyView()

            case let .failed(message):
                VStack(spacing: 14) {
                    authHeader(
                        systemImage: "exclamationmark.triangle",
                        title: "Sign-In Failed",
                        detail: shortSignInErrorMessage(message),
                        iconColor: .orange
                    )

                    Button {
                        model.beginCodexSignIn()
                    } label: {
                        Label("Try again", systemImage: "arrow.clockwise")
                            .frame(minWidth: 112)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .help(message)
                }
            }

            Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 26)
    }

    private func authHeader(
        systemImage: String? = nil,
        title: String,
        detail: String,
        iconColor: Color = .blue
    ) -> some View {
        VStack(spacing: 7) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 28, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(iconColor)
            }

            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func copyCodexCode(_ code: String?) {
        guard let code else {
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
    }

    private func shortSignInErrorMessage(_ message: String) -> String {
        if message.localizedCaseInsensitiveContains("Login was not completed") {
            return "That sign-in expired before Codex finished it."
        }
        if message.localizedCaseInsensitiveContains("Timed out") {
            return "Codex did not respond in time. Try again."
        }
        if message.count <= 96 {
            return message
        }
        return "\(message.prefix(93))..."
    }

    private var syncStatusDisplay: (text: String, systemImage: String, color: Color, help: String) {
        switch model.quotaSyncStatus {
        case .localOnly:
            ("local", "externaldrive", .secondary, "CloudKit sync is disabled for this build")
        case .syncing:
            ("syncing", "arrow.triangle.2.circlepath", .secondary, "Syncing quota samples with iCloud")
        case let .synced(date):
            (
                "iCloud \(DateFormatter.panelTime.string(from: date))",
                "icloud",
                .secondary,
                "Quota samples synced with iCloud"
            )
        case let .rateLimited(date):
            if let date {
                ("sync paused", "clock", .orange, "CloudKit rate limited; retrying at \(DateFormatter.panelTime.string(from: date))")
            } else {
                ("sync paused", "clock", .orange, "CloudKit rate limited; retrying later")
            }
        case let .unavailable(message):
            ("iCloud off", "icloud.slash", .orange, message)
        case let .failed(message):
            ("sync failed", "exclamationmark.icloud", .orange, message)
        }
    }

    private var renewalValue: String {
        guard let resetDate = model.projection.resetDate else {
            switch model.codexSignInState {
            case .needsSignIn, .startingSignIn, .signingIn(_):
                return "sign in"
            case .unknown, .signedIn, .failed:
                break
            }
            return model.lastQuotaErrorDate == nil ? "--:--" : "offline"
        }
        return DateFormatter.panelDate.string(from: resetDate)
    }

    private var primaryLegendValue: String {
        guard let primary = model.quotaSnapshot?.primary else {
            return "5h --"
        }
        let reset = primary.resetDate.map { " -> \(DateFormatter.panelTime.string(from: $0))" } ?? ""
        return "5h \(percent(primary.usedPercent))\(reset)"
    }

    private func percent(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }

    private func percentRange(low: Double, high: Double) -> String {
        let lowValue = Int(min(low, high).rounded())
        let highValue = Int(max(low, high).rounded())
        if lowValue == highValue {
            return "\(lowValue)%"
        }
        return "\(lowValue)-\(highValue)%"
    }

    private func paceText(_ state: QuotaPaceState) -> String {
        switch state {
        case .noData:
            "no data"
        case .fine:
            "ok"
        case .watch:
            "careful"
        case .slowDown:
            "slow down"
        }
    }

    private func paceColor(_ state: QuotaPaceState) -> Color {
        switch state {
        case .noData:
            .secondary
        case .fine:
            .green
        case .watch:
            .orange
        case .slowDown:
            .red
        }
    }

    private func estimateColor(_ estimate: Double) -> Color {
        if estimate >= 100 {
            return .red
        }
        if estimate >= 90 {
            return .orange
        }
        return .green
    }

    private func shortQuotaErrorMessage(_ message: String) -> String {
        if message.localizedCaseInsensitiveContains("Timed out") {
            return "Codex timeout"
        }
        if message.localizedCaseInsensitiveContains("process exited") {
            return "Codex exited"
        }
        if message.localizedCaseInsensitiveContains("process is not running") {
            return "Codex stopped"
        }
        if message.count <= 32 {
            return message
        }
        return "\(message.prefix(29))..."
    }
}


private extension DateFormatter {
    @MainActor
    static let panelDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE HH:mm"
        return formatter
    }()

    @MainActor
    static let panelTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}
