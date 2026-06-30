import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject var store: VMStore
    @State private var pathText: String = ""

    var body: some View {
        Form {
            Section("macosvm Binary") {
                HStack {
                    TextField("Path to macosvm", text: $pathText, prompt: Text("/usr/local/bin/macosvm"))
                        .textFieldStyle(.roundedBorder)
                    Button("Browse…") {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseDirectories = false
                        panel.canChooseFiles = true
                        if panel.runModal() == .OK, let url = panel.url {
                            pathText = url.path
                        }
                    }
                }

                HStack {
                    if let resolved = BinaryLocator.resolve(userOverride: pathText) {
                        Label("Found at \(resolved)", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label("Not found. Install from github.com/s-u/macosvm", systemImage: "xmark.circle.fill")
                            .foregroundStyle(.red)
                    }
                }
                .font(.caption)

                Text("Leave blank to auto-detect in /usr/local/bin, /opt/homebrew/bin, or PATH.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Save") {
                    store.binaryPath = pathText
                    store.saveSettings()
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { pathText = store.binaryPath }
        .padding()
    }
}
