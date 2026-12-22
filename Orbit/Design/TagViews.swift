import SwiftUI

extension Color {
    /// The way CSS writes a colour, so both apps can share the numbers.
    init(hue: Int, saturation s: Double, lightness l: Double) {
        let v = l + s * min(l, 1 - l)
        self.init(hue: Double(hue) / 360, saturation: v == 0 ? 0 : 2 * (1 - l / v), brightness: v)
    }
}

/// "#work", in its own colour.
struct TagChip: View {
    let name: String
    var onRemove: (() -> Void)?

    var body: some View {
        let hue = Tags.hue(name)
        HStack(spacing: 6) {
            Text("#\(name)")
                .font(.system(size: 13.5, weight: .medium))
                .lineLimit(1)
            if let onRemove = onRemove {
                Button {
                    Haptics.light()
                    onRemove()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 20, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove tag \(name)")
            }
        }
        .foregroundColor(Color(hue: hue, saturation: 0.75, lightness: 0.86))
        .padding(.leading, 12)
        .padding(.trailing, onRemove == nil ? 12 : 6)
        .frame(height: 30)
        .background(Capsule().fill(Color(hue: hue, saturation: 0.32, lightness: 0.24)))
    }
}

/// The tags of a task while it's being written, with the ones you use most to pick from.
struct TagsField: View {
    @Binding var tags: [String]
    /// What's typed but not added yet. The page that saves adds it too.
    @Binding var draft: String
    let known: [String]
    @FocusState private var focused: Bool

    private var ideas: [String] {
        let typed = draft.trimmingCharacters(in: .whitespaces).lowercased().drop { $0 == "#" }
        let used = Set(tags.map { $0.lowercased() })
        return Array(known.filter { !used.contains($0.lowercased()) && (typed.isEmpty || $0.lowercased().contains(typed)) }.prefix(6))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !tags.isEmpty {
                FlowLayout(spacing: 7, lineSpacing: 7) {
                    ForEach(tags, id: \.self) { tag in
                        TagChip(name: tag) { withAnimation(.easeInOut(duration: 0.2)) { tags.removeAll { $0 == tag } } }
                    }
                }
            }
            HStack(spacing: 11) {
                Image(systemName: "number")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.hint)
                TextField("", text: $draft, prompt: Text(tags.isEmpty ? "Add a tag, like work or home" : "Add another tag").foregroundColor(Theme.tertiaryText))
                    .font(.system(size: 15.5))
                    .foregroundColor(.white)
                    .focused($focused)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
                    .onSubmit { add(draft) }
                    .onChange(of: draft) { value in
                        if value.hasSuffix(",") { add(String(value.dropLast())) }
                    }
            }
            .frame(minHeight: 30)
            if !ideas.isEmpty {
                FlowLayout(spacing: 7, lineSpacing: 7) {
                    ForEach(ideas, id: \.self) { idea in
                        Button {
                            Haptics.selection()
                            add(idea)
                        } label: {
                            Text("+ \(idea)")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundColor(Color(hue: Tags.hue(idea), saturation: 0.6, lightness: 0.8))
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .overlay(Capsule().stroke(Color(hue: Tags.hue(idea), saturation: 0.3, lightness: 0.38), lineWidth: 1))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
    }

    private func add(_ tag: String) {
        withAnimation(.easeInOut(duration: 0.2)) { tags = Tags.clean(tags + [tag]) }
        draft = ""
    }
}
