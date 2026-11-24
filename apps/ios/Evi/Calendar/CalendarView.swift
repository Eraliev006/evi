import SwiftUI

struct CalendarView: View {
    let store: CalendarStore
    @State private var isAdding = false

    var body: some View {
        Group {
            switch store.access {
            case .notDetermined:
                AccessPrompt { Task { await store.requestAccess() } }
            case .denied:
                AccessDenied()
            case .granted:
                Agenda(store: store) { isAdding = true }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.canvas)
        .navigationTitle("Calendar")
        .toolbar {
            if store.access == .granted {
                ToolbarItemGroup {
                    Button("Previous week", systemImage: "chevron.left") { store.moveWeek(by: -1) }
                    Button("Today") { store.showWeek(of: .now) }
                    Button("Next week", systemImage: "chevron.right") { store.moveWeek(by: 1) }
                }
                ToolbarItem {
                    Button("New event", systemImage: "plus") { isAdding = true }
                        .keyboardShortcut("n", modifiers: [.command, .shift])
                        .help("New event (⇧⌘N)")
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            NewEventSheet(store: store, day: store.selectedDay)
        }
        #if DEBUG
        // `-EviSection calendar -EviNewEvent YES` opens the new event form right away.
        .onAppear { if UserDefaults.standard.bool(forKey: "EviNewEvent") { isAdding = true } }
        #endif
    }
}

private struct Agenda: View {
    let store: CalendarStore
    let onAdd: () -> Void

    private var selected: AgendaDay {
        store.days.first { Calendar.current.isDate($0.day, inSameDayAs: store.selectedDay) }
            ?? AgendaDay(day: store.selectedDay, events: [])
    }

    var body: some View {
        VStack(spacing: 0) {
            WeekStrip(store: store) { day in
                withAnimation(.smooth(duration: 0.2)) { store.selectedDay = day }
            }
            TimelineView(.everyMinute) { context in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        DayHeader(day: selected.day)
                        DayEvents(day: selected, now: context.date, store: store, onAdd: onAdd)
                        AccountsFooter(names: store.accountNames)
                    }
                    .id(selected.day)
                    .transition(.opacity)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
            }
        }
    }
}

private struct WeekStrip: View {
    let store: CalendarStore
    let onPick: (Date) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.range.start, format: .dateTime.month(.wide).year())
                .font(.title2.weight(.semibold))
            HStack(spacing: 6) {
                ForEach(store.days) { day in
                    DayCell(
                        day: day.day,
                        hasEvents: !day.events.isEmpty,
                        isSelected: Calendar.current.isDate(day.day, inSameDayAs: store.selectedDay)
                    ) { onPick(day.day) }
                }
            }
        }
        .frame(maxWidth: 720, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }
}

private struct DayCell: View {
    let day: Date
    let hasEvents: Bool
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(day, format: .dateTime.weekday(.abbreviated))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(day, format: .dateTime.day())
                    .font(.system(size: 17, weight: isToday ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(isToday ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                    .frame(width: 34, height: 34)
                    .background(isToday ? AnyShapeStyle(.primary) : AnyShapeStyle(.clear), in: .circle)
                Circle()
                    .fill(hasEvents ? AnyShapeStyle(.secondary) : AnyShapeStyle(.clear))
                    .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(background, in: .rect(cornerRadius: 12))
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).day().month(.wide)))
    }

    private var background: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.quaternary) }
        return isHovering ? AnyShapeStyle(.quaternary.opacity(0.5)) : AnyShapeStyle(.clear)
    }
}

private struct DayHeader: View {
    let day: Date

    var body: some View {
        HStack(spacing: 6) {
            Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
                .fontWeight(.semibold)
            if Calendar.current.isDateInToday(day) {
                Text("· Today").foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct DayEvents: View {
    let day: AgendaDay
    let now: Date
    let store: CalendarStore
    let onAdd: () -> Void

    var body: some View {
        if day.events.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Nothing planned")
                    .foregroundStyle(.secondary)
                Button("Add event", systemImage: "plus", action: onAdd)
                    .buttonStyle(.invertedCapsule)
            }
            .padding(.vertical, 8)
        } else {
            VStack(spacing: 2) {
                ForEach(day.events) { event in
                    EventRow(event: event, now: now) { try? store.delete(event) }
                }
            }
        }
    }
}

private struct EventRow: View {
    let event: CalendarEvent
    let now: Date
    let onDelete: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var isHovering = false
    @State private var isConfirmingDelete = false

    private var time: String {
        if event.isAllDay { return "All day" }
        let start = event.start.formatted(date: .omitted, time: .shortened)
        let end = event.end.formatted(date: .omitted, time: .shortened)
        return "\(start) – \(end)"
    }

    private var detail: String {
        [event.location, event.calendarTitle].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.color)
                .frame(width: 3, height: 32)
            Text(time)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 118, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .fontWeight(.medium)
                    .lineLimit(1)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if event.isHappening(at: now) {
                Text("Now")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .overlay(Capsule().strokeBorder(.separator))
            }
            if let url = event.meetingURL {
                Button("Join") { openURL(url) }
                    .buttonStyle(.invertedCapsule)
                    .font(.callout.weight(.medium))
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(isHovering ? AnyShapeStyle(.quaternary.opacity(0.5)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 10))
        .opacity(event.isOver(at: now) ? 0.5 : 1)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .contextMenu {
            if let url = event.meetingURL {
                Button("Join", systemImage: "video") { openURL(url) }
            }
            Button("Copy", systemImage: "square.on.square") { Clipboard.copy("\(event.title), \(time)") }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
        }
        .confirmationDialog("Delete “\(event.title)”?", isPresented: $isConfirmingDelete) {
            Button("Delete", role: .destructive, action: onDelete)
        } message: {
            Text("It's removed from \(event.calendarTitle) everywhere it syncs.")
        }
    }
}

private struct AccountsFooter: View {
    let names: [String]

    var body: some View {
        Text(names.isEmpty
             ? "Add Google or iCloud in System Settings → Internet Accounts to see their events here."
             : "From \(names.joined(separator: ", ")). Add more in System Settings → Internet Accounts.")
            .font(.caption)
            .foregroundStyle(.tertiary)
            .padding(.top, 28)
    }
}

private struct AccessPrompt: View {
    let onAllow: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Connect your calendar", systemImage: "calendar")
        } description: {
            Text("Evi shows events from the Calendar app on this Mac, including Google and iCloud accounts, and can add new ones.")
        } actions: {
            Button("Allow access", action: onAllow)
                .buttonStyle(.invertedCapsule)
        }
    }
}

private struct AccessDenied: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        ContentUnavailableView {
            Label("Calendar access is off", systemImage: "calendar.badge.exclamationmark")
        } description: {
            Text("Turn on Evi under Privacy & Security → Calendars.")
        } actions: {
            #if os(macOS)
            Button("Open System Settings") {
                openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
            }
            .buttonStyle(.invertedCapsule)
            #endif
        }
    }
}
