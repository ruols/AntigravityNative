import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: RemoteBridgeStore
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @Environment(\.dismiss) private var dismiss
    @State private var showSignOutConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearanceRaw) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Label(mode.title, systemImage: mode.systemImage)
                                .tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Remote Control Connection") {
                    LabeledContent("Instance") {
                        Text(store.snapshot.instanceName.isEmpty ? "Not Connected" : store.snapshot.instanceName)
                            .foregroundStyle(.secondary)
                    }
                    LabeledContent("Status") {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(store.authState == .connected ? Color.green : Color.orange)
                                .frame(width: 8, height: 8)
                            Text(store.authState == .connected ? "Connected" : "Connecting")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button {
                        store.reload()
                    } label: {
                        Label("Reconnect & Sync", systemImage: "arrow.clockwise")
                    }
                }

                Section {
                    Button {
                        dismiss()
                        store.isShowingLiveWebSheet = true
                    } label: {
                        Label("Open Live Web Portal", systemImage: "globe")
                    }

                    Button(role: .destructive) {
                        showSignOutConfirm = true
                    } label: {
                        Label("Sign Out & Clear Session", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .confirmationDialog(
                        "Sign out of Google Antigravity?",
                        isPresented: $showSignOutConfirm,
                        titleVisibility: .visible
                    ) {
                        Button("Sign Out", role: .destructive) {
                            dismiss()
                            store.signOutAndResetSession()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This clears your saved Google web session on this device.")
                    }
                } header: {
                    Text("Account & Fallback")
                } footer: {
                    Text("Appearance defaults to Auto and follows iOS Light & Dark mode automatically.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
