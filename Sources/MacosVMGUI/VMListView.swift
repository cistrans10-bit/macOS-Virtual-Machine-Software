import SwiftUI

struct VMListView: View {
    @EnvironmentObject var store: VMStore
    @Binding var selection: UUID?

    var body: some View {
        List(selection: $selection) {
            Section("Virtual Machines") {
                ForEach(store.vms) { vm in
                    VMRow(vm: vm)
                        .tag(vm.id)
                        .contextMenu {
                            Button("Reveal in Finder") {
                                store.revealInFinder(vm)
                            }
                            Divider()
                            Button("Delete VM…", role: .destructive) {
                                store.deleteVM(vm, removeFiles: false)
                            }
                        }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("macosvm")
        .frame(minWidth: 220)
    }
}

struct VMRow: View {
    @EnvironmentObject var store: VMStore
    let vm: VirtualMachine

    var body: some View {
        HStack {
            statusDot
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.name)
                    .fontWeight(.medium)
                Text(store.status(for: vm).label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var statusDot: some View {
        Circle()
            .fill(color(for: store.status(for: vm)))
            .frame(width: 8, height: 8)
    }

    private func color(for status: VMStatus) -> Color {
        switch status {
        case .stopped: return .gray
        case .starting, .stopping: return .yellow
        case .running: return .green
        case .error: return .red
        }
    }
}
