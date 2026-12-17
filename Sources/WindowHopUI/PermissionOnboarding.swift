import AppKit
import SwiftUI
import WindowHopKit

/// First-run explanation of the one permission WindowHop always needs, and an
/// honest account of the two things that are optional: Screen Recording for
/// Window Previews, and network access for software updates.
/// Polls only while this window is visible; closes itself once access is granted.
@MainActor
public final class PermissionOnboardingController {
    private let accessibility: SystemAccess.Accessibility
    private var window: NSWindow?
    private var pollTimer: Timer?
    public var onGranted: (() -> Void)?

    /// Owned by `AppDelegate`.
    public init(accessibility: SystemAccess.Accessibility) {
        self.accessibility = accessibility
    }

    public func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: PermissionOnboardingView(accessibility: accessibility))
            let newWindow = NSWindow(contentViewController: hosting)
            newWindow.title = String(localized: "Welcome to WindowHop")
            newWindow.styleMask = [.titled, .closable]
            newWindow.isReleasedWhenClosed = false
            newWindow.center()
            window = newWindow
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        accessibility.prompt()
        startPolling()
    }

    public func close() {
        pollTimer?.invalidate()
        pollTimer = nil
        window?.orderOut(nil)
    }

    /// Bounded polling: only while the onboarding window is on screen, because
    /// macOS offers no callback usable before the permission is first granted.
    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.window?.isVisible != true {
                    self.pollTimer?.invalidate()
                    self.pollTimer = nil
                    return
                }
                if self.accessibility.isGranted() {
                    self.close()
                    self.onGranted?()
                }
            }
        }
    }
}

struct PermissionOnboardingView: View {
    let accessibility: SystemAccess.Accessibility
    @State private var didResetGrant = false

    var body: some View {
        VStack(spacing: DesignTokens.onboardingStackSpacing) {
            Image(systemName: "rectangle.on.rectangle")
                .font(.system(size: DesignTokens.onboardingSymbolSize, weight: .light))
                .foregroundStyle(.tint)
            Text("WindowHop needs Accessibility access")
                .font(.title3.weight(.semibold))
            if accessibility.isTranslocated() {
                // quarantined apps run from a randomized path; no grant can stick
                Label {
                    Text(
                        "WindowHop is running from a temporary macOS location, so this permission can't be saved. Move WindowHop.app into Applications with Finder, then open it again."
                    )
                    .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                .font(.callout)
            }
            Text(
                "macOS requires this permission to list your windows and to switch between them with the keyboard. It is the only permission WindowHop always needs: the default App Icons appearance works without Screen Recording. If you turn on Window Previews, WindowHop asks for Screen Recording and takes snapshots only while the switcher is open, keeping them in memory — they are never saved or sent anywhere. The only time WindowHop uses the network is to check for and download its own updates."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            Button("Open System Settings") {
                accessibility.openSettings()
            }
            .keyboardShortcut(.defaultAction)
            Text("System Settings → Privacy & Security → Accessibility → enable WindowHop")
                .font(.footnote)
                .foregroundStyle(.tertiary)
            Divider()
            Text(
                "Enabled it but the toggle doesn't stick? An update can leave a stale entry behind — reset it and grant again:"
            )
            .font(.footnote)
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
            Button(didResetGrant ? "Permission reset — enable WindowHop in the list" : "Reset Stuck Permission…") {
                // clears our own stale TCC entry so the next grant binds cleanly
                accessibility.resetStaleGrant()
                didResetGrant = true
                accessibility.prompt()
                accessibility.openSettings()
            }
            .disabled(didResetGrant)
        }
        .padding(DesignTokens.onboardingPadding)
        .frame(width: DesignTokens.onboardingWidth)
    }
}
