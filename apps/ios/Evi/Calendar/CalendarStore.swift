import EventKit
import Observation
import SwiftUI

@Observable
final class CalendarStore {
    enum Access { case notDetermined, granted, denied }

    private(set) var access: Access
    private(set) var events: [CalendarEvent] = []
    private(set) var writableCalendars: [CalendarInfo] = []
    private(set) var accountNames: [String] = []
    private(set) var range: DateInterval
    var selectedDay: Date

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var changes: Task<Void, Never>?

    init() {
        access = Self.currentAccess()
        let today = Calendar.current.startOfDay(for: .now)
        selectedDay = today
        range = CalendarAgenda.week(containing: today)

        // Fires for edits made anywhere: the Calendar app, a phone, a synced Google account.
        changes = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                self?.reload()
            }
        }
        reload()
    }

    var days: [AgendaDay] {
        CalendarAgenda.days(events, in: range)
    }

    var defaultCalendarID: String? {
        store.defaultCalendarForNewEvents?.calendarIdentifier ?? writableCalendars.first?.id
    }

    func requestAccess() async {
        let granted = (try? await store.requestFullAccessToEvents()) ?? false
        access = granted ? .granted : .denied
        reload()
    }

    func showWeek(of date: Date) {
        let day = Calendar.current.startOfDay(for: date)
        selectedDay = day
        range = CalendarAgenda.week(containing: day)
        reload()
    }

    // Paging keeps the same weekday selected, so Wednesday stays Wednesday.
    func moveWeek(by weeks: Int) {
        guard let date = Calendar.current.date(byAdding: .weekOfYear, value: weeks, to: selectedDay) else { return }
        showWeek(of: date)
    }

    func create(_ draft: EventDraft) throws {
        let event = EKEvent(eventStore: store)
        event.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        event.isAllDay = draft.isAllDay
        event.startDate = draft.start
        event.endDate = draft.end
        event.location = draft.location.isEmpty ? nil : draft.location
        event.notes = draft.notes.isEmpty ? nil : draft.notes
        event.calendar = draft.calendarID.flatMap(store.calendar(withIdentifier:)) ?? store.defaultCalendarForNewEvents
        try store.save(event, span: .thisEvent)
        showWeek(of: draft.start)
    }

    func delete(_ event: CalendarEvent) throws {
        // A repeating event shares one identifier across occurrences, so find the exact one by its start.
        let predicate = store.predicateForEvents(withStart: event.start, end: event.end, calendars: nil)
        guard let match = store.events(matching: predicate)
            .first(where: { $0.eventIdentifier == event.eventID && $0.startDate == event.start }) else { return }
        try store.remove(match, span: .thisEvent)
        reload()
    }

    private func reload() {
        access = Self.currentAccess()
        guard access == .granted else {
            events = []
            return
        }
        let predicate = store.predicateForEvents(withStart: range.start, end: range.end, calendars: nil)
        events = store.events(matching: predicate).map { CalendarEvent($0) }
        let calendars = store.calendars(for: .event)
        writableCalendars = calendars.filter(\.allowsContentModifications).map { CalendarInfo($0) }
        accountNames = Array(Set(calendars.compactMap { $0.source?.title })).sorted()
    }

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }
}

extension CalendarEvent {
    init(_ event: EKEvent) {
        let eventID = event.eventIdentifier ?? UUID().uuidString
        let title = (event.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(
            id: "\(eventID)@\(event.startDate.timeIntervalSince1970)",
            eventID: eventID,
            title: title.isEmpty ? "Untitled" : title,
            start: event.startDate,
            end: event.endDate,
            isAllDay: event.isAllDay,
            location: event.location?.isEmpty == false ? event.location : nil,
            calendarTitle: event.calendar?.title ?? "",
            color: event.calendar.map { Color(cgColor: $0.cgColor) } ?? .secondary,
            meetingURL: MeetingLink.find(in: [event.url?.absoluteString, event.location, event.notes])
        )
    }
}

extension CalendarInfo {
    init(_ calendar: EKCalendar) {
        self.init(id: calendar.calendarIdentifier, title: calendar.title, color: Color(cgColor: calendar.cgColor))
    }
}
