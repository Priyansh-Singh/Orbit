import SwiftUI

struct ListsView: View {
    @EnvironmentObject var store: AppStore
    var onPlanner: () -> Void

    @State private var selectedId: UUID?
    @State private var editor: EditorContext?
    @State private var quickAdd: QuickAddContext?
    @State private var collapsed: Set<Priority> = []
    @StateObject private var settling = Settling()
    @State private var doneFolded = false
    @State private var showEarlier = false
    @State private var suggestionSeed = 0
    @State private var showNewList = false
    @State private var renamingList = false
    @State private var listNameText = ""
    @State private var confirmDeleteList = false

    private var currentList: TodoList? {
        if let id = selectedId, let list = store.list(withId: id) { return list }
        return store.lists.first
    }

    var body: some View {
        if #available(iOS 26.0, *), NativeBar.isOn {
            NavigationStack {
                page
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { buttons }
            }
        } else {
            page
        }
    }

    private var page: some View {
        ZStack(alignment: .top) {
            Theme.background.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    listTabs.padding(.top, 18)
                    if let list = currentList {
                        sections(of: list)
                            .padding(.top, 34)
                        suggestions(for: list).padding(.top, 28)
                    }
                    Color.clear.frame(height: NativeBar.room(130))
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
        .sheet(item: $editor) { ctx in
            TaskEditor(context: ctx)
                .environmentObject(store)
        }
        .sheet(item: $quickAdd) { ctx in
            QuickAddBar(context: ctx) { draft in
                quickAdd = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { editor = EditorContext(draft: draft) }
            }
            .environmentObject(store)
        }
        .onAppear {
            guard Demo.isActive, let list = currentList else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                if Demo.name == "lists-add" { startAdding(.none) }
                if Demo.name == "lists-item", let item = list.items.first { editor = EditorContext(draft: EntryDraft(item: item, in: list.id)) }
            }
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

    @available(iOS 26.0, *)
    @ToolbarContentBuilder private var buttons: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            StreakBadges(streak: store.currentStreak, gems: store.gems).fixedSize()
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: addList) { Image(systemName: "rectangle.stack.badge.plus") }
                .tint(Theme.text)
                .accessibilityLabel("New list")
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu { menu } label: { Image(systemName: "ellipsis") }
                .tint(Theme.text)
                .accessibilityLabel("More")
            Button {
                Haptics.light()
                startAdding(.none)
            } label: { Image(systemName: "plus") }
                .tint(Theme.text)
                .accessibilityLabel("Add")
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            StreakBadges(streak: store.currentStreak, gems: store.gems)
            Spacer()
            GlassCircleButton(systemName: "rectangle.stack.badge.plus", iconSize: 17, badge: Theme.hint, action: addList)
                .accessibilityLabel("New list")
            MenuPlusCapsule(menu: { menu }, onPlus: { startAdding(.none) })
        }
        .frame(height: 44)
    }

    private func addList() {
        Haptics.light()
        showNewList = true
    }

    @ViewBuilder private var menu: some View {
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
                            }
                        } label: {
                            Text(list.name)
                                .font(AppFont.display(31))
                                .foregroundColor(list.id == currentList?.id ? Theme.text : Theme.tertiaryText)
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

    private func sections(of list: TodoList) -> some View {
        let held = settling.waiting(in: list.id.uuidString, Set(list.items.filter { $0.done }.map { $0.id.uuidString }))
        let here = list.items.filter { !$0.done || held.contains($0.id.uuidString) }
        let finished = list.items.filter { $0.done && !held.contains($0.id.uuidString) }
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(Priority.allCases) { priority in
                prioritySection(priority, here.filter { $0.priority == priority }.sorted { $0.createdAt < $1.createdAt }, list: list)
            }
            if store.settings.showCompleted && !finished.isEmpty {
                doneSection(finished, list: list)
                    .transition(.opacity)
            }
        }
    }

    /// What's finished, by the day it was finished. Earlier days stay folded away until you ask for them.
    private func doneSection(_ items: [TodoItem], list: TodoList) -> some View {
        let days = TodoList.doneDays(items)
        let today = Day.key(Date())
        let earlier = days.filter { $0.key != today }.reduce(0) { $0 + $1.items.count }
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { doneFolded.toggle() }
            } label: {
                Pill(done: "Done (\(items.count))", expanded: !doneFolded)
            }
            .buttonStyle(PressableStyle())
            if !doneFolded {
                ForEach(days.filter { showEarlier || $0.key == today }) { day in
                    Text(day.title)
                        .font(.ui(13, .medium))
                        .foregroundColor(Theme.secondaryText)
                        .padding(.leading, 2)
                        .padding(.top, 4)
                    ForEach(day.items) { item in
                        itemRow(item, list: list, quiet: true)
                            .transition(Settling.arriving)
                    }
                }
                if earlier > 0 {
                    Button {
                        Haptics.selection()
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { showEarlier.toggle() }
                    } label: {
                        Text(showEarlier ? "Hide earlier days" : "Show earlier (\(earlier))")
                            .font(.ui(14, .medium))
                            .foregroundColor(Theme.hint)
                            .frame(height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func prioritySection(_ priority: Priority, _ items: [TodoItem], list: TodoList) -> some View {
        let left = items.filter { !$0.done }.count
        let isCollapsed = collapsed.contains(priority)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    if isCollapsed { collapsed.remove(priority) } else { collapsed.insert(priority) }
                }
            } label: {
                Pill(priority: priority, count: left == 0 ? nil : left, expanded: !isCollapsed, large: true)
            }
            .buttonStyle(PressableStyle())
            if !isCollapsed {
                ForEach(items) { item in
                    itemRow(item, list: list)
                        .transition(Settling.leaving)
                }
                DashedSlot(placeholder: priority.placeholder) { startAdding(priority) }
            }
        }
    }

    private func itemRow(_ item: TodoItem, list: TodoList, quiet: Bool = false) -> some View {
        HStack(spacing: 10) {
            EmojiBadge(emoji: item.emoji, color: color(for: item), size: 30, muted: item.done)
                .saturation(quiet ? 0 : 1)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(item.title)
                    .font(.ui(15, .semibold))
                    .strikethrough(item.done, color: Theme.secondaryText)
                    .foregroundColor(item.done ? Theme.secondaryText : Theme.text)
                    .lineLimit(2)
                if !item.done && !extras(item).isEmpty {
                    Text(extras(item))
                        .font(.ui(12))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 6)
            Spacer(minLength: 6)
            HStack(spacing: 0) {
                PointsLabel(item.id, day: item.done ? item.doneAt.map { Day.key($0) } : nil, in: store.game, quiet: quiet)
                Button {
                    if withAnimation(Settling.motion, { store.toggleItem(item.id, in: list.id) }) { Haptics.success() } else { Haptics.light() }
                } label: {
                    CheckCircle(status: item.done ? .done : nil, quiet: quiet)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 11.5)
        .padding(.trailing, 2)
        .padding(.vertical, 1.5)
        .frame(minHeight: 47)
        .background(QuietCard(quiet: quiet))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture { edit(item, in: list) }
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
            Button { edit(item, in: list) } label: { Label("Edit", systemImage: "pencil") }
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

    private func edit(_ item: TodoItem, in list: TodoList) {
        Haptics.light()
        editor = EditorContext(draft: EntryDraft(item: item, in: list.id))
    }

    /// "30m · 3 steps", or nothing.
    private func extras(_ item: TodoItem) -> String {
        var parts: [String] = []
        if let minutes = item.minutes { parts.append(Day.duration(minutes)) }
        if let steps = item.subtasks, !steps.isEmpty { parts.append(steps.count == 1 ? "1 step" : "\(steps.count) steps") }
        if let tags = item.tags, !tags.isEmpty { parts.append(tags.map { "#\($0)" }.joined(separator: " ")) }
        return parts.joined(separator: " · ")
    }

    private func startAdding(_ priority: Priority) {
        guard let list = currentList else { return }
        Haptics.light()
        collapsed.remove(priority)
        quickAdd = QuickAddContext(draft: EntryDraft(list: list.id, priority: priority))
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
                        .font(.ui(18, .bold))
                        .foregroundColor(Theme.text)
                    Text("Based on your list")
                        .font(.ui(13.5))
                        .foregroundColor(Theme.secondaryText)
                }
                Spacer()
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { suggestionSeed += 1 }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Theme.text)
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
                                    .font(.ui(14, .medium))
                                    .foregroundColor(Theme.text)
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
                .foregroundColor(Theme.text)
                .padding(.top, 28)
            HStack(spacing: 12) {
                Text(emoji)
                    .font(.system(size: 22))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.elevated))
                TextField("", text: $name, prompt: Text("List name").foregroundColor(Theme.tertiaryText))
                    .font(.ui(19, .semibold))
                    .foregroundColor(Theme.text)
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
                            .font(.ui(21))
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
