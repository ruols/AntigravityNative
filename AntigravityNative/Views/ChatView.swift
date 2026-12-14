import SwiftUI
import UIKit

struct ChatView: View {
    @ObservedObject var store: RemoteBridgeStore
    let initialConversation: RemoteConversation

    @State private var draft = ""
    @State private var copiedBlockId: String?

    private var displayTitle: String {
        let liveTitle = store.snapshot.chatTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return liveTitle.isEmpty ? initialConversation.title : liveTitle
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if store.snapshot.messages.isEmpty {
                        ContentUnavailableView(
                            "Loading Conversation",
                            systemImage: "ellipsis.bubble",
                            description: Text("Syncing messages from Antigravity…")
                        )
                        .padding(.top, 48)
                    } else {
                        ForEach(store.snapshot.messages) { message in
                            messageView(message)
                                .id(message.id)
                        }
                    }

                    if !store.snapshot.liveActions.isEmpty {
                        liveActionsBar
                    }

                    Color.clear
                        .frame(height: 12)
                        .id("bottom-anchor")
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .background(Color(.systemGroupedBackground))
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.snapshot.messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom-anchor", anchor: .bottom)
                }
            }
        }
        .navigationTitle(displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    store.isShowingLiveWebSheet = true
                } label: {
                    Image(systemName: "safari")
                }
                .accessibilityLabel("Open in Web View")
            }
        }
        .safeAreaInset(edge: .bottom) {
            floatingComposerBar
        }
        .onDisappear {
            store.navigateHome()
        }
    }

    @ViewBuilder
    private func messageView(_ message: RemoteMessage) -> some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 44)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(message.text)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color(.separator).opacity(0.25), lineWidth: 0.5)
                        )

                    if !message.relativeTime.isEmpty {
                        Text(message.relativeTime)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.trailing, 4)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if let thinking = message.thinkingSummary, !thinking.isEmpty {
                    Label(thinking, systemImage: "sparkles")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }

                if !message.text.isEmpty {
                    Text(markdownAttributed(message.text))
                        .font(.body)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(message.codeBlocks) { block in
                    codeBlockCard(block)
                }

                if message.hasReviewCard {
                    Button {
                        store.isShowingLiveWebSheet = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "doc.text.magnifyingglass")
                                .foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("File Changes")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                if let summary = message.reviewSummary, !summary.isEmpty {
                                    Text(summary)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text("Review")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                }

                if !message.relativeTime.isEmpty {
                    Text(message.relativeTime)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func codeBlockCard(_ block: RemoteCodeBlock) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(block.language)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    UIPasteboard.general.string = block.code
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    copiedBlockId = block.id
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        if copiedBlockId == block.id {
                            copiedBlockId = nil
                        }
                    }
                } label: {
                    Label(
                        copiedBlockId == block.id ? "Copied" : "Copy",
                        systemImage: copiedBlockId == block.id ? "checkmark" : "doc.on.doc"
                    )
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(copiedBlockId == block.id ? Color.green : Color.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.tertiarySystemFill).opacity(0.6))

            ScrollView(.horizontal, showsIndicators: false) {
                Text(block.code)
                    .font(.footnote.monospaced())
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .padding(12)
            }
        }
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.3), lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var liveActionsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(store.snapshot.liveActions) { action in
                    Button(role: action.isDestructive ? .destructive : nil) {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        store.triggerLiveAction(action)
                    } label: {
                        Text(action.title)
                            .font(.subheadline.weight(.semibold))
                    }
                    .modifier(ActionButtonStyleModifier(isPrimary: action.isPrimary))
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var floatingComposerBar: some View {
        NativeGlassContainer(spacing: 8) {
            VStack(spacing: 8) {
                HStack(alignment: .bottom, spacing: 10) {
                    TextField("Message Antigravity…", text: $draft, axis: .vertical)
                        .lineLimit(1...6)
                        .textFieldStyle(.plain)
                        .padding(.leading, 6)
                        .padding(.vertical, 4)

                    Button {
                        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        draft = ""
                        store.sendMessage(text)
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                            .foregroundStyle(
                                draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ? Color(.tertiaryLabel)
                                    : Color.accentColor
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Send message")
                }

                if !store.snapshot.selectedModel.isEmpty {
                    HStack {
                        Button {
                            store.isShowingLiveWebSheet = true
                        } label: {
                            Label(store.snapshot.selectedModel, systemImage: "sparkles")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .padding(.leading, 6)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .nativeGlassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: true)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    private func markdownAttributed(_ raw: String) -> AttributedString {
        if let parsed = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return parsed
        }
        return AttributedString(raw)
    }
}

private struct ActionButtonStyleModifier: ViewModifier {
    let isPrimary: Bool

    func body(content: Content) -> some View {
        if isPrimary {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}
