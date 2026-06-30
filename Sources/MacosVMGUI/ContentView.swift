import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var store: VMStore
    @State private var selection: UUID?
    @State private var showingNewVMSheet = false
    @State private var showingBinaryWarning = false

    var body: some View {
        NavigationSplitView {
            VMListView(selection: $selection)
                .toolbar {
                    ToolbarItem {
                        Button {
                            showingNewVMSheet = true
                        } label: {
                            Label("New VM", systemImage: "plus")
                        }
                        .help("Create a new virtual machine")
                    }
                }
        } detail: {
            if let selectedID = selection,
               let vm = store.vms.first(where: { $0.id == selectedID }) {
                VMDetailView(vm: vm)
            } else {
                EmptyStateView(showingNewVMSheet: $showingNewVMSheet)
            }
        }
        .sheet(isPresented: $showingNewVMSheet) {
            NewVMSheet { newVM in
                selection = newVM.id
            }
            .environmentObject(store)
        }
        .onReceive(NotificationCenter.default.publisher(for: .showNewVMSheet)) { _ in
            showingNewVMSheet = true
        }
        .onAppear {
            if !store.binaryResolved {
                showingBinaryWarning = true
            }
        }
        .alert("macosvm binary not found", isPresented: $showingBinaryWarning) {
            Button("Open Settings") {
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
            Button("Dismiss", role: .cancel) {}
        } message: {
            Text("MacosVMGUI couldn't find the macosvm command-line tool in /usr/local/bin, /opt/homebrew/bin, or your PATH. Install it from github.com/s-u/macosvm and set the path in Settings if needed.")
        }
    }
}

struct EmptyStateView: View {
    @Binding var showingNewVMSheet: Bool

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "server.rack")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("No VM Selected")
                .font(.title2)
                .fontWeight(.medium)
            Text("Select a virtual machine from the sidebar, or create a new one.")
                .foregroundStyle(.secondary)
            Button {
                showingNewVMSheet = true
            } label: {
                Label("New Virtual Machine", systemImage: "plus")
            }
            .controlSize(.large)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
