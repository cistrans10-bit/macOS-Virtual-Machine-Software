import SwiftUI

struct VMConsoleTab: View {
    @EnvironmentObject var store: VMStore
    let vm: VirtualMachine

    var body: some View {
        let lines = store.logs[vm.id] ?? []
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { idx, line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .id(idx)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.black.opacity(0.85))
            .onChange(of: lines.count) { _ in
                if let last = lines.indices.last {
                    proxy.scrollTo(last, anchor: .bottom)
                }
            }
            .overlay(alignment: .topTrailing) {
                if lines.isEmpty {
                    Text("No output yet. Start the VM to see logs here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding()
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    store.logs[vm.id] = []
                } label: {
                    Label("Clear", systemImage: "trash")
                }
            }
        }
    }
}
