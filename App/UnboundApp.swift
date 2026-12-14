import SwiftUI

@main
struct UnboundApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Unbound", id: "console") {
            ConsoleRootView()
                .environment(appDelegate.model)
                .frame(minWidth: 1024, minHeight: 640)
        }
        .defaultSize(width: 1280, height: 800)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Buscar actualizaciones…") { appDelegate.model.updater.check() }
                    .disabled(!appDelegate.model.updater.isAvailable)
            }
            CommandMenu("Desarrollador") {
                OpenDeveloperWindowButton()
            }
        }

        Window("Desarrollador", id: "dev") {
            DevConsoleView()
        }
    }
}

/// The technical window from phase 1. Only reachable from the menu bar, never from the controller.
private struct OpenDeveloperWindowButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Abrir ventana de desarrollo") { openWindow(id: "dev") }
    }
}
