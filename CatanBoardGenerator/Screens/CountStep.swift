import SwiftUI

/// A number with a minus and a plus beside it.
struct CountStep: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let id: String
    let name: String

    var body: some View {
        HStack(spacing: 0) {
            step(.minus, by: -1)
            Text(verbatim: "\(value)")
                .display(20)
                .monospacedDigit()
                .frame(minWidth: 30)
                .accessibilityLabel(Text(verbatim: "\(name): \(value)"))
                .accessibilityIdentifier("\(id).value")
            step(.plus, by: 1)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func step(_ icon: PrintIcon.Name, by change: Int) -> some View {
        let enabled = range.contains(value + change)
        return Button {
            value += change
        } label: {
            PrintDisc(icon: icon, size: 34, face: Theme.card, side: Theme.edge, tint: enabled ? Theme.accent : Theme.edge)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text(verbatim: change > 0 ? String(localized: "One more: \(name)") : String(localized: "One fewer: \(name)")))
        .accessibilityIdentifier("\(id).\(change > 0 ? "plus" : "minus")")
    }
}
