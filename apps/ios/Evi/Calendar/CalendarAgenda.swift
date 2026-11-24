import Foundation
import SwiftUI

struct CalendarEvent: Identifiable, Equatable {
    let id: String
    let eventID: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let location: String?
    let calendarTitle: String
    let color: Color
    let meetingURL: URL?

    func isHappening(at date: Date) -> Bool {
        !isAllDay && start <= date && date < end
    }

    func isOver(at date: Date) -> Bool {
        !isAllDay && end <= date
    }
}

struct CalendarInfo: Identifiable, Equatable {
    let id: String
    let title: String
    let color: Color
}

struct AgendaDay: Identifiable, Equatable {
    let day: Date
    let events: [CalendarEvent]

    var id: Date { day }
}

enum CalendarAgenda {
    // Every day of the range shows up, empty or not; a multi-day event appears on each day it covers.
    static func days(_ events: [CalendarEvent], in range: DateInterval, calendar: Calendar = .current) -> [AgendaDay] {
        var days: [AgendaDay] = []
        var day = calendar.startOfDay(for: range.start)
        while day < range.end {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            let covering = events
                .filter { $0.start < next && $0.end > day }
                .sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
            days.append(AgendaDay(day: day, events: covering))
            day = next
        }
        return days
    }

    static func week(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 7 * 24 * 3600)
    }
}

enum MeetingLink {
    private static let hosts = [
        "zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "meet.jit.si", "telemost.yandex.ru",
    ]

    static func find(in texts: [String?]) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for text in texts.compactMap({ $0 }) {
            let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches {
                guard let url = match.url, let host = url.host()?.lowercased() else { continue }
                if hosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return url }
            }
        }
        return nil
    }
}

struct EventDraft: Equatable {
    var title = ""
    var isAllDay = false
    var start: Date
    var end: Date
    var calendarID: String?
    var location = ""
    var notes = ""

    // Today starts at the next full hour, any other day at 10:00; an hour long either way.
    static func starting(on day: Date, now: Date = .now, calendarID: String?, calendar: Calendar = .current) -> EventDraft {
        let start: Date
        if calendar.isDate(day, inSameDayAs: now) {
            let hour = calendar.dateInterval(of: .hour, for: now)?.end ?? now
            start = hour
        } else {
            start = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day) ?? day
        }
        return EventDraft(start: start, end: start.addingTimeInterval(3600), calendarID: calendarID)
    }
}

enum TimeSlots {
    static let step: TimeInterval = 30 * 60

    static func day(of date: Date, calendar: Calendar = .current) -> [Date] {
        let start = calendar.startOfDay(for: date)
        return (0..<48).map { start.addingTimeInterval(Double($0) * step) }
    }

    // End times for an event starting at `start`: from half an hour to twelve hours later.
    static func after(_ start: Date) -> [Date] {
        (1...24).map { start.addingTimeInterval(Double($0) * step) }
    }

    static func duration(from start: Date, to end: Date) -> String {
        let minutes = Int(end.timeIntervalSince(start) / 60)
        if minutes < 60 { return "\(minutes) min" }
        let hours = Double(minutes) / 60
        return hours == hours.rounded() ? "\(Int(hours)) h" : String(format: "%.1f h", hours)
    }

    static func moving(_ date: Date, to day: Date, calendar: Calendar = .current) -> Date {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day) ?? day
    }
}

enum MonthGrid {
    // Six full weeks starting on the locale's first weekday, so every month fits the same grid.
    static func days(of month: Date, calendar: Calendar = .current) -> [Date] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        guard let first = calendar.date(byAdding: .day, value: -leading, to: interval.start) else { return [] }
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}
