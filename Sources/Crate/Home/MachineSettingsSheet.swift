// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import UniformTypeIdentifiers

/// One VM's settings, from its card's menu: its memory, whether its Vulkan
/// uses the GPU, and on iPhone Duo how its screen sits.
struct MachineSettingsSheet: View {
    let machine: Machine

    @Environment(MachineStore.self) private var store
    @Environment(MachineRunner.self) private var runner
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hasHinge) private var hasHinge

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Memory limit", selection: memoryGB) {
                        ForEach(memoryChoices, id: \.self) { gb in
                            Text("\(gb) GB").tag(gb)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    Text("Memory Limit")
                } footer: {
                    Text(memoryFooter)
                }

                Section {
                    Toggle("Vulkan on the GPU", isOn: venus)
                } header: {
                    Text("Graphics")
                } footer: {
                    Text(venusFooter)
                }

                FolderSettings(machineID: machine.id,
                               running: runner.isRunning && runner.machineID == machine.id)

                if hasHinge {
                    Section {
                        Toggle("Full Width in Landscape", isOn: fullWidth)
                    } header: {
                        Text("Display")
                    } footer: {
                        Text("With iPhone Duo open in landscape, the desktop runs under the toolbar to the edge of the screen, the toolbar's buttons over it. Off, it stops beside them.")
                    }
                }
            }
            .navigationTitle("\(machine.name) Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: - Memory

    /// What Install offers, and the VM's own if it's something else.
    private var memoryChoices: [Int] {
        Set(InstallScreen.memoryChoices + [current.memoryGB]).sorted()
    }

    /// The guest learns its memory as it boots, so a change waits for the next
    /// start: a running VM keeps what it started with.
    private var memoryFooter: String {
        var text = "The most memory the VM may use. A change applies the next time the VM starts."
        if let limit = MemoryReport().limit, UInt64(current.memoryGB) << 30 > limit {
            text += " crate can only claim \(Format.memory(limit)) on this \(UIDevice.current.localizedModel), so the VM gets less."
        }
        return text
    }

    private var memoryGB: Binding<Int> {
        Binding(
            get: { current.memoryGB },
            set: { gb in
                var changed = current
                changed.memoryGB = gb
                store.update(changed)
            })
    }

    // MARK: - Graphics

    private var venusFooter: String {
        var text = "Vulkan apps in the VM, such as games and Blender, draw on the GPU. Off, they draw on the CPU, much more slowly. The desktop uses the GPU either way. A change applies the next time the VM starts."
        if !Machine.venusByDefault(imageID: current.imageID) {
            text += " It starts off for Debian 13, whose Vulkan can't show a window this way."
        }
        return text
    }

    private var venus: Binding<Bool> {
        Binding(
            get: { current.usesVenus },
            set: { on in
                var changed = current
                changed.venus = on
                store.update(changed)
            })
    }

    // MARK: - Display

    /// Saved as it changes, from the store's copy: the sheet's own may be stale.
    private var fullWidth: Binding<Bool> {
        Binding(
            get: { current.isFullWidthInLandscape },
            set: { on in
                var changed = current
                changed.fullWidthInLandscape = on
                store.update(changed)
            })
    }

    private var current: Machine {
        store.machines.first { $0.id == machine.id } ?? machine
    }
}

private struct FolderSettings: View {
    let machineID: UUID
    let running: Bool
    @AppStorage private var saved: Data?
    @State private var choosing = false
    @State private var showError = false

    init(machineID: UUID, running: Bool) {
        self.machineID = machineID
        self.running = running
        _saved = AppStorage(SharedFolder.key(for: machineID))
    }

    var body: some View {
        Section {
            if let saved {
                let name = (try? PropertyListDecoder().decode(SharedFolder.self, from: saved))?.name
                LabeledContent("Folder", value: name ?? "Choose the folder again")
            }
            Button(saved == nil ? "Choose Folder…" : "Change Folder…") { choosing = true }
                .disabled(running)
            if saved != nil {
                Button("Stop Sharing", role: .destructive) { SharedFolder.remove(for: machineID) }
                    .disabled(running)
            }
        } header: {
            Text("Shared Folder")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Linux can read and write the selected folder at \(GuestFolderMount.mountPoint).")
                if running {
                    Text("Shut down the VM to change the folder.")
                } else {
                    Text("On Debian, install davfs2 once before starting with a shared folder:")
                    Text("sudo apt install davfs2").font(.footnote.monospaced()).textSelection(.enabled)
                }
            }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            do {
                try SharedFolder.select(result.get(), for: machineID)
            } catch let error as NSError {
                if error.domain != NSCocoaErrorDomain || error.code != NSUserCancelledError {
                    showError = true
                }
            }
        }
        .alert("Couldn’t share this folder", isPresented: $showError) {
            Button("OK") {}
        } message: {
            Text("Check that the folder is available in Files, then choose it again.")
        }
    }
}
