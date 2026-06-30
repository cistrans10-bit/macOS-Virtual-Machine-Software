import SwiftUI

@main
struct MacosVMGUIApp: App {
    @StateObject private var store = VMStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 900, minHeight: 600)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Virtual Machine…") {
                    NotificationCenter.default.post(name: .showNewVMSheet, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(store)
                .frame(width: 480, height: 220)
        }
    }
}

extension Notification.Name {
    static let showNewVMSheet = Notification.Name("showNewVMSheet")
}
