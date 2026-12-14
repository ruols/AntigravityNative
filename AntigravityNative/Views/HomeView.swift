import SwiftUI

struct HomeView: View {
    @ObservedObject var store: RemoteBridgeStore
    @State private var searchText = ""
    @State private var quickPrompt = ""
    @State private var showSettings = false
    @State private var collapsedProjectIds: Set<String> = []
    @State private var activeConversation: RemoteConversation?

    private var filteredProjects: [RemoteProject] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return store.snapshot.projects }
        return store.snapshot.projects.compactMap { project in
            if project.name.lowercased().contains(query) {
                return project
            }
            let matched = project.conversations.filter { $0.title.lowercased().contains(query) }
            guard !matched.isEmpty else { return nil }
            return RemoteProject(
                id: project.id,
                name: project.name,
                isExpanded: true,
                newChatHref: project.newChatHref,
                conversations: matched
            )
        }
    }

    private var filteredUngrouped: [RemoteConversation] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return store.snapshot.ungroupedConversations }
        return store.snapshot.ungroupedConversations.filter { $0.title.lowercased().contains(query) }
    }

    var body: some View {
        NavigationStack {
            Group {
                switch store.authState {
                case .loading, .connecting:
                    connectingView
                case .signedOut:
                    signedOutView
                case .connected:
                    projectsListView
                }
            }
            .navigationTitle(store.snapshot.instanceName.isEmpty ? "Antigravity" : store.snapshot.instanceName)
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, prompt: "Search conversations")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    statusPill
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        store.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Reload")

                    Button {
                        store.isShowingLiveWebSheet = true
                    } label: {
                        Image(systemName: "globe")
                    }
                    .accessibilityLabel("Open Web View")

                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(item: $activeConversation) { conversation in
                ChatView(store: store, initialConversation: conversation)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(store: store)
            }
        }
    }

    private var statusPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(store.authState == .connected ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            Text(store.authState == .connected ? "Online" : "Connecting")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }

    private var connectingView: some View {
        ContentUnavailableView {
            ProgressView()
                .controlSize(.large)
                .padding(.bottom, 8)
            Text(store.authState == .connecting ? "Syncing Antigravity Session" : "Connecting to Antigravity")
        } description: {
            Text("Establishing secure Remote Control tunnel with your host machine.")
        } actions: {
            Button("Open Sign-In / Web View") {
                store.isShowingSignInSheet = true
            }
            .buttonStyle(.bordered)
        }
    }

    private var signedOutView: some View {
        ContentUnavailableView {
            Label("Sign In Required", systemImage: "person.crop.circle.badge.exclamationmark")
        } description: {
            Text("Sign in with your Google Account to connect to your Antigravity Remote Control instances.")
        } actions: {
            Button("Sign In with Google") {
                store.isShowingSignInSheet = true
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var projectsListView: some View {
        List {
            if filteredProjects.isEmpty && filteredUngrouped.isEmpty {
                Section {
                    ContentUnavailableView(
                        "No Conversations",
                        systemImage: "bubble.left.and.bubble.right",
                        description: Text("Pull to refresh or start a new conversation below.")
                    )
                    .listRowBackground(Color.clear)
                }
            }

            ForEach(filteredProjects) { project in
                let isCollapsed = collapsedProjectIds.contains(project.id)
                Section {
                    if !isCollapsed {
                        ForEach(project.conversations) { conversation in
                            conversationRow(conversation)
                        }
                    }
                } header: {
                    HStack(spacing: 8) {
                        Button {
                            withAnimation(.snappy) {
                                if isCollapsed {
                                    collapsedProjectIds.remove(project.id)
                                } else {
                                    collapsedProjectIds.insert(project.id)
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "folder")
                                    .font(.caption.weight(.semibold))
                                Text(project.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            store.startNewConversation(in: project)
                            activeConversation = RemoteConversation(
                                id: "new-\(UUID().uuidString)",
                                title: "New Conversation",
                                href: project.newChatHref ?? "",
                                projectId: project.id,
                                relativeTime: "now",
                                hasAttention: false
                            )
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("New conversation in \(project.name)")
                    }
                    .textCase(nil)
                }
            }

            if !filteredUngrouped.isEmpty {
                Section("Conversations") {
                    ForEach(filteredUngrouped) { conversation in
                        conversationRow(conversation)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            store.reload()
        }
        .safeAreaInset(edge: .bottom) {
            floatingQuickComposer
        }
    }

    private func conversationRow(_ conversation: RemoteConversation) -> some View {
        Button {
            store.openConversation(conversation)
            activeConversation = conversation
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(conversation.title)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                if conversation.hasAttention {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 8, height: 8)
                }

                if !conversation.relativeTime.isEmpty {
                    Text(conversation.relativeTime)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var floatingQuickComposer: some View {
        NativeGlassContainer(spacing: 10) {
            HStack(spacing: 10) {
                TextField("Ask anything…", text: $quickPrompt, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.plain)
                    .padding(.leading, 6)

                Button {
                    let prompt = quickPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !prompt.isEmpty else { return }
                    quickPrompt = ""
                    store.sendMessage(prompt)
                    activeConversation = RemoteConversation(
                        id: "quick-\(UUID().uuidString)",
                        title: String(prompt.prefix(40)),
                        href: "",
                        projectId: "",
                        relativeTime: "now",
                        hasAttention: false
                    )
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                        .foregroundStyle(
                            quickPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Color(.tertiaryLabel)
                                : Color.accentColor
                        )
                }
                .buttonStyle(.plain)
                .disabled(quickPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send message")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .nativeGlassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: true)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }
}
