import SwiftUI

struct NewEventSheet: View {
    let store: CalendarStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: EventDraft
    @State private var errorText: String?
    @FocusState private var isTitleFocused: Bool

    init(store: CalendarStore, day: Date) {
        self.store = store
        _draft = State(initialValue: .starting(on: day, calendarID: store.defaultCalendarID))
    }

    private var canSave: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.end >= draft.start
    }

    private var selectedCalendar: CalendarInfo? {
        store.writableCalendars.first { $0.id == draft.calendarID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("Event title", text: $draft.title)
                .textFieldStyle(.plain)
                .font(.title2.weight(.semibold))
                .focused($isTitleFocused)
                .padding(.bottom, 14)

            Divider()
            // On a narrow screen the times don't fit next to the day, so they move to their own row.
            ViewThatFits(in: .horizontal) {
                FieldRow(icon: "calendar") {
                    dayButton
                    if !draft.isAllDay { timeRange }
                    Spacer(minLength: 8)
                    allDayToggle
                }
                VStack(alignment: .leading, spacing: 10) {
                    FieldRow(icon: "calendar") {
                        dayButton
                        Spacer(minLength: 8)
                        allDayToggle
                    }
                    if !draft.isAllDay {
                        FieldRow(icon: "clock") {
                            timeRange
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            Divider()
            FieldRow(icon: "circle.fill", iconColor: selectedCalendar?.color) {
                CalendarMenu(calendars: store.writableCalendars, selection: $draft.calendarID)
                Spacer()
            }
            Divider()
            FieldRow(icon: "mappin.and.ellipse") {
                TextField("Location or link", text: $draft.location)
                    .textFieldStyle(.plain)
            }
            Divider()
            FieldRow(icon: "text.alignleft", alignment: .top) {
                // The min height keeps room for a few lines while the first line, and its placeholder, stay at the top.
                TextField("Notes", text: $draft.notes, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...6)
                    .frame(minHeight: 60, alignment: .topLeading)
            }

            if let errorText {
                Text(errorText)
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .padding(.top, 12)
            }

            HStack(spacing: 12) {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button("Add event", action: save)
                    .buttonStyle(.invertedCapsule)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            .padding(.top, 22)
        }
        .padding(24)
        #if os(macOS)
        .frame(width: 500)
        #endif
        .onAppear { isTitleFocused = true }
        // Moving the start keeps the event's length, the way Calendar does it.
        .onChange(of: draft.start) { old, new in
            draft.end = new.addingTimeInterval(draft.end.timeIntervalSince(old))
        }
    }

    private var dayButton: some View {
        DayButton(date: $draft.start).fixedSize()
    }

    @ViewBuilder
    private var timeRange: some View {
        TimeMenu(time: $draft.start, slots: TimeSlots.day(of: draft.start)) {
            $0.formatted(date: .omitted, time: .shortened)
        }
        Text("–").foregroundStyle(.secondary)
        TimeMenu(time: $draft.end, slots: TimeSlots.after(draft.start)) { end in
            "\(end.formatted(date: .omitted, time: .shortened))  (\(TimeSlots.duration(from: draft.start, to: end)))"
        }
    }

    private var allDayToggle: some View {
        Toggle("All day", isOn: $draft.isAllDay)
            .toggleStyle(.switch)
            .controlSize(.mini)
            .foregroundStyle(.secondary)
    }

    private func save() {
        guard canSave else { return }
        do {
            try store.create(draft)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private struct FieldRow<Content: View>: View {
    let icon: String
    var iconColor: Color?
    var alignment: VerticalAlignment = .center
    @ViewBuilder let content: Content

    // The height of one line of body text, so a top-aligned icon sits level with the first line.
    private static var lineHeight: CGFloat {
        #if os(iOS)
        22
        #else
        16
        #endif
    }

    var body: some View {
        HStack(alignment: alignment, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: icon == "circle.fill" ? 9 : 14))
                .foregroundStyle(iconColor.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary))
                .frame(width: 22, height: alignment == .top ? Self.lineHeight : nil)
            content
        }
        .frame(minHeight: 30)
        .padding(.vertical, 8)
    }
}

private struct Chip: View {
    let text: String

    var body: some View {
        Text(text)
            .monospacedDigit()
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.quaternary.opacity(0.6), in: .capsule)
            .contentShape(.capsule)
    }
}

private struct DayButton: View {
    @Binding var date: Date
    @State private var isPicking = false

    // The calendar picks a day; the time of day stays what it was.
    private var day: Binding<Date> {
        Binding(get: { date }, set: { date = TimeSlots.moving(date, to: $0) })
    }

    var body: some View {
        Button { isPicking = true } label: {
            Chip(text: date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isPicking, arrowEdge: .bottom) {
            MonthPicker(selection: day) { isPicking = false }
        }
    }
}

private struct TimeMenu: View {
    @Binding var time: Date
    let slots: [Date]
    let label: (Date) -> String

    var body: some View {
        Menu {
            ForEach(slots, id: \.self) { slot in
                Button(label(slot)) { time = slot }
            }
        } label: {
            Chip(text: time.formatted(date: .omitted, time: .shortened))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

private struct CalendarMenu: View {
    let calendars: [CalendarInfo]
    @Binding var selection: String?

    var body: some View {
        Menu {
            ForEach(calendars) { calendar in
                Button(calendar.title) { selection = calendar.id }
            }
        } label: {
            HStack(spacing: 4) {
                Text(calendars.first { $0.id == selection }?.title ?? "Choose a calendar")
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}
