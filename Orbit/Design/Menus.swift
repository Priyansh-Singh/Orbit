import SwiftUI

// The parts Orbit's sheets are made of: a glass header, rounded cards, and rows with a value on the right.

/// Close on the left, the title in the middle, save on the right.
struct SheetHeader: View {
    let title: String
    var canSave: Bool = true
    var onClose: () -> Void
    var onSave: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
            HStack {
                CircleIconButton(systemName: "xmark", size: 46, action: onClose)
                    .accessibilityLabel("Close")
                Spacer()
                Button(action: onSave) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(canSave ? .white : Theme.tertiaryText)
                        .frame(width: 46, height: 46)
                        .contentShape(Circle())
                        .liquidGlass(in: Circle(), interactive: canSave, tint: canSave ? Color(hex: 0x7C68E0) : nil)
                }
                .buttonStyle(PressableStyle())
                .disabled(!canSave)
                .animation(.easeInOut(duration: 0.2), value: canSave)
                .accessibilityLabel("Save")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 10)
    }
}

/// A rounded card on a sheet.
struct MenuCard<Content: View>: View {
    var padding: CGFloat = 0
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.menuCard))
    }
}

struct MenuDivider: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
    }
}

/// The value at the right end of a row.
struct ValuePill: View {
    var icon: String? = nil
    let text: String
    var active: Bool = false

    var body: some View {
        HStack(spacing: 7) {
            if let icon = icon {
                Image(systemName: icon).font(.system(size: 14, weight: .medium))
            }
            Text(text)
                .font(.system(size: 16, weight: .medium))
                .lineLimit(1)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 13)
        .frame(height: 36)
        .background(Capsule().fill(active ? Theme.chipSelected : Theme.menuPill))
        .overlay(Capsule().stroke(active ? Theme.hint : Color.clear, lineWidth: 1.2))
        .contentShape(Capsule())
    }
}

/// A row with a name and a value. Tapping it opens its choices underneath.
struct MenuRow<Choices: View>: View {
    let title: String
    var icon: String? = nil
    let value: String
    let open: Bool
    var onTap: () -> Void
    @ViewBuilder var choices: () -> Choices

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) { onTap() }
            } label: {
                MenuRowLabel(title: title) { ValuePill(icon: icon, text: value, active: open) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), \(value)")
            if open {
                choices()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    .transition(.opacity)
            }
        }
    }
}

struct MenuRowLabel<Value: View>: View {
    let title: String
    @ViewBuilder var value: () -> Value

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 16.5, weight: .medium))
                .foregroundColor(.white)
            Spacer(minLength: 12)
            value()
        }
        .padding(.leading, 17)
        .padding(.trailing, 14)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
    }
}

/// One of the wide action pills on the task card.
struct ActionPill: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon).font(.system(size: 17, weight: .regular))
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .background(Capsule().fill(Theme.menuPill))
        .contentShape(Capsule())
    }
}

/// A sheet lit from the top by the colour of its task.
struct TintedSheet: View {
    let color: Color

    var body: some View {
        LinearGradient(stops: [
            Gradient.Stop(color: color.mixed(with: Theme.sheet, amount: 0.62), location: 0),
            Gradient.Stop(color: color.mixed(with: Theme.sheet, amount: 0.8), location: 0.26),
            Gradient.Stop(color: Theme.sheet, location: 0.6),
        ], startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea()
    }
}

/// Speak, Stop or Add: the light capsule at the end of a text bar.
struct LightCapsule: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold))
            Text(title).font(.system(size: 15, weight: .bold)).lineLimit(1)
        }
        .fixedSize()
        .foregroundColor(.black)
        .padding(.horizontal, 15)
        .frame(height: 36)
        .background(Capsule().fill(Color(hex: 0xF7F3EF)))
    }
}

/// How long a step gets on the timer.
struct StepTimeMenu: View {
    let step: Subtask
    var onPick: (Int?) -> Void
    private static let choices = [1, 2, 3, 5, 10, 15, 20, 30]

    var body: some View {
        Menu {
            Button { onPick(nil) } label: {
                if step.minutes == nil { Label("No timer", systemImage: "checkmark") } else { Text("No timer") }
            }
            ForEach(StepTimeMenu.choices, id: \.self) { m in
                Button {
                    Haptics.selection()
                    onPick(m)
                } label: {
                    if step.minutes == m { Label("\(m) min", systemImage: "checkmark") } else { Text("\(m) min") }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "clock").font(.system(size: 11.5, weight: .medium))
                if let minutes = step.minutes { Text(Day.duration(minutes)).font(.system(size: 13, weight: .medium)) }
            }
            .foregroundColor(step.minutes == nil ? Theme.tertiaryText : .white)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Capsule().fill(step.minutes == nil ? Color.clear : Theme.menuPill))
            .frame(minWidth: 40, minHeight: 40)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(step.minutes.map { "\($0) minutes for \(step.title)" } ?? "Time \(step.title)")
    }
}

/// The steps of a task while it's being written: each can be removed, and one more can be typed.
struct StepsField: View {
    @Binding var steps: [Subtask]
    /// What's typed but not added yet. The page that saves adds it too.
    @Binding var draft: String
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(steps) { step in
                HStack(spacing: 11) {
                    Circle()
                        .strokeBorder(Theme.secondaryText, lineWidth: 1.5)
                        .frame(width: 18, height: 18)
                    Text(step.title)
                        .font(.system(size: 15.5))
                        .foregroundColor(.white)
                    Spacer()
                    StepTimeMenu(step: step) { minutes in
                        if let i = steps.firstIndex(where: { $0.id == step.id }) { steps[i].minutes = minutes }
                    }
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { steps.removeAll { $0.id == step.id } }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(Theme.tertiaryText)
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(step.title)")
                }
                .padding(.leading, 3)
                .frame(minHeight: 40)
            }
            HStack(spacing: 11) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.hint)
                TextField("", text: $draft, prompt: Text("Add a tiny step").foregroundColor(Theme.tertiaryText))
                    .font(.system(size: 15.5))
                    .foregroundColor(.white)
                    .focused($focused)
                    .submitLabel(.next)
                    .onSubmit {
                        commit()
                        DispatchQueue.main.async { focused = true }
                    }
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.dashed, style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
            )
        }
    }

    private func commit() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        withAnimation(.easeInOut(duration: 0.2)) { steps.append(Subtask(title: title)) }
        draft = ""
    }
}
