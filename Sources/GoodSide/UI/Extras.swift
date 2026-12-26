// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// The report beside the title.
struct NoticeView: View {
    @ObservedObject var notices: Notices
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let notice = notices.notice {
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                Button { notices.hide() } label: {
                    HStack(spacing: 9) {
                        Image(systemName: notice.isTrouble ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(palette.accent.color)
                        Text(verbatim: notice.text).font(.system(size: 13, weight: .medium)).multilineTextAlignment(.leading).lineLimit(3)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(palette.panel.color, in: shape)
                    .overlay(shape.strokeBorder(palette.line.color, lineWidth: 1))
                    .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
                    .contentShape(shape)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: Metrics.notice)
                .padding(.horizontal, Metrics.sheetMargin)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .id(notice.id)
            }
        }
        .animation(.easeOut(duration: 0.2), value: notices.notice)
    }
}

/// A line that fills up.
struct ProgressLine: View {
    let share: Double
    @Environment(\.palette) private var palette

    var body: some View {
        Capsule().fill(palette.button.color)
            .overlay(alignment: .leading) { GeometryReader { area in Capsule().fill(palette.onFill).frame(width: max(area.size.width * min(max(share, 0), 1), Metrics.progress)) } }
            .clipShape(Capsule())
            .frame(height: Metrics.progress)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: Fmt.percent(Int(share * 100))))
    }
}

/// A slider in the colors of the theme.
struct ThemeSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step = 0.01
    @Environment(\.palette) private var palette
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        GeometryReader { area in
            let knob = Metrics.sliderKnob, room = area.size.width - knob
            let whole = range.upperBound - range.lowerBound, share = CGFloat((value - range.lowerBound) / whole)
            // Where there is a more and a less, the line begins at the nothing in between.
            let zero = range.lowerBound < 0 && range.upperBound > 0 ? CGFloat(-range.lowerBound / whole) : nil
            ZStack(alignment: .leading) {
                Capsule().fill(palette.switchOff.color).frame(height: Metrics.sliderLine)
                if let zero {
                    Capsule().fill(palette.onFill).frame(width: room * abs(share - zero), height: Metrics.sliderLine).offset(x: knob / 2 + room * min(share, zero))
                } else {
                    Capsule().fill(palette.onFill).frame(width: room * share + knob / 2, height: Metrics.sliderLine)
                }
                Circle().fill(.white).shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
                    .overlay { if palette.increased { Circle().strokeBorder(palette.line.color, lineWidth: 1) } }
                    .frame(width: knob, height: knob)
                    .offset(x: room * share)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                var part = Double((drag.location.x - knob / 2) / max(1, room))
                if direction == .rightToLeft { part = 1 - part }
                set(range.lowerBound + min(max(part, 0), 1) * (range.upperBound - range.lowerBound))
            })
        }
        .frame(height: Metrics.slider)
        .focusable(true, interactions: .activate)
        .onMoveCommand { move in
            switch move {
            case .left: set(value - step * (direction == .rightToLeft ? -1 : 1))
            case .right: set(value + step * (direction == .rightToLeft ? -1 : 1))
            case .down: set(value - step)
            case .up: set(value + step)
            default: break
            }
        }
        .accessibilityRepresentation { Slider(value: $value, in: range, step: step) { Text(verbatim: label) } }
    }

    private func set(_ new: Double) {
        let rounded = min(max((new / step).rounded() * step, range.lowerBound), range.upperBound)
        if rounded != value { value = rounded }
    }
}

/// A text in the middle of a page: its lines are about equally long.
struct MiddleText: View {
    let text: String
    let size: CGFloat
    let spacing: CGFloat

    init(_ text: String, _ size: CGFloat, spacing: CGFloat = 4) { (self.text, self.size, self.spacing) = (text, size, spacing) }

    var body: some View { Text(verbatim: text).font(.system(size: size)).lineSpacing(spacing).multilineTextAlignment(.center).frame(maxWidth: Fit.balanced(text, size, in: Metrics.words)) }
}

/// Nothing to show: a sign and why.
struct EmptyNote: View {
    let symbol: String
    let title: String
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(palette.accent.color)
                .frame(width: Metrics.emptySign, height: Metrics.emptySign)
                .background(palette.button.color, in: Circle())
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text(verbatim: title).font(.system(size: 15, weight: .semibold)).multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
    }
}

/// A question with one action.
struct QuestionSheet: View {
    let title: String
    let text: String
    let action: String
    var isRed = false
    let close: () -> Void
    let perform: () -> Void

    var body: some View {
        SheetFace(title: title) {
            Text(verbatim: text).font(.system(size: 13)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            SheetButtons(action: action, isRed: isRed, cancel: close) { close(); perform() }
        }
    }
}

/// The buttons of a sheet at its lower corner, all as wide as the longest of them. "others": what else may stand on them later.
struct SheetBar: View {
    let buttons: [Push]
    var others: [String] = []

    var body: some View {
        let width = max(Metrics.sheetButton.width, ((buttons.map(\.title) + others).map { Fit.width($0) }.max() ?? 0) + Metrics.buttonEdges + Metrics.buttonAir)
        HStack(spacing: Metrics.gap) {
            Spacer(minLength: 0)
            ForEach(buttons.indices, id: \.self) { PushButton(push: buttons[$0], height: Metrics.sheetButton.height).frame(maxWidth: width) }
        }
        .padding(.top, 18)
    }
}

/// "Cancel" and what the sheet is for.
struct SheetButtons: View {
    let action: String
    /// Red: Return does not press it, a hand has to.
    var isRed = false
    var isReady = true
    let cancel: () -> Void
    let perform: () -> Void

    var body: some View {
        SheetBar(buttons: [Push(title: L("Cancel"), shortcut: .cancelAction, action: cancel), Push(title: action, isMain: !isRed, isRed: isRed, isReady: isReady, shortcut: isRed ? nil : .defaultAction, action: perform)])
    }
}

/// One line to write in.
struct TextLine: View {
    let label: String
    let hint: String
    @Binding var text: String
    var height = Metrics.input
    /// The sheet begins with this field.
    var isFirst = false
    @FocusState private var isFocused: Bool
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.fieldCorner, style: .continuous)
        ZStack(alignment: .leading) {
            // The hint of the field itself would be as bright as a text.
            if text.isEmpty { Text(verbatim: hint).lineLimit(1).foregroundStyle(palette.secondary.color).opacity(palette.increased ? 1 : 0.7).accessibilityHidden(true) }
            TextField(text: $text, prompt: Text(verbatim: " ")) { Text(verbatim: label) }
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onSubmit { isFocused = false }
                .accessibilityHint(Text(verbatim: hint))
        }
        .font(.system(size: 13.5))
        .opacity(isEnabled ? 1 : 0.55)
        .padding(.horizontal, 11)
        .frame(height: height)
        .background(palette.field.color, in: shape)
        .overlay(shape.strokeBorder(palette.line.color, lineWidth: 1))
        .contentShape(shape)
        .onTapGesture { isFocused = true }
        .onAppear { if isFirst { isFocused = true } }
    }
}

/// Asks for a name.
struct NameSheet: View {
    let title: String
    @UIState private var name: String
    let done: (String?) -> Void

    init(title: String, name: String, done: @escaping (String?) -> Void) {
        self.title = title
        self.done = done
        _name = UIState(initialValue: name)
    }

    var body: some View {
        SheetFace(title: title) {
            TextLine(label: L("Name"), hint: L("For example, Work"), text: $name, isFirst: true)
            SheetButtons(action: L("Save"), isReady: !Self.clean(name).isEmpty, cancel: { done(nil) }) { done(Self.clean(name)) }
        }
    }

    static func clean(_ text: String) -> String { String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }
}
