import SwiftUI
import UIKit

/// The studio mark for the assistant: black with the brand's red glow.
private struct AssistantBadge: View {
    let size: CGFloat
    let iconSize: CGFloat

    // Brand chrome: the same solid red as the primary buttons ("Nauja
    // rezervacija"), with a hairline highlight — not a dark disc with a glow.
    var body: some View {
        ZStack {
            Circle().fill(
                LinearGradient(
                    colors: [Theme.accent, Theme.accent.opacity(0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1)
            Image("UMAssistant")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: iconSize, height: iconSize)
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// Floating button, bottom-right, above the tab bar. Opens the assistant.
struct AssistantFloatingButton: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @State private var isOpen = false
    @State private var session = AssistantSession()
    /// Things that need attention now (critical and high issues), shown on the button.
    @State private var attention = 0

    private static let announcedKey = "umw.senis.announced"

    var body: some View {
        Button {
            isOpen = true
        } label: {
            AssistantBadge(size: 52, iconSize: 22)
                .shadow(color: Theme.accent.opacity(0.35), radius: 10, y: 4)
                .overlay(alignment: .topTrailing) {
                    if attention > 0 && !isOpen {
                        Text(attention > 9 ? "9+" : "\(attention)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(.white, in: Capsule())
                            .offset(x: 4, y: -4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("assistant.open")
        .accessibilityLabel(attention > 0
            ? L10n.t("Senis, dėmesio reikia: \(attention)", "Senis, needs attention: \(attention)", "Сенис, требует внимания: \(attention)")
            : L10n.t("Senis", "Senis", "Сенис"))
        .task {
            // The guard: every 30 s recount what needs attention and announce
            // reminders that came due, once per reminder on this device.
            while !Task.isCancelled {
                watch()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .padding(.trailing, 16)
        .padding(.bottom, 16)
        .sheet(isPresented: $isOpen) {
            AssistantSheet(session: session, onNavigate: navigate, onOpenJob: openJob)
                .environment(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private func context() -> AssistantContext {
        AssistantContext(store: store, session: session, openJob: openJob, navigate: navigate, copy: { UIPasteboard.general.string = $0 })
    }

    private func watch() {
        let ctx = context()
        let now = Date()
        attention = SenisCore.attentionCount(ctx, now)
        let defaults = UserDefaults.standard
        var announced = Set(defaults.stringArray(forKey: Self.announcedKey) ?? [])
        let due = SenisCore.dueReminders(ctx, now, announced: announced)
        guard !due.isEmpty else { return }
        for record in due {
            store.pushNotification(kind: .job, title: L10n.t("Senis primena", "Senis reminds you", "Сенис напоминает"), message: record.text)
            announced.insert(record.id)
        }
        let open = Set(store.senis.filter { $0.status == "open" }.map(\.id))
        defaults.set(Array(announced.intersection(open)), forKey: Self.announcedKey)
    }

    private func openJob(_ id: UUID) {
        isOpen = false
        router.open(.job(id), in: .orders)
    }

    /// Opens any tab or studio section the role may see; false otherwise.
    private func navigate(_ target: String) -> Bool {
        let tabs = AppTab.tabs(for: store.role)
        if let tab = AppTab(rawValue: target) {
            guard tabs.contains(tab) else { return false }
            isOpen = false
            router.select(tab)
            return true
        }
        let destinations: [String: StudioDestination] = [
            "inventory": .inventory, "prices": .priceList, "requisites": .requisites, "reports": .reports,
            "payments": .finance, "staff": .team, "permissions": .permissions, "security": .security,
            "sessions": .sessions, "notifications": .notifications, "audit": .audit, "compliance": .compliance,
            "requests": .dataRequests, "integrations": .integrations, "system": .systemHealth,
            "appearance": .appearance, "account": .account, "support": .support, "sync": .sync,
        ]
        guard let destination = destinations[target] else { return false }
        if let permission = StudioCatalog.all.first(where: { $0.destination == destination })?.permission, !store.can(permission) {
            return false
        }
        isOpen = false
        router.selection = .studio
        router.studioPath = NavigationPath()
        router.studioPath.append(destination)
        return true
    }
}

private struct AssistantMessage: Identifiable {
    let id = UUID()
    let fromMe: Bool
    var text: String
    var reply: AssistantReply?
    var spent = false
}

/// The conversation. Everything runs on this device (see AssistantEngine):
/// no outside AI, no keys, nothing sent anywhere.
private struct AssistantSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let session: AssistantSession
    let onNavigate: (String) -> Bool
    let onOpenJob: (UUID) -> Void

    @State private var messages: [AssistantMessage] = []
    @State private var draft = ""
    @State private var orders: [SupplierOrder]?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.divider)
            conversation
            suggestionBar
            Divider().overlay(Theme.divider)
            composer
        }
        .background(Theme.surface)
        .onAppear {
            if messages.isEmpty { push(AssistantEngine.welcome(context())) }
        }
        .sheet(isPresented: Binding(get: { orders != nil }, set: { if !$0 { orders = nil } })) {
            if let orders { SupplierOrdersSheet(orders: orders) }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            AssistantBadge(size: 36, iconSize: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text("Senis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(L10n.t("Studijos skaitmeninis kolega", "The studio's digital colleague", "Цифровой коллега студии"))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L10n.t("Uždaryti", "Close", "Закрыть"))
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 10)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(messages) { message in
                        if message.fromMe {
                            HStack {
                                Spacer(minLength: 40)
                                Text(message.text)
                                    .font(.system(size: 15))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Theme.accent, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 6, topTrailingRadius: 18))
                            }
                        } else {
                            replyView(message)
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(16)
            }
            // The conversation sits on the bottom edge, next to the keyboard.
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
    }

    @ViewBuilder
    private func replyView(_ message: AssistantMessage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message.text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let reply = message.reply, !reply.items.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(reply.items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().overlay(Theme.divider) }
                        itemRow(item)
                    }
                }
                .background(Theme.surfaceElevated.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.divider, lineWidth: 1))
            }
            if let reply = message.reply, !reply.actions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(reply.actions) { action in
                            actionButton(action, message: message)
                        }
                    }
                }
            }
        }
    }

    /// Quick commands sit right above the text field, where the thumb is —
    /// like iMessage suggestions — and follow the latest reply.
    @ViewBuilder
    private var suggestionBar: some View {
        let suggestions = messages.last(where: { !$0.fromMe })?.reply?.suggestions ?? []
        if !suggestions.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button { ask(suggestion) } label: {
                            Text(suggestion)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Theme.surfaceElevated, in: Capsule())
                                .overlay(Capsule().stroke(Theme.divider, lineWidth: 1))
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private func itemRow(_ item: AssistantItem) -> some View {
        let row = HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(tint(item.tone))
                .frame(width: 6, height: 6)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                if !item.detail.isEmpty {
                    Text(item.detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if item.jobID != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .contentShape(Rectangle())

        if let jobID = item.jobID {
            Button { onOpenJob(jobID) } label: { row }.buttonStyle(.plain)
        } else {
            row
        }
    }

    private func actionButton(_ action: AssistantAction, message: AssistantMessage) -> some View {
        let confirm = action.kind == .confirm
        let spent = confirm && message.spent
        return Button { run(action, in: message) } label: {
            Text(spent ? L10n.t("Atlikta", "Done", "Готово") : action.label)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(confirm ? Color.white : Theme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background {
                    if confirm {
                        Capsule().fill(Theme.accent.opacity(spent ? 0.4 : 1))
                    } else {
                        Capsule().stroke(Theme.divider, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(spent)
    }

    private var composer: some View {
        HStack(spacing: 8) {
            TextField(L10n.t("Seni, …", "Ask Senis…", "Сенис, …"), text: $draft)
                .font(.system(size: 16))
                .focused($isFocused)
                .submitLabel(.send)
                .onSubmit { ask(draft) }
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Theme.surfaceElevated, in: Capsule())
            let canSend = !draft.trimmingCharacters(in: .whitespaces).isEmpty
            Button { ask(draft) } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Theme.accent.opacity(canSend ? 1 : 0.3), in: Circle())
            }
            .disabled(!canSend)
            .accessibilityLabel(L10n.t("Siųsti", "Send", "Отправить"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func tint(_ tone: AssistantTone?) -> Color {
        switch tone {
        case .warn: return Theme.warning
        case .ok: return Theme.success
        case .accent: return Theme.accent
        case nil: return Theme.textTertiary.opacity(0.5)
        }
    }

    private func context() -> AssistantContext {
        AssistantContext(
            store: store,
            session: session,
            openJob: { id in onOpenJob(id) },
            navigate: { target in onNavigate(target) },
            copy: { text in UIPasteboard.general.string = text }
        )
    }

    private func push(_ reply: AssistantReply) {
        messages.append(AssistantMessage(fromMe: false, text: reply.text, reply: reply))
        if !reply.supplierOrders.isEmpty { orders = reply.supplierOrders }
    }

    private func ask(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        messages.append(AssistantMessage(fromMe: true, text: clean))
        draft = ""
        let ctx = context()
        let reply = AssistantEngine.answer(ctx, clean)
        if reply.unknown {
            // Not understood on the device: ask Senis' big brain on the studio server.
            let history = messages.dropLast().suffix(6).map { Brain.Turn(fromMe: $0.fromMe, text: $0.text) }
            let placeholder = AssistantMessage(fromMe: false, text: L10n.t("Galvoju…", "Thinking…", "Думаю…"), reply: AssistantReply(text: ""))
            messages.append(placeholder)
            let config = store.sync.config
            let role = store.role.rawValue
            let name = store.account?.fullName ?? ""
            Task { @MainActor in
                let text = await Brain.ask(config: config, question: clean, history: Array(history), role: role, name: name)
                var final = reply
                if let text {
                    // The AI may prepare actions as "DO: <command>"; the device engine turns
                    // each into its usual reply with a confirm button — nothing runs unconfirmed.
                    let split = Brain.splitCommands(text)
                    let done = split.commands.map { AssistantEngine.answer(ctx, $0) }.filter { !$0.unknown }
                    final = AssistantReply(
                        text: ([split.text] + done.map(\.text)).filter { !$0.isEmpty }.joined(separator: "\n\n"),
                        items: done.flatMap(\.items),
                        actions: done.flatMap(\.actions),
                        suggestions: done.last?.suggestions ?? [],
                        supplierOrders: done.flatMap(\.supplierOrders),
                        plain: true
                    )
                    if !final.supplierOrders.isEmpty { orders = final.supplierOrders }
                }
                if let index = messages.firstIndex(where: { $0.id == placeholder.id }) {
                    messages[index].text = final.text
                    messages[index].reply = final
                }
                SenisCore.logChat(ctx, [SenisCore.ChatLine(fromMe: true, text: clean), SenisCore.ChatLine(fromMe: false, text: final.text)])
            }
            return
        }
        push(reply)
        // Today's conversation is remembered (per person, synced) so Senis can
        // answer "what did we talk about yesterday?" truthfully.
        SenisCore.logChat(ctx, [SenisCore.ChatLine(fromMe: true, text: clean), SenisCore.ChatLine(fromMe: false, text: reply.text)])
    }

    private func run(_ action: AssistantAction, in message: AssistantMessage) {
        if action.kind == .confirm, let index = messages.firstIndex(where: { $0.id == message.id }) {
            messages[index].spent = true
        }
        if let reply = action.run() {
            push(reply)
            SenisCore.logChat(context(), [SenisCore.ChatLine(fromMe: false, text: reply.text)])
        }
    }
}
