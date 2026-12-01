import AppKit
import Foundation
import Observation
import SwiftData

/// Ties the Claude bridge to the app: the Settings switch, starting at launch when it was left on,
/// and "open this diagram" requests from Claude.
@MainActor
@Observable
final class ClaudeIntegration {
    static let shared = ClaudeIntegration()
    private static let enabledKey = "claude.allowConnections"

    private(set) var bridge: ClaudeBridge?
    /// A diagram Claude asked to show; the window picks it up and clears it.
    var diagramToOpen: Diagram?
    private(set) var error: String?

    private(set) var isEnabled = false

    var isClientConnected: Bool { bridge?.isClientConnected ?? false }

    /// The command that adds Disegno to Claude Code, with this copy of the app's helper.
    var addCommand: String {
        let path = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/disegno-mcp").path
        let quoted = path.contains(" ") ? "\"\(path)\"" : path
        return "claude mcp add disegno -- \(quoted)"
    }

    /// Call once the library is open. A switch that was left on starts again (with a new token).
    func configure(context: ModelContext, startsIfEnabled: Bool = true) {
        guard bridge == nil else { return }
        let store = DiagramStore(context: context)
        let tools = ClaudeTools(store: store, presets: PresetLibrary.builtIn()) { [weak self] diagram in
            self?.diagramToOpen = diagram
        }
        bridge = ClaudeBridge(folder: URL(fileURLWithPath: NSHomeDirectory()), tools: tools)
        // Leftovers from a run that did not shut down cleanly: an old token must not stay around.
        bridge?.removeLeftovers()
        if startsIfEnabled, UserDefaults.standard.bool(forKey: Self.enabledKey) { setEnabled(true) }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ClaudeIntegration.shared.bridge?.stop() }
        }
    }

    func setEnabled(_ on: Bool) {
        error = nil
        guard let bridge else { return }
        if on {
            do {
                try bridge.start()
                isEnabled = true
            } catch {
                self.error = error.localizedDescription
                isEnabled = false
            }
        } else {
            bridge.stop()
            isEnabled = false
        }
        UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
    }

    func disconnect() { bridge?.disconnectClients() }
}
