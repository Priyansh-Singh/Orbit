import SwiftUI

struct ListsView: View {
    @EnvironmentObject var store: AppStore
    var onPlanner: () -> Void

    @State private var selectedId: UUID?
    @State private var adding: Priority?
    @State private var draft = ""
    @State private var collapsed: Set<Priority> = []
    @State private var suggestionSeed = 0
    @State private var showNewList = false
    @State private var renamingItem: TodoItem?
    @State private var renameText = ""
    @State private var renamingList = false
    @State private var listNameText = ""
    @State private var confirmDeleteList = false
    @FocusState private var draftFocused: Bool

    private var currentList: TodoList? {
        if let id = selectedId, let list = store.list(withId: id) { return list }
        return store.lists.first
    }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    listTabs.padding(.top, 18)
                    if let list = currentList {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(Priority.allCases) { priority in
                                prioritySection(priority, list: list)
                            }
                        }
                        .padding(.top, 34)
                        suggestions(for: list).padding(.top, 28)
                    }
                    Color.clear.frame(height: 130)
                }
                .padding(.horizontal, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .pinnedHeader {
                header.padding(.horizontal, 20)
            }
            TopFade(header: 44)
        }
        .sheet(isPresented: $showNewList) {
            NewListSheet { id in selectedId = id }
                .environmentObject(store)
        }
        .alert("Rename", isPresented: Binding(get: { renamingItem != nil }, set: { if !$0 { renamingItem = nil } })) {
            TextField("Title", text: $renameText)
            Button("Save") {
                if let item = renamingItem, let list = currentList {
                    store.renameItem(item.id, in: list.id, to: renameText)
                }
                renamingItem = nil
            }
            Button("Cancel", role: .cancel) { renamingItem = nil }
        }
        .alert("Rename list", isPresented: $renamingList) {
            TextField("Name", text: $listNameText)
            Button("Save") {
                if let list = currentList { store.renameList(list.id, to: listNameText) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this list?", isPresented: $confirmDeleteList, titleVisibility: .visible) {
            Button("Delete list", role: .destructive) {
                if let list = currentList {
                    store.deleteList(list.id)
                    selectedId = store.lists.first?.id
                }
            }
        } message: {
            Text("Everything on it will be removed.")
        }
    }

    // MARK: Header & tabs

    private var header: some View {
        HStack(spacing: 11) {
            StreakBadges(streak: store.currentStreak, gems: store.gems)
            Spacer()
            GlassCircleButton(systemName: "rectangle.stack.badge.plus", iconSize: 17, badge: Theme.hint) {
                Haptics.light()
                showNewList = true
            }
            .accessibilityLabel("New list")
            MenuPlusCapsule {
                Button { onPlanner() } label: { Label("Brain dump", systemImage: "sparkles") }
                if let list = currentList {
                    Button {
                        listNameText = list.name
                        renamingList = true
                    } label: { Label("Rename list", systemImage: "pencil") }
                    Button {
                        withAnimation { store.clearCompleted(in: list.id) }
                    } label: { Label("Clear completed", systemImage: "checkmark.circle") }
                    if !list.isDefault {
                        Button(role: .destructive) { confirmDeleteList = true } label: { Label("Delete list", systemImage: "trash") }
                    }
                }
            } onPlus: {
                startAdding(.none)
            }
        }
        .frame(height: 44)
    }

    private var listTabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .firstTextBaseline, spacing: 18) {
                    ForEach(store.lists) { list in
                        Button {
                            Haptics.selection()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                selectedId = list.id
                                adding = nil
                            }
                        } label: {
                            Text(list.name)
                                .font(AppFont.display(31))
                                .foregroundColor(list.id == currentList?.id ? .white : Color(hex: 0x6E6E73))
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        .id(list.id)
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
            .onChange(of: selectedId) { id in
                if let id = id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
            }
        }
    }

    // MARK: Sections

    private func prioritySection(_ priority: Priority, list: TodoList) -> some View {
        let items = list.items
            .filter { $0.priority == priority }
            .sorted { a, b in
                a.done == b.done ? a.createdAt < b.createdAt : !a.done
            }
        let isCollapsed = collapsed.contains(priority)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    if isCollapsed { collapsed.remove(priority) } else { collapsed.insert(priority) }
                }
            } label: {
                Pill(priority: priority, count: items.isEmpty ? nil : items.count, expanded: !isCollapsed, large: true)
            }
            .buttonStyle(PressableStyle())
            if !isCollapsed {
                ForEach(items) { item in
                    itemRow(item, list: list)
                        .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity),
                                                removal: .opacity))
                }
                if adding == priority {
                    inlineField(priority: priority, list: list)
                } else {
                    DashedSlot(placeholder: priority.placeholder) { startAdding(priority) }
                }
            }
        }
    }

    private func itemRow(_ item: TodoItem, list: TodoList) -> some View {
        HStack(spacing: 10) {
            EmojiBadge(emoji: item.emoji, color: color(for: item), size: 30, muted: item.done)
            Text(item.title)
                .font(.system(size: 15, weight: .semibold))
                .strikethrough(item.done, color: Theme.secondaryText)
                .foregroundColor(item.done ? Theme.secondaryText : .white)
                .lineLimit(2)
                .padding(.vertical, 6)
            Spacer(minLength: 6)
            Button {
                if store.toggleItem(item.id, in: list.id) { Haptics.success() } else { Haptics.light() }
            } label: {
                CheckCircle(status: item.done ? .done : nil)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 11.5)
        .padding(.trailing, 2)
        .padding(.vertical, 1.5)
        .frame(minHeight: 47)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
        .contextMenu {
            Button {
                store.scheduleToday(item)
                Haptics.success()
            } label: { Label("Add to today's plan", systemImage: "calendar.badge.plus") }
            Menu {
                ForEach(Priority.allCases) { p in
                    Button(p.title.capitalized) { store.setPriority(p, item: item.id, in: list.id) }
                }
            } label: { Label("Move to…", systemImage: "arrow.up.arrow.down") }
            Button {
                renameText = item.title
                renamingItem = item
            } label: { Label("Rename", systemImage: "pencil") }
            Button(role: .destructive) {
                withAnimation { store.deleteItem(item.id, in: list.id) }
            } label: { Label("Delete", systemImage: "trash") }
        }
    }

    private func color(for item: TodoItem) -> Color {
        let palette = Pastel.allCases
        let sum = item.id.uuidString.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[sum % palette.count].color
    }

    private func inlineField(priority: Priority, list: TodoList) -> some View {
        HStack(spacing: 10) {
            Text(draft.isEmpty ? "✨" : EmojiGuesser.emoji(for: draft, fallback: "📝"))
                .font(.system(size: 15))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.elevated))
            TextField("", text: $draft, prompt: Text("Type and press return").foregroundColor(Theme.tertiaryText))
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white)
                .focused($draftFocused)
                .submitLabel(.next)
                .onSubmit { commitDraft(priority: priority, list: list) }
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    adding = nil
                    draft = ""
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Theme.secondaryText)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color(hex: 0x2A2A2D)))
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .frame(height: 47)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.hint.opacity(0.6), lineWidth: 1))
    }

    private func startAdding(_ priority: Priority) {
        Haptics.light()
        if collapsed.contains(priority) { collapsed.remove(priority) }
        withAnimation(.easeInOut(duration: 0.2)) {
            adding = priority
            draft = ""
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { draftFocused = true }
    }

    private func commitDraft(priority: Priority, list: TodoList) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            withAnimation { adding = nil }
            return
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            store.addItem(text, priority: priority, to: list.id)
        }
        Haptics.soft()
        draft = ""
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { draftFocused = true }
    }

    // MARK: Suggestions

    private func suggestions(for list: TodoList) -> some View {
        let existing = Set(list.items.map { $0.title.lowercased() })
        let pool = Catalog.suggestions(forTemplate: list.templateId).filter { !existing.contains($0.0.lowercased()) }
        let start = pool.isEmpty ? 0 : (suggestionSeed * 4) % pool.count
        let rotated = Array(pool[start...] + pool[..<start])
        let picks = rotated.prefix(4).map { Suggestion(title: $0.0, emoji: $0.1) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Suggested tasks")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                    Text("Based on your list")
                        .font(.system(size: 13.5))
                        .foregroundColor(Theme.secondaryText)
                }
                Spacer()
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { suggestionSeed += 1 }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .rotationEffect(.degrees(Double(suggestionSeed) * 360))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("More suggestions")
            }
            if picks.isEmpty {
                HStack {
                    Spacer()
                    Image(systemName: "sparkle")
                        .font(.system(size: 22))
                        .foregroundColor(Theme.accent)
                    Spacer()
                }
                .padding(.vertical, 20)
            } else {
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(picks) { suggestion in
                        Button {
                            Haptics.soft()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                store.addItem(suggestion.title, emoji: suggestion.emoji, priority: .none, to: list.id)
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Text(suggestion.emoji).font(.system(size: 14))
                                Text(suggestion.title)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(Theme.secondaryText)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.chip))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.chipBorder, lineWidth: 1))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
    }
}

struct Suggestion: Identifiable {
    let title: String
    let emoji: String
    var id: String { title }
}

// MARK: - New list sheet

struct NewListSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var onCreated: (UUID) -> Void

    @State private var name = ""
    @State private var emoji = "📝"
    @FocusState private var focused: Bool

    private let emojis = ["📝", "🛒", "🏠", "🧹", "💼", "📌", "💸", "💊", "🎒", "🧳", "🧠", "🍿", "📚", "🌈", "🎁", "✨", "🎯", "🌱"]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("New list")
                .font(AppFont.display(28))
                .foregroundColor(.white)
                .padding(.top, 28)
            HStack(spacing: 12) {
                Text(emoji)
                    .font(.system(size: 22))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.elevated))
                TextField("", text: $name, prompt: Text("List name").foregroundColor(Theme.tertiaryText))
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(.white)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(create)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 9), spacing: 8) {
                ForEach(emojis, id: \.self) { e in
                    Button {
                        Haptics.selection()
                        emoji = e
                    } label: {
                        Text(e)
                            .font(.system(size: 21))
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(emoji == e ? Theme.chipSelected : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            FieldLabel(text: "Or pick one")
            FlowLayout(spacing: 10, lineSpacing: 10) {
                ForEach(Catalog.lists.filter { t in !store.lists.contains { $0.templateId == t.id } }) { template in
                    Button {
                        let id = store.addList(name: template.name, emoji: template.emoji, templateId: template.id)
                        Haptics.success()
                        onCreated(id)
                        dismiss()
                    } label: {
                        ChoiceChip(emoji: template.emoji, title: template.name, selected: false)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            Spacer(minLength: 0)
            PrimaryButton(title: "Create list", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty, action: create)
                .padding(.bottom, 10)
        }
        .padding(.horizontal, 22)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { focused = true }
        }
    }

    private func create() {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let id = store.addList(name: clean, emoji: emoji)
        Haptics.success()
        onCreated(id)
        dismiss()
    }
}
