import SwiftData
import SwiftUI

@main
struct DisegnoApp: App {
    /// The local library. If the store on disk cannot be opened, the app falls back to an empty
    /// in-memory library (and logs it) instead of refusing to launch.
    private let container: ModelContainer? = {
        // `-inMemoryStore` keeps the library out of the real store (used by UI tests).
        if ProcessInfo.processInfo.arguments.contains("-inMemoryStore") {
            return try? ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        }
        do {
            return try ModelContainer(for: Diagram.self, configurations: ModelConfiguration(cloudKitDatabase: .none))
        } catch {
            NSLog("Disegno: could not open the library store: \(error)")
            return try? ModelContainer(for: Diagram.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        }
    }()

    var body: some Scene {
        WindowGroup {
            if let container {
                RootView().modelContainer(container)
                    .task {
                        // UI tests use a throwaway library and never open the Claude socket.
                        ClaudeIntegration.shared.configure(
                            context: container.mainContext, startsIfEnabled: !ProcessInfo.processInfo.arguments.contains("-inMemoryStore"))
                    }
            } else {
                ContentUnavailableView("Disegno can't open its library", systemImage: "exclamationmark.triangle",
                                       description: Text("The library could not be created. Quit and open Disegno again."))
            }
        }
        .commands { AppCommands() }
        Settings { SettingsView() }
    }
}
