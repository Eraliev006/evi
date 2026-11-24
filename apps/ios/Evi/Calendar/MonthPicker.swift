import SwiftUI

struct MonthPicker: View {
    @Binding var selection: Date
    let onPick: () -> Void
    @State private var month: Date

    init(selection: Binding<Date>, onPick: @escaping () -> Void) {
        _selection = selection
        self.onPick = onPick
        _month = State(initialValue: selection.wrappedValue)
    }

    private let columns = Array(repeating: GridItem(.fixed(34), spacing: 2), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(month, format: .dateTime.month(.wide).year())
                    .font(.headline)
                Spacer()
                Button("Previous month", systemImage: "chevron.left") { shift(by: -1) }
                Button("Next month", systemImage: "chevron.right") { shift(by: 1) }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .padding(.horizontal, 4)

            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(MonthGrid.weekdaySymbols().enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(height: 22)
                }
                ForEach(MonthGrid.days(of: month), id: \.self) { day in
                    DayButton(
                        day: day,
                        isSelected: Calendar.current.isDate(day, inSameDayAs: selection),
                        isInMonth: Calendar.current.isDate(day, equalTo: month, toGranularity: .month)
                    ) {
                        selection = day
                        onPick()
                    }
                }
            }
        }
        .padding(14)
    }

    private func shift(by months: Int) {
        month = Calendar.current.date(byAdding: .month, value: months, to: month) ?? month
    }
}

private struct DayButton: View {
    let day: Date
    let isSelected: Bool
    let isInMonth: Bool
    let action: () -> Void
    @State private var isHovering = false

    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        Button(action: action) {
            Text(day, format: .dateTime.day())
                .font(.system(size: 13, weight: isToday || isSelected ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(foreground)
                .frame(width: 32, height: 32)
                .background(background, in: .circle)
                .overlay(Circle().strokeBorder(isToday && !isSelected ? AnyShapeStyle(.secondary) : AnyShapeStyle(.clear)))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).day().month(.wide)))
    }

    private var foreground: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.background) }
        return isInMonth ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary)
    }

    private var background: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.primary) }
        return isHovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)
    }
}
