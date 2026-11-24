import Foundation
import SwiftUI
import Testing
@testable import Evi

@Suite struct CalendarAgendaTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Bishkek")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    private func event(_ title: String, from start: Date, to end: Date, allDay: Bool = false) -> CalendarEvent {
        CalendarEvent(id: title, eventID: title, title: title, start: start, end: end, isAllDay: allDay,
                      location: nil, calendarTitle: "Work", color: .gray, meetingURL: nil)
    }

    @Test func weekStartsOnMondayAndHasSevenDays() {
        let week = CalendarAgenda.week(containing: date(25, 15), calendar: calendar)
        let days = CalendarAgenda.days([], in: week, calendar: calendar)

        #expect(week.start == date(23))
        #expect(days.count == 7)
        let isEmpty = days.allSatisfy { $0.events.isEmpty }
        #expect(isEmpty)
    }

    @Test func eventsLandOnTheirDayInTimeOrderAllDayFirst() {
        let week = CalendarAgenda.week(containing: date(25), calendar: calendar)
        let late = event("Review", from: date(25, 16), to: date(25, 17))
        let early = event("Daily", from: date(25, 10), to: date(25, 10, 30))
        let allDay = event("Birthday", from: date(25), to: date(26), allDay: true)

        let tuesday = CalendarAgenda.days([late, early, allDay], in: week, calendar: calendar)[2]

        #expect(tuesday.day == date(25))
        let titles = tuesday.events.map(\.title)
        #expect(titles == ["Birthday", "Daily", "Review"])
    }

    @Test func multiDayEventShowsOnEveryDayItCovers() {
        let week = CalendarAgenda.week(containing: date(25), calendar: calendar)
        let trip = event("Trip", from: date(24, 18), to: date(26, 9))

        let days = CalendarAgenda.days([trip], in: week, calendar: calendar)

        let counts = days.map { $0.events.count }
        #expect(counts == [0, 1, 1, 1, 0, 0, 0])
    }

    @Test func eventEndingAtMidnightStaysOnItsDay() {
        let week = CalendarAgenda.week(containing: date(25), calendar: calendar)
        let party = event("Party", from: date(25, 20), to: date(26))

        let days = CalendarAgenda.days([party], in: week, calendar: calendar)

        #expect(days[2].events.count == 1)
        #expect(days[3].events.isEmpty)
    }

    @Test func nowAndPastFollowTheClock() {
        let daily = event("Daily", from: date(25, 10), to: date(25, 10, 30))

        #expect(daily.isHappening(at: date(25, 10, 15)))
        #expect(!daily.isHappening(at: date(25, 10, 30)))
        #expect(daily.isOver(at: date(25, 11)))
        #expect(!event("Holiday", from: date(25), to: date(26), allDay: true).isOver(at: date(25, 23)))
    }

    @Test(arguments: [
        ("Join: https://us02web.zoom.us/j/123?pwd=x", "us02web.zoom.us"),
        ("https://meet.google.com/abc-defg-hij", "meet.google.com"),
        ("Teams https://teams.microsoft.com/l/meetup-join/1", "teams.microsoft.com"),
    ])
    func findsMeetingLinks(text: String, host: String) {
        #expect(MeetingLink.find(in: [nil, text])?.host() == host)
    }

    @Test func ignoresOrdinaryLinks() {
        #expect(MeetingLink.find(in: ["Agenda at https://docs.google.com/doc", "Room 4"]) == nil)
        #expect(MeetingLink.find(in: ["https://evilzoom.us/j/1"]) == nil)
    }

    @Test func draftForTodayStartsAtNextFullHour() {
        let draft = EventDraft.starting(on: date(25), now: date(25, 14, 20), calendarID: "work", calendar: calendar)

        #expect(draft.start == date(25, 15))
        #expect(draft.end == date(25, 16))
        #expect(draft.calendarID == "work")
    }

    @Test func draftForAnotherDayStartsAtTen() {
        let draft = EventDraft.starting(on: date(27), now: date(25, 14, 20), calendarID: nil, calendar: calendar)
        #expect(draft.start == date(27, 10))
    }
}

@Suite struct TimeSlotsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Bishkek")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func dayHasHalfHourSlotsFromMidnight() {
        let slots = TimeSlots.day(of: date(14, 15), calendar: calendar)
        #expect(slots.count == 48)
        #expect(slots.first == date(14, 0))
        #expect(slots.last == date(14, 23, 30))
    }

    @Test func endSlotsStartHalfAnHourLater() {
        let slots = TimeSlots.after(date(14, 9))
        #expect(slots.first == date(14, 9, 30))
        #expect(slots.last == date(14, 21))
    }

    @Test(arguments: [(30, "30 min"), (60, "1 h"), (90, "1.5 h"), (180, "3 h")])
    func durationReadsNaturally(minutes: Int, label: String) {
        let start = date(14, 9)
        #expect(TimeSlots.duration(from: start, to: start.addingTimeInterval(Double(minutes) * 60)) == label)
    }

    @Test func movingToAnotherDayKeepsTheTime() {
        #expect(TimeSlots.moving(date(14, 9, 30), to: date(20, 0), calendar: calendar) == date(20, 9, 30))
    }
}

@Suite struct MonthGridTests {
    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Bishkek")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    @Test func decemberStartsOnTheMondayBefore() {
        let calendar = calendar(firstWeekday: 2)
        let month = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        let days = MonthGrid.days(of: month, calendar: calendar)

        #expect(days.count == 42)
        #expect(days.first == calendar.date(from: DateComponents(year: 2026, month: 11, day: 30)))
        #expect(calendar.component(.weekday, from: days[0]) == 2)
    }

    @Test func sundayFirstLocalesShiftTheGrid() {
        let calendar = calendar(firstWeekday: 1)
        let month = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1))!

        #expect(MonthGrid.days(of: month, calendar: calendar).first == calendar.date(from: DateComponents(year: 2026, month: 11, day: 29)))
        #expect(MonthGrid.weekdaySymbols(calendar: calendar).first == calendar.veryShortStandaloneWeekdaySymbols[0])
    }
}
